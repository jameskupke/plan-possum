#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# = test_issue316_chart_minute_scale.rb -- The TaskJuggler III Project Management Software
#
# Copyright (c) 2006 - 2026
#               by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of version 2 of the GNU General Public License as
# published by the Free Software Foundation.
#
# Regression test for issue #316: projects shorter than a day need a Gantt
# chart scale finer than 'hour'. 'scale minute' must step the lower header
# row in one-minute cells, place task bars proportionally to the schedule at
# a uniform pixels-per-minute rate, keep the two-row header and edge label
# alignment working, and stay viewable via the scrollbar when the chart is
# wider than the report view. Multi-day projects at minute scale must not
# crash.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'tmpdir'

require 'taskjuggler/Tj3Config'
require 'taskjuggler/TaskJuggler'

class TestIssue316ChartMinuteScale < Test::Unit::TestCase
  # Reporter-style cooking plan: six tasks of minutes-long duration within
  # less than two hours.
  REPRO_TJP = <<'EOT'
project cooking "Cooking plan" 2026-01-10-08:00 +10h {
  timezone "America/Chicago"
  timingresolution 5 min
  now 2026-01-10-09:30
  workinghours mon - sun 08:00 - 18:00
}

resource chef "Chef"
resource stove "Stove"
resource oven "Oven"

task prep "Prep vegetables" {
  effort 20min
  allocate chef
}
task boil "Boil water" {
  effort 15min
  allocate stove
  depends prep
}
task chop "Chop herbs" {
  effort 10min
  allocate chef
  depends prep
}
task simmer "Simmer sauce" {
  effort 45min
  allocate stove
  depends boil
}
task bake "Bake bread" {
  effort 90min
  allocate oven
}
task plate "Plate and serve" {
  effort 15min
  allocate chef
  depends simmer, chop, bake
}

taskreport "MinuteGantt" {
  formats html
  columns name, chart { scale minute }
}
taskreport "HourGantt" {
  formats html
  columns name, chart { scale hour }
}
EOT

  # Canonical schedule of REPRO_TJP in report row order (sorted by start, as
  # in the reference CSV report). Minutes after 2026-01-10-00:00 local time.
  SCHEDULE = [
    [ 'prep',   8 * 60,       8 * 60 + 20 ],
    [ 'bake',   8 * 60,       9 * 60 + 30 ],
    [ 'boil',   8 * 60 + 20,  8 * 60 + 35 ],
    [ 'chop',   8 * 60 + 20,  8 * 60 + 30 ],
    [ 'simmer', 8 * 60 + 35,  9 * 60 + 20 ],
    [ 'plate',  9 * 60 + 30,  9 * 60 + 45 ]
  ].freeze
  NOW_MINUTE = 9 * 60 + 30

  # A project spanning several days must still render at minute scale.
  LONG_TJP = <<'EOT'
