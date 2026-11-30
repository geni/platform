Rails.application.routes.draw do
  # This will also mount Tr8n::Engine at /tr8n and WillFilter::Engine at will_filter
  mount Platform::Engine => "/platform"

  # A host route under the engine's mount point, declared after the mount.  The engine's catch-all
  # stands aside for it (Platform::Engine.host_route_for?); test/integration/routes_test.rb checks.
  get '/platform/host_check', to: 'dummy#index'

  get '/login', to: 'dummy#index', as: :login
  get '/dummy/switch_user', to: 'dummy#switch_user', as: :switch_user
  get '/', to: 'dummy#index', as: :root
end
