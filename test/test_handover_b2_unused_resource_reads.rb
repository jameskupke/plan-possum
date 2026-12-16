#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# Regression test for the FY28 handover finding B2: reading an unused resource
# (bookedTask/booked?/available?) before any other call must not crash. The
# scoreboard is lazily initialized, and every read path has to initialize it.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'tmpdir'

require 'taskjuggler/Tj3Config'
require 'taskjuggler/TaskJuggler'

class TestUnusedResourceReads < Test::Unit::TestCase
  TJP = <<'EOT'
project b2 "B2" 2026-01-05 +2w {
  timezone "UTC"
  timingresolution 15min
  now 2026-01-05
}
resource worker "Worker"
resource idle1 "Idle 1"
resource idle2 "Idle 2"
resource idle3 "Idle 3"
resource idle4 "Idle 4"
resource away "Away" { leaves annual 2026-01-05 - 2026-01-19 }
task work "Work" { effort 8h allocate worker }
EOT

  def schedule_project
    Dir.mktmpdir('b2') do |tmpDir|
      tjpFile = File.join(tmpDir, 'b2.tjp')
      File.write(tjpFile, TJP)
      AppConfig.appName = 'taskjuggler3'
      tj = TaskJuggler.new
      assert(tj.parse([ tjpFile ]), 'Parser failed')
      assert(tj.schedule, 'Scheduler failed')
      yield tj.project
    end
  end

  # A working, free slot for an untouched resource. bookable? is the one read
  # path that already initialized the scoreboard before this fix.
  def working_slot(project)
    control = project.resource('idle3')
    (0...project.scoreboardSize).find { |i| control.bookable?(0, i) } or
      flunk('No working slot found')
  end

  def test_cold_reads_on_unused_resource
    schedule_project do |project|
      slot = working_slot(project)

      # Each call gets a fresh resource so no earlier call can have primed it.
      assert_nil(project.resource('idle1').bookedTask(0, slot),
                 'bookedTask on an unused resource must return nil')
      assert_equal(false, project.resource('idle2').booked?(0, slot),
                   'booked? on an unused resource must return false')
      assert_equal(true, project.resource('idle4').available?(0, slot),
                   'available? on an unused resource must reflect working time')
    end
  end

  def test_cold_reads_preserve_leave_and_bookings
    schedule_project do |project|
      slot = working_slot(project)

      # An untouched resource that is on leave must not look available.
      assert_equal(false, project.resource('away').available?(0, slot),
                   'Leave must make a cold resource unavailable')

      # A booked resource must report its booking when read cold.
      worker = project.resource('worker')
      booked = (0...project.scoreboardSize).find { |i| worker.booked?(0, i) }
      assert_not_nil(booked, 'Worker should have a booking')
      assert_equal(true, worker.booked?(0, booked))
      assert_equal(project.task('work'), worker.bookedTask(0, booked))
      assert_equal(false, worker.available?(0, booked))
    end
  end
end
