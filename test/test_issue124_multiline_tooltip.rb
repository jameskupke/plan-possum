#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# = test_issue124_multiline_tooltip.rb -- The TaskJuggler III Project Management Software
#
# Copyright (c) 2006 - 2026
#               by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of version 2 of the GNU General Public License as
# published by the Free Software Foundation.
#
# Regression test for issue #124: clicking the details.png paper clip (or the
# task icon) of a task with a multi-line name never shows the tooltip. The
# onclick handler embedded the raw name into a JavaScript string literal, so
# a raw newline made the handler a JS syntax error, and apostrophes were
# double-escaped (&amp;apos;). Both the name-cell triggers (ReportTableCell)
# and the Gantt chart bar triggers (GanttLine) must emit handlers that are
# valid JavaScript after the browser's single HTML-attribute decode.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'tmpdir'

require 'taskjuggler/Tj3Config'
require 'taskjuggler/TaskJuggler'

class TestIssue124MultilineTooltip < Test::Unit::TestCase
  TJP = <<'EOT'
project Issue124 "Issue 124" "1.0" 2002-01-16 +1m {
  timezone "UTC"
  now 2002-01-20
}
resource r "R"
task t "First line's
  second line" {
  effort 1d
  allocate r
}
task s "Single line name" {
  effort 1d
  allocate r
}
taskreport rep "Rep" {
  formats html
  columns bsi, name, start, end,
          chart { tooltip istask() "<-query attribute='name'->" }
}
EOT

  def generate_report
    Dir.mktmpdir('issue124') do |tmpDir|
      tjp = File.join(tmpDir, 'issue124.tjp')
      File.write(tjp, TJP)
      AppConfig.appName = 'taskjuggler3'
      tj = TaskJuggler.new
      assert(tj.parse([ tjp ]), 'Parser failed')
      assert(tj.schedule, 'Scheduler failed')
      tj.generateReports(tmpDir)
      yield File.read(File.join(tmpDir, 'Rep.html'))
    end
  end

  # The browser decodes an attribute value exactly once.
  def html_decode_once(str)
    str.gsub(/&(amp|apos|quot|lt|gt);/) do
      { 'amp' => '&', 'apos' => "'", 'quot' => '"',
        'lt' => '<', 'gt' => '>' }[$1]
    end
  end

  # A JS single-quoted string body may not contain raw newlines or unescaped
  # quotes, and every backslash must escape a following character.
  def assert_valid_js_string_body(body, context)
    i = 0
    while i < body.length
      c = body[i]
      if c == '\\'
        assert(i + 1 < body.length,
               "#{context}: dangling backslash in JS string literal")
        i += 2
      else
        refute(c == "\n" || c == "\r",
               "#{context}: raw newline in JS string literal")
        refute(c == "'",
               "#{context}: unescaped apostrophe in JS string literal")
        i += 1
      end
    end
  end

  def onclick_handlers(html)
    html.scan(/onclick="([^"]*)"/).map { |m| html_decode_once(m[0]) }
  end

  def test_all_tooltip_handlers_are_valid_javascript
    generate_report do |html|
      handlers = onclick_handlers(html)
      # Name cell: icon + paper clip per task, plus the Gantt chart bars.
      assert(handlers.size >= 4,
             "Expected name-cell and chart tooltip triggers, got #{handlers.size}")
      handlers.each do |h|
        m = h.match(/\ATagToTip\('ID\d+', TITLE, '(.*)'\)\z/m)
        assert(m, "Malformed TagToTip handler: #{h.inspect}")
        assert_valid_js_string_body(m[1], h.inspect)
        refute(h.include?('&apos;'),
               "Double-escaped apostrophe survived HTML decode: #{h.inspect}")
      end
    end
  end

  def test_multiline_name_handler_escapes_newline_and_apostrophe
    generate_report do |html|
      multi = onclick_handlers(html).select { |h| h.include?('second line') }
      refute(multi.empty?, 'No tooltip handler for the multi-line task found')
      multi.each do |h|
        assert(h.include?('\n'), "Newline must be JS-escaped: #{h.inspect}")
        assert(h.include?("\\'"), "Apostrophe must be JS-escaped: #{h.inspect}")
        assert_valid_js_string_body(
          h.match(/TITLE, '(.*)'\)/m)[1], h.inspect)
      end
    end
  end

  def test_tooltip_box_still_contains_full_name
    generate_report do |html|
      boxes = html.scan(/class="tj_tooltip_box"[^>]*>(.*?)<\/div>/m)
      assert(boxes.any? { |b| b[0].include?("First line's") &&
                              b[0].include?('second line') },
             'Tooltip box must contain the complete multi-line name')
    end
  end

  def test_single_line_control_unchanged
    generate_report do |html|
      single = onclick_handlers(html).select { |h| h.include?('Single line name') }
      refute(single.empty?, 'No tooltip handler for the control task found')
      single.each do |h|
        assert_equal("TagToTip('ID#{h[/ID(\d+)/, 1]}', TITLE, 'Single line name')",
                     h, 'Single-line handler must stay a plain one-line literal')
      end
    end
  end
end