project long "Long plan" "1.0" 2026-01-10 - 2026-01-13 {
  timezone "America/Chicago"
  workinghours mon - sun 08:00 - 18:00
}
resource dev "Developer"
task a "First" {
  start 2026-01-10-08:00
  effort 2d
  allocate dev
}
task b "Second" {
  effort 1d
  allocate dev
  depends a
}
taskreport "LongMinute" {
  formats html
  columns name, chart { scale minute }
}
EOT

  def generate_report(tjp, reportFile)
    Dir.mktmpdir('issue316') do |tmpDir|
      file = File.join(tmpDir, 'issue316.tjp')
      File.write(file, tjp)
      AppConfig.appName = 'taskjuggler3'
      mh = TaskJuggler::MessageHandlerInstance.instance
      mh.reset
      mh.outputLevel = :none
      mh.trapSetup = true
      tj = TaskJuggler.new
      begin
        assert(tj.parse([ file ]), 'Parser failed')
      rescue TaskJuggler::TjRuntimeError
        flunk('Parser failed')
      end
      assert(tj.schedule, 'Scheduler failed')
      tj.generateReports(tmpDir)
      yield File.read(File.join(tmpDir, reportFile))
    end
  end

  # Chart window width and the lower (minute) / upper (hour) header cells.
  def chart_geometry(html)
    w = html[/position:relative; width:(\d+)px; height:\d+px; font-size/, 1].to_i
    cells = lambda do |top|
      html.scan(Regexp.new(
        '<div class="tabhead" style="font-weight:bold; position:absolute; ' \
        "left:(-?\\d+)px; top:#{top}px; width:(-?\\d+)px; height:\\d+px; " \
        '"><div style="padding:3px; ([^"]*)">([^<]*)</div></div>')).map do
          |x, cw, style, label|
        { x: x.to_i, w: cw.to_i, style: style, label: label }
      end
    end
    [ w, cells.call(20), cells.call(0) ]
  end

  # Width of the inner (full resolution) chart div.
  def inner_width(html)
    html[/position:absolute; overflow:hidden; top:0px; left:0px; width:(\d+)px/, 1].to_i
  end

  # Pixels per minute derived from the lower header cell positions.
  def pixels_per_minute(lower)
    assert(lower.length > 2, 'Need multiple minute cells to derive the rate')
    (lower.last[:x] - lower.first[:x]).to_f / (lower.length - 1)
  end

  # Start of the chart window in minutes after 2026-01-10-00:00, derived from
  # the first minute cell (its label plus the hour cell that contains it).
  def window_start_minute(lower, upper, rate)
    first = lower.first
    hourCell = upper.find { |c| c[:x] <= first[:x] && first[:x] < c[:x] + c[:w] }
    assert(hourCell, 'First minute cell must lie inside an hour cell')
    t0 = hourCell[:label].to_i * 60 + first[:label].to_i
    t0 - first[:x] / rate
  end

  def expected_x(minute, windowStart, rate)
    (minute - windowStart) * rate
  end

  def assert_close(expected, actual, what)
    assert((expected - actual).abs <= 2,
           "#{what}: expected #{expected.round(1)}px, got #{actual}px")
  end

  # Label text box computation as in test_issue72_chart_month_labels.rb.
  def label_box(cell)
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
    else
      [ x + w / 2.0 - lw / 2.0, x + w / 2.0 + lw / 2.0 ]
    end
  end

  def test_minute_scale_report_generates
    generate_report(REPRO_TJP, 'MinuteGantt.html') do |html|
      assert(html.include?('taskbarframe'), 'Chart must contain task bars')
    end
  end

  def test_minute_header_steps_one_minute_with_hour_context
    generate_report(REPRO_TJP, 'MinuteGantt.html') do |html|
      w, lower, upper = chart_geometry(html)
      rate = pixels_per_minute(lower)
      assert(rate > 0, 'Minute cells must advance left to right')
      # Lower row labels are consecutive minutes (mod 60).
      lower.each_cons(2) do |a, b|
        assert_equal((a[:label].to_i + 1) % 60, b[:label].to_i,
                     'Lower header row must step one minute per cell')
        assert_close(rate, b[:x] - a[:x], 'Minute cell spacing')
      end
      # Upper row provides hour context, one cell per hour.
      assert(upper.map { |c| c[:label] }.include?('08'),
             'Upper header row must label the hours')
      upper.each { |c| assert_close(60 * rate, c[:w] + 1, 'Hour cell width') }
      # Edge-cell label alignment must keep all hour labels visible.
      upper.each do |c|
        lo, hi = label_box(c)
        assert(lo >= 0 && hi <= w,
               "Hour label '#{c[:label]}' text box [#{lo}, #{hi}] outside " \
               "window [0, #{w}] (style=#{c[:style].inspect})")
      end
    end
  end

  def test_task_bars_and_now_line_match_canonical_schedule
    generate_report(REPRO_TJP, 'MinuteGantt.html') do |html|
      _w, lower, upper = chart_geometry(html)
      rate = pixels_per_minute(lower)
      windowStart = window_start_minute(lower, upper, rate)
      # Ignore the report legend, which also draws a sample task bar.
      chartHtml = html.split('<tr class="tj_legend_row">').first
      bars = chartHtml.scan(Regexp.new(
        '<div class="taskbarframe" style="left:(-?\d+)px; top:\d+px; ' \
        'width:(-?\d+)px;')).map { |x, bw| { x: x.to_i, w: bw.to_i } }
      assert_equal(SCHEDULE.length, bars.length, 'One bar per task')
      SCHEDULE.zip(bars).each do |(name, s, e), bar|
        assert_close(expected_x(s, windowStart, rate), bar[:x], "#{name} start")
        assert_close((e - s) * rate, bar[:w] - 1, "#{name} width")
      end
      byName = SCHEDULE.map { |n, s, e| [ n, [ s, e ] ] }.to_h
      prep, boil, chop = byName.values_at('prep', 'boil', 'chop')
      bake, plate = byName.values_at('bake', 'plate')
      assert_equal(prep[1], boil[0], 'Prep must end where Boil starts')
      assert_equal(prep[1], chop[0], 'Prep must end where Chop starts')
      assert_equal(bake[1], plate[0], 'Bake must end where Plate starts')
      boilBar = bars[SCHEDULE.index { |n, _| n == 'boil' }]
      chopBar = bars[SCHEDULE.index { |n, _| n == 'chop' }]
      assert(boilBar[:w] > chopBar[:w],
             'Boil (15min) must be wider than Chop (10min)')
      nowX = html[/<div class="nowline" style="left:(-?\d+)px;/, 1].to_i
      assert_close(expected_x(NOW_MINUTE, windowStart, rate), nowX, 'now line')
    end
  end

  def test_minute_chart_is_wider_than_hour_scale_and_scrollable
    generate_report(REPRO_TJP, 'MinuteGantt.html') do |html|
      w, _lower, _upper = chart_geometry(html)
      assert(w > 360, "Minute chart (#{w}px) must be wider than the 360px " \
                      'hour-scale chart')
      assert(html.include?('overflow:auto; width:450px;'),
             'A chart wider than the view must use the scrollbar mechanism')
    end
  end

  # Control: the existing hour scale must keep its BASE chart width (360px
  # for the reporter's project) — the minute-scale addition must not
  # disturb it.
  def test_hour_scale_control_width_unchanged
    generate_report(REPRO_TJP, 'HourGantt.html') do |hourHtml|
      assert_equal(360, inner_width(hourHtml),
                   'hour-scale control width changed')
    end
  end

  def test_multi_day_project_at_minute_scale_generates
    generate_report(LONG_TJP, 'LongMinute.html') do |html|
      w, lower, _upper = chart_geometry(html)
      assert(w > 450, 'Multi-day minute chart must exceed the view width')
      assert(lower.length > 24 * 60, 'Must cover more than a day of minutes')
      assert(html.include?('overflow:auto; width:450px;'),
             'Multi-day minute chart must be scrollable')
    end
  end
end
