require_relative '../test_helper'

# Platform::Config.api_default_version falls back to the newest supported version when config.yml
# does not name one.  See Platform::Developer::HelpControllerTest for what the nil it used to
# return did to the documentation.
class ConfigTest < ActiveSupport::TestCase

  test 'the configured default version wins' do
    with_api(:default_version => '0', :supported_versions => ['1', '0']) do
      assert_equal '0', Platform::Config.api_default_version
    end
  end

  test 'an absent default version falls back to the newest supported version' do
    with_api(:supported_versions => ['1', '0']) do
      assert_equal '1', Platform::Config.api_default_version
    end
  end

  # Comparing as version numbers rather than as strings: '1.10.0' is newer than '1.9.0' but sorts
  # before it as a string, which is the case the obvious implementation gets wrong.
  test 'versions are compared numerically rather than lexicographically' do
    with_api(:supported_versions => ['1.9.0', '1.10.0']) do
      assert_equal '1.10.0', Platform::Config.api_latest_supported_version
    end

    with_api(:supported_versions => ['9', '10']) do
      assert_equal '10', Platform::Config.api_latest_supported_version
    end
  end

  test 'the format this gem ships in config.yml resolves' do
    with_api(:supported_versions => ['1.0.0', '2.0.0']) do
      assert_equal '2.0.0', Platform::Config.api_latest_supported_version
    end
  end

  # A host application is free to put anything in this list, and a documentation page that raises
  # is worse than one that picks the wrong version.
  test 'a version that is not a number falls back to the last entry' do
    with_api(:supported_versions => ['1', 'experimental']) do
      assert_equal 'experimental', Platform::Config.api_latest_supported_version
    end
  end

  test 'an empty supported version list does not raise' do
    with_api(:supported_versions => []) do
      assert_nil Platform::Config.api_latest_supported_version
    end
  end

  test 'the real configuration resolves to a supported version' do
    assert Platform::Config.api_supported_versions.include?(Platform::Config.api_default_version),
           "api_default_version #{Platform::Config.api_default_version.inspect} is not in #{Platform::Config.api_supported_versions.inspect}"
  end

private

  # No mocking library in this bundle, so swap the singleton method and put it back.  The derived
  # value is memoized for the life of the process, so it has to be cleared on both sides.
  def with_api(api)
    singleton = Platform::Config.singleton_class
    original  = singleton.instance_method(:api)

    singleton.send(:define_method, :api) { HashWithIndifferentAccess.new(api) }
    clear_memoized_version
    yield
  ensure
    singleton.send(:define_method, :api, original)
    clear_memoized_version
  end

  def clear_memoized_version
    Platform::Config.instance_variable_set(:@api_latest_supported_version, nil)
  end
end
