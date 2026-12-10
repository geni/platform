require_relative '../../test_helper'

# Every template in this engine, checked without rendering it.
#
# There is a reason to do this as well as render pages.  Only a fraction of these templates sit
# behind a route a functional test can reach -- some are lightboxes loaded over XHR, some belong to
# controllers the host application routes itself, and some are only reachable with fixtures that
# cost more to build than the coverage is worth.  Those are exactly the templates where a mistake
# survives longest, and both checks below look for the kind a reader does not see: ERB that does
# not compile, and ERB that compiles and then silently renders nothing.
class TemplateSyntaxTest < ActiveSupport::TestCase

  TEMPLATE_ROOT = File.expand_path('../../../app/views', File.dirname(__FILE__))

  def self.templates
    @templates ||= Dir[File.join(TEMPLATE_ROOT, '**', '*.erb')].sort
  end

  # Rails 2.3 compiles templates with the stdlib ERB; Rails 3 compiles them with its own Erubis
  # subclass.  Which one matters, because the two disagree about the very syntax at issue here:
  # ERB wraps an output tag's expression in parentheses, so <%= helper do %> cannot parse, while
  # Erubis assigns it and can.
  def self.erb_handler
    @erb_handler ||= if defined?(ActionView::Template::Handlers::ERB)
                       ActionView::Template::Handlers::ERB
                     else
                       ActionView::TemplateHandlers::ERB
                     end
  end

  def self.compiled_ruby(source)
    if erb_handler.respond_to?(:erb_implementation)
      erb_handler.erb_implementation.new(source, :trim => (erb_handler.erb_trim_mode.to_s == '-')).src
    else
      require 'erb'

      # Keywords where the stdlib ERB has them, which is erb 2.2 (Ruby 2.6) and later.  The
      # positional spelling still works there, but each of safe_level, trim_mode and eoutvar earns
      # a deprecation warning, and this method runs once per template -- hundreds of lines of
      # warning, all of them attributed to activesupport's rails_lts/erb_patch, which is merely
      # the frame that forwards them.  On the 2.3 branch that buried three real errors in this
      # suite's output.
      #
      # Dead code on this branch, and kept only so the branches do not diverge here: Rails 3.2's
      # ERB handler carries `class_attribute :erb_implementation`, so the Erubis arm above is the
      # one that runs and the stdlib ERB is never constructed at all.
      #
      # Detected the same way erb_patch itself detects it, rather than by RUBY_VERSION: the patch
      # prepends an initialize that keeps ERB's keywords, so asking the method what it accepts
      # stays correct whether or not the patch is loaded.
      if ::ERB.instance_method(:initialize).parameters.any? { |type, _| type == :key }
        ::ERB.new(source, :trim_mode => erb_handler.erb_trim_mode, :eoutvar => '@output_buffer').src
      else
        ::ERB.new(source, nil, erb_handler.erb_trim_mode, '@output_buffer').src
      end
    end
  end

  # Helpers that return their output rather than writing it to the buffer, which makes them unsafe
  # to open with a non-output tag.
  #
  # form_for and fields_for are on this list, and are not on the Rails 2.3 branch's: 2.3's
  # form_for wrote to the output buffer and yielded, so the non-output tag was the correct
  # spelling there, and the output spelling was not even available -- the stdlib ERB that version
  # compiles with parenthesizes an output tag's expression.  Rails 3.1 is where both of those
  # reversed.
  BUFFER_UNSAFE_HELPERS = %w[form_tag form_for fields_for javascript_tag content_tag
                             field_set_tag].freeze

  BLOCK_TAG = /<%(?!=|#|%)-?\s*([A-Za-z_][A-Za-z_0-9]*)\b[^%]*?\bdo\s*(\|[^|]*\|)?\s*-?%>/

  test 'every template compiles' do
    assert templates.length > 50, "found only #{templates.length} templates; the glob is wrong"

    failures = []

    templates.each do |path|
      source = File.read(path)
      begin
        # Compiled by whatever this Rails version's own template handler would use, so a template
        # that compiles here compiles when it is rendered -- and so that the branches do not have
        # to agree about which ERB implementation that is.  The generated Ruby is parsed and
        # never run.
        # Wrapped in a method because a layout's compiled source contains a bare yield, which is
        # only valid inside one.  Parsed, never called.
        RubyVM::InstructionSequence.compile("def __template_probe__\n#{self.class.compiled_ruby(source)}\nend")
      rescue SyntaxError, ScriptError => ex
        failures << "#{relative(path)}: #{ex.message.to_s.split("\n").first}"
      rescue Exception => ex
        failures << "#{relative(path)}: #{ex.class} #{ex.message.to_s.split("\n").first}"
      end
    end

    assert_equal [], failures, "templates that do not compile:\n  #{failures.join("\n  ")}"
  end

  # The bug this guards against is invisible in the template and invisible in the response: a
  # helper opened with <% rather than <%= has its whole block discarded from Rails 3.1 on, so the
  # page renders without its form -- no fields, no submit button -- and still answers 200.  That
  # took out the OAuth consent screen, both device-grant pages and the entire help sidebar before
  # anybody noticed, because no test rendered any of them.
  test 'no template opens a buffer-unsafe helper with a non-output tag' do
    failures = []

    templates.each do |path|
      File.read(path).each_line.each_with_index do |line, index|
        next unless (match = BLOCK_TAG.match(line))
        next unless BUFFER_UNSAFE_HELPERS.include?(match[1])
        failures << "#{relative(path)}:#{index + 1}: <% #{match[1]} ... do %> discards its block; " \
                    "call it without a block and close the element by hand"
      end
    end

    assert_equal [], failures, "templates that would render nothing:\n  #{failures.join("\n  ")}"
  end

private

  def templates
    self.class.templates
  end

  def relative(path)
    path.sub("#{TEMPLATE_ROOT}/", '')
  end
end
