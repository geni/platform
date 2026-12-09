require_relative '../../../test_helper'

class Platform::OauthControllerTest < ActionController::TestCase

  test 'authorize requires login' do
    get :authorize
    assert_template 'authorize_failure'
  end

  # Ticket 18822
  test 'authorize gracefully fails if no client app' do
    login_as user
    get :authorize, :client_id => 'invalid', :redirect_uri => 'http://foo.com/callback'
    assert_response :redirect
    assert_match 'invalid', @response.body
  end

  test 'get authorize' do
    login_as user
    token = app.create_request_token(user, callback_url)

    get :authorize, :client_id => app.id
    assert_response :success
    assert_template 'authorize_web'
  end


  ##########################################################################
  #### The refresh_token grant and its grace period
  ####
  #### RFC 9700 section 4.14.2 asks for family revocation on replay and leaves the detection
  #### window to the implementation; Okta's refresh token rotation ships that allowance as its
  #### grace period.
  ##########################################################################

  # The response has to carry a refresh token a client can actually present again.  This is the
  # assertion that catches handing back a digested token's unrecoverable value: refresh tokens are
  # in oauth_hashed_token_types, so OauthToken#client_token answers nil for any row read back from
  # the database, and a reply built from one would serialize "refresh_token": null.
  test 'the refresh grant returns a usable refresh token' do
    refresh = app.create_refresh_token(user)

    get :request_token, :grant_type => 'refresh_token', :refresh_token => refresh.client_token,
                        :client_id => app.key, :client_secret => app.secret
    assert_response :success

    result = JSON.parse(@response.body)

    assert result['refresh_token'].present?, "no refresh token in #{@response.body}"
    assert result['access_token'].present?,  "no access token in #{@response.body}"

    # Presentable: the value in the reply finds the row it names, and that row is usable.
    issued = Platform::Oauth::RefreshToken.find_by_presented_token(result['refresh_token'])
    assert_not_nil issued, 'the returned value should find its row'
    assert issued.valid_token?
  end

  # Two presentations of one token inside the window: the second is a retry, and it is served
  # rather than answered by revoking everything the user has.
  test 'a second refresh inside the grace period is served, not revoked' do
    refresh   = app.create_refresh_token(user)
    presented = refresh.client_token

    get :request_token, :grant_type => 'refresh_token', :refresh_token => presented,
                        :client_id => app.key, :client_secret => app.secret
    assert_response :success
    first = JSON.parse(@response.body)

    get :request_token, :grant_type => 'refresh_token', :refresh_token => presented,
                        :client_id => app.key, :client_secret => app.secret
    assert_response :success
    second = JSON.parse(@response.body)

    assert second['refresh_token'].present?, "no refresh token in #{@response.body}"
    assert_not_equal first['refresh_token'], second['refresh_token'],
                     'the value cannot be replayed, so the retry gets its own'

    # And the first caller's token is still good: it was not swept up by a revocation.
    # #find_by_presented_token is a lookup rather than a validity check -- it answers invalidated
    # rows too -- so the liveness is what gets asserted.
    first_issued = Platform::Oauth::RefreshToken.find_by_presented_token(first['refresh_token'])
    assert_not_nil first_issued
    assert first_issued.valid_token?, 'the first caller should not have been revoked by the retry'
  end

  # Outside the window the strict behavior stands: two holders, and the family goes.
  test 'a second refresh outside the grace period revokes the family' do
    refresh   = app.create_refresh_token(user)
    presented = refresh.client_token

    get :request_token, :grant_type => 'refresh_token', :refresh_token => presented,
                        :client_id => app.key, :client_secret => app.secret
    assert_response :success
    first = JSON.parse(@response.body)

    # Push the exchange out of the window rather than waiting for it.
    exchanged = Platform::Oauth::RefreshToken.find(refresh.id)
    stale     = exchanged.class.connection.quoted_date(
                  Platform::Oauth::RefreshToken.now_in_database_timezone -
                    Platform::Config.oauth_refresh_token_grace_period - 60)
    exchanged.class.connection.update(
      "UPDATE #{exchanged.class.table_name} SET exchanged_at = '#{stale}' WHERE id = #{exchanged.id.to_i}"
    )

    get :request_token, :grant_type => 'refresh_token', :refresh_token => presented,
                        :client_id => app.key, :client_secret => app.secret

    result = JSON.parse(@response.body)
    assert_equal 'invalid_grant', result['error']
    assert_match 'revoked',       result['error_description']

    # The family is gone, including the replacement the first caller is holding.  The row survives
    # the sweep -- #revoke_all_for invalidates rather than deletes -- so this asserts that it can no
    # longer be used, not that it has vanished.
    first_issued = Platform::Oauth::RefreshToken.find_by_presented_token(first['refresh_token'])
    assert_not_nil first_issued
    assert first_issued.invalidated?, 'the family revocation should have swept this up'
    assert !first_issued.valid_token?
  end

  # Ticket 19135
  test 'grant_type password allowed' do
    user.update_attributes!(:name => 'foo', :password => 'bar')
    app.allow_grant_type_password!

    get :request_token, :grant_type => 'password', :client_id => app.key, :client_secret => app.secret, :username => 'foo', :password => 'bar'
    assert_response :success

    assert_match 'access_token', @response.body
  end

  # Ticket 19193
  test 'grant_type password allowed iphone' do
    user.update_attributes!(:name => 'foo', :password => 'bar')
    app.allow_grant_type_password!

    @request.user_agent = 'iPhone'
    get :request_token, :grant_type => 'password', :client_id => app.key, :client_secret => app.secret, :username => 'foo', :password => 'bar'
    assert_response :success

    # scope joined this list when the grant started reporting what it actually granted rather
    # than echoing what was asked for.  RFC 6749 section 5.1 makes scope REQUIRED in the response
    # when the granted scope differs from the requested one, and now that #granted_scope can
    # narrow, this is the only way a client can tell that it was narrowed.
    expected = ['access_token', 'expires_in', 'refresh_token', 'scope']
    assert_equal expected, JSON.parse(@response.body).keys.sort, 'iPhone clients should get json'
  end

  # Ticket 19135
  test 'grant_type password denied' do
    get :request_token, :grant_type => 'password', :client_id => app.key
    assert_response :unauthorized
    assert_match 'not authorized', @response.body
  end

  # Ticket 19135
  test 'request_token with invalid client key' do
    get :request_token, :grant_type => 'password', :client_id => 'invalid'
    assert_response :unauthorized
    assert_match 'invalid client application id', @response.body
  end

  # Ticket 19177
  test 'validate_token invalid token' do
    get :validate_token, :access_token => 'invalid'
    assert_response :bad_request

    result = JSON.parse(@response.body)
    assert_equal 'invalid_token', result['error']
    assert_match 'invalid token', result['error_description']
  end

  # Ticket 19177
  test 'validate_token valid token' do
    access_token = Platform::Oauth::AccessToken.create!(:user => user, :application => app, :token => "foo_#{Time.now.to_f}")
    get :validate_token, :access_token => access_token.token
    assert_response :success

    assert_equal 'OK', JSON.parse(@response.body)['result']
  end

  # Ticket 16124
  test 'invalidate_token' do
    access_token = Platform::Oauth::AccessToken.create(:user => user, :application => app, :token => "foo_#{Time.now.to_f}")
    get :invalidate_token, :access_token => access_token.token
    assert_response :success
    assert_equal 'OK', JSON.parse(@response.body)['result'] # Ticket 19267
  end

  ##########################################################################
  #### Applications held to every check, whatever Registry.oauth.enforce says
  ####
  #### The switches stage each check for applications that already work.  A public client, and
  #### an application registered after the checks went live, have no pre-hardening integration
  #### to protect, so #oauth_violation! rejects for them instead of logging.  See
  #### Platform::Application#oauth_strict?.
  ##########################################################################

  test 'a public client cannot exchange a code issued without a challenge' do
    assert !Platform::Config.oauth_enforce?(:pkce),
           'this test is only meaningful while the pkce switch is off'

    app.public_client!
    token = app.create_request_token(user, callback_url)

    get :request_token, :grant_type => 'authorization_code', :client_id => app.key,
                        :code => token.client_token, :redirect_uri => callback_url

    assert_response :bad_request
    result = JSON.parse(@response.body)
    assert_equal 'invalid_request', result['error']
    assert_match 'code_challenge', result['error_description']
  end

  # The interception case: the legitimate client sent a challenge, and whoever intercepted the
  # code redeems it without the verifier.
  test 'a public client cannot exchange a code bound to a challenge without its verifier' do
    assert !Platform::Config.oauth_enforce?(:pkce),
           'this test is only meaningful while the pkce switch is off'

    app.public_client!
    token = app.create_request_token(user, callback_url, 'basic',
                                     Platform::Config.oauth_request_token_lifetime, pkce_challenge)

    get :request_token, :grant_type => 'authorization_code', :client_id => app.key,
                        :code => token.client_token, :redirect_uri => callback_url

    assert_response :bad_request
    result = JSON.parse(@response.body)
    assert_equal 'invalid_grant', result['error']
    assert_match 'code_verifier', result['error_description']
  end

  test 'a public client that presents its verifier is issued a token' do
    app.public_client!
    token = app.create_request_token(user, callback_url, 'basic',
                                     Platform::Config.oauth_request_token_lifetime, pkce_challenge)

    get :request_token, :grant_type => 'authorization_code', :client_id => app.key,
                        :code => token.client_token, :redirect_uri => callback_url,
                        :code_verifier => PKCE_VERIFIER

    assert_response :success
    assert JSON.parse(@response.body)['access_token'].present?
  end

  # The staging is still what governs an application that predates the checks.
  test 'a pre-existing confidential app missing its verifier is only logged' do
    assert !app.oauth_strict?, 'the test helper app must predate OAUTH_STRICT_SINCE'

    token = app.create_request_token(user, callback_url, 'basic',
                                     Platform::Config.oauth_request_token_lifetime, pkce_challenge)

    get :request_token, :grant_type => 'authorization_code', :client_id => app.key,
                        :client_secret => app.secret,
                        :code => token.client_token, :redirect_uri => callback_url

    assert_response :success
    assert JSON.parse(@response.body)['access_token'].present?
  end

  test 'an application registered after the cutoff is held to every check' do
    assert !Platform::Config.oauth_enforce?(:client_secret),
           'this test is only meaningful while the client_secret switch is off'

    fresh = Platform::Application.create!(:callback_url => 'http://localhost', :url => 'http://localhost',
                                          :contact_email => 'dev@geni.com', :name => 'FreshApp',
                                          :developer => developer(user)) do |a|
      # Not through mass assignment, which the attr_accessible allowlist would silently drop.
      a.created_at = Platform::Config::OAUTH_STRICT_SINCE + 1.day
    end
    assert fresh.oauth_strict?

    token = fresh.create_request_token(user, callback_url)

    get :request_token, :grant_type => 'authorization_code', :client_id => fresh.key,
                        :code => token.client_token, :redirect_uri => callback_url

    assert_response :unauthorized
    assert_equal 'invalid_client', JSON.parse(@response.body)['error']
  end

  test 'oauth_strict? draws the line at OAUTH_STRICT_SINCE' do
    cutoff = Platform::Config::OAUTH_STRICT_SINCE

    # created_at assigned directly: it is not in the attr_accessible allowlist.
    registered_at = lambda { |time| Platform::Application.new.tap { |a| a.created_at = time } }

    assert !registered_at.call(cutoff - 1).oauth_strict?
    assert  registered_at.call(cutoff).oauth_strict?
    assert !Platform::Application.new.oauth_strict?, 'an unsaved application has no history to judge'

    legacy = registered_at.call(cutoff - 1)
    legacy.public_client
    assert legacy.oauth_strict?, 'a public client is strict whenever it was registered'
  end

  ##########################################################################
  #### The device authorization grant, RFC 8628
  ####
  #### The status codes are the point of most of these.  Section 3.5 hands its four polling
  #### errors to RFC 6749 section 5.2, which makes them 400s -- including
  #### authorization_pending, which is the expected answer for most of a device authorization
  #### rather than a failure.  They used to fall through to a 200, so a client that branched on
  #### the HTTP status saw every poll succeed.
  ##########################################################################

  DEVICE_GRANT = 'urn:ietf:params:oauth:grant-type:device_code'.freeze

  test 'device_authorization returns a code pair the client can poll with' do
    post :device_authorization, :client_id => app.key
    assert_response :success

    result = JSON.parse(@response.body)

    assert result['device_code'].present?, "no device_code in #{@response.body}"
    assert result['user_code'].present?,   "no user_code in #{@response.body}"
    assert result['verification_uri'].present?
    assert result['expires_in'].to_i > 0
    assert_equal Platform::Config.oauth_device_poll_interval, result['interval']

    # The device_code is presentable and the user_code is the formatted one, not the stored form.
    assert_not_nil Platform::Oauth::DeviceCode.find_by_presented_token(result['device_code'])
    assert_match(/-/, result['user_code'])
  end

  test 'device_authorization requires POST' do
    get :device_authorization, :client_id => app.key
    assert_response :bad_request
    assert_equal 'invalid_request', JSON.parse(@response.body)['error']
  end

  test 'polling before the user approves is authorization_pending, and a 400' do
    code = app.create_device_code

    get :request_token, :grant_type => DEVICE_GRANT, :client_id => app.key,
                        :device_code => code.device_code

    assert_response :bad_request
    assert_equal 'authorization_pending', JSON.parse(@response.body)['error']
  end

  test 'polling after the user approves returns a token' do
    code = app.create_device_code
    code.user = user
    code.authorize!

    get :request_token, :grant_type => DEVICE_GRANT, :client_id => app.key,
                        :device_code => code.device_code

    assert_response :success
    result = JSON.parse(@response.body)

    assert result['access_token'].present?,  "no access token in #{@response.body}"
    assert result['refresh_token'].present?, "no refresh token in #{@response.body}"
    assert result['expires_in'].to_i > 0
  end

  test 'polling a denied code is access_denied, and a 400' do
    code = app.create_device_code
    code.invalidate!

    get :request_token, :grant_type => DEVICE_GRANT, :client_id => app.key,
                        :device_code => code.device_code

    assert_response :bad_request
    assert_equal 'access_denied', JSON.parse(@response.body)['error']
  end

  test 'polling an expired code is expired_token, and a 400' do
    code = app.create_device_code
    expire(code)

    get :request_token, :grant_type => DEVICE_GRANT, :client_id => app.key,
                        :device_code => code.device_code

    assert_response :bad_request
    assert_equal 'expired_token', JSON.parse(@response.body)['error']
  end

  # The replay check runs before the denied check, because the exchange both records exchanged_at
  # and invalidates the row -- so a consumed code is also an invalidated one, and answering
  # access_denied here would tell a client the user had refused a request they in fact approved.
  test 'presenting an exchanged code again is invalid_grant, not access_denied' do
    code = app.create_device_code
    code.user = user
    code.authorize!

    get :request_token, :grant_type => DEVICE_GRANT, :client_id => app.key,
                        :device_code => code.device_code
    assert_response :success

    presented = code.device_code
    get :request_token, :grant_type => DEVICE_GRANT, :client_id => app.key,
                        :device_code => presented

    assert_response :bad_request
    assert_equal 'invalid_grant', JSON.parse(@response.body)['error']
  end

  test 'polling without a device_code is invalid_request' do
    get :request_token, :grant_type => DEVICE_GRANT, :client_id => app.key

    assert_response :bad_request
    assert_equal 'invalid_request', JSON.parse(@response.body)['error']
  end

  ##########################################################################
  #### The pages a person has to be able to use
  ####
  #### Everything above this point talks to the endpoints directly, posting the parameters a
  #### browser would have posted.  That is how the interactive half of this controller came to
  #### have no coverage at all: a consent screen whose form never reaches the page still answers
  #### 200, and a test that posts :authorize itself never notices that nobody could have.
  ####
  #### So these tests render, and they look for the form element and the control that answers
  #### rather than for the page around them.  A template can lose a whole block -- the form tag,
  #### every field inside it, the submit button -- and still return a page with a heading, the
  #### application's name and the right HTTP status on it.
  ##########################################################################

  # display=hidden is deliberately not in this list.  A consent form inside a hidden iframe can
  # never be clicked, so that case answers the opener over the xd channel instead of rendering --
  # which is its own test, below.
  CONSENT_DISPLAYS = %w[web popup iframe mobile desktop fluid].freeze

  test 'the consent form renders on every display that shows one' do
    login_as user

    failures = []

    CONSENT_DISPLAYS.each do |display|
      get :authorize, :client_id => app.id, :response_type => 'code', :display => display

      unless @response.success?
        failures << "#{display}: responded #{@response.response_code}"
        next
      end

      body = @response.body

      failures << "#{display}: the consent fields are not inside a form" unless platform_form_rendered?(body, 'auth_form')
      failures << "#{display}: no authorize field to carry the answer" unless body.include?('name="authorize"')
      failures << "#{display}: no Accept handler to submit the form" unless body.include?('doAccept')
    end

    assert_equal [], failures, "the consent screen did not render:\n  #{failures.join("\n  ")}"
  end

  # PKCE's challenge arrives on the GET and is only used once the user clicks Allow, so it has to
  # make the round trip through this form.  If the form is lost the challenge is lost with it, and
  # the client's later code_verifier has nothing to be checked against.
  test 'the consent form carries the pkce challenge through to the post' do
    login_as user
    challenge = 'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM'

    get :authorize, :client_id => app.id, :response_type => 'code',
                    :code_challenge => challenge, :code_challenge_method => 'S256'

    assert_response :success
    assert platform_form_rendered?(@response.body, 'auth_form'), 'the consent form did not render'
    assert_match challenge, @response.body
    assert_match 'S256', @response.body
  end

  test 'display=hidden answers the opener rather than rendering a form nobody can click' do
    login_as user

    get :authorize, :client_id => app.id, :response_type => 'code', :display => 'hidden'

    assert_response :success
    assert_template 'xd'
    assert_no_match(/auth_form/, @response.body)
  end

  test 'the device code page renders a form to type the code into' do
    login_as user

    get :device

    assert_response :success
    assert platform_form_rendered?(@response.body), 'the device code form did not render'
    assert_match 'name="user_code"', @response.body
  end

  test 'the device confirmation page renders both answers as submit buttons' do
    login_as user
    code = app.create_device_code

    post :device, :user_code => code.user_code_for_display

    assert_response :success
    assert_template 'device_confirm'
    assert platform_form_rendered?(@response.body), 'the device confirmation form did not render'

    # Named the same, valued differently: it is the one form, and which button was pressed is the
    # whole answer.  Losing the form turns both buttons into no-ops.
    assert_match 'name="authorize"', @response.body
    assert_match 'value="1"', @response.body
    assert_match 'value="0"', @response.body
    assert_match app.name, @response.body
  end

  # The desktop flow lands here, and the script is the entire page: it reads the response out of
  # the URL fragment and hands it to the opener.  No form to lose, but the same block syntax, and
  # the same silence if it goes -- a blank page and a desktop application that waits forever.
  test 'the desktop landing pages render their script' do
    login_as user

    get :auth_success
    assert_response :success
    assert_match '<script', @response.body

    get :auth_failed
    assert_response :success
    assert_match '<script', @response.body
  end

private

  PKCE_VERIFIER = 'v' * 64

  def pkce_challenge
    { :code_challenge        => Base64.urlsafe_encode64(OpenSSL::Digest::SHA256.digest(PKCE_VERIFIER)).delete('='),
      :code_challenge_method => 'S256' }
  end

  def callback_url
    'http://callback.url'
  end

  # Put a token's expiry in the past.
  #
  # An UPDATE rather than #update_attributes(:valid_to => ...).  valid_to is not in
  # Platform::Oauth::OauthToken's attr_accessible list, and on the branch where
  # whitelist_attributes is on the assignment is dropped without a word -- so the row stayed live,
  # the poll answered authorization_pending, and the test asserting expired_token failed for a
  # reason nothing in it mentions.  Writing the column directly means the same thing everywhere,
  # the way #clear_expiry in oauth_token_test.rb already does.
  def expire(token)
    token.class.connection.update(
      "UPDATE #{token.class.table_name} SET valid_to = '#{1.minute.ago.to_s(:db)}' " \
      "WHERE id = #{token.id.to_i}")
    token.reload
  end

end
