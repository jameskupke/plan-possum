#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# = test_issue72_chart_month_labels.rb -- The TaskJuggler III Project Management Software
#
# Copyright (c) 2006 - 2026
#               by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of version 2 of the GNU General Public License as
# published by the Free Software Foundation.
#
# Regression test for issue #72: on a day-scale Gantt chart whose window only
# covers the tail of one month and the start of the next, the large-scale
# header labels ('Jul 2012', 'Aug 2012') were centered in month cells that
# extend far beyond the chart window, so both labels were clipped away. The
# labels must be aligned toward the visible part of their cell. The same
# shared header code path must keep fully visible months centered and must
# also show the trailing year label on a month-scale chart.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'tmpdir'

require 'taskjuggler/Tj3Config'
require 'taskjuggler/TaskJuggler'

class TestIssue72ChartMonthLabels < Test::Unit::TestCase
  REPRO_TJP = <<'EOT'
project prj "MonthLabel" "1.0" 2012-07-20 - 2012-08-11 {
  timezone "America/Chicago"
}
task t1 "Span task" {
  start 2012-07-20
  end 2012-08-10
}
taskreport rep "Day scale report" {
  formats html
  columns bsi, name, chart { scale day }
}
EOT

  # A window shorter than a month: the single month cell is clipped on both
  # sides and its label must stay visible (centered in the window).
  SHORT_TJP = <<'EOT'
project prj "ShortMonth" "1.0" 2012-07-10 - 2012-07-26 {
  timezone "America/Chicago"
}
task t1 "Short task" {
  start 2012-07-10
  end 2012-07-24
}
taskreport rep "Short report" {
  formats html
  columns bsi, name, chart { scale day }
}
EOT

  # Month scale: the trailing '2013' year cell is clipped at the right edge.
  MONTH_TJP = <<'EOT'
project prj "YearLabel" "1.0" 2012-07-20 - 2013-02-11 {
  timezone "America/Chicago"
}
task t1 "Span task" {
  start 2012-07-20
  end 2013-02-10
}
taskreport rep "Month scale report" {
  formats html
  columns bsi, name, chart { scale month }
}
EOT

  # Control: fully visible months must keep their centered labels.
  CONTROL_TJP = <<'EOT'
project prj "Control" "1.0" 2012-07-01 - 2012-09-02 {
  timezone "America/Chicago"
}
task t1 "July task" {
  start 2012-07-01
  end 2012-08-01
}
task t2 "August task" {
  start 2012-08-01
  end 2012-09-01
}
taskreport rep "Control report" {
  formats html
  columns bsi, name, chart { scale day }
}
EOT

  def generate_report(tjp, reportFile)
    Dir.mktmpdir('issue72') do |tmpDir|
      file = File.join(tmpDir, 'issue72.tjp')
      File.write(file, tjp)
      AppConfig.appName = 'taskjuggler3'
      tj = TaskJuggler.new
      assert(tj.parse([ file ]), 'Parser failed')
      assert(tj.schedule, 'Scheduler failed')
      tj.generateReports(tmpDir)
      yield File.read(File.join(tmpDir, reportFile))
    end
  end

  # The large-scale header cells (top:0px) with the chart window width.
  def large_scale_cells(html)
    w = html[/position:relative; width:(\d+)px; height:39px;/, 1].to_i
    cells = html.scan(Regexp.new(
      '<div class="tabhead" style="font-weight:bold; position:absolute; ' \
      'left:(-?\d+)px; top:0px; width:(\d+)px; height:\d+px; ' \
      '"><div style="padding:3px; ([^"]*)">([^<]*)</div></div>'))
    [ w, cells.map { |x, cw, style, label|
      { x: x.to_i, w: cw.to_i, style: style, label: label } } ]
  end

  # Compute the label text box from the emitted geometry/styles. 6px/char is
  # a conservative upper bound for the 9px bold header font (~5px actual).
  def label_box(cell, chart_w)
    lw = 6 * cell[:label].length
    x = cell[:x]
    w = cell[:w]
    if (m = cell[:style].match(/margin-left:(-?\d+)px; width:(\d+)px;/))
      center = x + m[1].to_i + (m[2].to_i + 6) / 2.0
      [ center - lw / 2.0, center + lw / 2.0 ]
    elsif cell[:style].include?('text-align:right;')
      [ x + w - 3 - lw, x + w - 3 ]
    elsif cell[:style].include?('text-align:left;')
      [ x + 3, x + 3 + lw ]
    else # CSS default: centered in the cell
      [ x + w / 2.0 - lw / 2.0, x + w / 2.0 + lw / 2.0 ]
    end
  end

  def assert_label_visible(cell, chart_w)
    lo, hi = label_box(cell, chart_w)
    assert(lo >= 0 && hi <= chart_w,
           "Label '#{cell[:label]}' text box [#{lo}, #{hi}] is not fully " \
           "inside the chart window [0, #{chart_w}] " \
           "(cell left=#{cell[:x]} width=#{cell[:w]} " \
           "style=#{cell[:style].inspect})")
  end

  def test_day_scale_edge_month_labels_are_visible
    generate_report(REPRO_TJP, 'Day scale report.html') do |html|
      w, cells = large_scale_cells(html)
      assert_equal([ 'Jul 2012', 'Aug 2012' ], cells.map { |c| c[:label] })
      cells.each { |c| assert_label_visible(c, w) }
    end
  end

  def test_single_month_window_label_stays_visible
    generate_report(SHORT_TJP, 'Short report.html') do |html|
      w, cells = large_scale_cells(html)
      assert_equal([ 'Jul 2012' ], cells.map { |c| c[:label] })
      cells.each { |c| assert_label_visible(c, w) }
    end
  end

  def test_month_scale_trailing_year_label_is_visible
    generate_report(MONTH_TJP, 'Month scale report.html') do |html|
      w, cells = large_scale_cells(html)
      assert_equal(%w[2012 2013], cells.map { |c| c[:label] })
      cells.each { |c| assert_label_visible(c, w) }
    end
  end

  def test_fully_visible_months_stay_centered
    generate_report(CONTROL_TJP, 'Control report.html') do |html|
      w, cells = large_scale_cells(html)
      full = cells.select { |c| c[:x] >= 0 && c[:x] + c[:w] <= w }
      assert_equal([ 'Jul 2012', 'Aug 2012' ], full.map { |c| c[:label] })
      full.each do |c|
        assert_equal('', c[:style],
                     "Fully visible month '#{c[:label]}' must keep the " \
                     'default centered label')
        assert_label_visible(c, w)
      end
    end
  end
end
