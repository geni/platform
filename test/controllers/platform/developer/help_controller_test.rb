require 'test_helper'

# The developer documentation.  Like the API Explorer it skips :validate_guest_user and
# :validate_developer -- documentation is readable before signing up -- and every action runs
# :set_version, because the API reference is versioned.
class Platform::Developer::HelpControllerTest < Platform::ControllerTestCase

  # The static pages, each of which renders _navigation and so exercises the whole sidebar: the
  # version picker, the API object list and the links to every other page in here.
  #
  # rate_limits, scopes, terms, widget_doc and widget_tree are in the list but have no method on
  # the controller -- they are templates with no action.  They render all the same, and
  # _navigation links to two of them, so a 404 here would be a broken sidebar everywhere.
  %w[index reference branding oauth_intro oauth_server_side oauth_client_side
     oauth_trusted_client oauth_app_login oauth_desktop oauth_mobile oauth_device
     oauth_extensions
     sdk_js sdk_ios rate_limits scopes terms widget_doc widget_tree].each do |action|
    test action do
      get action.to_sym
      assert_response :success
    end
  end

  test 'index is reachable by a guest' do
    get :index
    assert_response :success
  end

  test 'set_version defaults to the configured api version' do
    get :index
    assert_not_nil Platform::Config.api_default_version
    assert_equal Platform::Config.api_default_version, assigned(:version)
  end

  test 'set_version takes the version asked for' do
    get :index, params: {version: '1.0.0'}
    assert_equal '1.0.0', assigned(:version)
  end

  ##########################################################################
  #### api -- the generated reference page
  ##########################################################################

  test 'api refuses a version it has no reference for' do
    get :api, params: {version: '0.0.1', path: '/profile'}
    assert_redirected_to action: :index, version: '0.0.1'
    assert_match 'Unsupported API version', flash[:trfe]
  end

  test 'api requires a path' do
    get :api
    assert_redirected_to action: :index, version: Platform::Config.api_default_version
    assert_match 'API path must be provided', flash[:trfe]
  end

  test 'api refuses a path the reference does not describe' do
    stub_reference

    get :api, params: {path: '/nonesuch'}
    assert_redirected_to action: :index, version: Platform::Config.api_default_version
    assert_match 'Unsupported API path', flash[:trfe]
  end

  test 'api documents an object' do
    stub_reference

    get :api, params: {path: '/profile'}
    assert_response :success
    assert_equal '/profile', assigned(:api)[:path]
  end

  # A leading slash leaves an empty first element behind when the path is split, which the action
  # drops before looking the object up.
  # A host application's reference yml may put tr8n_params alongside a description, so that a
  # count or a limit it configures elsewhere appears in the prose rather than being written out
  # twice.  The page used to pass the description to tr() with no parameters at all, so a host
  # that did this got the braces rendered to the reader.
  test 'api interpolates the tr8n_params a description names' do
    Platform::Config.stubs(:api_reference).returns(HashWithIndifferentAccess.new(
      'profile' => {
        'path'        => '/profile',
        'description' => 'Returns up to {count} relatives',
        'tr8n_params' => {'count' => 25},
        'actions'     => {},
      }
    ))

    get :api, params: {path: '/profile'}
    assert_response :success
    assert_match 'Returns up to 25 relatives', response.body
    assert_no_match(/\{count\}/, response.body)
  end

  test 'api documents an object named without a leading slash' do
    stub_reference

    get :api, params: {path: 'profile'}
    assert_response :success
    assert_equal '/profile', assigned(:api)[:path]
  end

  # One segment and a :default_action on the object means "document that action".
  test 'api falls through to the object\'s default action' do
    stub_reference

    get :api, params: {path: '/union'}
    assert_response :success
    assert_equal '/union-partners', assigned(:api)[:path]
    assert_equal '/union', assigned(:api)[:parent][:path]
  end

  test 'api documents an action of an object' do
    stub_reference

    get :api, params: {path: '/profile/immediate-family'}
    assert_response :success
    assert_equal '/profile-immediate-family', assigned(:api)[:path]
    assert_equal '/profile', assigned(:api)[:parent][:path]
  end

  # Two segments where the object has no such action.  The action says so and renders the object
  # it did find rather than redirecting.
  test 'api reports an action the object does not have' do
    stub_reference

    get :api, params: {path: '/profile/nonesuch'}
    assert_response :success
    # On the page rather than in flash[]: the response renders, and tr8n's _flashes partial shows
    # the message and clears it on the way past.
    assert_match 'Unsupported API path', response.body
    assert_equal '/profile', assigned(:api)[:path]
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
    assert_match 'does not currently define any scopes', response.body
    assert_no_match(/Available scopes/, response.body)
  end

  test 'the navigation offers no scopes link when no scopes are defined' do
    get :oauth_intro
    assert_no_match(/help\/scopes/, response.body)
  end

  test 'the scopes page lists the catalog when scopes are defined' do
    with_scopes('user_photos' => 'Access the photos you have uploaded.') do
      get :scopes
      assert_response :success
      assert_match 'Available scopes', response.body
      assert_match 'user_photos', response.body
      assert_match 'Access the photos you have uploaded.', response.body
      assert_no_match(/does not currently define any scopes/, response.body)
    end
  end

  test 'the navigation offers the scopes link when scopes are defined' do
    with_scopes('user_photos' => 'Access the photos you have uploaded.') do
      get :oauth_intro
      assert_match 'help/scopes', response.body
    end
  end

  test 'the example urls name a real scope when scopes are defined' do
    with_scopes('user_photos' => 'Access the photos you have uploaded.') do
      get :oauth_intro
      assert_match 'scope=user_photos', response.body
    end
  end

  # The gap that testing Platform::Config.enable_scopes? alone left open.  An administrator can
  # turn the switch on before populating platform_scopes, and in that window the pages used to
  # claim scopes existed and the example URLs emitted a bare "&scope=" with nothing after it.
  test 'an enabled switch with an empty catalog reads as no scopes at all' do
    with_scopes({}) do
      get :scopes
      assert_response :success
      assert_match 'does not currently define any scopes', response.body
      assert_no_match(/Available scopes/, response.body)

      get :oauth_intro
      assert_response :success
      assert_no_match(/&scope=/, response.body)
      assert_no_match(/help\/scopes/, response.body)
      assert_match 'does not currently define any scopes', response.body
    end
  end

