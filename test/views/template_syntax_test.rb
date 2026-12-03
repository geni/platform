require "test_helper"

# Every template in this engine, checked without rendering it.
#
# There is a reason to do this as well as render pages.  Only a fraction of these templates sit
# behind a route a controller test can reach -- some are lightboxes loaded over XHR, some belong to
# controllers the host application routes itself, and some are only reachable with fixtures that
# cost more to build than the coverage is worth.  Those are exactly the templates where a mistake
# survives longest, and the one below is the kind a reader does not see: ERB that compiles and then
# silently renders nothing.
class TemplateSyntaxTest < ActiveSupport::TestCase
  TEMPLATE_ROOT = Platform::Engine.root.join("app", "views")

  # Helpers that return their output rather than writing it to the buffer, which makes them unsafe
  # to open with a non-output tag.
  #
  # content_for is deliberately absent: it is the one block helper here that is meant to be opened
  # with <%, because it stores its block rather than returning it.
  BUFFER_UNSAFE_HELPERS = %w[form_tag form_for form_with fields_for javascript_tag content_tag
                             field_set_tag].freeze

  BLOCK_TAG = /<%(?!=|#|%)-?\s*([A-Za-z_][A-Za-z_0-9]*)\b[^%]*?\bdo\s*(\|[^|]*\|)?\s*-?%>/

  # The bug this guards against is invisible in the template and invisible in the response.  A
  # block helper opened with <% rather than <%= has its whole block discarded -- the form tag,
  # every field inside it, the submit button -- so the page renders without the form on it and
  # still answers 200.  That spelling was correct in Rails 2.3, where these templates were
  # written: the helper wrote to the output buffer and yielded, so throwing the return value away
  # cost nothing.  Rails 3.1 reversed it, and the device grant's two pages were still carrying it
  # here -- a code-entry page with no field and a consent page with neither button.
  test "no template opens a buffer-unsafe helper with a non-output tag" do
    templates = Dir[TEMPLATE_ROOT.join("**", "*.erb")].sort
    assert_operator templates.length, :>, 50, "found only #{templates.length} templates"

    failures = []

    templates.each do |path|
      File.read(path).each_line.each_with_index do |line, index|
        next unless (match = BLOCK_TAG.match(line))
        next unless BUFFER_UNSAFE_HELPERS.include?(match[1])
        failures << "#{path.sub("#{TEMPLATE_ROOT}/", '')}:#{index + 1}: " \
                    "<% #{match[1]} ... do %> discards its block"
      end
    end

    assert_equal [], failures, "templates that would render nothing:\n  #{failures.join("\n  ")}"
  end
end
