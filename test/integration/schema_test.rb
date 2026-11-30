require 'test_helper'

# The dummy app's tr8n and will_filter tables come from the tr8n gem's own migrations.  They used
# to come from a 2011 copy in this gem's db/migrate, which had 25 of tr8n's 34 tables -- so
# switching language raised PG::UndefinedTable, and the tests (which run with tr8n disabled)
# never noticed.
class SchemaTest < ActiveSupport::TestCase

  test 'every tr8n model has its table' do
    Rails.application.eager_load!
    models = ActiveRecord::Base.descendants.select { |m| m.name.to_s.start_with?('Tr8n::') && !m.abstract_class? }

    assert_not_empty models
    assert_empty models.map(&:table_name).uniq.reject { |table| ActiveRecord::Base.connection.table_exists?(table) }
  end

end # class SchemaTest
