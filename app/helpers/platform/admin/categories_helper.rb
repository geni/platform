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

module Platform
  module Admin
    module CategoriesHelper

      # The category tree is built by ftiens4.js from javascript this generates.  Each node has a
      # label, which ftiens4 writes into the page as HTML, and a javascript: link, which it puts
      # in a single-quoted href='...'.  So a category name is escaped for every layer it passes
      # through.  It used to be dropped in with only its single quotes backslashed -- and the
      # result was returned unsafe, so the view escaped the whole script into &#39;s and the tree
      # never loaded ("Unexpected token '&'").
      def generate_tree(html, parent, parent_name, checkboxes=false)
        parent.children.each_with_index do |child, index|
          name = "#{parent_name}_#{index}"

          html << "#{name} = insFld(#{parent_name}, gFld(#{tree_label(child, 'tree_item')}, #{tree_action(child, checkboxes)}))"
          html << "#{name}.xID = #{js_string(child.id)}"
          if checkboxes and child.children.size == 0
            checkbox = "<td valign=middle align=left width=40px><input type=checkbox id='check_#{child.id.to_i}' class='tree-checkbox'></td>"
            html << "#{name}.prependHTML = #{js_string(checkbox)}"
          end
          generate_tree(html, child, name, checkboxes)
        end
      end

      def generate_categories_javascript(root, checkboxes=false)
        html = []
        html << "foldersTree = gFld(#{tree_label(root, 'tree_root')}, #{tree_action(root, checkboxes)})"
        html << "foldersTree.treeID = 'categoriesTree'"
        html << "foldersTree.xID = #{js_string(root.id)}"
        generate_tree(html, root, "foldersTree", checkboxes)
        html.join("; \n").html_safe
      end

    private

      # A single-quoted javascript string literal.
      def js_string(value)
        "'#{escape_javascript(value.to_s)}'"
      end

      # The node's label: HTML (ftiens4 writes it as-is), inside a javascript string.
      def tree_label(category, css_class)
        js_string("&nbsp;<span class=#{css_class}>#{ERB::Util.html_escape(category.name)}</span>")
      end

      # The node's link, or '' for the checkbox tree.  The name is JSON inside the call, with '
      # and % encoded too -- a javascript: URL is HTML-decoded, then percent-decoded, before it
      # runs -- and the link is HTML-escaped for the href attribute, inside a javascript string.
      def tree_action(category, checkboxes)
        return "''" if checkboxes

        name = category.name.to_s.to_json.gsub("'", '\\u0027').gsub('%', '\\u0025')
        js_string(ERB::Util.html_escape("javascript:openSubCategory(#{category.id.to_i.to_json}, #{name});"))
      end

    end # module CategoriesHelper
  end # module Admin
end # module Platform
