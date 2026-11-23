#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# = test_issue228_charge_inactive_scenario.rb -- TaskJuggler III
#
# Regression test for issue #228: `charge ... perhour` (and other charge
# modes) on a task crash with "Interval start must be a date, not a
# NilClass" when a scenario is inactive, because the task is never
# scheduled in that scenario. The charge must simply contribute nothing.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'fileutils'
require 'tmpdir'

require 'taskjuggler/Tj3Config'
require 'taskjuggler/TaskJuggler'

class TestIssue228ChargeInactiveScenario < Test::Unit::TestCase
  TJP = <<'EOT'
project prj "Test" "1.0" 2007-01-01 - 2007-01-31 {
  timezone "America/Denver"
  scenario plan "Plan" {
    active no
  }
}
account cost "Cost"
resource tux "Tux" { rate 100 }
task t "Task" {
  effort 2d
  allocate tux
  chargeset cost
  charge 10.0 perhour
  charge 5.0 perday
  charge 2.0 perweek
  charge 1.0 onstart
  charge 2.0 onend
}
accountreport "Acc" {
  formats html
  columns name, weekly
}
EOT

  def test_charge_on_unscheduled_task_does_not_crash
    Dir.mktmpdir('issue228') do |tmpDir|
      tjp = File.join(tmpDir, 'issue228.tjp')
      File.write(tjp, TJP)

      ENV['TZ'] = 'America/Denver'
      AppConfig.appName = 'taskjuggler3'
      tj = TaskJuggler.new
      assert(tj.parse([ tjp ]), 'Parser failed')
      assert(tj.schedule, 'Scheduler failed')
      tj.generateReports(tmpDir)

      assert(File.exist?(File.join(tmpDir, 'Acc.html')),
             'Expected report Acc.html to be generated')
    end
  end
end