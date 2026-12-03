# Rails 2.3 routes (only for Rails 2.3, skipped for Rails 3.0+)
if defined?(ActionController::Routing::Routes)
  ActionController::Routing::Routes.draw do |map|

    map.connect '/platform/developer/apps/:id',
                :controller => 'platform/developer/apps', :action => 'delete',
                :conditions => {:method => :delete}

    map.connect '/platform/developer/apps/:id',
                :controller => 'platform/developer/apps', :action => 'update',
                :conditions => {:method => :put}

    [:apps, :home, :login, :oauth, :forum, :ratings].each do |ctrl|
      map.connect "/platform/#{ctrl}/:action", :controller => "platform/#{ctrl}"
    end

    [:apps, :blog, :dashboard, :forum, :help, :info, :issues, :registration, :resources].each do |ctrl|
      map.connect "/platform/developer/#{ctrl}/:action", :controller => "platform/developer/#{ctrl}"
    end

    [:apps, :categories, :developers].each do |ctrl|
      map.connect "/platform/admin/#{ctrl}/:action", :controller => "platform/admin/#{ctrl}"
    end

    map.namespace :platform do |subdomain|
      subdomain.root :controller => 'home', :action => 'index'
      subdomain.namespace :developer do |subsubdomain|
        subsubdomain.root :controller => 'dashboard', :action => 'index'
      end
      subdomain.namespace :admin do |subsubdomain|
        subsubdomain.root :controller => 'apps', :action => 'index'
      end
    end

  end
end

# Rails 3.0+ routes
if defined?(PlatformGem::Application)
  PlatformGem::Application.routes.draw do
    # Stub tr8n routes for Rails 3.0 compatibility
    namespace :tr8n do
      match 'home' => 'home#index', :via => [:get, :post]
    end

    # Platform routes
    delete '/platform/developer/apps/:id' => 'platform/developer/apps#delete'
    put '/platform/developer/apps/:id' => 'platform/developer/apps#update'

    [:apps, :home, :login, :oauth, :forum, :ratings].each do |ctrl|
      # Rails 3.1: Use explicit controller scope for proper action routing in tests
      controller "platform/#{ctrl}" do
        match "/platform/#{ctrl}(/:action)", :via => [:get, :post]
      end
    end

    # :info is routed because Platform::Developer::InfoController exists and the dashboard links
    # to it; without a route the dashboard could not even generate the link.  :issues is in this
    # list and has no controller, which is harmless -- a route only answers if something
    # implements it.
    [:apps, :blog, :dashboard, :forum, :help, :info, :issues, :registration, :resources].each do |ctrl|
      # Rails 3.1: Use explicit controller scope for proper action routing in tests
      controller "platform/developer/#{ctrl}" do
        match "/platform/developer/#{ctrl}(/:action(/:id))", :via => [:get, :post, :put, :delete]
      end
    end

    [:apps, :categories, :developers].each do |ctrl|
      # Same explicit controller scope the two blocks above use, and for the same reason: with
      # the "controller#:action" spelling Rails 3.1 would not generate a route for these at all,
      # so every admin page was unreachable from a functional test and the :action segment went
      # missing from generated URLs.
      controller "platform/admin/#{ctrl}" do
        match "/platform/admin/#{ctrl}(/:action)", :via => [:get, :post]
      end
    end

    namespace :platform do
      root :to => 'home#index'
      namespace :developer do
        root :to => 'dashboard#index'
      end
      namespace :admin do
        root :to => 'apps#index'
      end
    end
  end
end
