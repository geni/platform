Platform::Engine.routes.draw do
  # Stub tr8n routes for compatibility
  namespace :tr8n do
    match 'home' => 'home#index', :via => [:get, :post]
  end

  # Platform routes
  delete '/developer/apps/:id' => 'developer/apps#delete'
  put '/developer/apps/:id' => 'developer/apps#update'

  [:apps, :home, :login, :oauth, :forum, :ratings].each do |ctrl|
    controller "platform/#{ctrl}" do
      match "/#{ctrl}(/:action)", :via => [:get, :post]
    end
  end

  # :info is here because Platform::Developer::InfoController exists and the dashboard links to
  # it; without a route the dashboard could not even generate the link.  :issues is in this list
  # and has no controller, which is harmless -- a route only answers if something implements it.
  [:apps, :blog, :dashboard, :forum, :help, :info, :issues, :registration, :resources].each do |ctrl|
    controller "platform/developer/#{ctrl}" do
      match "/developer/#{ctrl}(/:action(/:id))", :via => [:get, :post, :put, :delete]
    end
  end

  [:apps, :categories, :developers].each do |ctrl|
    # Same explicit controller scope the two blocks above use, and for the same reason: with the
    # "controller#:action" spelling the router would not generate a route for these at all, so
    # every admin page was unreachable from a functional test and the :action segment went missing
    # from generated URLs.
    controller "platform/admin/#{ctrl}" do
      match "/admin/#{ctrl}(/:action)", :via => [:get, :post]
    end
  end

  namespace :developer do
    root :to => 'dashboard#index'
  end

  namespace :admin do
    root :to => 'apps#index'
  end

  root :to => 'home#index'
end
