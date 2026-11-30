Rails.application.routes.draw do
  # Platform's own routes mount Tr8n::Engine inside it, at /platform/tr8n.  The gem's pages
  # link to /tr8n, which is where geni mounts it, so the dummy app mounts it there too.
  mount Platform::Engine => "/platform"
  mount Tr8n::Engine => "/tr8n"

  # The host routes the API (geni's add_api_routes), and the gem has just one API controller of
  # its own.  Routed here so the developer API Explorer has something to call in the dummy app.
  get '/api/apps', to: 'platform/api/apps#index'

  # A host route under the engine's mount point, declared after the mount.  The engine's catch-all
  # stands aside for it (Platform::Engine.host_route_for?); test/integration/routes_test.rb checks.
  get '/platform/host_check', to: 'dummy#index'

  get '/login', to: 'dummy#index', as: :login
  get '/logout', to: 'dummy#logout', as: :logout
  get '/dummy/switch_user', to: 'dummy#switch_user', as: :switch_user
  get '/', to: 'dummy#index', as: :root
end
