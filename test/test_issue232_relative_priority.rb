#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# = test_issue232_relative_priority.rb -- The TaskJuggler III Project Management Software
#
# Copyright (c) 2006 - 2026
#               by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of version 2 of the GNU General Public License as
# published by the Free Software Foundation.
#
# Regression test for issue #232: task priorities may be specified relative
# to the inherited priority of the enclosing task using a plus or minus
# sign. A signed priority is added to the effective priority of the nearest
# ancestor task so that a whole task tree can be raised or lowered by
# changing the priority of its top-level task.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'fileutils'
require 'tmpdir'

require 'taskjuggler/Tj3Config'
require 'taskjuggler/TaskJuggler'

class TestIssue232RelativePriority < Test::Unit::TestCase
  HEADER = <<'EOT'
project issue232 "Issue 232" "1.0" 2026-01-01 +2w {
  dailyworkinghours 8
  timeformat "%Y-%m-%d"
  now 2026-01-01
  scenario plan "Plan" {}
}
resource r "R"
EOT

  # Parse the given project body and return the parsed TaskJuggler object or
  # nil if parsing failed. Parser errors raise TjRuntimeError instead of
  # exiting the process.
  def parse(body)
    AppConfig.appName = 'taskjuggler3'
    mh = TaskJuggler::MessageHandlerInstance.instance
    tj = TaskJuggler.new
    mh.trapSetup = true
    begin
      Dir.mktmpdir('issue232') do |tmpDir|
        tjpFile = File.join(tmpDir, 'issue232.tjp')
        File.write(tjpFile, HEADER + body)
        tj.parse([ tjpFile ]) ? tj : nil
      end
    ensure
      mh.trapSetup = false
    end
  end

  def test_signed_priority_is_added_to_inherited_priority
    tj = parse(<<EOT
task tree "Tree" {
  priority +100
  task leaf "Leaf" {
    priority +20
  }
  task other "Other" {
    priority -30
  }
}
EOT
    )
    assert_not_nil(tj, 'Signed priorities must parse')
    tree = tj.project.task('tree')
    leaf = tj.project.task('tree.leaf')
    other = tj.project.task('tree.other')
    # The task inherits the project default of 500, +100 makes 600. The
    # sub-tasks inherit the effective priority of the parent task.
    assert_equal(600, tree['priority', 0])
    assert_equal(620, leaf['priority', 0])
    assert_equal(570, other['priority', 0])
  end

  def test_unsigned_priority_stays_absolute
    # Absolute values must keep the documented semantics: they are not
    # relative to the parent priority.
    tj = parse(<<EOT
task tree "Tree" {
  priority 80
  task leaf "Leaf" {
    priority 30
  }
  task inheriting "Inheriting" {
  }
}
EOT
    )
    assert_not_nil(tj, 'Absolute priorities must parse')
    tree = tj.project.task('tree')
    leaf = tj.project.task('tree.leaf')
    inheriting = tj.project.task('tree.inheriting')
    assert_equal(80, tree['priority', 0])
    assert_equal(30, leaf['priority', 0])
    assert_equal(80, inheriting['priority', 0])
  end

  def test_signed_priority_out_of_range_is_an_error
    error = TaskJuggler::TjRuntimeError
    assert_raise(error) do
      parse(<<EOT
task tree "Tree" {
  priority +1000
}
EOT
           )
    end
    assert_raise(error) do
      parse(<<EOT
task tree "Tree" {
  priority 10
  task leaf "Leaf" {
    priority -1000
  }
}
EOT
           )
    end
  end

  def test_scheduler_uses_resolved_priority
    # A parent task priority of +100 raises the inherited priority of its
    # sub-task to 600. It must beat the absolute 550 of the competing task
    # for the shared resource. With absolute-only priorities the sub-task
    # would have the default 500 and lose.
    tj = parse(<<EOT
task tree "Tree" {
  priority +100
  task leaf "Leaf" {
    effort 2d
    allocate r
  }
}
task rival "Rival" {
  priority 550
  effort 2d
  allocate r
}
taskreport csv "CSV" {
  columns id, name, priority, start, end
  loadunit days
  formats csv
}
EOT
    )
    assert_not_nil(tj, 'Signed priorities must parse')
    assert(tj.schedule, 'Scheduler failed')
    Dir.mktmpdir('issue232') do |tmpDir|
      assert(tj.generateReports(tmpDir), 'Report generation failed')
      rows = {}
      File.read(File.join(tmpDir, 'CSV.csv')).each_line do |line|
        cols = line.strip.split(';').map { |c| c.gsub(/^"|"$/, '') }
        next if cols.empty? || cols[0] == 'Id'
        rows[cols[0]] = cols
      end
      assert_equal('600', rows['tree.leaf'][2],
                   'The leaf task must have the resolved priority 600')
      assert_equal('550', rows['rival'][2])
      # The leaf task must get the resource before the lower priority rival.
      assert(rows['tree.leaf'][3] < rows['rival'][3],
             "Leaf (#{rows['tree.leaf'][3]}) must be scheduled before " +
             "rival (#{rows['rival'][3]})")
    end
  end
end