private

  # Turn the scope system on with exactly the catalog the test names.
  #
  # Clearing the table first, because the test database is seeded with the default scopes by
  # Platform::Config.init_default_scopes.  Leaving those in place made the empty-catalog case
  # untestable and made the example URLs pick a seeded keyword rather than the one under test.
  # The rows come back with the transaction around each test; the config switch does not, so that
  # is restored by hand.
  def with_scopes(scopes)
    original = Platform::Config.config[:enable_scopes]
    Platform::Config.config[:enable_scopes] = true

    Platform::Scope.delete_all

    scopes.each_with_index do |(keyword, description), index|
      Platform::Scope.create!(keyword: keyword, description: description, position: index)
    end

    yield
  ensure
    Platform::Config.config[:enable_scopes] = original
  end

  # The API reference is host configuration -- a directory of yml files under
  # Platform::Config.api[:config_path], naming the host's own API objects -- so the gem ships
  # none and there is nothing to document without this.
  def stub_reference
    Platform::Config.stubs(:api_reference).returns(HashWithIndifferentAccess.new(
      'profile' => {
        'path'        => '/profile',
        'description' => 'A person',
        'actions'     => {
          'immediate-family' => {'path' => '/profile-immediate-family', 'description' => 'Parents, partners and children'},
        },
      },
      'union' => {
        'path'           => '/union',
        'description'    => 'A marriage or partnership',
        'default_action' => 'partners',
        'actions'        => {'partners' => {'path' => '/union-partners', 'description' => 'The two people in it'}},
      }
    ))
  end

end # class Platform::Developer::HelpControllerTest
