module Platform
  class Engine < ::Rails::Engine
    config.generators do |g|
      g.test_framework :test_unit, fixture: false
    end

    # Ensure our app paths are properly configured
    config.autoload_paths << File.expand_path("../../app/models", File.dirname(__FILE__))
    config.autoload_paths << File.expand_path("../../app/controllers", File.dirname(__FILE__))
    config.autoload_paths << File.expand_path("../../app/helpers", File.dirname(__FILE__))

    # Generate URLs against this engine's own route set.
    #
    # This engine is not isolated, so its controllers inherit _routes from the host application,
    # whose route set knows the mount point and nothing inside it.  Every view in here that names
    # a destination as a hash -- :controller => "platform/developer/help", :action => :oauth_intro,
    # which is how nearly all of them do it -- therefore raised "No route matches" instead of
    # producing a path, because the application route set has never heard of that controller.
    #
    # Pointing the engine's own base controllers at the engine's route set fixes generation for
    # every view they render and leaves the host application's controllers alone.  It also gets
    # the mount prefix right wherever the host mounts us, which a hand-written path string cannot.
    #
    # In to_prepare because these controllers are autoloaded, and are thrown away and loaded
    # again on every reload in development.
    # Done by including the route set's own url_helpers, which is what Rails does for the
    # application's controllers: #_routes has no writer, it is a method the included module
    # defines.
    config.to_prepare do
      [Platform::BaseController, Platform::Api::BaseController].each do |base|
        base.send(:include, Platform::Engine.routes.url_helpers)
      end
    end
  end
end
