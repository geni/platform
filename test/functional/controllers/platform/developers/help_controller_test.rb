require_relative '../../../../test_helper'

# Every page of the developer documentation, rendered.
#
# These pages had no coverage at all until this test, which is how they came to be unrenderable
# without anybody noticing: api.default_version is absent from the config template this gem ships,
# so Platform::Config.api_reference(nil) returned nil and the help navigation called .keys on it.
# One missing config key took out all sixteen pages, in every application generated from the
# template, and the whole suite stayed green because nothing ever asked for one.
#
# Deriving the actions from the controller rather than listing them, so a page added later is
# covered by the time it is reachable.
class Platform::Developer::HelpControllerTest < ActionController::TestCase

  # :api documents a single API reference path and redirects without one -- it has its own test
  # below rather than being asked to render bare.  :branding and :terms render /company/_branding
  # and /company/_api_terms_of_use, partials the host application owns and this gem does not ship,
  # so neither can render here at all.
  UNTESTABLE = ['api', 'branding', 'terms'].freeze

  ACTIONS = (Platform::Developer::HelpController.public_instance_methods(false).map { |m| m.to_s } - UNTESTABLE).sort

  # Collecting the failures rather than asserting inside the loop: one broken page should not hide
  # the state of the thirteen after it, which is most of the value of a test like this.
  test 'every help page renders' do
    assert ACTIONS.length > 10, "parsed too few help actions: #{ACTIONS.inspect}"

    failures = []

    ACTIONS.each do |action|
      begin
        get action.to_sym
        failures << "#{action}: responded #{@response.response_code}" unless @response.success?
      rescue Exception => ex
        failures << "#{action}: #{ex.class} #{ex.message.to_s.split("\n").first}"
      end
    end

    assert_equal [], failures, "help pages failed to render:\n  #{failures.join("\n  ")}"
  end

  test 'help pages render for every supported api version' do
    Platform::Config.api_supported_versions.each do |version|
      get :oauth_intro, :version => version
      assert_response :success, "oauth_intro did not render for version #{version}"
    end
  end

  test 'the api reference page redirects without a path' do
    get :api
    assert_redirected_to :action => :index, :version => Platform::Config.api_default_version
  end

end
