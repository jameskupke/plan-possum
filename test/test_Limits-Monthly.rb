#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# = test_Limits-Monthly.rb -- The TaskJuggler III Project Management Software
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

# Regression test for upstream issue #204: monthlymax limits must apply to
# calendar months, not to fixed 30-day periods that drift across month
# boundaries. With a 1.5d monthly limit, 31-day months must never be
# over-committed and the 31st must not steal the budget of the next month.
class TestLimitsMonthly < Test::Unit::TestCase

  TJP = <<'EOT'
project test "Test" 2017-01-02 +2m {
  timeformat "%d %b %Y"
  dailyworkinghours 8
}
resource dev "Dev"
task t1 "T1" {
  effort 5d
  allocate dev
  limits { monthlymax 1.5d }
}
resourcereport "." {
  formats csv
  columns no, name, daily
  loadunit days
  hidetask 0
  hideresource 0
}
EOT

  def test_monthlymax_never_exceeds_calendar_month
    TaskJuggler::TjTime.setTimeZone('UTC')
    (mh = TaskJuggler::MessageHandlerInstance.instance).reset
    tj = TaskJuggler.new
    file = File.join(Dir.mktmpdir, 'monthly-limit.tjp')
    File.write(file, TJP)
    assert(tj.parse([ file ]), 'Parser failed')
    assert(tj.schedule, 'Scheduler failed')
    out = captureStdout do
      assert(tj.generateReports(File.dirname(file)),
             'Report generation failed')
    end
    assert(mh.messages.empty?, mh.to_s)

    rows = CSVFile.new.parse(out)
    header = rows[0]
    # Sum the daily allocations of the resource line per calendar month.
    months = Hash.new(0.0)
    total = 0.0
    header[2..-1].zip(rows[1][2..-1]) do |date, val|
      next if val.nil? || val.to_s.strip.empty?

      months[date.split[1..2].join(' ')] += val.to_f
      total += val.to_f
    end

    # January (31 days) must be limited to 1.5d, one full and one half day,
    # and must not borrow budget from February.
    assert_equal(1.5, months['Jan 2017'])
    assert_equal(1.5, months['Feb 2017'])
    # The total effort must still be fully allocated.
    assert_equal(5.0, total)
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
