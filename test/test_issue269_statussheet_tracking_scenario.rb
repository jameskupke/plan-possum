#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# = test_issue269_statussheet_tracking_scenario.rb -- The TaskJuggler III Project Management Software
#
# Copyright (c) 2006 - 2026
#               by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of version 2 of the GNU General Public License as
# published by the Free Software Foundation.
#
# Regression test for issue #269: a statussheetreport must read responsibility
# data from the tracking scenario, not from the first scenario by index. When
# 'responsible' is declared for the tracking scenario (which may have a
# non-zero index), the report previously considered the resource responsible
# for no task and emitted an empty file.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'tmpdir'

require 'taskjuggler/TaskJuggler'

class TestIssue269StatussheetTrackingScenario < Test::Unit::TestCase

  # The tracking scenario 'actual' has index 1, so picking scenario index 0
  # ('plan') misses the responsibility declared with 'actual:responsible'.
  TJP_TRACKING = <<'EOT'
project p "P" 2026-01-01 - 2026-01-31 {
  scenario plan "Plan" {
    scenario actual "Actual" {
    }
  }
  trackingscenario actual
  now 2026-01-10
}

resource r1 "R1"
resource r2 "R2"

task t1 "T1" {
  effort 5d
  allocate r1
  actual:responsible r2
}

statussheet r2 2026-01-05 {
  task t1 {
    status green "ok" {
      author r2
      summary "all good"
    }
  }
}

statussheetreport "DefaultReport" {
  start 2026-01-01
  end 2026-01-31
}
EOT

  # Control: responsibility declared normally and the tracking scenario is
  # index 0. This worked before the fix and must keep working.
  TJP_PLAIN = <<'EOT'
project p "P" 2026-01-01 - 2026-01-31 {
  scenario plan "Plan" {
  }
  trackingscenario plan
  now 2026-01-10
}

resource r2 "R2"

task t1 "T1" {
  effort 5d
  allocate r2
  responsible r2
}

statussheet r2 2026-01-05 {
  task t1 {
    status green "ok" {
      author r2
      summary "all good"
    }
  }
}

statussheetreport "DefaultReport" {
  start 2026-01-01
  end 2026-01-31
}
EOT

  def generate_report(tjpText, tmpDir)
    tjpFile = File.join(tmpDir, 'issue269.tjp')
    File.write(tjpFile, tjpText)
    Dir.chdir(tmpDir) do
      tj = TaskJuggler.new
      assert(tj.parse([ tjpFile ]), 'Parser failed')
      assert(tj.schedule, 'Scheduler failed')
      assert(tj.generateReports, 'Report generation failed')
    end
    File.read(File.join(tmpDir, 'DefaultReport.tji'))
  end

  def assert_has_status(report)
    assert_not_equal(0, report.length,
                     "The status sheet report is empty:\n#{report}")
    assert_match(/statussheet r2 /, report,
                 "Missing r2 status sheet:\n#{report}")
    assert_match(/# Task: T1/, report,
                 "Missing task t1 status:\n#{report}")
    assert_match(/# status green "ok"/, report,
                 "Missing t1 status entry:\n#{report}")
  end

  def test_responsibility_from_non_zero_tracking_scenario
    Dir.mktmpdir('issue269') do |tmpDir|
      assert_has_status(generate_report(TJP_TRACKING, tmpDir))
    end
  end

  def test_plain_responsibility_with_tracking_scenario_at_index_zero
    Dir.mktmpdir('issue269') do |tmpDir|
      assert_has_status(generate_report(TJP_PLAIN, tmpDir))
    end
  end

end
