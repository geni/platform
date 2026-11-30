require 'test_helper'

class Platform::ConfigTest < Platform::TestCase

  ##########################################################################
  #### site_host and site_url
  ####
  #### These replaced two bare constants -- SITE and DEFAULT_SITE_LINK -- that
  #### Platform::Application#admin_link, #app_url and the widget_doc help page interpolated and
  #### that the gem never defined anywhere.  They came from the host application's own top-level
  #### namespace, so on any host without them those three call sites raised NameError.
  ##########################################################################

  test 'site_host is the configured bare hostname' do
    assert_equal 'www.example.com', Platform::Config.site_host
  end

  test 'site_host reads the host key rather than a hardcoded value' do
    with_site_info(host: 'other.example.com') do
      assert_equal 'other.example.com', Platform::Config.site_host
    end
  end

  # #config reads the *host application's* config/platform/config.yml rather than merging with
  # the gem's, so a host that has not copied the new `host:` key in would get nil -- and
  # #site_url would build "https://".  The fallback is #site_base_url, which the developer help
  # pages and Platform::OauthHardening's host check already treat as this same hostname.
  test 'site_host falls back to site_base_url when the host key is absent' do
    Platform::Config.stubs(:site_base_url).returns('legacy.example.com')

    with_site_info(host: nil) do
      assert_equal 'legacy.example.com', Platform::Config.site_host
    end
  end

  test 'site_url is the scheme and host with no trailing slash' do
    assert_equal 'https://www.example.com', Platform::Config.site_url
  end

  test 'site_url follows site_host' do
    Platform::Config.stubs(:site_host).returns('other.example.com')

    assert_equal 'https://other.example.com', Platform::Config.site_url
  end

  test 'site_url takes an explicit protocol' do
    assert_equal 'http://www.example.com', Platform::Config.site_url('http')
  end

  ##########################################################################
  #### default_protocol
  ####
  #### http only in development.  Platform::Application#oauth_url had this expression inline and
  #### now shares it, so the two cannot drift.
  ##########################################################################

  test 'default_protocol is https outside development' do
    assert_equal 'test', Platform::Config.env.to_s
    assert_equal 'https', Platform::Config.default_protocol
  end

  test 'default_protocol is http in development' do
    Platform::Config.stubs(:env).returns('development')

    assert_equal 'http', Platform::Config.default_protocol
  end

  test 'default_protocol is https in production' do
    Platform::Config.stubs(:env).returns('production')

    assert_equal 'https', Platform::Config.default_protocol
  end

  # Rails.env is a StringInquirer rather than a String, so the comparison has to survive that.
  test 'default_protocol copes with a StringInquirer env' do
    Platform::Config.stubs(:env).returns(ActiveSupport::StringInquirer.new('development'))

    assert_equal 'http', Platform::Config.default_protocol
  end

  ##########################################################################
  #### site_base_url
  ####
  #### Left as found, but worth pinning: it is defined twice in config.rb and the second
  #### definition -- api[:base_url] -- shadows the first, so site_info[:base_url] is dead
  #### configuration.  #site_host is what new code should read.
  ##########################################################################

  test 'site_base_url resolves to the API base url, not site_info' do
    assert_equal Platform::Config.api[:base_url], Platform::Config.site_base_url
    assert_equal Platform::Config.api_base_url,   Platform::Config.site_base_url
  end

  test 'site_info carries no base_url for the shadowed definition to have read' do
    assert_nil Platform::Config.site_info[:base_url]
  end

  ##########################################################################
  #### user_link
  ####
  #### The host names the method (user_info.methods.link -- geni's is platform_path).  When the
  #### user has no such method this used to answer "/tr8n", so every user name on the forum
  #### and ratings linked to tr8n's home page.
  ##########################################################################

  test 'user_link calls the configured method' do
    linked_user = ::User.new(name: 'Linked')
    linked_user.define_singleton_method(:path) { '/people/linked' }

    assert_equal '/people/linked', Platform::Config.user_link(linked_user)
  end

  test 'user_link is nil when the user has no such method' do
    assert_nil Platform::Config.user_link(::User.new(name: 'No Path'))
  end

  ##########################################################################
  #### logout_url and admin_links
  ####
  #### The host's pages.  The gem used to hard-code /platform/login/out, /platform/admin/users
  #### and /platform/admin/admins, none of which ever existed.
  ##########################################################################

  test 'logout_url defaults to /logout and carries params' do
    assert_equal '/logout', Platform::Config.logout_url
    assert_equal '/logout?client_id=7&display=popup', Platform::Config.logout_url(display: 'popup', client_id: 7)
  end

  test 'logout_url comes from site_info' do
    with_site_info(logout_url: '/sign_out') do
      assert_equal '/sign_out', Platform::Config.logout_url
    end
  end

  test 'admin_links is empty unless the host lists its admin pages' do
    assert_equal [], Platform::Config.admin_links

    with_site_info(admin_links: [{label: 'Users', url: '/admin/users'}, {label: 'Admins', url: '/admin/admins'}]) do
      assert_equal [['Users', '/admin/users'], ['Admins', '/admin/admins']], Platform::Config.admin_links
    end
  end

  ##########################################################################
  #### data_file
  ####
  #### The icon_path / logo_path in the default_applications yml: the host's first, then the
  #### gem's.  Hosts' ymls from the old generator -- geni's among them -- write them with a
  #### leading slash, which Pathname#join took as an absolute path, so seeding raised ENOENT.
  ##########################################################################

  test 'data_file finds a host file named with a leading slash' do
    assert_equal Rails.root.join('public/icon.png'), Platform::Config.data_file('/public/icon.png')
    assert File.exist?(Platform::Config.data_file('/public/icon.png'))
  end

  test 'data_file falls back to the gem, with or without a leading slash' do
    gem_icon = Platform::Engine.root.join('app/assets/images/platform/images/apps/app_icon.gif')

    assert_equal gem_icon, Platform::Config.data_file('app/assets/images/platform/images/apps/app_icon.gif')
    assert_equal gem_icon, Platform::Config.data_file('/app/assets/images/platform/images/apps/app_icon.gif')
    assert File.exist?(gem_icon)
  end

private

  # Platform::Config.config is memoized on the class, so a test that needs different site_info
  # has to swap the memo and put it back.
  def with_site_info(overrides)
    original = Platform::Config.config
    swapped  = original.deep_dup
    overrides.each { |key, value| swapped[:site_info][key] = value }

    Platform::Config.instance_variable_set(:@config, swapped)
    yield
  ensure
    Platform::Config.instance_variable_set(:@config, original)
  end

end # class Platform::ConfigTest
