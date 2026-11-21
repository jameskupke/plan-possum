#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# = test_issue309_include_inside_task.rb -- The TaskJuggler III Project Management Software
#
# Copyright (c) 2006 - 2026
#               by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of version 2 of the GNU General Public License as
# published by the Free Software Foundation.
#
# Regression test for issue #309: include inside a task body must insert the
# included file's tasks as sub-tasks of that task, so a large epic can be
# decomposed across several files. The in-task form must produce the same
# trees and schedules as the equivalent global include with taskprefix, and
# content after the include must stay in the enclosing task's scope. The
# oracle CSVs below were generated at BASE (b9913e71) with the taskprefix
# form. The existing include forms and the container-task rule must not
# change.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'fileutils'
require 'tmpdir'

require 'taskjuggler/Tj3Config'
require 'taskjuggler/TaskJuggler'

class TestIssue309IncludeInsideTask < Test::Unit::TestCase
  HEADER = <<'EOT'
project prj "IncludeProbe" "1.0" 2026-01-05 +2m {
  timezone "America/Chicago"
  timeformat "%Y-%m-%d"
  numberformat "-" "" "," "." 1
  currency "USD"
  scenario plan "Plan"
}
resource dev "Dev" { efficiency 1.0 }
EOT

  REPORT = <<'EOT'
taskreport "out" {
  formats csv
  columns name, id, effort, start, end
  sorttasks tree
}
EOT

  STORIES_TJI = <<'EOT'
task story1 "Story One" {
  effort 2d
  allocate dev
}
task story2 "Story Two" {
  effort 3d
  allocate dev
  depends !story1
}
EOT

  SUB_TJI = <<'EOT'
task sub1 "Sub One" {
  effort 1d
  allocate dev
}
EOT

  ORACLE_R1 = <<'EOT'
"Name";"Id";"Effort";"Start";"End"
"Epic";"epic";5.0;"2026-01-05";"2026-01-09"
"  Story One";"epic.story1";2.0;"2026-01-05";"2026-01-06"
"  Story Two";"epic.story2";3.0;"2026-01-07";"2026-01-09"
EOT

  ORACLE_R3 = <<'EOT'
"Name";"Id";"Effort";"Start";"End"
"Epic";"epic";4.0;"2026-01-05";"2026-01-08"
"  Story One";"epic.story1";1.0;"2026-01-05";"2026-01-05"
"    Sub One";"epic.story1.sub1";1.0;"2026-01-05";"2026-01-05"
"  Story Two";"epic.story2";3.0;"2026-01-06";"2026-01-08"
EOT

  ORACLE_R5 = <<'EOT'
"Name";"Id";"Effort";"Start";"End"
"Epic";"epic";6.0;"2026-01-05";"2026-01-12"
"  Story One";"epic.story1";2.0;"2026-01-05";"2026-01-06"
"  Story Two";"epic.story2";3.0;"2026-01-07";"2026-01-09"
"  Story Three";"epic.story3";1.0;"2026-01-12";"2026-01-12"
EOT

  ORACLE_R4 = <<'EOT'
"Name";"Id";"Effort";"Start";"End"
"Epic";"epic";0.0;"2026-01-04";"2026-01-04"
"Story One";"story1";2.0;"2026-01-05";"2026-01-06"
"Story Two";"story2";3.0;"2026-01-07";"2026-01-09"
EOT

  def test_r1_include_inside_task_inserts_subtasks
    assert_equal(ORACLE_R1, schedule_csv(<<'EOT'))
task epic "Epic" {
  include "stories.tji"
}
EOT
  end

  def test_r3_include_inside_nested_task
    assert_equal(ORACLE_R3, schedule_csv(<<'EOT'))
task epic "Epic" {
  task story1 "Story One" {
    include "sub.tji"
  }
  task story2 "Story Two" {
    effort 3d
    allocate dev
    depends !story1
  }
}
EOT
  end

  def test_r5_content_after_include_stays_in_task_scope
    assert_equal(ORACLE_R5, schedule_csv(<<'EOT'))
task epic "Epic" {
  include "stories.tji"
  task story3 "Story Three" {
    effort 1d
    allocate dev
  }
}
EOT
  end

  # Control: the existing global include with taskprefix must keep working
  # byte-identically.
  def test_control_taskprefix_form_unchanged
    assert_equal(ORACLE_R1, schedule_csv(<<'EOT'))
