#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# = test_issue220_duration_column.rb -- The TaskJuggler III Project Management Software
#
# Copyright (c) 2006 - 2026
#               by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of version 2 of the GNU General Public License as
# published by the Free Software Foundation.
#
# Regression test for issue #220: the `duration` report column showed the
# task's elapsed calendar time (start to end divided by 24h), so a task that
# kept a resource busy for one full working day reported e. g. 0.3 days
# instead of 1.0 day. The duration column must report working time, in the
# same terms as the `effort` column.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'fileutils'
require 'tmpdir'

require 'taskjuggler/Tj3Config'
require 'taskjuggler/TaskJuggler'

class TestIssue220DurationColumn < Test::Unit::TestCase
  TJP = <<'EOT'
project Issue220 "Issue 220" "1.0" 2026-01-05 +2w {
  dailyworkinghours 8
  timeformat "%Y-%m-%d"
}
resource dev "Dev"
task one "FullDay" {
  effort 1d
  allocate dev
}
task two "TwoDays" {
  depends !one
  effort 2d
  allocate dev
}
taskreport csv "CSV" {
  columns no, name, effort, duration
  loadunit days
  formats csv
}
EOT

  def generate_csv
    Dir.mktmpdir('issue220') do |tmpDir|
      tjp = File.join(tmpDir, 'issue220.tjp')
      File.write(tjp, TJP)
      AppConfig.appName = 'taskjuggler3'
      tj = TaskJuggler.new
      assert(tj.parse([ tjp ]), 'Parser failed')
      assert(tj.schedule, 'Scheduler failed')
      assert(tj.generateReports(tmpDir), 'Report generation failed')
      File.read(File.join(tmpDir, 'CSV.csv'))
    end
  end

  # Returns a hash mapping the task name to [ effort, duration ].
  def parse_rows(csv)
    rows = {}
    csv.lines.each do |line|
      cells = line.chomp.split(';').map { |c| c.sub(/\A"(.*)"\z/) { $1 } }
      next unless cells.length == 4 && cells[0] =~ /^\d/
      rows[cells[1]] = [ cells[2].to_f, cells[3].to_f ]
    end
    rows
  end

  def test_full_day_effort_reports_full_working_day_duration
    rows = parse_rows(generate_csv)
    # A task that occupies the resource for a full working day must report
    # a duration of one working day, not the calendar fraction of the day.
    assert_in_delta(1.0, rows['FullDay'][1], 0.01,
                    "FullDay duration must be 1.0d, got #{rows['FullDay'][1]}")
    assert_in_delta(1.0, rows['FullDay'][0], 0.01, 'Effort must stay 1.0d')
  end

  def test_multi_day_effort_reports_working_time_spanned
    rows = parse_rows(generate_csv)
    # Two full working days of effort span 2 working days of working time,
    # even though the task stretches over 3 calendar days.
    assert_in_delta(2.0, rows['TwoDays'][1], 0.01,
                    "TwoDays duration must be 2.0d, got #{rows['TwoDays'][1]}")
    assert_in_delta(2.0, rows['TwoDays'][0], 0.01, 'Effort must stay 2.0d')
  end
end
