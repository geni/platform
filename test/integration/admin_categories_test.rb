require 'test_helper'

# What the admin Categories page's javascript does, with forgery protection on (the test
# environment turns it off, which is how the suite missed all of this):
#
# * the subcategory panel loads from categories/items -- it requested "subCategories" as a URL
# * assign, unassign and delete are POSTs -- they were GETs, which the actions ignore
# * those POSTs carry the page's CSRF token as X-CSRF-Token -- Platform.Utils.ajax sent none,
#   and the layout had no csrf_meta_tags to send
class AdminCategoriesTest < ActionDispatch::IntegrationTest

  setup do
    @forgery_protection = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true

    admin = ::User.create!(name: 'Admin')
    get '/dummy/switch_user', params: {user_id: admin.id}

    @root  = Platform::Category.find_by(keyword: 'root') || Platform::Category.create!(name: 'Root', keyword: 'root')
    @games = Platform::Category.create!(name: 'Games', keyword: 'admin_test_games', parent_id: @root.id)
    developer = Platform::Developer::Developer.find_or_create_by(user: ::User.create!(name: 'Developer'))
    @app = Platform::Application.create!(name: 'Categorised', developer: developer, contact_email: 'dev@example.com',
                                         callback_url: 'http://localhost', url: 'http://localhost')
  end

  teardown do
    ActionController::Base.allow_forgery_protection = @forgery_protection
  end

  test 'the page carries a CSRF token for its javascript' do
    assert_not_nil csrf_token
  end

  test 'a category opens its subcategories' do
    get '/platform/admin/categories/items', params: {parent_id: @root.id, sub_categories: true, objects: true}
    assert_response :success
    assert_includes response.body, 'Games'
  end

  test 'assigning and unassigning an app are POSTs with the page token' do
    token = csrf_token

    post '/platform/admin/categories/assign_category', params: {app_id: @app.id, category_id: @games.id, checked: 'true'},
                                                         headers: {'X-CSRF-Token' => token}
    assert_response :success
    assert_includes @app.reload.categories, @games

    post '/platform/admin/categories/assign_category', params: {app_id: @app.id, category_id: @games.id},
                                                         headers: {'X-CSRF-Token' => token}
    assert_response :success
    assert_not_includes @app.reload.categories, @games
  end

  test 'deleting a category is a POST with the page token' do
    post '/platform/admin/categories/delete_category', params: {category_id: @games.id},
                                                         headers: {'X-CSRF-Token' => csrf_token}
    assert_redirected_to '/platform/admin/categories'
    assert_nil Platform::Category.find_by(id: @games.id)
  end

  # checkAssignedCategories was a Ruby string printed with <%= %>, so its quotes came out as
  # &quot; and the tree's script failed -- but only for an app that already had a category.
  test 'the category assigner ticks an app\'s categories in a script that parses' do
    @app.add_category(@games)

    get '/platform/admin/categories/category_assigner_tree', params: {app_id: @app.id}
    assert_response :success

    script = Nokogiri::HTML(response.body).css('script:not([src])').map(&:text).join("\n")
    assert_includes script, "checkCategory('check_#{@games.id}', true);"
    assert_not_includes script, '&quot;'
    assert_not_includes script, '&#39;'
  end

  # The Feature / Unfeature and Delete links in an app's category list (admin apps index and
  # view).  The list showed "<strong>(featured)</strong>" and "Root &raquo; Games" as text.
  test 'an app\'s category links feature it and show its path as text' do
    @app.add_category(@games)
    app_category = @app.application_categories.find_by(category_id: @games.id)

    post '/platform/admin/categories/update_featured_flag', params: {app_id: @app.id, app_category_id: app_category.id, checked: 'true'},
                                                              headers: {'X-CSRF-Token' => csrf_token}
    assert_response :success
    assert_predicate app_category.reload, :featured?

    box = Nokogiri::HTML(response.body)
    assert_includes box.text, 'Root » Games'
    assert_equal '(featured)', box.at_css('strong')&.text
    assert_not_includes response.body, '&amp;raquo;'
    assert_not_includes response.body, '&lt;strong&gt;'
    assert box.css('a').map(&:text).include?('Unfeature')
  end

  test 'a POST without the token is refused' do
    post '/platform/admin/categories/delete_category', params: {category_id: @games.id}
    assert_response :unprocessable_content
    assert_not_nil Platform::Category.find_by(id: @games.id)
  end

private

  def csrf_token
    get '/platform/admin/categories'
    assert_response :success
    Nokogiri::HTML(response.body).at_css('meta[name="csrf-token"]')&.[]('content')
  end

end # class AdminCategoriesTest