task epic "Epic" {
}
include "stories.tji" { taskprefix epic }
EOT
  end

  # Control: a plain global include still inserts top-level tasks.
  def test_control_global_include_unchanged
    assert_equal(ORACLE_R4, schedule_csv(<<'EOT'))
task epic "Epic" {
}
include "stories.tji"
EOT
  end

  # The existing scheduler semantics must be preserved: a task that gains
  # sub-tasks becomes a container and may not carry its own effort.
  def test_container_rule_still_applies_to_in_task_include
    Dir.mktmpdir('issue309') do |tmpDir|
      File.write(File.join(tmpDir, 'stories.tji'), STORIES_TJI)
      tjp = File.join(tmpDir, 'main.tjp')
      File.write(tjp, HEADER + <<'EOT' + REPORT)
task epic "Epic" {
  effort 1d
  allocate dev
  include "stories.tji"
}
EOT
      ENV['TZ'] = 'America/Chicago'
      AppConfig.appName = 'taskjuggler3'
      (mh = TaskJuggler::MessageHandlerInstance.instance).reset
      mh.outputLevel = :none
      mh.trapSetup = true
      tj = TaskJuggler.new
      assert(tj.parse([ tjp ]), 'Parser failed')
      begin
        tj.schedule
      rescue TaskJuggler::TjRuntimeError
      end
      assert(mh.messages.any? { |m| m.id == 'container_duration' },
             'Container task with own effort must still be rejected')
    end
  end

  # Control: the recursive inclusion guard must stay intact.
  def test_control_recursive_include_rejected
    messages = failure_messages(%(include "recursive.tji"\n),
                                'recursive.tji' => %(include "recursive.tji"\n))
    assert(messages.any? { |m| m.id == 'include_recursion' },
           'Recursive inclusion must still be detected')
  end

  # The in-task form takes no include attributes: the enclosing task already
  # defines the scope. The include itself is accepted; the block is rejected.
  def test_include_attributes_not_allowed_in_task_body
    body = <<'EOT'
task epic "Epic" {
  include "stories.tji" { taskprefix epic }
}
EOT
    messages = failure_messages(body, 'stories.tji' => STORIES_TJI)
    assert(messages.any? { |m|
             m.id == 'no_reduce' && m.to_s.include?("Unexpected token '{'")
           },
           'Include attributes must be rejected inside task bodies')
  end

  private

  # Parse, schedule and generate the CSV report for a project with the given
  # task declarations. Returns the CSV as a String.
  def schedule_csv(tasks)
    Dir.mktmpdir('issue309') do |tmpDir|
      File.write(File.join(tmpDir, 'stories.tji'), STORIES_TJI)
      File.write(File.join(tmpDir, 'sub.tji'), SUB_TJI)
      tjp = File.join(tmpDir, 'main.tjp')
      File.write(tjp, HEADER + tasks + REPORT)

      ENV['TZ'] = 'America/Chicago'
      AppConfig.appName = 'taskjuggler3'
      tj = TaskJuggler.new
      assert(tj.parse([ tjp ]), 'Parser failed')
      assert(tj.schedule, 'Scheduler failed')
      assert(tj.generateReports(tmpDir), 'Report generation failed')
      return File.read(File.join(tmpDir, 'out.csv'))
    end
  end

  # Parse (and optionally schedule) a project that is expected to fail;
  # return the collected messages instead of letting the handler exit.
  def failure_messages(body, includes = {}, schedule = false)
    Dir.mktmpdir('issue309') do |tmpDir|
      includes.each do |name, content|
        File.write(File.join(tmpDir, name), content)
      end
      tjp = File.join(tmpDir, 'main.tjp')
      File.write(tjp, HEADER + body + REPORT)
      ENV['TZ'] = 'America/Chicago'
      AppConfig.appName = 'taskjuggler3'
      (mh = TaskJuggler::MessageHandlerInstance.instance).reset
      mh.outputLevel = :none
      mh.trapSetup = true
      tj = TaskJuggler.new
      begin
        return mh.messages if tj.parse([ tjp ]) && (!schedule || tj.schedule)
      rescue TaskJuggler::TjRuntimeError
        # Expected: the error is recorded in the message handler.
      end
      mh.messages
    end
  end
end
