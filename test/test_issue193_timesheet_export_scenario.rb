#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# = test_issue193_timesheet_export_scenario.rb -- The TaskJuggler III Project
# Management Software
#
# Copyright (c) 2006 - 2026
#               by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of version 2 of the GNU General Public License as
# published by the Free Software Foundation.
#
# Regression test for issue #193: the work reported in time sheets must be
# converted into bookings of the tracking scenario. An export of these
# bookings must carry the tracking scenario ID, so that the exported file
# books the work into the tracking scenario again when it is included into
# the project. Previously, the time sheet work was not booked at all and the
# export only contained the schedule of the main scenario.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'tmpdir'

require 'taskjuggler/TaskJuggler'

class TestIssue193TimesheetExportScenario < Test::Unit::TestCase

  # The project header is shared by the source project and the round-trip
  # project that includes the exported bookings again.
  TJP_HEADER = <<'EOT'
project issue193 "Issue 193" "1.0" 2026-01-05 +3m {
  dailyworkinghours 8
  weekstartsmonday
  scenario plan "Plan" {
    scenario actual "Actual" {
    }
  }
  trackingscenario actual
  now 2026-01-09-17:00
}
resource dev "Developer"
task t1 "Task 1" {
  effort 10d
  allocate dev
}
EOT

  # The reported week lies completely before 'now'. The export uses the
  # configuration reported in issue #193.
  TJP_SOURCE = <<EOT
#{TJP_HEADER}
timesheet dev 2026-01-05 +1w {
  task t1 {
    work 5d
    remaining 5d
    status green "On track"
  }
}
export bookings "bookings" {
  definitions -
  hidetask 0
  end 2026-01-09-17:00
  taskattributes booking
  resourceattributes -
}
EOT

  # TJP format reports are always written relative to the current working
  # directory, so the project is processed with the tmpDir as working
  # directory.
  def run_tj(tjpText, tmpDir, reports = true)
    tjpFile = File.join(tmpDir, 'issue193.tjp')
    File.write(tjpFile, tjpText)
    Dir.chdir(tmpDir) do
      tj = TaskJuggler.new
      assert(tj.parse([ tjpFile ]), 'Parser failed')
      assert(tj.schedule, 'Scheduler failed')
      if reports
        assert(tj.generateReports, 'Report generation failed')
      end
      tj
    end
  end

  def test_timesheet_work_is_exported_for_the_tracking_scenario
    Dir.mktmpdir('issue193') do |tmpDir|
      run_tj(TJP_SOURCE, tmpDir)
      bookings = File.read(File.join(tmpDir, 'bookings.tji'))

      # The exported bookings of the time sheet must be marked as bookings
      # of the tracking scenario.
      assert_match(/actual:booking dev 2026-01-05/, bookings,
                   "The time sheet work must be exported as a booking of " \
                   "the tracking scenario:\n#{bookings}")
    end
  end

  def test_round_trip_books_timesheet_work_into_tracking_scenario
    Dir.mktmpdir('issue193') do |tmpDir|
      run_tj(TJP_SOURCE, tmpDir)
      assert(File.file?(File.join(tmpDir, 'bookings.tji')),
             'The booking export file is missing')

      # Round-trip: a build of the project without the time sheet, but with
      # the exported bookings included.
      tj = run_tj(
        TJP_HEADER + "include \"#{File.join(tmpDir, 'bookings.tji')}\"\n",
        tmpDir, false)
      project = tj.project

      actualIdx = project.scenarioIdx('actual')
      assert_not_nil(actualIdx, 'No actual scenario')
      bookings = project.resource('dev').getBookings(actualIdx, nil, false)
      assert(!bookings.empty?, 'The tracking scenario has no bookings')
      # The first booked slot must be on the Monday of the reported week:
      # the time sheet work must have arrived in the tracking scenario, and
      # not in the main scenario.
      assert_equal('2026-01-05',
                   bookings[0].intervals[0].start.to_s('%Y-%m-%d'),
                   'The time sheet work was not booked into the tracking ' \
                   'scenario')
    end
  end

end
