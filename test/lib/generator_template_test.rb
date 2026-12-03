require "test_helper"

# The install generator template has to agree with db/schema.rb, column for column.
#
# This gem carries the schema in two places and nothing reconciled them.  db/migrate holds the
# incremental migrations, which is what an existing installation applies and what db/schema.rb is
# built from -- on this branch it is the dummy application's test/dummy/db/schema.rb, which is
# where the engine's migrations are loaded;
# lib/generators/platform/templates/create_platform_tables.rb is one big create-tables
# migration, and it is what `rails generate platform` copies into a *new* host application.  A
# column added to the first and not the second works everywhere it is tested and is missing the
# moment somebody installs the gem fresh.
#
# That is not hypothetical.  platform_oauth_tokens.replaced_by_id went into db/migrate and
# db/schema.rb in the refresh-token grace period commit and never reached the template, which
# surfaced as a production "column does not exist" error; platform_applications.consent_label had
# been missing from the template since 2016 the same way.  Both are a silent class of bug -- the
# whole suite passes, because the suite runs against the schema rather than the template.
#
# Comparing names rather than types, deliberately.  The two files are written in different
# dialects -- :timestamp here against :datetime there, `t.column :name, :type` in the older tables
# against `t.type :name` in the newer ones -- so comparing declared types would report differences
# that are not drift.  A missing or misspelled column is the failure that actually ships.
class GeneratorTemplateTest < ActiveSupport::TestCase

  TEMPLATE = Platform::Engine.root.join("lib", "generators", "platform", "templates", "create_platform_tables.rb")
  SCHEMA   = Platform::Engine.root.join("test", "dummy", "db", "schema.rb")

  test 'the install template declares every platform column in db/schema.rb' do
    template = parse_template
    schema   = parse_schema

    # Guard the parsers themselves: an expression change that made either return nothing would
    # otherwise make this test vacuously pass.
    assert template.keys.length > 15, "parsed too few template tables: #{template.keys.inspect}"
    assert_not_nil template['platform_oauth_tokens']
    assert_not_nil schema['platform_oauth_tokens']

    schema.each do |table, columns|
      # tr8n and will_filter own their own tables; this template is only responsible for platform's.
      next unless table.index('platform_') == 0

      declared = template[table]
      assert_not_nil declared, "#{table} is in db/schema.rb but the install template never creates it"

      missing = columns - declared
      assert_equal [], missing,
                   "#{table}: the install template is missing #{missing.join(', ')} -- " \
                   "a fresh `rails generate platform` would create the table without it"

      extra = declared - columns
      assert_equal [], extra,
                   "#{table}: the install template declares #{extra.join(', ')}, " \
                   "which is not in db/schema.rb"
    end
  end

private

  # t.string :a, :limit => 50   /   t.timestamp :a, :b   /   t.column :a, :string   /   t.timestamps
  def parse_template
    tables = {}
    current = nil

    File.read(TEMPLATE).each_line do |line|
      if (match = line.match(/create_table :(\w+)/))
        current = match[1]
        tables[current] = []
      elsif line =~ /^\s*end\s*$/
        current = nil
      elsif current and (match = line.match(/^\s*t\.(\w+)\s+(.*)$/))
        type, rest = match[1], match[2]

        if type == 'timestamps'
          tables[current] += %w[created_at updated_at]
        elsif type == 'column'
          # the name is the first symbol, the second is the type
          tables[current] << rest.scan(/:(\w+)/).flatten.first
        else
          # stop at the first option, so :limit => 8 does not read as a column called "limit"
          names = rest.split(/,\s*:(?:limit|default|null|precision|scale)/).first.to_s
          tables[current] += names.scan(/:(\w+)/).flatten
        end
      end
    end

    tables
  end

  # t.string "a", :limit => 50
  def parse_schema
    tables = {}
    current = nil

    File.read(SCHEMA).each_line do |line|
      if (match = line.match(/create_table "(\w+)"/))
        current = match[1]
        tables[current] = []
      elsif line =~ /^\s*end\s*$/
        current = nil
      elsif current and (match = line.match(/^\s*t\.\w+\s+"(\w+)"/))
        tables[current] << match[1]
      end
    end

    tables
  end

end
