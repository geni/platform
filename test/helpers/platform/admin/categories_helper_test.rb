require 'test_helper'

# The category tree is javascript for ftiens4.js.  It used to come back as a plain String, so the
# view escaped it into &#39;s and the tree never loaded -- and a category's name was dropped into
# it with only its single quotes backslashed.
class Platform::Admin::CategoriesHelperTest < ActionView::TestCase
  include Platform::Admin::CategoriesHelper

  NAME = %q{Tom's <b>Games</b> 100%27}

  setup do
    @root  = Platform::Category.create!(name: 'Root', keyword: 'helper_test_root')
    @child = Platform::Category.create!(name: NAME, keyword: 'helper_test_child', parent_id: @root.id)
  end

  test 'the tree is safe to output as it is' do
    assert_predicate generate_categories_javascript(@root), :html_safe?
  end

  test 'a category name cannot add markup or end a string' do
    js = generate_categories_javascript(@root)

    assert_not_includes js, '<b>'
    assert_includes js, '&lt;b&gt;Games&lt;/b&gt;'                # the label, as text
    assert_includes js, '\\u0027'                                  # the link's ' is encoded
    assert_includes js, '\\u002527'                                # and its %, so it isn't URL-decoded
    assert_no_match(/openSubCategory\([^)]*Tom's/, js)
  end

  test 'the checkbox tree has no links' do
    assert_includes generate_categories_javascript(@root, true), "gFld('&nbsp;<span class=tree_root>Root<\\/span>', '')"
  end

end # class Platform::Admin::CategoriesHelperTest
