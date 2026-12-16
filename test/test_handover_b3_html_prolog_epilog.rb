#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# Regression test for the FY28 handover finding B3: the HTML table reports
# parsed 'prolog' and 'epilog' but never rendered them. They must appear once,
# in documented order (header, prolog, data, epilog, footer), for both task
# and resource reports, and an absent field must render nothing.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'tmpdir'

require 'taskjuggler/Tj3Config'
require 'taskjuggler/TaskJuggler'

class TestHtmlPrologEpilog < Test::Unit::TestCase
  TJP = <<'EOT'
project b3 "B3" 2026-01-05 +2w {
  timezone "UTC"
  now 2026-01-05
}
resource a "Alpha"
task t "Task" { effort 8h allocate a }

taskreport "tasks" {
  formats html
  columns name, start, end, resources
  header "HeaderMark"
  prolog "PrologMark"
  epilog "EpilogMark"
  footer "FooterMark"
}
resourcereport "people" {
  formats html
  columns name, effort
  header "HeaderMark"
  prolog "PrologMark"
  epilog "EpilogMark"
  footer "FooterMark"
}
taskreport "plain" {
  formats html
  columns name, start, end
}
EOT

  def generate_reports
    Dir.mktmpdir('b3') do |tmpDir|
      tjpFile = File.join(tmpDir, 'b3.tjp')
      File.write(tjpFile, TJP)
      AppConfig.appName = 'taskjuggler3'
      tj = TaskJuggler.new
      assert(tj.parse([ tjpFile ]), 'Parser failed')
      assert(tj.schedule, 'Scheduler failed')
      assert(tj.generateReports(tmpDir), 'Report generation failed')
      yield tmpDir
    end
  end

  def markers(html)
    %w[HeaderMark PrologMark EpilogMark FooterMark].map do |marker|
      [ marker, html.index(marker), html.scan(marker).length ]
    end
  end

  def test_prolog_and_epilog_are_rendered_once_in_order
    generate_reports do |dir|
      %w[tasks people].each do |name|
        html = File.read(File.join(dir, "#{name}.html"))
        found = markers(html)
        found.each do |marker, index, count|
          assert_equal(1, count, "#{name}: #{marker} must appear exactly once")
          assert_not_nil(index, "#{name}: #{marker} must be rendered")
        end
        indexes = found.map { |_, index, _| index }
        assert_equal(indexes.sort, indexes,
                     "#{name}: expected header, prolog, epilog, footer order")
      end
    end
  end

  def test_absent_prolog_and_epilog_render_nothing
    generate_reports do |dir|
      html = File.read(File.join(dir, 'plain.html'))
      assert_equal(0, html.scan('PrologMark').length)
      assert_equal(0, html.scan('EpilogMark').length)
    end
  end
end
