require 'test_helper'

module Platform
  module Developer
    class AppsControllerTest < Platform::ControllerTestCase

      test 'apps requires login' do
        get :index
        assert_redirected_to Platform::Config.default_url
      end

      test 'apps' do
        login_as user
        get :index
        assert_redirected_to '/platform/developer/registration'
      end

      test 'index shows the developer\'s application' do
        login_as developer
        app

        get :index
        assert_response :success
        assert_equal app, assigned(:app)
        assert_equal [app], assigned(:apps).to_a
        assert_match app.name, response.body
      end

      test 'index shows the application asked for' do
        login_as developer
        app
        second = create_app(name: 'Second')

        get :index, params: {id: second.id}
        assert_response :success
        assert_equal second, assigned(:app)
      end

      # The :id is not a capability: another developer's application is dropped and the viewer's
      # own most recently updated one is shown instead.
      test 'index will not show another developer\'s application' do
        other_app = create_app(developer: developer(create_user('Other Developer')))
        login_as developer
        app

        get :index, params: {id: other_app.id}
        assert_response :success
        assert_equal app, assigned(:app)
      end

      test 'index with no applications at all' do
        login_as developer

        get :index
        assert_response :success
        assert_nil assigned(:app)
        assert_empty assigned(:apps).to_a
      end

      # The menu belongs to the application family rather than to the version being looked at, so
      # a child version shows its parent's menu.
      test 'index hangs the menu off the parent version' do
        login_as developer
        parent = app
        child  = create_app(name: 'Child')
        child.update!(parent_id: parent.id)

        get :index, params: {id: child.id}
        assert_equal child,  assigned(:app)
        assert_equal parent, assigned(:menu_app)
      end

      # Only top-level applications are listed; the versions under one are reached through it.
      test 'index lists only the top level applications' do
        login_as developer
        parent = app
        child  = create_app(name: 'Child')
        child.update!(parent_id: parent.id)

        get :index
        assert_equal [parent], assigned(:apps).to_a
      end

      test 'new requires login' do
        get :new
        assert_redirected_to Platform::Config.default_url
      end

      test 'new' do
        login_as developer
        get :new
        assert_response :success

        # The form element, not just the page.  A template that loses its form still renders its
        # heading and still answers 200; there is simply nothing on it to fill in.
        assert_select 'form input#application_name'
      end

      test 'create requires login' do
        get :create
        assert_redirected_to Platform::Config.default_url
      end

      test 'create successful' do
        login_as developer

        assert_difference 'Platform::Application.count' do
          post :create, params: {application: {name: 'TestApp', url: 'http://localhost', callback_url: 'http://localhost', contact_email: 'dev@example.com'}, authenticity_token: form_authenticity_token}
        end

        app = Platform::Application.order('id desc').first
        assert_redirected_to action: :index, id: app.id
        assert_match 'registered', flash[:trfn]
        assert_nil flash[:trfe]

        assert_equal 'TestApp', app.name
        assert_not_nil app.key
        assert_not_nil app.secret
      end

      test 'create failure' do
        login_as developer

        assert_no_difference 'Platform::Application.count' do
          post :create, params: {application: {name: 'TestApp', url: '\0'}, authenticity_token: form_authenticity_token}
          assert_response :success
        end

        assert_match 'Register New Application', response.body
        assert_nil flash[:trfn]
        assert_match 'invalid', flash[:error]
      end

      ##########################################################################
      #### What the registration form is allowed to set
      ####
      #### Two ways for the permit list to be wrong, and only one of them is loud.  Too narrow and
      #### the form silently loses settings: the developer fills a field in, is told the
      #### application was updated, and gets the field back empty.  Too wide and #permissions is
      #### reachable, which is the column holding every capability flag -- including :trusted,
      #### which skips the consent screen entirely.
      ##########################################################################

      # Every field _form.html.erb posts has to survive.  The list here was six names long while
      # the form posted twenty-one, so fifteen went over the side without a word.
      test 'create keeps every field the form posts' do
        login_as developer

        post :create, params: {
          application: {name: 'TestApp', url: 'http://localhost',
                        callback_url: 'http://localhost', contact_email: 'dev@example.com',
                        site_domain: 'example.com', support_url: 'http://support.example.com',
                        privacy_policy_url: 'http://example.com/privacy',
                        terms_of_service_url: 'http://example.com/tos',
                        deauthorize_callback_url: 'http://example.com/deauth',
                        canvas_url: 'http://example.com/canvas', canvas_name: 'testapp',
                        ios_bundle_id: 'com.example.testapp', itunes_app_store_id: '123456',
                        android_key_hash: 'abc123', api_version: '1.0', locale: 'en',
                        description: 'Described', mobile_application_type: 'native'},
          authenticity_token: form_authenticity_token
        }

        app = Platform::Application.order('id desc').first
        assert_equal 'example.com',                app.site_domain
        assert_equal 'http://support.example.com', app.support_url
        assert_equal 'http://example.com/privacy', app.privacy_policy_url
        assert_equal 'http://example.com/tos',     app.terms_of_service_url
        assert_equal 'http://example.com/deauth',  app.deauthorize_callback_url
        assert_equal 'http://example.com/canvas',  app.canvas_url
        assert_equal 'testapp',                    app.canvas_name
        assert_equal 'com.example.testapp',        app.ios_bundle_id
        assert_equal '123456',                     app.itunes_app_store_id
        assert_equal 'abc123',                     app.android_key_hash
        assert_equal '1.0',                        app.api_version
        assert_equal 'en',                         app.locale
        assert_equal 'Described',                  app.description
        assert_equal 'native',                     app.mobile_application_type
      end

      test 'update keeps every field the form posts' do
        login_as developer
        app = developer.applications.create!(name: 'TestApp', url: 'http://localhost', callback_url: 'http://localhost', contact_email: 'dev@example.com')

        put :update, params: {
          id: app.id,
          application: {name: 'TestApp', site_domain: 'example.com',
                        privacy_policy_url: 'http://example.com/privacy',
                        canvas_name: 'testapp', ios_bundle_id: 'com.example.testapp'},
          authenticity_token: form_authenticity_token
        }

        app.reload
        assert_equal 'example.com',                app.site_domain
        assert_equal 'http://example.com/privacy', app.privacy_policy_url
        assert_equal 'testapp',                    app.canvas_name
        assert_equal 'com.example.testapp',        app.ios_bundle_id
      end

      test 'create cannot grant capability flags through permissions' do
        login_as developer

        post :create, params: {
          application: {name: 'TestApp', url: 'http://localhost',
                        callback_url: 'http://localhost', contact_email: 'dev@example.com',
                        permissions: 'trusted,public_client,no_rate_limit,grant_type_password'},
          authenticity_token: form_authenticity_token
        }

        app = Platform::Application.order('id desc').first
        assert_equal 'TestApp', app.name, 'the registration itself should still succeed'

        assert_not app.trusted?,                   'trusted must not be self-grantable'
        assert_not app.public_client?,             'public_client must not be self-grantable through permissions'
        assert app.rate_limited?,                  'no_rate_limit must not be self-grantable'
        assert_not app.allow_grant_type_password?, 'grant_type_password must not be self-grantable'
      end

      test 'update cannot grant capability flags through permissions' do
        login_as developer
        app = developer.applications.create!(name: 'TestApp', url: 'http://localhost', callback_url: 'http://localhost', contact_email: 'dev@example.com')

        put :update, params: {
          id: app.id,
          application: {name: 'Updated', permissions: 'trusted,no_rate_limit'},
          authenticity_token: form_authenticity_token
        }

        app.reload
        assert_equal 'Updated', app.name, 'the permitted field should still have been applied'
        assert_not app.trusted?
        assert app.rate_limited?
      end

      test 'create cannot choose its own key or secret' do
        login_as developer

        post :create, params: {
          application: {name: 'TestApp', url: 'http://localhost',
                        callback_url: 'http://localhost', contact_email: 'dev@example.com',
                        key: 'chosen_key', secret: 'chosen_secret'},
          authenticity_token: form_authenticity_token
        }

        app = Platform::Application.order('id desc').first
        assert_not_equal 'chosen_key',    app.key
        assert_not_equal 'chosen_secret', app.secret
        assert_equal 40, app.key.length
      end

      ##########################################################################
      #### Client type, which the developer declares
      ##########################################################################

      test 'a developer can declare the application a public client' do
        login_as developer

        post :create, params: {
          application: {name: 'TestApp', url: 'http://localhost',
                        callback_url: 'http://localhost', contact_email: 'dev@example.com'},
          public_client: '1',
          authenticity_token: form_authenticity_token
        }

        app = Platform::Application.order('id desc').first
        assert app.public_client?, 'the declaration should have been recorded'

        # The trade: no client_secret required, PKCE required unconditionally in exchange.
        assert app.pkce_required?, 'declaring public must also require PKCE'
      end

      test 'an application is confidential unless it declares otherwise' do
        login_as developer

        post :create, params: {
          application: {name: 'TestApp', url: 'http://localhost',
                        callback_url: 'http://localhost', contact_email: 'dev@example.com'},
          authenticity_token: form_authenticity_token
        }

        app = Platform::Application.order('id desc').first
        assert_not app.public_client?
        assert_not app.pkce_required?
      end

      test 'clearing the client type drops both flags' do
        login_as developer
        app = developer.applications.create!(name: 'TestApp', url: 'http://localhost', callback_url: 'http://localhost', contact_email: 'dev@example.com')
        app.public_client
        app.pkce_required
        app.save!

        put :update, params: {
          id: app.id,
          application: {name: 'TestApp'},
          authenticity_token: form_authenticity_token
        }

        app.reload
        assert_not app.public_client?, 'unchecking should clear the declaration'
        assert_not app.pkce_required?, 'and should clear the PKCE requirement with it'
      end

      # Declaring a client type must not become a back door to the admin-only flags.
      test 'declaring the client type leaves other flags alone' do
        login_as developer
        app = developer.applications.create!(name: 'TestApp', url: 'http://localhost', callback_url: 'http://localhost', contact_email: 'dev@example.com')
        app.trusted
        app.save!

        put :update, params: {
          id: app.id,
          application: {name: 'TestApp'},
          public_client: '1',
          authenticity_token: form_authenticity_token
        }

        app.reload
        assert app.public_client?
        assert app.trusted?, 'an admin-granted flag must survive a client type change'
      end

      # An admin flagged these public before the form had the field, and they may be
      # mid-integration and not sending a challenge yet.  Editing an unrelated field must not
      # quietly start requiring PKCE of them.
      test 'an application an admin flagged public is not newly held to PKCE' do
        login_as developer
        app = developer.applications.create!(name: 'TestApp', url: 'http://localhost', callback_url: 'http://localhost', contact_email: 'dev@example.com')
        app.public_client
        app.save!

        put :update, params: {
          id: app.id,
          application: {name: 'Updated', public_client: nil},
          public_client: '1',
          authenticity_token: form_authenticity_token
        }

        app.reload
        assert_equal 'Updated', app.name
        assert app.public_client?,     'the flag the admin set should still be there'
        assert_not app.pkce_required?, 'and re-saving the form should not have added the requirement'
      end

      test 'the registration form offers the client type' do
        login_as developer
        get :new

        assert_select 'input[type=checkbox][name=public_client]', 1
      end

      test 'edit requires login' do
        get :edit
        assert_redirected_to Platform::Config.default_url
      end

      test 'edit' do
        login_as developer
        app = developer.applications.create!(name: 'TestApp', url: 'http://localhost', callback_url: 'http://localhost', contact_email: 'dev@example.com')
        get :edit, params: {id: app.id}
        assert_response :success
        assert_select 'form input#application_name'
      end

      # Platform::BaseController#record_not_found: the developer section's start page.
      test 'edit on an application that does not exist' do
        login_as developer
        get :edit, params: {id: 0}
        assert_redirected_to '/platform/developer'
        assert_match "couldn't be found", flash[:trfe]
      end

      test 'update requires login' do
        put :update
        assert_redirected_to Platform::Config.default_url
      end

      test 'update' do
        login_as developer
        app = developer.applications.create!(name: 'TestApp', url: 'http://localhost', callback_url: 'http://localhost', contact_email: 'dev@example.com')

        put :update, params: {id: app.id, application: {name: 'Updated'}, authenticity_token: form_authenticity_token}
        assert_redirected_to controller: 'platform/developer/apps', action: :index, id: app.id

        app.reload
        assert_equal 'Updated', app.name, 'Name should have changed'
      end

      test 'delete requires login' do
        delete :delete
        assert_redirected_to Platform::Config.default_url
      end

      test 'delete' do
        login_as developer
        app = developer.applications.create!(name: 'TestApp', url: 'http://localhost', callback_url: 'http://localhost', contact_email: 'dev@example.com')

        assert_difference 'Platform::Application.count', -1 do
          delete :delete, params: {id: app.id, authenticity_token: form_authenticity_token}
          assert_redirected_to controller: 'platform/developer/apps', action: :index
        end
      end

      ######################################################################
      #### validate_application_developer
      ####
      #### The before_action in front of every action that names an :id.  Without it a developer
      #### could edit, version, re-secret, submit or delete any application on the site by id.
      ######################################################################

      test 'another developer\'s application cannot be edited' do
        other_app = create_app(developer: developer(create_user('Other Developer')))
        login_as developer

        get :edit, params: {id: other_app.id}
        assert_redirected_to action: :index
        assert_match 'not authorized', flash[:trfe]
      end

      test 'another developer\'s application cannot be deleted' do
        other_app = create_app(developer: developer(create_user('Other Developer')))
        login_as developer

        assert_no_difference 'Platform::Application.count' do
          delete :delete, params: {id: other_app.id, authenticity_token: form_authenticity_token}
        end

        assert_redirected_to action: :index
        assert_match 'not authorized', flash[:trfe]
      end

      test 'another developer\'s application cannot be updated' do
        other_app = create_app(developer: developer(create_user('Other Developer')))
        login_as developer

        put :update, params: {id: other_app.id, application: {name: 'Hijacked'},
                              authenticity_token: form_authenticity_token}
        assert_redirected_to action: :index
        assert_not_equal 'Hijacked', other_app.reload.name
      end

      test 'another developer\'s secret cannot be reset' do
        other_app = create_app(developer: developer(create_user('Other Developer')))
        secret = other_app.secret
        login_as developer

        post :reset_secret, params: {id: other_app.id, authenticity_token: form_authenticity_token}
        assert_redirected_to action: :index
        assert_equal secret, other_app.reload.secret
      end

      ######################################################################
      #### create
      ######################################################################

      test 'create stores an icon and a logo when they are given' do
        login_as developer

        with_tmp_media_path do
          post :create, params: {application: {name: 'TestApp', url: 'http://localhost',
                                               callback_url: 'http://localhost',
                                               contact_email: 'dev@example.com'},
                                 new_icon: uploaded_image, new_logo: uploaded_image,
                                 authenticity_token: form_authenticity_token}
        end

        created = Platform::Application.order('id desc').first
        assert_not_nil created.icon_id
        assert_not_nil created.logo_id
      end

      ######################################################################
      #### update
      ######################################################################

      test 'update replaces the application\'s scopes' do
        login_as developer
        Platform::Scope.find_or_create('user_basic')
        Platform::Scope.find_or_create('family_basic')
        app.add_scope('user_basic')

        put :update, params: {id: app.id, application: {name: app.name},
                              scopes: 'family_basic',
                              authenticity_token: form_authenticity_token}
        assert_redirected_to action: :index, id: app.id

        assert_equal ['family_basic'], app.reload.scope_keywords
      end

      test 'update with no scopes clears them' do
        login_as developer
        Platform::Scope.find_or_create('user_basic')
        app.add_scope('user_basic')

        put :update, params: {id: app.id, application: {name: app.name},
                              authenticity_token: form_authenticity_token}
        assert_empty app.reload.scope_keywords
      end

      test 'update re-renders the form when the application is invalid' do
        login_as developer

        put :update, params: {id: app.id, application: {url: '\0'},
                              authenticity_token: form_authenticity_token}
        assert_response :success
        assert_match 'invalid', flash[:error]
        assert_not_equal '\0', app.reload.url
      end

      # Not a put or post, or an unverified one: the action falls through to re-rendering the
      # edit form rather than saving.
      test 'update over GET renders the edit form' do
        login_as developer

        get :update, params: {id: app.id, application: {name: 'Updated'}}
        assert_response :success
        assert_not_equal 'Updated', app.reload.name
      end

      ######################################################################
      #### reset_secret
      ######################################################################

      test 'reset_secret rotates the secret' do
        login_as developer
        secret = app.secret

        post :reset_secret, params: {id: app.id, authenticity_token: form_authenticity_token}
        assert_redirected_to action: :index, id: app.id
        assert_match 'has been reset', flash[:trfn]

        assert_not_equal secret, app.reload.secret
        assert_equal 40, app.secret.length
      end

      test 'reset_secret does nothing over GET' do
        login_as developer
        secret = app.secret

        get :reset_secret, params: {id: app.id}
        assert_redirected_to action: :index, id: app.id
        assert_equal secret, app.reload.secret
      end

      ######################################################################
      #### submit
      ######################################################################

      test 'submit sends the application for review' do
        login_as developer

        post :submit, params: {id: app.id, authenticity_token: form_authenticity_token}
        assert_redirected_to action: :index, id: app.id
        assert_equal 'submitted', app.reload.state
      end

      test 'submit does nothing over GET' do
        login_as developer

        get :submit, params: {id: app.id}
        assert_redirected_to action: :index, id: app.id
        assert_equal 'new', app.reload.state
      end

      ######################################################################
      #### create_version / version
      ######################################################################

      test 'create_version offers a copy of the application to edit' do
        login_as developer

        get :create_version, params: {id: app.id}
        assert_response :success
        assert_equal app, assigned(:current_app)
        assert assigned(:app).new_record?
        assert_equal app.name, assigned(:app).name
        assert_select 'form input#application_name'
      end

      test 'version creates the new version and retires the old one under it' do
        login_as developer
        old_app = app

        assert_difference 'Platform::Application.count' do
          post :version, params: {current_version_id: old_app.id,
                                  application: {name: 'TestApp', version: '2.0',
                                                url: 'http://localhost',
                                                callback_url: 'http://localhost',
                                                contact_email: 'dev@example.com'},
                                  authenticity_token: form_authenticity_token}
        end

        new_app = Platform::Application.order('id desc').first
        assert_redirected_to action: :index, id: new_app.id

        assert_equal '2.0', new_app.version
        assert_equal developer, new_app.developer
        assert_equal new_app.id, old_app.reload.parent_id
      end

      # The new version inherits the old one's artwork unless new artwork is uploaded with it.
      test 'version carries the icon and logo over' do
        login_as developer
        old_app = app
        with_tmp_media_path do
          old_app.store_icon(fixture_image)
          old_app.store_logo(fixture_image)
        end

        post :version, params: {current_version_id: old_app.id,
                                application: {name: 'TestApp', version: '2.0',
                                              url: 'http://localhost',
                                              callback_url: 'http://localhost',
                                              contact_email: 'dev@example.com'},
                                authenticity_token: form_authenticity_token}

        new_app = Platform::Application.order('id desc').first
        assert_equal old_app.reload.icon_id, new_app.icon_id
        assert_equal old_app.logo_id,        new_app.logo_id
      end

      # Versioning an application that already has versions moves them under the new one, so the
      # family stays one generation deep.
      test 'version re-parents the versions the old application had' do
        login_as developer
        old_app = app
        child   = create_app(name: 'Child')
        child.update!(parent_id: old_app.id)

        post :version, params: {current_version_id: old_app.id,
                                application: {name: 'TestApp', version: '2.0',
                                              url: 'http://localhost',
                                              callback_url: 'http://localhost',
                                              contact_email: 'dev@example.com'},
                                authenticity_token: form_authenticity_token}

        new_app = Platform::Application.order('id desc').first
        assert_equal new_app.id, child.reload.parent_id
        assert_equal new_app.id, old_app.reload.parent_id
      end

      ######################################################################
      #### lb_scopes -- the scope picker
      ######################################################################

      test 'update stores a new icon and logo when they are given' do
        login_as developer

        with_tmp_media_path do
          put :update, params: {id: app.id, application: {name: app.name},
                                new_icon: uploaded_image, new_logo: uploaded_image,
                                authenticity_token: form_authenticity_token}
        end

        app.reload
        assert_not_nil app.icon_id
        assert_not_nil app.logo_id
      end

      test 'lb_scopes offers every scope and ticks the ones the application holds' do
        login_as developer
        held    = Platform::Scope.find_or_create('user_basic')
        not_held = Platform::Scope.find_or_create('family_basic')
        app.add_scope('user_basic')

        get :lb_scopes, params: {id: app.id}
        assert_response :success
        assert_equal Platform::Scope.developer_options.to_a, assigned(:options).to_a
        assert_no_match '<html', response.body

        # @scopes holds Platform::Scope records, because the view asks @scopes.include?(option).
        # It used to hold the comma-separated capability-flag string, so no box ever rendered
        # ticked and opening the picker cleared every scope the application had.
        assert_equal [held], assigned(:scopes).to_a
        assert_not_includes assigned(:scopes).to_a, not_held
      end

    private

      # #store_icon writes the file itself, so it needs a real upload rather than the plain
      # filename a File argument turns into on the way through a controller test.
      def uploaded_image
        Rack::Test::UploadedFile.new(Rails.root.join('public', 'icon.png'), 'image/png')
      end

    end # class AppsControllerTest
  end # module Developer
end # module Platform