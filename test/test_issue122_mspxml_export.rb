#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# = test_issue122_mspxml_export.rb -- The TaskJuggler III Project Management Software
#
# Copyright (c) 2006 - 2026
#               by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of version 2 of the GNU General Public License as
# published by the Free Software Foundation.
#
# Regression test for issue #122: the MS Project XML export wrote the
# calendar span between task start and end into both Duration and Work
# (e.g. PT652H instead of PT156H/PT80H for a 10d-effort task limited to
# 4h/day), named the assignment date elements 'start'/'finish' instead of
# the MSPDI schema names 'Start'/'Finish', omitted the assignment Work
# element and pointed the project CalendarUID at the first resource
# calendar (UID 1) instead of the project's Standard calendar (UID 0).

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'tmpdir'
require 'time'

require 'taskjuggler/Tj3Config'
require 'taskjuggler/TaskJuggler'

class TestIssue122MspXmlExport < Test::Unit::TestCase
  TJP = <<'EOT'
project issue122 "Issue 122" 2012-12-20 +4m {
  timezone "Europe/Berlin"
  now 2013-01-10
}
resource max_meier "Max Meier"
resource r2 "R Two"
resource r3 "R Three"
task example_project "Example Project" {
  start 2013-01-01
  task example_task "Example Task" {
    effort 10d
    allocate max_meier
    limits { dailymax 4h { resources max_meier } }
  }
  task split "Split" {
    start 2013-02-01
    effort 10d
    allocate r2, r3
  }
  task ms "Milestone" {
    start 2013-01-15
    milestone
  }
}
task plain "Plain" {
  start 2013-01-01
  duration 5d
}
export "mspxml" {
  formats mspxml
  loadunit weeks
  scenarios plan
}
EOT

  # Same schedule as the reporter's project, but without any resource, so
  # no resource calendar exists and CalendarUID must not dangle.
  TJP_NO_RESOURCES = <<'EOT'
project issue122nores "Issue 122 No Resources" 2012-12-20 +2m {
  timezone "Europe/Berlin"
  now 2013-01-10
}
task t "T" {
  start 2013-01-01
  duration 5d
}
export "mspxml" {
  formats mspxml
  loadunit days
  scenarios plan
}
EOT

  # Same schedule as the reporter's project, but with non-zero resource rates
  # so that assignment Cost can be checked against rate x effort.
  TJP_RATED = <<'EOT'
