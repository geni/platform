require 'mocha/minitest'
require 'pp'
require 'tmpdir'

ENV["RAILS_ENV"] = "test"

# This has to happen before other files are loaded
unless defined?($SKIP_COVERAGE)
  require 'simplecov'
  SimpleCov.start do
    add_filter 'config'
    add_filter 'test'
    add_filter 'vendor'
  end
end

require_relative "../test/dummy/config/environment"

module Platform
  # Including this in an ActionDispatch::IntegrationTest won't work
  # because ActionDispatch::IntegrationTest has an app method.
  module TestMixins

  private

    # The test's application.  Memoized, so every call in one test is the same record -- which is
    # what most tests want, and what the tests written before #create_app existed rely on.  Pass
    # params only on the first call; later calls ignore them.
    def app(params={})
      @app ||= create_app(params)
    end

    # An additional application, for the tests that need two of them.  Takes the same defaults as
    # #app and is not memoized, so each call is a distinct record.
    #
    # A key given explicitly wins even when its value is nil or blank, which the registered
    # callback and origin tests depend on: "an application with no callback_url" is a case with
    # its own behavior, and `||=` would have quietly filled the default back in.
    def create_app(params={})
      {
        callback_url: 'http://localhost',
        contact_email: 'dev@example.com',
        name: 'TestApp',
        url: 'http://localhost',
      }.each { |key, value| params[key] = value unless params.key?(key) }

      params[:developer] = developer unless params.key?(:developer)

      # Registered before the hardening checks went live, so the staged checks govern it.  Left
      # to default to now, every test app would fall on the strict side of the cutoff and the
      # suite would change meaning from 2026-12-09 on.  See Platform::Application#oauth_strict?.
      # Assigned in the block, not through params, so it reads the same on every branch: the
      # 3.2 one keeps created_at out of mass assignment.
      created_at = params.key?(:created_at) ? params.delete(:created_at) : Platform::Config::OAUTH_STRICT_SINCE - 1.year

      Platform::Application.create!(params) { |a| a.created_at = created_at }
    end

    def user
      @user ||= create_user
    end

    # The admin, for Platform::Admin::BaseController#validate_admin.  ::User#admin? in the dummy
    # application is a name check, so the name is the whole of what makes this user an admin.
    def admin_user
      @admin_user ||= create_user('Admin')
    end

    # An additional user.  Not memoized; #user is the memoized one.  The name matters in a couple
    # of places -- ::User#guest? and #admin? in the dummy application are name checks -- so it is
    # a parameter rather than a constant.
    def create_user(name='user name')
      ::User.create!(name: name)
    end

    def developer(user=nil)
      return Platform::Developer::Developer.find_or_create_by(user: user) unless user.nil?

      @developer ||= begin
        user = ::User.create!(name: 'Developer')
        Platform::Developer::Developer.find_or_create_by(user: user)
      end
    end

    # A throwaway media root for the tests that exercise Platform::Media::Media#write, which
    # really does resize and write a file.  Without this they would litter the dummy
    # application's public directory, since Platform::Config.media_path points there.
    def with_tmp_media_path
      dir = Dir.mktmpdir('platform-media')
      Platform::Config.stubs(:media_path).returns(dir)
      yield dir
    ensure
      FileUtils.remove_entry(dir) if dir && File.exist?(dir)
    end

    # The image the media tests resize.  512x512, so a resize is visible.
    def fixture_image
      File.new(Rails.root.join('public', 'icon.png'))
    end

  end # module TestMixins

  class TestCase < ActiveSupport::TestCase
    include Platform::TestMixins
  end # class TestCase

  class ControllerTestCase < ActionController::TestCase
    include Platform::Engine.routes.url_helpers
    include Platform::TestMixins

    def setup
      @routes = Platform::Engine.routes

      # Platform::Config keeps the current user in a thread local, and the test runner reuses the
      # thread -- so without this a test sees whoever the test before it logged in as.  It does
      # not show up in a Platform::BaseController test, because :init_platform overwrites the
      # thread local from the session on every request; Platform::Api::BaseController has no such
      # callback, and that is where the leak was visible.
      Platform::Config.reset!
    end

  private

    def login_as(user)
      user = user.user if user.is_a?(Platform::Developer::Developer)
      @request.session[:user_id] = user.id
    end

    def logout
      @request.session[:user_id] = nil
    end

    def form_authenticity_token
      @controller.send(:form_authenticity_token)
    end

    # What the action assigned for its view.  #assigns itself moved out of Rails into the
    # rails-controller-testing gem, which this suite does not carry; the controller's view assigns
    # are the same hash it used to read.
    def assigned(name)
      @controller.view_assigns[name.to_s]
    end

  end # ControllerTest
end # module Platform

class Object

  def tap_pp(*args)
    pp [*args, self]
    self
  end

end # class Object

Tr8n::Config.config[:enable_tr8n] = false

ActiveRecord::Migrator.migrations_paths = [ File.expand_path("../test/dummy/db/migrate", __dir__) ]
ActiveRecord::Migrator.migrations_paths << File.expand_path("../db/migrate", __dir__)
ActiveRecord::Migrator.migrations_paths << Tr8n::Engine.root.join("db/migrate").to_s
require "rails/test_help"

# Test-only routes.
#
# config/routes.rb routes every engine page, so the tests go through the real routes and a page
# with no route fails here.  The API is the exception: the host application routes it (geni's
# add_api_routes), so ActionController::TestCase needs a route drawn for it here.
#
# `disable_clear_and_finalize` makes #draw append instead of replacing, so config/routes.rb's own
# routes survive -- and because these come last, none of them can shadow a real route.  URL
# generation picks the first route that fits, which is still the real one wherever there is one.
#
# The load has to be forced before that, below.  Routes are lazy in Rails 8, so #draw would
# otherwise trigger the reload itself -- and Rails::Application::RoutesReloader#revert hands
# `disable_clear_and_finalize` back to false on its way out, which would leave #draw clearing the
# very routes it had just loaded.
module Platform
  TEST_ONLY_ROUTES = {
    'api/apps' => %w[index],
  }.freeze
end

Rails.application.reload_routes_unless_loaded

Platform::Engine.routes.disable_clear_and_finalize = true
Platform::Engine.routes.draw do
  Platform::TEST_ONLY_ROUTES.each do |controller, actions|
    actions.each do |action|
      match "/#{controller}/#{action}(/:id)", to: "#{controller}##{action}", via: :all
    end
  end
end
Platform::Engine.routes.disable_clear_and_finalize = false
Platform::Engine.routes.finalize!

# Load fixtures from the engine
if ActiveSupport::TestCase.respond_to?(:fixture_paths=)
  ActiveSupport::TestCase.fixture_paths = [ File.expand_path("fixtures", __dir__) ]
  ActionDispatch::IntegrationTest.fixture_paths = ActiveSupport::TestCase.fixture_paths
  ActiveSupport::TestCase.file_fixture_path = File.expand_path("fixtures", __dir__) + "/files"
  ActiveSupport::TestCase.fixtures :all
end
