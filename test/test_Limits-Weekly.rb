#!/usr/bin/env ruby -w
# frozen_string_literal: true

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'date'
require 'stringio'
require 'tempfile'
require 'test/unit'

require 'taskjuggler/TaskJuggler'
require 'taskjuggler/reports/CSVFile'

class TaskJuggler

# Regression test for audit-5: weeklymax must cap the final partial week too.
class TestLimitsWeekly < Test::Unit::TestCase

  TJP = <<'EOT'
project test "Test" 2017-01-02 +10d {
  timeformat "%d %b %Y"
  dailyworkinghours 8
}
resource dev "Dev"
task t1 "T1" {
  effort 5d
  allocate dev
  limits { weeklymax 2d }
}
resourcereport "." {
  formats csv
  columns no, name, daily
  loadunit days
  hidetask 0
  hideresource 0
}
EOT

  def test_weeklymax_caps_partial_final_week
    TaskJuggler::TjTime.setTimeZone('UTC')
    (mh = TaskJuggler::MessageHandlerInstance.instance).reset
    mh.outputLevel = :none
    mh.trapSetup = true
    tj = TaskJuggler.new
    file = File.join(Dir.mktmpdir, 'weekly-limit.tjp')
    File.write(file, TJP)
    assert(tj.parse([ file ]), 'Parser failed')
    assert_raise(TaskJuggler::TjRuntimeError) { tj.schedule }
    out = captureStdout do
      assert(tj.generateReports(File.dirname(file)),
             'Report generation failed')
    end
    assert(mh.messages.any? { |m| m.id == 'sched_runaway' }, mh.to_s)

    rows = TaskJuggler::CSVFile.new.parse(out)
    header = rows[0]
    weeks = Hash.new(0.0)
    total = 0.0
    header[2..-1].zip(rows[1][2..-1]) do |date, val|
      next if val.nil? || val.to_s.strip.empty?
      monday = Date.parse(date) - ((Date.parse(date).wday + 6) % 7)
      weeks[monday.to_s] += val.to_f
      total += val.to_f
    end

    # Two touched weeks, each capped at 2d; the trailing 1d is runaway.
    assert_equal(2, weeks.size)
    weeks.each_value { |v| assert_equal(2.0, v) }
    assert_equal(4.0, total)
  ensure
    mh.trapSetup = false
  end

  private

  def captureStdout
    oldStdOut = $stdout
    $stdout = (out = StringIO.new)
    begin
      yield
    ensure
      $stdout = oldStdOut
    end
    out.string
  end

end

end