project issue122rated "Issue 122 Rated" 2012-12-20 +4m {
  timezone "Europe/Berlin"
  now 2013-01-10
}
resource max_meier "Max Meier" { rate 100.0 }
resource r2 "R Two" { rate 200.0 }
resource r3 "R Three" { rate 50.0 }
task example_project "Example Project" {
  start 2013-01-01
  task example_task "Example Task" {
    effort 10d
    allocate max_meier
    limits { dailymax 4h { resources max_meier } }
  }
  task split "Split" {
    start 2013-02-01
    effort 10d
    allocate r2, r3
  }
  task ms "Milestone" {
    start 2013-01-15
    milestone
  }
}
task plain "Plain" {
  start 2013-01-01
  duration 5d
}
export "mspxml" {
  formats mspxml
  loadunit weeks
  scenarios plan
}
EOT
  def generate_xml(tjp = TJP)
    Dir.mktmpdir('issue122') do |tmpDir|
      file = File.join(tmpDir, 'issue122.tjp')
      File.write(file, tjp)
      AppConfig.appName = 'taskjuggler3'
      tj = TaskJuggler.new
      assert(tj.parse([ file ]), 'Parser failed')
      assert(tj.schedule, 'Scheduler failed')
      assert(tj.generateReports(tmpDir), 'Report generation failed')
      File.read(File.join(tmpDir, 'mspxml.xml'))
    end
  end

  # Tasks do not nest, so each non-greedy block is exactly one task.
  def task_block(xml, name)
    xml.scan(/<Task>.*?<\/Task>/m).
      find { |b| b.include?("<Name>#{name}</Name>") }
  end

  def value(block, tag)
    block && block[/<#{tag}>(.*?)<\/#{tag}>/m, 1]
  end

  def test_duration_and_work_are_scheduled_working_time
    xml = generate_xml
    # 10d effort at 4h/day spans 19.5 working days (156h) of working time;
    # the calendar span is 652h and must not be exported.
    t = task_block(xml, 'Example Task')
    assert_equal('PT156H0M0S', value(t, 'Duration'))
    assert_equal('PT80H0M0S', value(t, 'Work'))
    # Two resources split 10d effort over 5 working days.
    t = task_block(xml, 'Split')
    assert_equal('PT40H0M0S', value(t, 'Duration'))
    assert_equal('PT80H0M0S', value(t, 'Work'))
    # 'duration 5d' without resources schedules to 4.0 working days; the
    # values must come from the scheduler, not the input specification.
    t = task_block(xml, 'Plain')
    assert_equal('PT32H0M0S', value(t, 'Duration'))
    assert_equal('PT0H0M0S', value(t, 'Work'))
  end

  def test_assignment_schema_names_and_work
    xml = generate_xml
    assignments = xml.scan(/<Assignment>.*?<\/Assignment>/m)
    assert_equal(3, assignments.length)
    assert_empty(xml[/<Assignments>.*<\/Assignments>/m].scan(/<(start|finish)>/),
                 'lowercase start/finish are not MSPDI element names')
    assignments.each do |a|
      # Ignore the TimephasedData children, which have their own Start.
      header = a.split('<TimephasedData>').first
      assert_equal('1.0', value(header, 'Units'))
      task = xml[/<Task>\s*<UID>#{value(header, 'TaskUID')}<\/UID>.*?<\/Task>/m]
      assert_equal(value(task, 'Start'), value(header, 'Start'))
      assert_equal(value(task, 'Finish'), value(header, 'Finish'))
    end
    assn = assignments.find { |a| value(a, 'ResourceUID') == '1' }
    assert_equal('PT80H0M0S', value(assn.split('<TimephasedData>').first, 'Work'))
    splitWorks = assignments.reject { |a| value(a, 'ResourceUID') == '1' }.
                 map { |a| value(a.split('<TimephasedData>').first, 'Work') }
    assert_equal([ 'PT40H0M0S', 'PT40H0M0S' ], splitWorks.sort)
  end

  def test_timephased_data_is_preserved
    xml = generate_xml
    assn = xml.scan(/<Assignment>.*?<\/Assignment>/m).
           find { |a| value(a, 'ResourceUID') == '1' }
    tds = assn.scan(/<TimephasedData>.*?<\/TimephasedData>/m)
    assert_equal(28, tds.length)
    total = 0
    tds.each do |td|
      hours = value(td, 'Value')[/\APT(\d+)H/, 1].to_i
      total += hours
      day = Time.parse(value(td, 'Start')).wday
      assert_equal(day.between?(1, 5) ? 4 : 0, hours)
    end
    assert_equal(80, total)
  end

  def test_milestone_and_container_have_no_duration_or_work
    xml = generate_xml
    ms = task_block(xml, 'Milestone')
    assert_equal('1', value(ms, 'Milestone'))
    assert_nil(value(ms, 'Duration'))
    assert_nil(value(ms, 'Work'))
    container = task_block(xml, 'Example Project')
    assert_equal('1', value(container, 'Summary'))
    assert_nil(value(container, 'Duration'))
    assert_nil(value(container, 'Work'))
  end

  def test_project_calendar_uid_references_standard_calendar
    [ TJP, TJP_NO_RESOURCES ].each do |tjp|
      xml = generate_xml(tjp)
      # The project attribute is the first CalendarUID in the document.
      uid = xml[/<CalendarUID>(.*?)<\/CalendarUID>/m, 1]
      standard = xml[/<Calendar>.*?<UID>(.*?)<\/UID>\s*<Name>Standard<\/Name>/m, 1]
      assert_equal(standard, uid,
                   'CalendarUID must reference the Standard calendar')
      assert_equal('0', uid)
    end
  end

  def test_assignment_cost_reflects_rate_times_effort
    xml = generate_xml(TJP_RATED)
    assignments = xml.scan(/<Assignment>.*?<\/Assignment>/m)
    assert_equal(3, assignments.length)
    assn = assignments.find { |a| value(a, 'ResourceUID') == '1' }
    header = assn.split('<TimephasedData>').first
    assert_equal('1000.0', value(header, 'Cost'))
    split = assignments.reject { |a| value(a, 'ResourceUID') == '1' }
    c = split.map { |a| value(a.split('<TimephasedData>').first, 'Cost') }.sort
    assert_equal([ '1000.0', '250.0' ], c)
  end
end
