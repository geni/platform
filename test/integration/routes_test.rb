require 'test_helper'

# The engine's routes are listed one action at a time, in place of the Rails 2.3 catch-all
# /:controller/:action routes.  Controller tests don't go through the router, so these are what
# catch a page linked to by controller and action that has no route.
#
# assert_recognizes and assert_generates in an integration test check the dummy app's routes,
# so the engine's are checked directly here, with paths relative to its /platform mount point.
class RoutesTest < ActionDispatch::IntegrationTest

  test 'every route points at an action that exists' do
    missing = routes.routes.filter_map do |route|
      controller, action = route.defaults.values_at(:controller, :action)
      next unless controller && action

      klass = "#{controller.camelize}Controller".safe_constantize
      next "#{controller}##{action}" unless klass
      next if klass.action_methods.include?(action)
      next if klass.new.template_exists?(action, klass._prefixes)
      "#{controller}##{action}"
    end

    assert_empty missing
  end

  # The home page links to the developer help pages by controller and action, which raised
  # ActionController::UrlGenerationError while those pages had no routes.
  test 'the home page renders for a guest' do
    get '/platform'
    assert_response :success

    get '/platform/home'
    assert_response :success
  end

  test 'the developer help pages are routed' do
    assert_equal ['platform/developer/help', 'index'], recognize('/developer/help')
    assert_equal ['platform/developer/help', 'oauth_server_side'], recognize('/developer/help/oauth_server_side')
  end

  # /apps/:id used to come first and read /apps/new as an app called "new".
  test 'developer app pages are not read as an app id' do
    assert_equal ['platform/developer/apps', 'new'], recognize('/developer/apps/new')
    assert_equal ['platform/developer/apps', 'edit'], recognize('/developer/apps/7')
    assert_equal '/platform/developer/apps/7',
                 routes.path_for(controller: 'platform/developer/apps', action: 'edit', id: '7')
  end

  # The edit form posts here; only PUT was routed.
  test 'the developer app form can be saved with a POST' do
    assert_equal ['platform/developer/apps', 'update'], recognize('/developer/apps/update', :post)
  end

  test 'admin actions that change data need a POST' do
    assert_equal ['platform/admin/apps', 'block'], recognize('/admin/apps/block', :post)
    # A GET falls through to the catch-all: the not-found page, not the action.
    assert_equal ['platform/errors', 'not_found'], recognize('/admin/apps/block', :get)
  end

  # Unknown addresses under the mount point get Platform's not-found page, a 404, rather than
  # Rails' routing error -- for a guest too, and whatever the method.
  test 'an unknown address gets the not-found page' do
    get '/platform/home/test'
    assert_response :not_found
    assert_match "The page you were looking for doesn't exist.", CGI.unescapeHTML(response.body)

    post '/platform/home/test'
    assert_response :not_found

    get '/platform/home/test', xhr: true
    assert_response :not_found
    assert_empty response.body
  end

  # A host route under /platform, declared after the mount (test/dummy/config/routes.rb), still
  # reaches the host: the catch-all's constraint stands aside for it.
  test 'the catch-all does not hide host routes under the mount point' do
    get '/platform/host_check'
    assert_response :success
    assert_match 'Platform Dummy App', response.body

    get '/platform/host_check_typo'
    assert_response :not_found
    assert_match "The page you were looking for doesn't exist.", CGI.unescapeHTML(response.body)
  end

  test 'the catch-all does not shadow real pages' do
    assert_equal ['platform/home', 'index'], recognize('/home')
    assert_equal ['platform/developer/help', 'oauth_intro'], recognize('/developer/help/oauth_intro')
  end

  # RFC 7009's name for the endpoint; the controller aliases it to invalidate_token.
  test 'revoke is routed' do
    assert_equal ['platform/oauth', 'revoke'], recognize('/oauth/revoke', :post)
  end

private

  def routes
    Platform::Engine.routes
  end

  def recognize(path, method = :get)
    routes.recognize_path(path, method: method).values_at(:controller, :action)
  end

end # class RoutesTest
