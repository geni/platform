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

module PlatformHelper

  def platform_user_login_tag(opts = {})
    opts[:class] ||= 'tr8n_right_horiz_list'
    render(:partial => '/platform/common/user_login', :locals => {:opts => opts})
  end

  def platform_toggler_tag(content_id, label = "", open = true, opts = {})
    style = opts[:style] || 'text-align:center;vertical-align:middle;'
    style = style + ';text-decoration:none;'

    html = "<span id='#{content_id}_open' "
    html << "style='display:none'" unless open
    html << ">"
    html << link_to_function("&#x25BC; #{label}", "Platform.Effects.toggle('#{content_id}_open','#{content_id}_closed','#{content_id}')", :style => style)
    html << "</span>"
    html << "<span id='#{content_id}_closed' "
    html << "style='display:none'" if open
    html << ">"
    html << link_to_function("&#x25BA; #{label}", "Platform.Effects.toggle('#{content_id}_open','#{content_id}_closed','#{content_id}')", :style => style)
    html << "</span>"
  end

  def platform_documentation_tag(url_options = {})
    link_to(image_tag("/platform/images/bullet_go.png", :style=>"vertical-align:middle;"), url_options.merge({:controller => "/platform/developer/help", :action => "api"}))
  end

  def platform_documentation_field_decorators_tag(field)
    return unless field[:status]
    return image_tag("/platform/images/cancel.png", :style=>"vertical-align:top;height:10px;", :title => trl("This field has been deprecated and will no longer be supported in the future versions")) if ['deprecated', 'removed'].include?(field[:status])
    return image_tag("/platform/images/exclamation.png", :style=>"vertical-align:top;height:10px;", :title => trl("This field will be changed in the future versions")) if field[:status] == 'changed'
    return image_tag("/platform/images/add.png", :style=>"vertical-align:top;height:10px;", :title => trl("This field has been added")) if field[:status] == 'added'
    return image_tag("/platform/images/accept.png", :style=>"vertical-align:top;height:10px;", :title => trl("This field has been changed")) if field[:status] == 'updated'
  end

  def platform_documentation_api_decorators_tag(api)
    return unless api[:status]
    return image_tag("/platform/images/exclamation.png", :style=>"vertical-align:top;height:10px;", :title => trl("The API structure has changed")) if ['changed'].include?(api[:status])
    return image_tag("/platform/images/cancel.png", :style=>"vertical-align:top;height:10px;", :title => trl("The API has been removed")) if ['removed', 'deprecated'].include?(api[:status])
    return image_tag("/platform/images/add.png", :style=>"vertical-align:top;height:10px;", :title => trl("This API has been added")) if api[:status] == 'added'
    return image_tag("/platform/images/accept.png", :style=>"vertical-align:top;height:10px;", :title => trl("This API has been updated")) if api[:status] == 'updated'
  end

  #########################################################
  # Scopes in the developer documentation
  #
  # Every OAuth help page documents a scope parameter, and what is true about it depends entirely
  # on the host application.  Platform::Config.enable_scopes? is off for Geni, and while it is off
  # nothing in platform_scopes is offered to anybody: Platform::Application#registered_scopes
  # answers empty for every application whatever rows exist, and #granted_scope therefore passes
  # every request through unnarrowed.
  #
  # Documenting a list of scope keywords in that state would be worse than documenting none.  A
  # developer would request user_photos, actually receive full access, and write code against a
  # boundary nothing enforces -- or read the list and believe they were limited when they were not.
  #
  # One helper per place rather than a conditional in each of the eight pages, so there is a single
  # answer to "what do we say about scopes" and the pages cannot drift apart again.  The existing
  # wording had already drifted: oauth_client_side and oauth_extensions carried a "subject to
  # change in the upcoming releases" sentence that the other five did not.
  #
  # trl rather than tr, matching the helpers above: this is plain prose with no Tr8n decorations,
  # so it needs no markup and survives being escaped on the branches that escape by default.
  #########################################################

  # The scope catalog a developer may request from, loaded once per request.
  #
  # Shared by the predicate below and by the scopes page itself, so a page that both tests whether
  # scopes exist and lists them does not go to the database twice.
  def platform_developer_scopes
    @platform_developer_scopes ||= Platform::Config.enable_scopes? ? Platform::Scope.developer_options : []
  end

  # Does this installation actually offer scopes to developers?
  #
  # Both halves are needed, and testing only Platform::Config.enable_scopes? -- which is what every
  # helper here did first -- is wrong in a reachable state.  An administrator can turn the switch on
  # before anybody populates platform_scopes through the admin screens, and in that window the
  # documentation would claim scopes exist, the navigation would offer a page with an empty table,
  # and the example URLs would emit a bare "&scope=" with nothing after it.  What a developer can
  # actually ask for is the catalog, not the switch.
  def platform_scopes_defined?
    not platform_developer_scopes.empty?
  end

  # The description cell for the scope request parameter.
  def platform_documentation_scope_parameter_tag
    return trl("A comma delimited list of the scopes your application needs.") + " " +
           trl("Omit it to receive the default scope for your application.") if platform_scopes_defined?

    trl("The {site_title} API does not currently define any scopes, so this parameter has no effect: an access token carries whatever access its user authorized your application for.", "", :site_title => Platform::Config.site_title) + " " +
    trl("It is still accepted, and the scope actually granted is returned with the token, so read that rather than assuming.")
  end

  # The description cell for the scope field in a token or code response.
  def platform_documentation_scope_response_tag
    return trl("The scope that was actually granted, which may be narrower than the one you asked for.") if platform_scopes_defined?

    trl("The scope that was granted.  The {site_title} API does not currently define any scopes, so this is the default scope and means full access to whatever its user authorized.", "", :site_title => Platform::Config.site_title)
  end

  # The scope fragment for an example URL, or nothing.
  #
  # The examples used to carry invented keywords -- scope=read_profile,write_profile -- which no
  # host application has ever defined.  A copy-pasteable example asking for a scope that does not
  # exist is the most directly misleading form this can take, so while no scopes are defined the
  # parameter simply is not in the example.
  def platform_documentation_scope_example_tag(keywords = nil)
    return "" unless platform_scopes_defined?

    keywords ||= platform_developer_scopes.collect { |scope| scope.keyword }.first(2).join(",")
    return "" if keywords.blank?

    "&scope=#{keywords}"
  end

  # The host's Content-Security-Policy nonce, for the nonce= attribute of a literal inline
  # <script> this engine writes.  nil when the host has no policy, which is the right answer
  # rather than a fallback: a page whose policy names no nonce allows inline script outright.
  #
  # Needed at all because a policy that *does* name one makes 'unsafe-inline' inert -- browsers
  # ignore 'unsafe-inline' whenever a nonce or a hash is present -- so an inline script with no
  # nonce is blocked however permissive the rest of script-src looks, and silently: the script
  # does not run and the only notice is a console message naming a line in the rendered page.
  #
  # Asked for by name rather than through javascript_tag(:nonce => true), because
  # test/functional/views/template_syntax_test lists javascript_tag as buffer-unsafe on this
  # branch -- Rails 2.3's returns its tag instead of writing it, so the only safe spellings are a
  # literal element or an output tag, and a literal element reaches no helper at all.
  #
  # Both names are tried because a host may expose either: Rails 5.2.3 and later call the view
  # helper content_security_policy_nonce, and Geni's own name for it is csp_nonce (defined in
  # ControllerHelperMethods, which ApplicationHelper includes).  respond_to? passes true for
  # include_all because that module declares it below `private`, and a private helper is still
  # callable -- just not detectable without it.  Without the guard this raises NameError in any
  # host that has neither, test/dummy included.
  def platform_csp_nonce
    [:csp_nonce, :content_security_policy_nonce].each do |name|
      return send(name) if respond_to?(name, true)
    end

    nil
  end

  def platform_scripts_tag(opts = {})
    render(:partial => '/platform/common/scripts', :locals => {:opts => opts})
  end

  def platform_app_rank_tag(app, rank = nil, opts = {})
    return "" unless app

    rank ||= app.rank || 0
    rank = rank * 100 / 5

    html = "<span dir='ltr'>"
    1.upto(5) do |i|
      if rank > i * 20 - 10  and rank < i * 20
        html << image_tag("/tr8n/images/rating_star05.png")
      elsif rank < i * 20 - 10
        html << image_tag("/tr8n/images/rating_star0.png")
      else
        html << image_tag("/tr8n/images/rating_star1.png")
      end
    end
    html << "</span>"
    html.html_safe
  end

  def platform_rating_tag(rating, opts = {})
    return "" unless rating

    value = rating.value || 0
    style = []
    style << "width:#{opts[:width]}" if opts[:width]

    html = "<span dir='ltr'>"
    1.upto(5) do |i|
      if i <= value
        html << image_tag("/tr8n/images/rating_star1.png", :style => style.join(";"))
      else
        html << image_tag("/tr8n/images/rating_star0.png", :style => style.join(";"))
      end
    end
    html << "</span>"
    html.html_safe
  end

  def platform_spinner_tag(id = "spinner", label = nil, cls='spinner')
    html = "<div id='#{id}' class='#{cls}' style='display:none'>"
    html << image_tag("/platform/images/spinner.gif", :style => "vertical-align:middle;")
    html << " #{trl(label)}" if label
    html << "</div>"
  end

  def platform_user_tag(user, options = {})
    return "Deleted Translator" unless user

    link = Platform::Config.user_link(user) if options[:linked]

    if link
      link_to(Platform.escape_html(Platform::Config.user_name(user)), link)
    else
      Platform.escape_html(Platform::Config.user_name(user))
    end
  end

  def platform_user_mugshot_tag(user, options = {})
    if user and !Platform::Config.user_mugshot(user).blank?
      img_url = Platform::Config.user_mugshot(user)
    else
      img_url = Platform::Config.silhouette_image(user)
    end

    img_tag = "<img src='#{img_url}' style='width:48px'>"

    link = Platform::Config.user_link(user) if options[:linked]

    if user and link
      link_to(img_tag, link)
    else
      img_tag
    end

    img_tag.html_safe
  end

  def platform_help_icon_tag(path = "index", opts = {})
    link_to(image_tag("/platform/images/help.png", :style => "border:0px; vertical-align:middle;", :title => trl("Help")), opts.merge({:controller => "/platform/developer/help", :action => path}), :target => "_new")
  end

end
