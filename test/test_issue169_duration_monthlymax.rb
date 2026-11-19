#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# = test_issue169_duration_monthlymax.rb -- The TaskJuggler III Project Management Software
#
# Copyright (c) 2006 - 2026
#               by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of version 2 of the GNU General Public License as
# published by the Free Software Foundation.
#

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'stringio'
require 'tempfile'
require 'test/unit'

require 'taskjuggler/TaskJuggler'
require 'taskjuggler/reports/CSVFile'

class TaskJuggler

# Regression test for upstream issue #169: a duration task with a monthlymax
# limit must not over-allocate the last calendar month. The project end
# (2015-06-01 +12m -> 2016-05-31) falls inside May 2016, and the limit
# generation dropped that last partial month, so May was booked fully
# (21d instead of 12d) and the total effort was 153d instead of 12 x 12d.
class TestIssue169DurationMonthlyMax < Test::Unit::TestCase

  TJP = <<'EOT'
project test169 "Test169" 2015-06-01-00:00 +12m {
  now 2015-06-01-00:00:00
  timeformat "%d %b %Y"
}

resource dev "DEVS" {
  resource sajan "M" { }
}

task Z "ZASOBY" {
  start 2015-06-01-00:00

  allocate sajan

  task SLA "SLA" {
    task ADD "ADD" { duration 12m limits { monthlymax 12d } }
  }
}

resourcereport "." {
  formats csv
  columns no, name, effort, daily
  loadunit days
  hidetask 0
  hideresource 0
}
EOT

  def test_duration_task_respects_monthlymax_in_last_month
    TaskJuggler::TjTime.setTimeZone('UTC')
    (mh = TaskJuggler::MessageHandlerInstance.instance).reset
    tj = TaskJuggler.new
    file = File.join(Dir.mktmpdir, 'issue169.tjp')
    File.write(file, TJP)
    assert(tj.parse([ file ]), 'Parser failed')
    assert(tj.schedule, 'Scheduler failed')
    out = captureStdout do
      assert(tj.generateReports(File.dirname(file)),
             'Report generation failed')
    end
    assert(mh.messages.empty?, mh.to_s)

    # The task span must remain the full 12 months.
    add = tj.project.task('Z.SLA.ADD')
    assert_equal('2015-06-01', add['start', 0].strftime('%Y-%m-%d'))
    assert_equal('2016-05-31', add['end', 0].strftime('%Y-%m-%d'))

    rows = CSVFile.new.parse(out)
    header = rows[0]
    # 12 months x monthlymax 12d = 144d, for the group and the leaf resource.
    assert_equal(144.0, rows[1][2].to_f)
    assert_equal(144.0, rows[2][2].to_f)

    # Sum the daily allocations of the leaf resource per calendar month.
    months = Hash.new(0.0)
    total = 0.0
    header[3..-1].zip(rows[2][3..-1]) do |date, val|
      next if val.nil? || val.to_s.strip.empty?

      months[date.split[1..2].join(' ')] += val.to_f
      total += val.to_f
    end
    assert_equal(144.0, total)
    assert_equal(12, months.size)
    months.each do |month, load|
      assert(load <= 12.0, "#{month} exceeds monthlymax 12d: #{load}")
    end
    # The reporter's violation: the last month was fully allocated.
    assert_equal(12.0, months['May 2016'])
  end

  private

  # This function captures the $stdout output of the passed block to a String
  # and returns it.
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
