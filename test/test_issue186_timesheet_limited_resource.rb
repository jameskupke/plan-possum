#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# = test_issue186_timesheet_limited_resource.rb -- TaskJuggler III
#
# Copyright (c) 2006 - 2026
#               by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of version 2 of the GNU General Public License as
# published by the Free Software Foundation.
#
# Regression test for issue #186: a resource capped by dailymax has fewer
# working hours than the project default. The time-sheet expected total must
# use the resource's real capacity (4h * 5 days = 20h = 2.5 man-days), so
# reporting exactly 20h must trigger neither a ts_work error nor a
# reported/planned delta warning.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'tmpdir'
require 'open3'
require 'rbconfig'

class TestIssue186TimesheetLimitedResource < Test::Unit::TestCase

  TJP = <<'EOT'
project "issue186" 2016-03-14 +12d {
  trackingscenario plan
  now 2016-03-14
  timezone "America/New_York"
}
resource jd "John Doe" {
  rate 100.0
  limits { dailymax 4h }
}
task t1 "Task 1" {
  effort 4d
  allocate jd
}
timesheet jd 2016-03-14-01:00 - 2016-03-19-17:00 {
  task t1 {
    work 20h
    remaining 12h
    status green "ongoing" {
      summary "everything as expected"
    }
  }
}
EOT

  def test_limited_resource_weekly_capacity_is_expected_work
    Dir.mktmpdir('issue186') do |dir|
      tjp = File.join(dir, 'issue186.tjp')
      File.write(tjp, TJP)
      output, status = Open3.capture2e(RbConfig.ruby,
                                       File.expand_path('../bin/tj3', __dir__),
                                       '--warn-ts-deltas', tjp, chdir: dir)

      assert_equal(0, status.exitstatus, "tj3 failed:\n#{output}")
      assert_no_match(/total work to be reported/, output,
                      '20h is jd\'s exact capacity; no ts_work error expected')
      assert_no_match(/worked (?:more|less) on t1/, output,
                      'Reported work must agree with planned 2.5d')
      assert_no_match(/requests (?:more|less) remaining effort for task t1/,
                      output, 'Reported remaining must agree with planned 1.5d')
    end
  end

end
