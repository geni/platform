#--
# Copyright (c) 2011 Michael Berkovich
#
# Permission is hereby granted, free of charge, to any person obtaining
# a copy of this software and associated documentation files (the
# "Software"), to deal in the Software without restriction, including
# without limitation the rights to use, copy, modify, merge, publish,
# distribute, sublicense, and/or sell copies of the Software, and to
# permit persons to whom the Software is furnished to do so, subject to
# the following conditions:
#
# The above copyright notice and this permission notice shall be
# included in all copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
# EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
# MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
# NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE
# LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION
# OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION
# WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
#++

class Platform::Config

  def self.init(site_current_user, current_application = nil)
    Thread.current[:platform_current_user] = site_current_user
    Thread.current[:platform_current_developer] = Platform::Developer.for(site_current_user)
    Thread.current[:platform_current_application] = current_application
  end

  def self.current_user
    Thread.current[:platform_current_user]
  end

  def self.current_developer
    Thread.current[:platform_current_developer]
  end

  def self.current_application
    Thread.current[:platform_current_application]
  end

  def self.current_application=(app)
    Thread.current[:platform_current_application] = app
  end

  def self.current_user_is_developer?
    Thread.current[:platform_current_developer] != nil
  end

  def self.reset!
    Thread.current[:platform_current_user] = nil
    Thread.current[:platform_current_developer] = nil
    Thread.current[:platform_current_application] = nil
  end

  def self.models
    @models ||= begin
      mdls = [
          Platform::ApplicationDeveloper, Platform::ApplicationScope, Platform::ApplicationUser,
          Platform::ApplicationCategory, Platform::Category,
          Platform::ForumMessage, Platform::ForumTopic,
          Platform::Scope, Platform::Rating,
          Platform::Developer, Platform::Application,
          Platform::Oauth::OauthToken, Platform::Oauth::AccessToken,
          Platform::Oauth::RequestToken, Platform::Oauth::RefreshToken,
          Platform::Media::Media, Platform::Media::Image,
          Platform::ApplicationLog, Platform::RollupLog,
          Platform::ApplicationMetric, Platform::DailyApplicationMetric,
          Platform::WeeklyApplicationMetric, Platform::MonthlyApplicationMetric,
          Platform::TotalApplicationMetric, Platform::ApplicationUsageMetric,
          Platform::LoggedException
      ]

      if user_class_name == "Platform::PlatformUser" # used for stand-alone deployment only
        mdls << [Platform::PlatformUser, Platform::PlatformAdmin]
      end

      mdls.flatten
    end
  end

  def self.reset_all!
    models.each do |cls|
      puts ">> Resetting #{cls.name}..."
      cls.delete_all
    end

    init_default_categories
    init_default_scopes
    # init_default_applications

    puts "Done."
  end

  def self.system_user
    if user_class_name == "Platform::PlatformUser"
      @system_user ||= Platform::PlatformUser.first || Platform::PlatformUser.create(:name => "System User")
      return @system_user
    end

    return nil unless site_info[:system_user_id]
    @system_user ||= user_class_name.constantize.find_by_id(site_info[:system_user_id])
  end

  def self.system_developer
    @system_developer ||= Platform::Developer.find_or_create(Platform::Config.system_user)
  end

  # Seed platform_scopes from config/platform/data/default_scopes.yml.
  #
  # Two shapes are in use and both have to work, because the host application overrides this file
  # wholesale.  The gem ships a flat list of bare keywords:
  #
  #   user_basic:
  #   family_basic:
  #
  # Geni ships groups, each with its own heading and a nested hash of the scopes under it:
  #
  #   user_scopes:
  #     headline: "My Profile Information"
  #     scopes:
  #       user_basic:
  #         position: 10
  #         headline: "Access my basic information"
  #
  # The old version handled neither.  It did `default_permissions.each do |keyword, data|` and
  # passed `data` straight to update_attributes, so against the gem's file it called
  # update_attributes(nil) and against Geni's it tried to create a scope named after the *group*
  # with a nested hash of attributes.  Which is why production never had this catalog in it --
  # only the two rows somebody added by hand.
  SCOPE_COLUMNS = %w[headline description position].freeze

  def self.init_default_scopes
    puts "Initializing default scopes..."

    default_scopes.each do |keyword, value|
      nested = value.is_a?(Hash) && (value['scopes'] || value[:scopes])

      if nested
        nested.each { |scope_keyword, data| upsert_default_scope(scope_keyword, data) }
      else
        upsert_default_scope(keyword, value)
      end
    end
  end

  # Assigns only the keys that are columns.  The file also carries `default`, which is
  # consent-screen presentation rather than scope data, and the group level carries a `headline`
  # and `description` of its own for the heading above the checkboxes.
  def self.upsert_default_scope(keyword, data)
    data = {} unless data.is_a?(Hash)

    scope = Platform::Scope.find_or_create(keyword)
    return unless scope

    attrs = {}
    SCOPE_COLUMNS.each do |column|
      value = data.has_key?(column) ? data[column] : data[column.to_sym]
      attrs[column] = value unless value.nil?
    end

    # description is NOT NULL and the files leave it out on plenty of entries.
    attrs['description'] = scope.description.to_s if attrs['description'].nil?

    scope.update_attributes(attrs)
  end

  def self.init_default_applications
    puts "Initializing default applications..."
    unless system_developer
      puts "Cannot initialize default application because system user id is not specified in the config."
      return
    end

    default_applications.each do |keyword, description|
      category_keywords = description.delete("category_keywords")
      icon_path = description.delete("icon_path")
      logo_path = description.delete("logo_path")

      app = Platform::Application.create(description.merge(:developer => system_developer))
      app.store_icon(File.new("#{root}/#{icon_path}", "r")) if icon_path
      app.store_logo(File.new("#{root}/#{logo_path}", "r")) if logo_path

      puts "Initialized #{app.name}."
      app.approve!
    end
  end

  def self.init_default_categories
    puts "Initializing default categories..."
    init_categories(Platform::Category.root, default_categories)
  end

  def self.init_categories(parent, categories)
    categories.each do |keyword, info|
      cat = Platform::Category.create(:parent => parent, :keyword => keyword, :name => info[:name], :position => info[:position])
      init_categories(cat, info[:categories]) if info[:categories]
    end
  end

  def self.default_applications
    @default_applications ||= load_yml("/config/platform/data/default_applications.yml")
  end

  def self.default_scopes
    @default_scopes ||= load_yml("/config/platform/data/default_scopes.yml")
  end

  def self.default_categories
    @default_categories ||= load_yml("/config/platform/data/default_categories.yml")
  end

  def self.root
    Rails.root
  end

  def self.env
    Rails.env
  end

  def self.load_yml(file_path, for_env = env)
    yml = YAML.load_file("#{root}#{file_path}")
    yml = yml[for_env] unless for_env.nil?
    HashWithIndifferentAccess.new(yml)
  end

  def self.config
    @config ||= load_yml("/config/platform/config.yml")
  end

  def self.enabled?
    config[:enable_platform]
  end

  def self.disabled?
    not enabled?
  end

  def self.enable_app_directory?
    config[:enable_app_directory]
  end

  def self.enable_embedded_applications?
    config[:enable_embedded_applications]
  end

  def self.enable_mobile_applications?
    config[:enable_mobile_applications]
  end

  def self.enable_developer_agreement?
    config[:enable_developer_agreement]
  end

  def self.enable_developer_tabs?
    config[:enable_developer_tabs]
  end

  def self.enable_app_statistics?
    config[:enable_app_statistics]
  end

  def self.enable_api_verification?
    config[:enable_api_verification]
  end

  # Is the OAuth scope system on?
  #
  # Off means: the developer screens hide the scope picker, and
  # Platform::Application#registered_scopes returns [] whatever is granted, so #granted_scope
  # hands every request back unnarrowed.  Renamed from enable_permissions? -- the word
  # "permissions" in this codebase now means capability flags only, which are always on and are
  # not affected by this switch.
  def self.enable_scopes?
    config[:enable_scopes]
  end

  def self.default_app_icon
    "/platform/images/default_app_icon.gif"
  end

  def self.default_app_logo
    "/platform/images/default_app_logo.gif"
  end

  #########################################################
  # Config Sections
  #########################################################
  def self.caching
    config[:caching]
  end

  def self.logger
    config[:logger]
  end

  def self.site_info
    config[:site_info]
  end

  def self.api
    config[:API]
  end

  #########################################################
  # OAuth hardening
  #
  # Every check that can reject a request a third-party client used to get away with is gated
  # here, and ships *off*.  With the switch off the check still runs and still logs what it would
  # have rejected (Platform::OauthController#oauth_enforce!), it just does not reject it, so you
  # can read the logs for legitimate clients that would break and chase them down before turning
  # the check on.  Same shape as the host app's warn_from_forgery.
  #
  # The switches only govern applications that predate the checks.  Public clients, and
  # applications registered after 2026-12-08, are held to all of them; see OAUTH_STRICT_SINCE.
  #
  # The checks, and what turning each one on starts rejecting:
  #
  #   client_secret   - an authorization_code or refresh_token exchange that does not
  #                     authenticate the client.  Both are *documented* as sending client_secret
  #                     (developer/help/oauth_server_side shows it in the request), so this is
  #                     enforcing the published contract -- it should be the first one you flip.
  #                     RFC 6749 section 4.1.3.
  #   client_secret_password
  #                   - the same requirement on the password grant, kept separate because its
  #                     risk is not the same.  developer/help/oauth_trusted_client documents that
  #                     grant with client_id, username and password and never mentions
  #                     client_secret, so unlike the two above there are probably clients in the
  #                     field that have never sent one.  Flipping this will break them; find them
  #                     in the OAUTH_WOULD_REJECT logs and give them notice first.
  #   pkce            - an authorization_code exchange whose code was issued with a
  #                     code_challenge but that presents no code_verifier.  Public clients are
  #                     held to PKCE whatever this says (see OAUTH_STRICT_SINCE below), so for
  #                     the applications it still governs this is the only PKCE case that can
  #                     arise.  A verifier that does not match is always rejected.
  #                     OAuth 2.1 / RFC 9700 section 2.1.1.
  #   redirect_uri    - an authorize request whose redirect_uri does not match a registered
  #                     callback on scheme, host, port and path.  RFC 6749 section 3.1.2.
  #   revocation_auth - a validate_token / invalidate_token / revoke call that does not
  #                     authenticate the client, or that arrives over GET.  RFC 7009 section 2.1.
  #   xd_origin       - a popup or hidden authorize response whose opener claimed an origin the
  #                     application has not registered.  Needs its own switch because a browser
  #                     extension's origin cannot be registered: Chrome reports
  #                     chrome-extension://<id>, Firefox reports moz-extension://<uuid> with a
  #                     uuid generated per *installation*, and #registered_origins is built from
  #                     callback_url / url / site_domain, which are http(s).  Enforcing without a
  #                     census would silently stop delivering tokens to every extension using the
  #                     xd flow.  RFC 9700 section 4.1.
  #   scope           - an authorize request asking for a scope the application is not
  #                     registered for, and an access token that relies on "basic" meaning
  #                     unrestricted.  See Platform::Application#granted_scope.
  #########################################################
  OAUTH_CHECKS = [:client_secret, :client_secret_password, :pkce, :redirect_uri,
                  :revocation_auth, :scope, :xd_origin].freeze

  # The switches above protect applications that already work.  An application registered from
  # this moment on was built against the hardened server, so it has nothing to protect and is
  # held to every check regardless of the switches, as is any public client.  See
  # Platform::Application#oauth_strict?.  The checks went live on 2026-12-08; "after" that day
  # starts at midnight UTC, which is config.time_zone.
  OAUTH_STRICT_SINCE = Time.utc(2026, 12, 9).freeze

  def self.oauth
    config[:oauth] || HashWithIndifferentAccess.new
  end

  def self.oauth_enforce?(check)
    raise ArgumentError, "unknown oauth check #{check.inspect}" unless OAUTH_CHECKS.include?(check.to_sym)

    (oauth[:enforce] || {})[check] ? true : false
  end

  # Which token types are stored as a digest rather than in the clear.  See
  # Platform::Oauth::OauthToken.store_digest? for why access and client tokens are not in the
  # default list.
  #
  # The default is the list, not [].  #config reads the *host application's*
  # config/platform/config.yml -- root is Rails.root -- so a host that has not copied the oauth
  # block in gets whatever these methods default to, and defaulting to [] would silently store
  # every token in the clear.
  DEFAULT_HASHED_TOKEN_TYPES = %w[Platform::Oauth::RequestToken Platform::Oauth::RefreshToken].freeze

  def self.oauth_hashed_token_types
    types = oauth[:hashed_token_types]
    return DEFAULT_HASHED_TOKEN_TYPES.dup if types.nil?

    types.map(&:to_s)
  end

  # Whether a token presented by a client may still be looked up by its cleartext value.  Needed
  # while rows written before hashing was turned on are still in play; each successful cleartext
  # lookup rewrites that row as a digest, so this can be turned off once the tail has aged out
  # past the longest token lifetime.
  # Defaults to true when unset, and the default matters more than it looks.
  #
  # With hashing on, every token written before the switch is still cleartext in the column, and
  # this is what finds them.  With hashing off, *every* token is cleartext and this is the only
  # lookup that can succeed at all -- so defaulting it to false would mean no access token could
  # ever be found, on any host application that had not copied the oauth config block in.
  #
  # Turn it off deliberately, once the longest token lifetime has elapsed since hashing was
  # enabled, and not before.
  def self.oauth_allow_cleartext_token_lookup?
    value = oauth[:allow_cleartext_token_lookup]
    return true if value.nil?

    value ? true : false
  end

  def self.oauth_refresh_token_lifetime
    (oauth[:refresh_token_lifetime] || 90.days).to_i
  end

  def self.oauth_refresh_token_grace_period
    (oauth[:refresh_token_grace_period] || 60.seconds).to_i
  end

  def self.oauth_request_token_lifetime
    (oauth[:request_token_lifetime] || 10.minutes).to_i
  end

  ##########################################################
  #### Device authorization grant, RFC 8628
  ##########################################################

  # How long a device_code / user_code pair stays usable.  RFC 8628 section 3.2 has no required
  # value; 10 minutes is what the user has to notice the prompt, pick up a phone and type eight
  # characters, and it is short enough that a phished code is not worth much by the time it is
  # used.
  def self.oauth_device_code_lifetime
    (oauth[:device_code_lifetime] || 10.minutes).to_i
  end

  # The minimum seconds between polls, handed to the client as "interval".  Section 3.5 lets the
  # server answer slow_down to push it up; the client is required to honor that by adding five
  # seconds, so this is a floor rather than a promise.
  def self.oauth_device_poll_interval
    (oauth[:device_poll_interval] || 5).to_i
  end

  # How many user_code guesses one session may make before the verification page stops answering.
  #
  # This is load-bearing rather than defensive.  A user_code is eight characters from a
  # twenty-letter alphabet -- a little over 34 bits -- which RFC 8628 section 6.1 considers
  # adequate only in combination with a limit like this one.  Without it the code is short enough
  # to grind.
  def self.oauth_device_code_attempts
    (oauth[:device_code_attempts] || 10).to_i
  end

  # Where the user is told to go to enter the code.  Host applications mount this wherever reads
  # best -- Geni routes /device at Platform::OauthController#device -- so it cannot be derived
  # from the gem's own routes.
  #
  # Built with a scheme, because site_base_url has none: Geni's is "www.geni.com", and RFC 8628
  # section 3.2 needs verification_uri to be something the user can open.  http in development
  # and https elsewhere, matching Platform::Application#oauth_url, which makes the same choice for
  # the same reason.  Set device_verification_uri explicitly to override the whole thing -- a host
  # behind a path prefix or on a different hostname will need to.
  def self.oauth_device_verification_uri
    return oauth[:device_verification_uri] if oauth[:device_verification_uri].present?

    scheme = (env == 'development' ? 'http' : 'https')
    "#{scheme}://#{site_base_url}/device"
  end

  #########################################################

  #########################################################
  # Caching
  #########################################################
  def self.enable_caching?
    caching[:enabled]
  end

  def self.cache_adapter
    caching[:adapter]
  end

  def self.cache_store
    caching[:store]
  end

  def self.cache_version
    caching[:version]
  end
  #########################################################

  #########################################################
  # Logger
  #########################################################
  def self.enable_logger?
    logger[:enabled]
  end

  def self.log_path
    logger[:log_path]
  end
  #########################################################

  #########################################################
  # Site Info
  def self.site_title
    site_info[:title]
  end

  def self.site_base_url
    site_info[:base_url]
  end

  def self.default_url
    site_info[:default_url]
  end

  def self.site_layout
    site_info[:platform_layout]
  end

  def self.admin_layout
    site_info[:admin_layout]
  end

  def self.oauth_layout
    site_info[:oauth_layout]
  end

  def self.media_directory
    site_info[:media_directory]
  end

  def self.media_path
    "#{root}/public#{media_directory}"
  end

  def self.helpers
    return [] unless site_info[:helpers]
    @tr8n_helpers ||= site_info[:helpers].collect{|helper| helper.to_sym}
  end

  def self.admin_helpers
    return [] unless site_info[:admin_helpers]
    @admin_helpers ||= site_info[:admin_helpers].collect{|helper| helper.to_sym}
  end

  def self.skip_before_filters
    return [] unless site_info[:skip_before_filters]
    @skip_before_filters ||= site_info[:skip_before_filters].collect{|filter| filter.to_sym}
  end

  def self.before_filters
    return [] unless site_info[:before_filters]
    @before_filters ||= site_info[:before_filters].collect{|filter| filter.to_sym}
  end

  def self.after_filters
    return [] unless site_info[:after_filters]
    @after_filters ||= site_info[:after_filters].collect{|filter| filter.to_sym}
  end

  #########################################################
  # site user info
  # The following methods could be overloaded in the initializer
  #########################################################
  def self.site_user_info
    site_info[:user_info]
  end

  def self.current_user_method
    site_user_info[:current_user_method]
  end

  def self.logout_method
    site_user_info[:logout_method]
  end

  def self.login_url
    site_info[:login_url]
  end

  def self.site_user_info_enabled?
    site_user_info[:enabled].nil? ? true : site_user_info[:enabled]
  end

  def self.site_user_info_disabled?
    !site_user_info_enabled?
  end

  def self.user_class_name
    return site_user_info[:class_name] if site_user_info_enabled?
    "Platform::PlatformUser"
  end

  def self.user_class
    user_class_name.constantize
  end

  def self.user_id(user = current_user)
    begin
      user.send(site_user_info[:methods][:id])
    rescue Exception => ex
      Platform::Logger.error("Failed to fetch user id: #{ex.to_s}")
      return 0
    end
  end

  def self.user_name(user = current_user)
    begin
      user.send(site_user_info[:methods][:name])
    rescue Exception => ex
      Platform::Logger.error("Failed to fetch #{user_class_name} name: #{ex.to_s}")
      return "Unknown user"
    end
  end

  def self.user_email(user = current_user)
    begin
      user.send(site_user_info[:methods][:email])
    rescue Exception => ex
      Platform::Logger.error("Failed to fetch #{user_class_name} name: #{ex.to_s}")
      return nil
    end
  end

  def self.user_gender(user = current_user)
    begin
      user.send(site_user_info[:methods][:gender])
    rescue Exception => ex
      Platform::Logger.error("Failed to fetch #{user_class_name} name: #{ex.to_s}")
      return "unknown"
    end
  end

  def self.user_mugshot(user = current_user)
    begin
      mugshot_image = user.send(site_user_info[:methods][:mugshot])
    rescue Exception => ex
      Platform::Logger.error("Failed to fetch #{user_class_name} image: #{ex.to_s}")
    end

    mugshot_image || silhouette_image(user)
  end

  def self.user_link(user = current_user)
    begin
      user.send(site_user_info[:methods][:link])
    rescue Exception => ex
      Platform::Logger.error("Failed to fetch #{user_class_name} link: #{ex.to_s}")
      return "/tr8n"
    end
  end

  def self.user_locale(user = current_user)
    begin
      user.send(site_user_info[:methods][:locale])
    rescue Exception => ex
      Platform::Logger.error("Failed to fetch #{user_class_name} locale: #{ex.to_s}")
      return default_locale
    end
  end

  def self.admin_user?(user = current_user)
    begin
      user.send(site_user_info[:methods][:admin])
    rescue Exception => ex
      Platform::Logger.error("Failed to fetch #{user_class_name} admin flag: #{ex.to_s}")
      return false
    end
  end

  def self.current_user_is_admin?
    admin_user?
  end

  def self.guest_user?(user = current_user)
    return true unless user

    begin
      user.send(site_user_info[:methods][:guest])
    rescue Exception => ex
      Platform::Logger.error("Failed to fetch #{user_class_name} guest flag: #{ex.to_s}")
      return true
    end
  end

  def self.current_user_is_guest?
    guest_user?
  end
  #########################################################

  #########################################################
  # site media info
  # The following methods could be overloaded in the initializer
  #########################################################
  def self.site_media_info
    site_info[:media_info]
  end

  def self.site_media_enabled?
    site_media_info[:enabled] rescue false
  end

  def self.site_media_class
    return "Platform::Media::Image" unless site_media_enabled?
    site_media_info[:class_name]
  end

  def self.site_media_write_method
    site_media_info[:write_method]
  end

  def self.create_media(file)
    begin
      media = site_media_class.constantize.create
      media.send(site_media_write_method, file)
      media
    rescue Exception => ex
      pp ex
      Platform::Logger.error("Failed to create media: #{ex.to_s}")
      nil
    end
  end

  def self.logo_url(media)
    begin
      eval("media.#{site_media_info[:logo_url_method]}")
    rescue Exception => ex
      Platform::Logger.error("Failed to fetch logo url: #{ex.to_s}")
      default_app_logo
    end
  end

  def self.icon_url(media)
    begin
      eval("media.#{site_media_info[:icon_url_method]}")
    rescue Exception => ex
      Platform::Logger.error("Failed to fetch icon url: #{ex.to_s}")
      default_app_icon
    end
  end
  #########################################################

  #########################################################
  # Application Directory
  #########################################################
  def self.featured_apps_enabled?
    true
  end

  def self.featured_apps_title
    "Featured Applications"
  end

  def self.featured_apps_per_row
    2
  end

  def self.featured_apps_per_page
    2
  end

  def self.suggested_apps_title
    "Applications You May Like"
  end

  def self.suggested_apps_per_row
    5
  end

  def self.suggested_apps_per_page
    20
  end

  def self.searched_apps_title
    "Search Results"
  end

  def self.searched_apps_per_page
    15
  end

  #########################################################
  # API
  #########################################################
  def self.enable_api?
    api[:enabled]
  end

  def self.enable_api_log?
    api[:logging_enabled]
  end

  def self.api_request_limit
    api[:request_limit]
  end

  def self.api_request_window
    api[:request_window]
  end

  def self.api_token_lifetime
    api[:token_lifetime] || 1.day
  end

  def self.api_cookies_enabled?
    api[:cookies_enabled]
  end

  def self.enable_public_api?
    api[:public_enabled]
  end

  def self.api_max_models
    api[:max_models]
  end

  def self.site_base_url
    api[:base_url]
  end

  def self.api_base_url
    api[:base_url]
  end

  def self.api_supported_versions
    api[:supported_versions]
  end

  def self.api_supported_version_options
    @api_supported_version_options ||= api[:supported_versions].collect{|v| ["v #{v}", v]}
  end

  # The API version used when a request does not name one.  config.yml may set api.default_version
  # explicitly, and should; when it does not, fall back to the newest supported version rather than
  # to nil.
  #
  # nil here is not a harmless default.  api_reference(nil) returns nil, and the help navigation
  # calls .keys on whatever it gets back, so a missing default_version takes out every page in the
  # developer documentation.  The config template this gem ships has never carried the key, which
  # means no application generated from it ever had working help pages until somebody noticed and
  # added it by hand -- so deriving the value fixes installations that already copied the template,
  # which adding the key to the template would not.
  def self.api_default_version
    api[:default_version] || api_latest_supported_version
  end

  # The highest of api.supported_versions, compared as version numbers rather than as strings.
  # String comparison gets ['1.9.0', '1.10.0'] backwards, and the two config.yml files in front of
  # me disagree about the format enough -- ['1', '0'] against ['1.0.0', '2.0.0'] -- that assuming
  # either one is not safe.  A value Gem::Version cannot parse falls back to the last entry, which
  # is the order config.yml lists versions in.
  def self.api_latest_supported_version
    @api_latest_supported_version ||= begin
      versions = (api_supported_versions || []).compact
      begin
        versions.max_by { |version| Gem::Version.new(version.to_s) }
      rescue ArgumentError
        versions.last
      end
    end
  end

  def self.api_explorer_app_id
    config[:api_explorer_app_id]
  end

  def self.api_explorer_app?
    !api_explorer_app_id.blank?
  end
  #########################################################
  # API References
  #########################################################

  def self.api_reference(api_version = api_default_version)
    @api_reference ||= begin
      ref = HashWithIndifferentAccess.new
      api_supported_versions.each do |version|
        ref[version] = {}
        path = "#{root}/#{api[:config_path]}/#{version}"
        files = Dir.glob("#{path}/*.yml")
        files.each do |file|
          ref[version].merge!(YAML.load_file(file))
        end
      end
      ref.freeze
    end
    @api_reference[api_version]
  end

  def self.api_explorer_groups(api_version = api_default_version)
    api[:explorer_groups][api_version]
  end

  #########################################################

  def self.silhouette_image(user = current_user)
    "/platform/images/photo_silhouette.gif"
  end

  def self.features
    @features ||= begin
      defs = load_yml("/config/platform/site/features.yml")
      feats = []
      defs[:enabled_features].each do |key|
        defs[key][:key] = key
        feats << defs[key]
      end
      feats
    end
  end

end
