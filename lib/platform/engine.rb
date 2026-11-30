# not auto-included from gemspec
require 'acts_as_tree'

# ActiveRecord#to_xml, which Rails 5 moved out of ActiveRecord into this gem.  Required here
# rather than left to Bundler for the same reason as acts_as_tree above: Bundler.require only
# requires the Gemfile's own entries, not a gemspec dependency's.
#
# Platform::Api::BaseController#render_response offers ?format=xml, and without this XmlMini has
# no serializer to call -- so every element came out holding the model's #to_s rather than its
# attributes.  The gem's railtie includes the module into ActiveRecord::Base on load.
require 'activemodel-serializers-xml'

module Platform
  class Engine < ::Rails::Engine
    isolate_namespace Platform
    config.autoload_paths << root.join('lib')

    def self.mount_point(route_set=nil)
      return nil unless defined?(Rails) && Rails.application
      @mount_point ||=  begin
        route_set ||= Rails.application.routes
        path        = nil

        route_set.routes.each do |route|
          break if path
          next unless route.app.app.is_a?(Class) && route.app.app < Rails::Engine
          if route.app.app == self
            path = route.path.spec.to_s
          elsif route.app.app.respond_to?(:routes)
            path = mount_point(route.app.app.routes)
          end
        end

        path.gsub(/\([^)]*\)/, '').chomp('/') if path
      end
    end

    # Whether the host application has a route of its own for this request -- one other than the
    # line that mounts this engine.  The engine's catch-all (the last route in config/routes.rb)
    # only answers when it doesn't: otherwise a host route declared after
    # `mount Platform::Engine => '/platform'` for a path under /platform would never be reached,
    # because the engine would take every request under the mount point.
    def self.host_route_for?(request)
      return false unless defined?(Rails) && Rails.application

      # The engine sees the path with its mount point moved into script_name; the host's routes
      # are matched against the whole path.
      env = request.env.merge('SCRIPT_NAME' => '', 'PATH_INFO' => "#{request.script_name}#{request.path_info}")
      host_request = ActionDispatch::Request.new(env)

      Rails.application.routes.router.recognize(host_request) do |route, _params|
        app = route.app.respond_to?(:app) ? route.app.app : route.app
        next if app == self
        return true
      end
      false
    end

    #
    # initializer blocks are excecuted during boot (order can vary)
    #
    initializer 'platform.init' do |app|
    end

    #
    # to_prepare blocks are executed after all classes are loaded
    #
    config.to_prepare do
      WillFilter.configure do |config|
        # Set in every environment, test included.  It used to be skipped in test, which left
        # WillFilter::Filter pointing at its own default table (will_filter_filters) while the
        # dummy application's schema -- like production's -- has wf_filters.  The effect was that
        # no filter could be instantiated under test at all, so none of them were testable.
        config.table_name_prefix = 'wf'
      end

      # will_filter's own engine includes this into ::ApplicationRecord -- the *host
      # application's* base class, which Platform's models do not inherit from: they descend from
      # Platform::ApplicationRecord, which is an ActiveRecord::Base of its own.  So Model.filter,
      # which every admin screen in this gem calls, was never defined on any Platform model and
      # raised NoMethodError.
      Platform::ApplicationRecord.include(WillFilter::Concerns::WillFilterMethods)
    end

  end
end
