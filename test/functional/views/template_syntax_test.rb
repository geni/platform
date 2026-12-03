require_relative '../../test_helper'

# Every template in this engine, checked without rendering it.
#
# There is a reason to do this as well as render pages.  Only a fraction of these templates sit
# behind a route a functional test can reach -- some are lightboxes loaded over XHR, some belong to
# controllers the host application routes itself, and some are only reachable with fixtures that
# cost more to build than the coverage is worth.  Those are exactly the templates where a mistake
# survives longest, and ERB that does not compile is the kind of mistake a reader does not see:
# four templates in here had been unrenderable for years.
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
      ::ERB.new(source, nil, erb_handler.erb_trim_mode, '@output_buffer').src
    end
  end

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

private

  def templates
    self.class.templates
  end

  def relative(path)
    path.sub("#{TEMPLATE_ROOT}/", '')
  end
end
