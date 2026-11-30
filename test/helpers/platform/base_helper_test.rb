require 'test_helper'

class Platform::BaseHelperTest < ActionView::TestCase
  include Platform::BaseHelper

  test 'platform_post_link_to builds an inline form that posts' do
    html = platform_post_link_to('Block', '/platform/admin/apps/block?app_id=1')

    assert_dom_equal(
      %(<form class="button_to" method="post" action="/platform/admin/apps/block?app_id=1" style="display:inline">) +
      %(<button class="platform_post_link" type="submit">Block</button></form>),
      html
    )
  end

  # A host on load_defaults before 7.0 has button_to_generates_button_tag off, and button_to's
  # plain-label form then renders <input type="submit">, which .platform_post_link doesn't style.
  test 'platform_post_link_to renders a button whatever the host setting' do
    original = ActionView::Helpers::UrlHelper.button_to_generates_button_tag
    ActionView::Helpers::UrlHelper.button_to_generates_button_tag = false

    html = platform_post_link_to('Block', '/block')
    assert_includes html, '<button class="platform_post_link" type="submit">Block</button>'
    assert_not_includes html, '<input'
  ensure
    ActionView::Helpers::UrlHelper.button_to_generates_button_tag = original
  end

  test 'platform_post_link_to escapes a plain label' do
    assert_includes platform_post_link_to('<b>Block</b>', '/block'), '&lt;b&gt;Block&lt;/b&gt;'
  end

  # confirm: stopped being a link_to option after Rails 3, so it was written out as a dead
  # attribute.  Here it asks before the form is sent.
  test 'platform_post_link_to asks for confirmation' do
    html = platform_post_link_to('Block', '/block', confirm: "Don't you want to?")

    assert_includes html, %(onsubmit="if (!confirm(&#39;Don\\&#39;t you want to?&#39;)) return false;")
    assert_not_includes html, 'confirm="'
  end

  # The caller's form: options used to be replaced outright.
  test 'platform_post_link_to keeps the form options it is given' do
    form = Nokogiri::HTML(platform_post_link_to('Delete', '/delete', form: {id: 'delete_form', 'data-x' => '1', style: 'margin:0'})).at_css('form')

    assert_equal 'delete_form', form['id']
    assert_equal '1', form['data-x']
    assert_equal 'display:inline; margin:0', form['style']
  end

  test 'platform_post_link_to runs a given onsubmit only after confirmation' do
    form = Nokogiri::HTML(platform_post_link_to('Delete', '/delete', confirm: 'Sure?', form: {onsubmit: 'track();'})).at_css('form')

    assert_equal "if (!confirm('Sure?')) return false; track();", form['onsubmit']
  end

  test 'platform_post_link_to keeps a class it is given' do
    html = platform_post_link_to('Agree', '/proceed', class: 'button super blue')

    assert_includes html, 'class="button super blue"'
    assert_not_includes html, 'platform_post_link'
  end

  test 'platform_post_link_to takes a block for markup' do
    html = platform_post_link_to('/perm') { safe_join(['Add ', content_tag(:strong, "'x'")]) }

    assert_includes html, "<button class=\"platform_post_link\" type=\"submit\">Add <strong>&#39;x&#39;</strong></button>"
  end

  # platform_user_mugshot_tag built the link and returned the bare image, and wrote the photo URL
  # into the tag unescaped.
  test 'platform_user_mugshot_tag links the photo with linked: true' do
    photo_user = ::User.new(name: 'Linked')
    Platform::Config.stubs(:user_mugshot).returns('/photos/1.jpg')
    Platform::Config.stubs(:user_link).returns('/people/1')

    link = Nokogiri::HTML(platform_user_mugshot_tag(photo_user, linked: true)).at_css('a')
    assert_equal '/people/1', link['href']
    assert_equal '/photos/1.jpg', link.at_css('img')['src']
    assert_equal 'Linked', link.at_css('img')['alt']
  end

  test 'platform_user_mugshot_tag is an unlinked photo without linked: or a link' do
    Platform::Config.stubs(:user_mugshot).returns('/photos/1.jpg')
    Platform::Config.stubs(:user_link).returns(nil)
    photo_user = ::User.new(name: 'Plain')

    assert_nil Nokogiri::HTML(platform_user_mugshot_tag(photo_user)).at_css('a')
    assert_nil Nokogiri::HTML(platform_user_mugshot_tag(photo_user, linked: true)).at_css('a')
  end

  test 'platform_user_mugshot_tag escapes the photo URL' do
    Platform::Config.stubs(:user_mugshot).returns(%q{/p.jpg' onerror='alert(1)})

    img = Nokogiri::HTML(platform_user_mugshot_tag(::User.new(name: 'X'))).at_css('img')
    assert_equal %q{/p.jpg' onerror='alert(1)}, img['src']
    assert_nil img['onerror']
  end

  test 'platform_user_mugshot_tag shows the silhouette for no user' do
    img = Nokogiri::HTML(platform_user_mugshot_tag(nil, linked: true))
    assert_match %r{platform/images/photo_silhouette}, img.at_css('img')['src']
    assert_nil img.at_css('a')
  end

  # The Platform headers and layouts had dir="ltr" and lang="en" written in.
  test 'platform_dir and platform_locale follow the current language' do
    hebrew = Tr8n::Language.new(locale: 'he', right_to_left: true)
    Tr8n::Config.stubs(:enabled?).returns(true)
    Tr8n::Config.stubs(:current_language).returns(hebrew)

    assert_equal 'rtl', platform_dir
    assert_equal 'he', platform_locale
  end

  test 'platform_dir and platform_locale fall back to ltr and en' do
    Tr8n::Config.stubs(:enabled?).returns(false)

    assert_equal 'ltr', platform_dir
    assert_equal 'en', platform_locale
  end

end # class Platform::BaseHelperTest
