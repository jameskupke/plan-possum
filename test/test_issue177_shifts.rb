#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# = test_issue177_shifts.rb -- TaskJuggler regression test for issue #177
#
# Regression test for issue #177: a task that has a shift assigned must skip
# the shift's leave days when computing its length.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0
$:.unshift File.dirname(__FILE__)

require 'test/unit'
require 'tmpdir'
require 'taskjuggler/TaskJuggler'

class TestIssue177Shifts < Test::Unit::TestCase

  TJP = <<'EOT'
project Projects2015 "Projects2015" 2015-01-01 +1y {
  weekstartsmonday
  timingresolution 60 min
  workinghours mon - fri 0:00-24:00
  workinghours sat - sun off
  dailyworkinghours 24
}

shift shift1 "Shift1" {vacation "Urlaub" 2015-08-24 - 2015-08-25}
shift shift2 "Shift2" { }

task First "Task 1" {
  shifts shift1
  start 2015-08-21
  length 5d
  complete 0
}

task Second "Task 2" {
  start 2015-08-21
  length 5d
  complete 0
}

task Third "Task 3" {
  shifts shift2
  start 2015-08-21
  length 5d
  complete 0
}
EOT

  def test_task_with_shift_skips_leave_day
    ENV['TZ'] = 'Europe/Berlin'
    (mh = TaskJuggler::MessageHandlerInstance.instance).reset
    mh.outputLevel = :none
    tj = TaskJuggler.new
    file = File.join(Dir.mktmpdir, 'issue177.tjp')
    File.write(file, TJP)
    assert(tj.parse([file]), 'Parser failed')
    assert(tj.schedule, 'Scheduler failed')

    first = tj.project.task('First')
    second = tj.project.task('Second')
    third = tj.project.task('Third')
    assert_equal('2015-08-21', first['start', 0].strftime('%Y-%m-%d'))
    assert_equal('2015-08-29', first['end', 0].strftime('%Y-%m-%d'))
    assert_equal('2015-08-21', second['start', 0].strftime('%Y-%m-%d'))
    assert_equal('2015-08-28', second['end', 0].strftime('%Y-%m-%d'))
    assert_equal('2015-08-21', third['start', 0].strftime('%Y-%m-%d'))
    assert_equal('2015-08-28', third['end', 0].strftime('%Y-%m-%d'))
  end
end
