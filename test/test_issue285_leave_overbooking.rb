#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# = test_issue285_leave_overbooking.rb -- The TaskJuggler III Project Management Software
#
# Copyright (c) 2006 - 2026
#               by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of version 2 of the GNU General Public License as
# published by the Free Software Foundation.
#
# Regression test for issue #285: work booked over a leave (overbooking) is
# shown as such in the Gantt chart, but the resource report calendar columns
# (the dashboard) reported the affected cells as normal working time. The
# cells that contain overbooked time must be reported as overbooked time.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'fileutils'
require 'tmpdir'

require 'taskjuggler/Tj3Config'
require 'taskjuggler/TaskJuggler'

class TestIssue285LeaveOverbooking < Test::Unit::TestCase
  TJP_HEADER = <<'EOT'
project Issue285 "Issue 285" "1.0" 2026-01-01 +2w {
  dailyworkinghours 8
  timeformat "%Y-%m-%d-%H:%M"
  weekstartsmonday
  now 2026-01-08
  scenario plan "Plan" {}
  trackingscenario plan
}
resource test "Test" {
EOT

  TJP_OVERBOOKED = <<EOT
#{TJP_HEADER}
  leaves annual "r1" 2026-01-05 + 1d
}
task one "Work" {
  scheduling asap
  effort 24h
  allocate test
  # The resource works on Monday despite the leave: overbooked leave time.
  booking test 2026-01-05-09:00 + 8h { overtime 2 }
  booking test 2026-01-06-09:00 + 8h
  booking test 2026-01-07-09:00 + 8h
}
resourcereport rr "RR" {
  columns no, name, weekly
  formats html
}
EOT

  TJP_PLAIN = <<EOT
#{TJP_HEADER}
  leaves annual "r1" 2026-01-05 + 1d
}
task one "Work" {
  scheduling asap
  effort 24h
  allocate test
}
resourcereport rr "RR" {
  columns no, name, weekly
  formats html
}
EOT

  def generate_html(tjp)
    Dir.mktmpdir('issue285') do |tmpDir|
      tjpFile = File.join(tmpDir, 'issue285.tjp')
      File.write(tjpFile, tjp)
      AppConfig.appName = 'taskjuggler3'
      tj = TaskJuggler.new
      assert(tj.parse([ tjpFile ]), 'Parser failed')
      assert(tj.schedule, 'Scheduler failed')
      assert(tj.generateReports(tmpDir), 'Report generation failed')
      File.read(File.join(tmpDir, 'RR.html'))
    end
  end

  # Number of calendar cells that are flagged as overbooked time.
  def overbookedCells(html)
    html.scan(/<td class="overbooked[12]"/).length
  end

  def test_overbooked_leave_is_reported_as_overbooked_time
    html = generate_html(TJP_OVERBOOKED)
    # The leave is on the Monday of the second report week. Exactly that
    # weekly cell must be flagged as overbooked time.
    assert_equal(1, overbookedCells(html),
                 "Expected exactly one overbooked cell, got " +
                 "#{overbookedCells(html)}")
    # The cell still reports the booked load: Mon-Wed 8h each = 3 days.
    assert_match(/<td class="overbooked[12]".*?3\.0</m, html,
                 'The overbooked cell must report the booked load')
  end

  def test_leave_without_overbooking_stays_normal
    html = generate_html(TJP_PLAIN)
    # Without an overbooking, no cell may be flagged as overbooked.
    assert_equal(0, overbookedCells(html),
                 'No cell may be flagged as overbooked time')
  end
end
