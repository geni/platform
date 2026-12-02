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

  # Generated methods are rejected as well as the untestable ones.  Rails 3.0 compiles the
  # before_filter conditions into a public method on the controller class itself --
  # _one_time_conditions_valid_802? -- so deriving actions from public_instance_methods picks it
  # up and then fails trying to render it.  No action starts with an underscore or ends in ?, !
  # or =, which is a rule that holds whatever a given Rails version decides to define here.
  ACTIONS = (Platform::Developer::HelpController.public_instance_methods(false).map { |m| m.to_s }.
               reject { |name| name =~ /\A_/ or name =~ /[?!=]\z/ } - UNTESTABLE).sort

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

  #########################################################
  # Scopes
  #
  # The documentation has to be right in three states, because what is true about scopes is host
  # configuration rather than anything this gem decides: the switch off, the switch on with a
  # populated catalog, and the switch on with an empty one.
  #########################################################

  test 'the scopes page says so when no scopes are defined' do
    get :scopes
    assert_response :success
    assert_match 'does not currently define any scopes', @response.body
    assert_no_match(/Available scopes/, @response.body)
  end

  test 'the navigation offers no scopes link when no scopes are defined' do
    get :oauth_intro
    assert_no_match(/help\/scopes/, @response.body)
  end

  test 'the scopes page lists the catalog when scopes are defined' do
    with_scopes('user_photos' => 'Access the photos you have uploaded.') do
      get :scopes
      assert_response :success
      assert_match 'Available scopes', @response.body
      assert_match 'user_photos', @response.body
      assert_match 'Access the photos you have uploaded.', @response.body
      assert_no_match(/does not currently define any scopes/, @response.body)
    end
  end

  test 'the navigation offers the scopes link when scopes are defined' do
    with_scopes('user_photos' => 'Access the photos you have uploaded.') do
      get :oauth_intro
      assert_match 'help/scopes', @response.body
    end
  end

  test 'the example urls name a real scope when scopes are defined' do
    with_scopes('user_photos' => 'Access the photos you have uploaded.') do
      get :oauth_intro
      assert_match 'scope=user_photos', @response.body
    end
  end

  # The gap that testing Platform::Config.enable_scopes? alone left open.  An administrator can
  # turn the switch on before populating platform_scopes, and in that window the pages used to
  # claim scopes existed and the example URLs emitted a bare "&scope=" with nothing after it.
  test 'an enabled switch with an empty catalog reads as no scopes at all' do
    with_scopes({}) do
      get :scopes
      assert_response :success
      assert_match 'does not currently define any scopes', @response.body
      assert_no_match(/Available scopes/, @response.body)

      get :oauth_intro
      assert_response :success
      assert_no_match(/&scope=/, @response.body)
      assert_no_match(/help\/scopes/, @response.body)
      assert_match 'does not currently define any scopes', @response.body
    end
  end

private

  # Turn the scope system on with exactly the catalog the test names.
  #
  # Clearing the table first, because the test database is seeded with the default scopes by
  # Platform::Config.init_default_scopes.  Leaving those in place made the empty-catalog case
  # untestable and made the example URLs pick a seeded keyword rather than the one under test --
  # which is how this helper was wrong the first time.  The rows come back with the transaction
  # around each test; the config switch does not, so that is restored by hand.
  def with_scopes(scopes)
    original = Platform::Config.config[:enable_scopes]
    Platform::Config.config[:enable_scopes] = true

    Platform::Scope.delete_all

    scopes.each_with_index do |(keyword, description), index|
      Platform::Scope.create!(:keyword => keyword, :description => description, :position => index)
    end

    yield
  ensure
    Platform::Config.config[:enable_scopes] = original
  end
end
