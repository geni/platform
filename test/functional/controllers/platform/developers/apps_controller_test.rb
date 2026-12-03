require_relative '../../../../test_helper'

class Platform::Developer::AppsControllerTest < ActionController::TestCase

  test 'apps requires login' do
    get :index
    assert_redirected_to Platform::Config.default_url
  end

  test 'apps' do
    login_as user
    get :index
    assert_redirected_to '/platform/developer/registration'
  end

  test 'new requires login' do
    get :new
    assert_redirected_to Platform::Config.default_url
  end

  test 'new' do
    login_as developer
    get :new
    assert_response :success
    assert platform_form_rendered?(@response.body), 'the registration form did not render'
  end

  test 'create requires login' do
    get :create
    assert_redirected_to Platform::Config.default_url
  end

  test 'create successful' do
    login_as developer

    assert_difference 'Platform::Application.count' do
      post :create, :application => {:name => 'TestApp', :url => 'http://localhost', :callback_url => 'http://localhost', :contact_email => 'dev@geni.com'}, :authenticity_token => form_authenticity_token
    end

    app = Platform::Application.first(:order => 'id desc')
    assert_redirected_to :action => :index, :id => app.id
    # And again as a literal path.  These redirects were once written out by hand as
    # "/developer/apps/index/#{id}" -- correct-looking, and missing whatever prefix the host mounts
    # this engine under, so a developer who registered an application landed on a 404.  The
    # assertion above does catch that, but only because it generates its expectation from the
    # engine's route set; the pair of them agree with each other whatever that route set says.  One
    # assertion that names the path outright is what pins the mount prefix itself.  The dummy
    # application mounts the engine at /platform.
    assert_equal "/platform/developer/apps/index/#{app.id}",
                 URI.parse(@response.redirect_url).path
    # Rails 3.0 uses @response.flash, Rails 3.1+ uses flash
    flash_accessor = defined?(Rails::VERSION) && Rails::VERSION::MAJOR == 3 && Rails::VERSION::MINOR >= 1 ? flash : @response.flash
    assert_match 'registered', flash_accessor[:trfn]
    assert_nil flash_accessor[:trfe]

    assert_equal 'TestApp', app.name
    assert_not_nil app.key
    assert_not_nil app.secret
  end

  test 'create failure' do
    login_as developer

    assert_no_difference 'Platform::Application.count' do
      post :create, :application => {:name => 'TestApp', :url => '\0'}, :authenticity_token => form_authenticity_token
      assert_response :success
    end

    # Rails 2.3 uses 'new.html.erb', Rails 3.0+ uses 'platform/developer/apps/new'
    if defined?(Rails::VERSION) && Rails::VERSION::MAJOR >= 3
      assert_template 'platform/developer/apps/new'
    else
      assert_template 'new.html.erb'
    end
    # Rails 3.0 uses @response.flash, Rails 3.1+ uses flash
    flash_accessor = defined?(Rails::VERSION) && Rails::VERSION::MAJOR == 3 && Rails::VERSION::MINOR >= 1 ? flash : @response.flash
    assert_nil flash_accessor[:trfn]
    assert_match 'invalid', flash_accessor[:error]
  end

  test 'edit requires login' do
    test_app = app
    get :edit, :id => test_app.id
    assert_redirected_to Platform::Config.default_url
  end

  test 'edit' do
    login_as developer
    app = developer.applications.create!(:name => 'TestApp', :url => 'http://localhost', :callback_url => 'http://localhost', :contact_email => 'dev@geni.com')
    get :edit, :id => app.id
    assert_response :success
    assert platform_form_rendered?(@response.body), 'the edit form did not render'
  end

  # The remaining two pages that render a form here.  Both were written with the Rails 2.3
  # block-helper syntax and asserting on the status code alone would not have noticed either of
  # them coming back without the form.
  test 'the new version page renders its form' do
    login_as developer
    app = developer.applications.create!(:name => 'TestApp', :url => 'http://localhost', :callback_url => 'http://localhost', :contact_email => 'dev@geni.com')

    get :create_version, :id => app.id

    assert_response :success
    assert platform_form_rendered?(@response.body), 'the new version form did not render'
  end

  test 'the scopes lightbox renders its script' do
    login_as developer
    app = developer.applications.create!(:name => 'TestApp', :url => 'http://localhost', :callback_url => 'http://localhost', :contact_email => 'dev@geni.com')

    get :lb_scopes, :id => app.id

    assert_response :success
    assert_match '<script', @response.body
  end

  test 'update requires login' do
    test_app = app
    put :update, :id => test_app.id
    assert_redirected_to Platform::Config.default_url
  end

  test 'update' do
    login_as developer
    app = developer.applications.create!(:name => 'TestApp', :url => 'http://localhost', :callback_url => 'http://localhost', :contact_email => 'dev@geni.com')

    put :update, :id => app.id, :application => {:name => 'Updated'}, :authenticity_token => form_authenticity_token
    assert_redirected_to :controller => 'platform/developer/apps', :action => :index, :id => app.id

    app.reload
    assert_equal 'Updated', app.name, 'Name should have changed'
  end

  ##########################################################################
  #### What the registration form may and may not set
  ####
  #### The capability flags live in a #permissions string column, so before the whitelist a
  #### developer could post application[permissions] and grant themselves any of them --
  #### including :trusted, which skips the consent screen entirely.
  ##########################################################################

  test 'create cannot grant capability flags through permissions' do
    login_as developer

    post :create,
         :application => {:name => 'TestApp', :url => 'http://localhost',
                          :callback_url => 'http://localhost', :contact_email => 'dev@geni.com',
                          :permissions => 'trusted,public_client,no_rate_limit,grant_type_password'},
         :authenticity_token => form_authenticity_token

    app = Platform::Application.first(:order => 'id desc')
    assert_equal 'TestApp', app.name, 'the registration itself should still succeed'

    assert !app.trusted?,                     'trusted must not be self-grantable'
    assert !app.public_client?,               'public_client must come from the client type field, not permissions'
    assert app.rate_limited?,                 'no_rate_limit must not be self-grantable'
    assert !app.allow_grant_type_password?,   'grant_type_password must not be self-grantable'
  end

  test 'update cannot grant capability flags through permissions' do
    login_as developer
    app = developer.applications.create!(:name => 'TestApp', :url => 'http://localhost', :callback_url => 'http://localhost', :contact_email => 'dev@geni.com')

    put :update, :id => app.id,
        :application => {:name => 'Updated', :permissions => 'trusted,no_rate_limit'},
        :authenticity_token => form_authenticity_token

    app.reload
    assert_equal 'Updated', app.name, 'the permitted field should still have been applied'
    assert !app.trusted?
    assert app.rate_limited?
  end

  test 'create cannot choose its own key or secret' do
    login_as developer

    post :create,
         :application => {:name => 'TestApp', :url => 'http://localhost',
                          :callback_url => 'http://localhost', :contact_email => 'dev@geni.com',
                          :key => 'chosen_key', :secret => 'chosen_secret'},
         :authenticity_token => form_authenticity_token

    app = Platform::Application.first(:order => 'id desc')
    assert_not_equal 'chosen_key',    app.key
    assert_not_equal 'chosen_secret', app.secret
    assert_equal 40, app.key.length
  end

  # Every field _form.html.erb posts has to survive, or the form silently loses settings: the
  # developer fills a field in, is told the application was updated, and gets it back empty.
  test 'create keeps every field the form posts' do
    login_as developer

    post :create,
         :application => {:name => 'TestApp', :url => 'http://localhost',
                          :callback_url => 'http://localhost', :contact_email => 'dev@geni.com',
                          :site_domain => 'example.com', :support_url => 'http://support.example.com',
                          :privacy_policy_url => 'http://example.com/privacy',
                          :terms_of_service_url => 'http://example.com/tos',
                          :deauthorize_callback_url => 'http://example.com/deauth',
                          :description => 'Described', :mobile_application_type => 'native'},
         :authenticity_token => form_authenticity_token

    app = Platform::Application.first(:order => 'id desc')
    assert_equal 'example.com',                    app.site_domain
    assert_equal 'http://support.example.com',     app.support_url
    assert_equal 'http://example.com/privacy',     app.privacy_policy_url
    assert_equal 'http://example.com/tos',         app.terms_of_service_url
    assert_equal 'http://example.com/deauth',      app.deauthorize_callback_url
    assert_equal 'Described',                      app.description
    assert_equal 'native',                         app.mobile_application_type
  end

  ##########################################################################
  #### Client type, which the developer declares
  ##########################################################################

  test 'a developer can declare the application a public client' do
    login_as developer

    post :create,
         :application => {:name => 'TestApp', :url => 'http://localhost',
                          :callback_url => 'http://localhost', :contact_email => 'dev@geni.com'},
         :public_client => '1',
         :authenticity_token => form_authenticity_token

    app = Platform::Application.first(:order => 'id desc')
    assert app.public_client?, 'the declaration should have been recorded'

    # The trade: no client_secret required, PKCE required unconditionally in exchange.
    assert app.pkce_required?, 'declaring public must also require PKCE'
  end

  test 'an application is confidential unless it declares otherwise' do
    login_as developer

    post :create,
         :application => {:name => 'TestApp', :url => 'http://localhost',
                          :callback_url => 'http://localhost', :contact_email => 'dev@geni.com'},
         :authenticity_token => form_authenticity_token

    app = Platform::Application.first(:order => 'id desc')
    assert !app.public_client?
    assert !app.pkce_required?
  end

  test 'clearing the client type drops both flags' do
    login_as developer
    app = developer.applications.create!(:name => 'TestApp', :url => 'http://localhost', :callback_url => 'http://localhost', :contact_email => 'dev@geni.com')
    app.public_client
    app.pkce_required
    app.save!

    put :update, :id => app.id,
        :application => {:name => 'TestApp'},
        :authenticity_token => form_authenticity_token

    app.reload
    assert !app.public_client?, 'unchecking should clear the declaration'
    assert !app.pkce_required?, 'and should clear the PKCE requirement with it'
  end

  # Declaring a client type must not become a back door to the admin-only flags.
  test 'declaring the client type leaves other flags alone' do
    login_as developer
    app = developer.applications.create!(:name => 'TestApp', :url => 'http://localhost', :callback_url => 'http://localhost', :contact_email => 'dev@geni.com')
    app.trusted
    app.save!

    put :update, :id => app.id,
        :application => {:name => 'TestApp'},
        :public_client => '1',
        :authenticity_token => form_authenticity_token

    app.reload
    assert app.public_client?
    assert app.trusted?, 'an admin-granted flag must survive a client type change'
  end

  test 'delete requires login' do
    test_app = app
    delete :delete, :id => test_app.id
    assert_redirected_to Platform::Config.default_url
  end

  test 'delete' do
    login_as developer
    app = developer.applications.create!(:name => 'TestApp', :url => 'http://localhost', :callback_url => 'http://localhost', :contact_email => 'dev@geni.com')

    assert_difference 'Platform::Application.count', -1 do
      delete :delete, :id => app.id, :authenticity_token => form_authenticity_token
      assert_redirected_to :controller => 'platform/developer/apps', :action => :index
    end
  end

end