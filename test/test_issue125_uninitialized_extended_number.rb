#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# = test_issue125_uninitialized_extended_number.rb -- The TaskJuggler III Project Management Software
#
# Copyright (c) 2006 - 2026
#               by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of version 2 of the GNU General Public License as
# published by the Free Software Foundation.
#
# Regression test for issue #125: an extended task attribute of type number
# was initialized with nil. Sorting by it crashed with "undefined method
# `-@' for nil" (nil <=> number yields nil, which sortInternal negates for
# descending order), hidetask comparisons like `plan.Oops > 50` crashed on
# the nil-to-'' coercion, and `plan.Oops = 0` never matched unset tasks.
# Unset extended numbers now default to 0.0, so they sort, compare and
# render like explicitly set zeros.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'tmpdir'

require 'taskjuggler/Tj3Config'
require 'taskjuggler/TaskJuggler'

class TestIssue125UninitializedExtendedNumber < Test::Unit::TestCase
  TJP = <<'EOT'
project issue125 "Issue 125" 2013-11-01 +2m {
  timeformat "%Y-%m-%d"
  numberformat "-" "" "," "." 1
  extend task {
    number Oops "Oops"
    text Comment "Comment"
  }
}
task test_project "Test Project" {
  task t1 "Task 1 Uninitialized" {
  }
  task t2 "Task 2 Hundred" {
    Oops 100
    Comment "Hello"
  }
  task t3 "Task 3 Fifty" {
    Oops 50
  }
  task t4 "Task 4 Also Uninitialized" {
  }
}
taskreport sortdown "SortDown" {
  formats html
  columns name, Oops
  sorttasks Oops.down
}
taskreport sortup "SortUp" {
  formats html
  columns name, Oops
  sorttasks Oops.up
}
taskreport hideeq "HideEq" {
  formats html
  columns name, Oops
  hidetask (plan.Oops = 0)
}
taskreport hidegt "HideGt" {
  formats html
  columns name, Oops
  hidetask (plan.Oops > 50)
}
EOT

  T1 = 'Task 1 Uninitialized'
  T2 = 'Task 2 Hundred'
  T3 = 'Task 3 Fifty'
  T4 = 'Task 4 Also Uninitialized'

  def generate_reports
    Dir.mktmpdir('issue125') do |tmpDir|
      tjp = File.join(tmpDir, 'issue125.tjp')
      File.write(tjp, TJP)
      AppConfig.appName = 'taskjuggler3'
      tj = TaskJuggler.new
      assert(tj.parse([ tjp ]), 'Parser failed')
      assert(tj.schedule, 'Scheduler failed')
      tj.generateReports(tmpDir)
      yield Dir.glob(File.join(tmpDir, '*.html')).map { |f|
        [ File.basename(f, '.html'), File.read(f) ]
      }.to_h
    end
  end

  # Return the task names in the order they appear in the report body.
  def row_order(html)
    [ T1, T2, T3, T4 ].sort_by { |name| html.index(name) || html.length }
                     .select { |name| html.include?(name) }
  end

  def test_sort_down_with_unset_values
    generate_reports do |reports|
      # 100, 50, then the unset (0) tasks in stable input order.
      assert_equal([ T2, T3, T1, T4 ], row_order(reports['SortDown']),
                   'Descending sort must place set values first, unset last')
    end
  end

  def test_sort_up_with_unset_values
    generate_reports do |reports|
      # Unset (0) tasks first in stable input order, then 50, then 100.
      assert_equal([ T1, T4, T3, T2 ], row_order(reports['SortUp']),
                   'Ascending sort must place unset values first')
    end
  end

  def test_hidetask_equal_zero_hides_unset
    generate_reports do |reports|
      html = reports['HideEq']
      refute(html.include?(T1), 'Unset task must be hidden by plan.Oops = 0')
      refute(html.include?(T4), 'Unset task must be hidden by plan.Oops = 0')
      assert(html.include?(T2), 'Task with Oops 100 must remain visible')
      assert(html.include?(T3), 'Task with Oops 50 must remain visible')
    end
  end

  def test_hidetask_greater_than_with_unset_values
    generate_reports do |reports|
      html = reports['HideGt']
      refute(html.include?(T2), 'Task with Oops 100 must be hidden by > 50')
      assert(html.include?(T1), 'Unset task must survive plan.Oops > 50')
      assert(html.include?(T3), 'Task with Oops 50 must survive > 50')
      assert(html.include?(T4), 'Unset task must survive plan.Oops > 50')
    end
  end

  def test_unset_number_cell_renders_zero
    generate_reports do |reports|
      html = reports['SortUp']
      # Window from the name label cell to the following Oops cell (the name
      # cell contains a nested table, so slicing to </tr> would cut too early).
      row = html[html.index(">#{T1}</td>"), 400]
      assert(row.include?('>0.0</td>'),
             "Unset number cell must render as 0.0, got: #{row}")
    end
  end
end
