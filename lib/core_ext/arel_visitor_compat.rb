# Arel 3.x (Rails 3.2) compatibility patch
#
# Arel dispatches its visitors on the class name and knows about Fixnum, which Ruby 2.4 folded
# into Integer.  So every visitor that handles a raw integer -- the one a WHERE, LIMIT or OFFSET
# clause puts in the tree -- fails to dispatch and raises "Cannot visit Integer" on the Ruby this
# branch runs on.
#
# This adds the missing methods to both visitors that need them.

if defined?(Arel::VERSION) && Arel::VERSION =~ /^3\./
  module Arel
    module Visitors
      class ToSql
        # Add visit_Integer method for handling raw integer values in WHERE clauses
        unless method_defined?(:visit_Integer)
          def visit_Integer(o)
            o.to_s
          end
        end
      end

      # DepthFirst is how Relation#count inspects the query it is about to run: Rails greps the
      # AST for an outer join before deciding whether the count has to be DISTINCT.  Without this,
      # any count on a relation carrying a LIMIT or OFFSET raises instead -- which is what took
      # down the developer dashboard, on nothing more than a count of the developer's own
      # applications.
      class DepthFirst
        unless method_defined?(:visit_Integer)
          alias :visit_Integer :terminal
        end
      end
    end
  end
end
