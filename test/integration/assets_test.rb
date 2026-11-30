require 'test_helper'

# In Rails 2.3 the gem's images, scripts and stylesheets were copied into the host's
# public/platform, so /platform/images/add.png was a file.  In Rails 8 they are in the asset
# pipeline (as tr8n's are), and a path like that reaches the engine's routes instead.
class AssetsTest < ActionDispatch::IntegrationTest

  SOURCES = Dir[Platform::Engine.root.join('{app,lib}/**/*.{erb,rb,js,css}').to_s]

  test 'nothing points at the old public/ asset paths' do
    stale = SOURCES.flat_map do |file|
      File.readlines(file).each_with_index.filter_map do |line, i|
        next unless line =~ %r{["'(]/(platform|tr8n|wf)/(images|javascripts|stylesheets)/}
        "#{file.delete_prefix("#{Platform::Engine.root}/")}:#{i + 1}"
      end
    end

    assert_empty stale
  end

  test 'every image the gem names is in the asset pipeline' do
    refs = SOURCES.flat_map do |file|
      File.read(file).scan(/(?:image_tag|image_path|asset_path)\(\s*["']((?:platform|tr8n)\/[^"'#]+)["']/).flatten
    end.uniq

    assert_not_empty refs
    assert_empty refs.reject { |ref| Rails.application.assets.find_asset(ref) }
  end

  # The stylesheets and scripts are .erb so their image paths can be fingerprinted.
  test 'the stylesheets and scripts compile with fingerprinted image paths' do
    %w[platform/platform.css platform/components.css platform/platform.js
       platform/api_explorer.js platform/ftiens4.js].each do |logical_path|
      source = Rails.application.assets.find_asset(logical_path).to_s

      assert_not_includes source, '<%', logical_path
      assert_match %r{/assets/platform/images/[\w/]+-\h{16,}\.(gif|png)}, source, logical_path
    end
  end

end # class AssetsTest
