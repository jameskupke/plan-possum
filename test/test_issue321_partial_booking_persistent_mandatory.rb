#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# Regression test for issue #321: partial booking of multiple persistent
# mandatory resources with alternatives. A persistent mandatory resource that
# is unavailable must abort the whole slot instead of letting the task book
# its other persistent mandatory resources.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'fileutils'
require 'tmpdir'

require 'taskjuggler/Tj3Config'
require 'taskjuggler/TaskJuggler'

class TestIssue321PartialBookingPersistentMandatory < Test::Unit::TestCase

  TJP = <<'EOT'
/* 1. Project Header: ID, Name, Version, and Timeframe */
project prj "My First Project" "1.0" 2026-03-30 - 2027-03-30 {
  timeformat "%Y-%m-%d"
  shorttimeformat "%H:%M"
  now 2026-03-30
}

/* 2. Resources: Who is doing the work? */
/* 2.1 People */
resource t1 "Teacher1"
resource t2 "Teacher2"
resource t3 "Teacher3"

macro allocate_Teacher [
  allocate t1 {alternative t2
               select minallocated
               persistent
               mandatory
               }
]

/* 2.2 Rooms */
resource r1 "Room1" { efficiency 0.0 }
resource r2 "Room2" { efficiency 0.0 }
resource r3 "Room3" { efficiency 0.0 }

/* 3. Tasks: What needs to be done? */
task c001 "Class1" { effort 4h  ${allocate_Teacher} allocate r1 { alternative r2, r3 select minallocated persistent mandatory } }
task c002 "Class2" { effort 8h  ${allocate_Teacher} allocate r1 { alternative r2, r3 select minallocated persistent mandatory } priority 600 start 2026-03-31}
task c003 "Class3" { effort 16h ${allocate_Teacher} allocate r1 { alternative r2, r3 select minallocated persistent mandatory } priority 550 }
task c004 "Class4" { effort 24h ${allocate_Teacher} allocate r1 { alternative r2, r3 select minallocated persistent mandatory } }
task c005 "Class5" { effort 26h ${allocate_Teacher} allocate r1 { alternative r2, r3 select minallocated persistent mandatory } }

/* 4. Reports */
taskreport "PlanCorrected" {
  formats html
  headline "My Project Gantt ChartCorrected"
  loadunit hours
  columns bsi { title 'WBS' }, name, start, end, duration, effort, resources, chart { scale hour width 1000 }
}
EOT

  def schedule_project
    Dir.mktmpdir('issue321') do |tmpDir|
      tjpFile = File.join(tmpDir, 'issue321.tjp')
      File.write(tjpFile, TJP)
      AppConfig.appName = 'taskjuggler3'
      tj = TaskJuggler.new
      assert(tj.parse([tjpFile]), 'Parser failed')
      assert(tj.schedule, 'Scheduler failed')
      yield tj.project
    end
  end

  def test_no_partial_booking_for_class3
    schedule_project do |project|
      task = project.task('c003')
      room = project.resource('r1')
      teachers = %w[t1 t2 t3].map { |id| project.resource(id) }

      room_slots = []
      teacher_slots = []
      scoreboard_size = room.instance_variable_get(:@data)[0]
                                 .instance_variable_get(:@scoreboard).size
      teachers.each do |teacher|
        sc = teacher.instance_variable_get(:@data)[0]
        sc.send(:initScoreboard) if sc.instance_variable_get(:@scoreboard).nil?
      end
      room_sc = room.instance_variable_get(:@data)[0]
      room_sc.send(:initScoreboard) if room_sc.instance_variable_get(:@scoreboard).nil?
      (0...scoreboard_size).each do |slot|
        room_slots << slot if room.bookedTask(0, slot) == task
        teachers.each do |teacher|
          teacher_slots << slot if teacher.bookedTask(0, slot) == task
        end
      end
      teacher_slots.uniq!

      missing = teacher_slots - room_slots
      assert_equal([], missing,
                   "Class3 booked a teacher without Room1 at slots " +
                   missing.inspect)
    end
  end
end