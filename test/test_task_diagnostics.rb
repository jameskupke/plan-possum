#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# Tests for the delayed-task diagnostics (FY28 handover P1).

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'tmpdir'
require 'json'
require 'open3'
require 'rbconfig'

require 'taskjuggler/Tj3Config'
require 'taskjuggler/TaskJuggler'

class TestTaskDiagnostics < Test::Unit::TestCase
  def schedule(tasks, resources = 'resource r "R"')
    tjp = <<~EOT
      project diag "Diagnostics" 2026-01-05 +3w {
        timezone "UTC"
        workinghours mon - fri 09:00 - 17:00
        now 2026-01-05
      }
      #{resources}
      #{tasks}
    EOT
    Dir.mktmpdir('diag') do |tmpDir|
      tjpFile = File.join(tmpDir, 'diag.tjp')
      File.write(tjpFile, tjp)
      AppConfig.appName = 'taskjuggler3'
      tj = TaskJuggler.new
      assert(tj.parse([ tjpFile ]), 'Parser failed')
      assert(tj.schedule, 'Scheduler failed')
      yield tj.project, tjpFile
    end
  end

  def kinds(diagnosis)
    diagnosis['reasons'].map { |reason| reason['kind'] }.uniq
  end

  def test_dependency_delay
    tasks = <<~EOT
      task a "A" { effort 8h allocate r }
      task b "B" { depends !a effort 8h allocate r }
    EOT
    schedule(tasks) do |project|
      diagnosis = TaskJuggler::TaskDiagnostics.explain(project.task('b'))
      assert_include(kinds(diagnosis), 'dependency')
      assert_operator(diagnosis['earliest_possible_start'], :<=,
                      diagnosis['scheduled_start'])
      assert_include(diagnosis['reasons'].map { |r| r['task'] }, 'a')
    end
  end

  def test_resource_contention
    tasks = <<~EOT
      task a "A" { effort 8h allocate r }
      task b "B" { effort 8h allocate r }
    EOT
    schedule(tasks) do |project|
      diagnosis = TaskJuggler::TaskDiagnostics.explain(project.task('b'))
      assert_include(kinds(diagnosis), 'resource contention')
      assert_include(diagnosis['competing_tasks'], 'a')
      assert_include(diagnosis['contended_resources'], 'r')
    end
  end

  def test_limit_delay
    tasks = <<~EOT
      task a "A" { effort 8h allocate r }
      task b "B" { effort 8h allocate r }
    EOT
    schedule(tasks, 'resource r "R" { limits { weeklymax 8h } }') do |project|
      diagnosis = TaskJuggler::TaskDiagnostics.explain(project.task('b'))
      assert_include(kinds(diagnosis), 'allocation limit')
    end
  end

  def test_normal_task_has_no_false_contention
    tasks = <<~EOT
      task a "A" { effort 8h allocate r }
    EOT
    schedule(tasks) do |project|
      diagnosis = TaskJuggler::TaskDiagnostics.explain(project.task('a'))
      assert_equal([], diagnosis['reasons'])
      assert_equal(diagnosis['earliest_possible_start'],
                   diagnosis['scheduled_start'])
      assert_equal(true, diagnosis['earliest_bookable_start_exact'])
    end
  end

  def test_container_subtask_delay
    tasks = <<~EOT
      task a "A" { effort 8h allocate r }
      task phase "Phase" {
        task b "B" { effort 8h allocate r }
      }
    EOT
    schedule(tasks) do |project|
      diagnosis = TaskJuggler::TaskDiagnostics.explain(project.task('phase.b'))
      assert_include(kinds(diagnosis), 'resource contention')
      assert_operator(diagnosis['earliest_possible_start'], :<,
                      diagnosis['scheduled_start'])
    end
  end

  def test_cli_explain_task
    tasks = <<~EOT
      task a "A" { effort 8h allocate r }
      task b "B" { effort 8h allocate r }
    EOT
    schedule(tasks) do |_, tjpFile|
      bin = File.expand_path('../bin/possum', __dir__)
      out, err, status = Open3.capture3(
        RbConfig.ruby, bin, '--silent', '--no-reports',
        '--explain-task', 'b', '--explain-task-json', tjpFile)
      assert(status.success?, "CLI failed: #{err}")
      diagnosis = JSON.parse(out)
      assert_include(kinds(diagnosis), 'resource contention')

      _, _, badStatus = Open3.capture3(
        RbConfig.ruby, bin, '--silent', '--no-reports',
        '--explain-task', 'no-such-task', tjpFile)
      assert_equal(false, badStatus.success?,
                   'An unknown task must fail the CLI')
    end
  end
end
