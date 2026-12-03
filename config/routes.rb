Platform::Engine.routes.draw do
  # also mounts WillFilter::Engine at /will_filter
  mount Tr8n::Engine => '/tr8n'

  # Every page is listed explicitly; these replace the Rails 2.3 catch-all
  # /:controller/:action routes.
  #
  # * get           - pages, partials and lightboxes
  # * post          - actions that only change data on a POST (the controller
  #                   checks request.post?)
  # * get and post  - actions that render a form on GET and save it on POST,
  #                   and the OAuth endpoints, which accept both and decide
  #                   for themselves when to refuse a GET

  namespace :admin do
    scope 'apps', controller: 'apps', as: 'apps' do
      get   '/', action: :index, as: nil
      get   :index
      get   :view
      get   :tokens
      get   :users
      get   :scopes
      get   :ratings
      get   :lb_edit
      match :lb_scope, via: [:get, :post]
      post  :delete_scope
      post  :block
      post  :unblock
      post  :approve
      post  :reject
      post  :set_permission
      post  :remove_permission
      post  :update
    end

    scope 'categories', controller: 'categories', as: 'categories' do
      get  '/', action: :index, as: nil
      get  :index
      get  :tree
      get  :items
      get  :lb_update_category
      get  :lb_update_application_category
      get  :category_assigner
      get  :category_assigner_tree
      post :update_category
      post :update_application_category
      post :delete_category
      post :assign_category
      post :update_featured_flag
    end

    scope 'clientsdk', controller: 'clientsdk', as: 'clientsdk' do
      get '/', action: :index, as: nil
      get :index
    end

    scope 'developers', controller: 'developers', as: 'developers' do
      get  '/', action: :index, as: nil
      get  :index
      get  :view
      get  :lb_edit
      post :update
    end

    scope 'forum', controller: 'forum', as: 'forum' do
      get '/', action: :index, as: nil
      get :index
      get :messages
    end

    scope 'metrics', controller: 'metrics', as: 'metrics' do
      get '/', action: :index, as: nil
      get :index
      get :usage
      get :application_log
      get :rollup_log
    end

    root to: 'apps#index'
  end # namespace :admin

  namespace :developer do
    scope 'api_explorer', controller: 'api_explorer', as: 'api_explorer' do
      get '/', action: :index, as: nil
      get :index
      get :history
      get :options
      get :oauth_lander
    end

    # :id is numeric so that /apps/new, /apps/edit and the rest aren't read as
    # an id.  These come first so links to an app still generate /apps/123.
    constraints id: /\d+/ do
      get     '/apps/:id'          => 'apps#edit'
      delete  '/apps/:id'          => 'apps#delete'
      put     '/apps/:id'          => 'apps#update'
    end
    get     '/apps'                => 'apps#index'
    get     '/apps/new'            => 'apps#new'
    post    '/apps/create'         => 'apps#create'
    get     '/apps/edit'           => 'apps#edit'
    match   '/apps/update'         => 'apps#update',        via: [:post, :put]
    match   '/apps/delete'         => 'apps#delete',        via: [:post, :delete]
    get     '/apps/create_version' => 'apps#create_version'
    post    '/apps/version'        => 'apps#version'
    post    '/apps/reset_secret'   => 'apps#reset_secret'
    post    '/apps/submit'         => 'apps#submit'
    get     '/apps/lb_scopes'      => 'apps#lb_scopes'

    scope 'blog', controller: 'blog', as: 'blog' do
      get '/', action: :index, as: nil
      get :index
    end

    scope 'dashboard', controller: 'dashboard', as: 'dashboard' do
      get   '/', action: :index, as: nil
      get   :index
      get   :settings
      match :update_section, via: [:get, :post]
    end

    scope 'forum', controller: 'forum', as: 'forum' do
      get   '/', action: :index, as: nil
      get   :index
      match :topic, via: [:get, :post]
      post  :delete_topic
      post  :delete_message
    end

    scope 'help', controller: 'help', as: 'help' do
      get '/', action: :index, as: nil
      get :index
      get :reference
      get :branding
      get :oauth_intro
      get :oauth_server_side
      get :oauth_client_side
      get :oauth_trusted_client
      get :oauth_app_login
      get :oauth_desktop
      get :oauth_mobile
      get :oauth_device
      get :oauth_extensions
      get :sdk_js
      get :sdk_ios
      get :api
      # Templates with no method on the controller, which Rails renders anyway.
      # The help navigation links to them.
      get :rate_limits
      get :scopes
      get :terms
      get :widget_doc
      get :widget_tree
    end

    scope 'info', controller: 'info', as: 'info' do
      get   '/', action: :index, as: nil
      get   :index
      match :update_section, via: [:get, :post]
    end

    scope 'registration', controller: 'registration', as: 'registration' do
      get  '/', action: :index, as: nil
      get  :index
      post :proceed
    end

    scope 'resources', controller: 'resources', as: 'resources' do
      get '/', action: :index, as: nil
      get :index
    end

    root to: 'dashboard#index'
  end # namespace :developer

  get     '/apps'                 => 'apps#index'
  get     '/apps/paginate_module' => 'apps#paginate_module'
  get     '/apps/:id'             => 'apps#view', as: 'app'

  scope 'forum', controller: 'forum', as: 'forum' do
    post :new_message
    post :delete_topic
    post :delete_message
  end

  get     '/home' => 'home#index'
  # HomeController's branding, rate_limits, tokens, rules and docs are empty
  # stubs with no template and nothing linking to them, so they aren't routed.
  # The License and Credits pages were removed.
  scope 'home', controller: 'home', as: 'home' do
    get :index
  end

  scope 'oauth', controller: 'oauth', as: 'oauth' do
    match :authorize,        via: [:get, :post]
    get   :authorize_web
    match :request_token,    via: [:get, :post]
    # RFC 8628.  #device_authorization is the endpoint a device posts to for its code pair, and
    # #device is the page a person types the user code into -- so the flow needs both, and had
    # neither: the catch-all at the bottom of this file was answering each of them with the
    # not-found page.  GET is routed as well as POST because #device_authorization answers a GET
    # with invalid_request, which is the protocol's own answer and better than a routing error.
    match :device_authorization, via: [:get, :post]
    match :device,               via: [:get, :post]
    match :token,            via: [:get, :post]
    match :validate_token,   via: [:get, :post]
    match :invalidate_token, via: [:get, :post]
    match :revoke,           via: [:get, :post]
    match :deauthorize,      via: [:get, :post]
    get   :logout
    get   :status
    get   :xd
    get   :auth_success
    get   :auth_failed
  end

  scope 'ratings', controller: 'ratings', as: 'ratings' do
    post :submit_app_rating
    post :delete_app_rating
  end

  get '/', to: 'home#index'

  # Last, so it only catches what nothing above matched: an unknown address under the mount point
  # gets Platform's not-found page rather than Rails' routing error.  The constraint stands aside
  # when the host has a route of its own for the path -- one declared after the mount -- so the
  # request carries on to it rather than stopping here.
  match '*path', to: 'errors#not_found', via: :all, format: false,
                 constraints: ->(request) { !Platform::Engine.host_route_for?(request) }
end # Platform::Engine.routes.draw
