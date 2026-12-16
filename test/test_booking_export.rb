#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# Tests for the versioned, filterable booking export (FY28 handover P1).

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'tmpdir'
require 'json'
require 'open3'
require 'rbconfig'

require 'taskjuggler/Tj3Config'
require 'taskjuggler/TaskJuggler'

class TestBookingExport < Test::Unit::TestCase
  TJP = <<'EOT'
project bx "Booking Export" 2026-01-05 +3d {
  timezone "UTC"
  timingresolution 60min
  workinghours mon - fri 09:00 - 17:00
  now 2026-01-05
}
resource team "Team" { resource alice "Alice" }
resource bob "Bob"
task a "A" { effort 8h allocate alice }
task b "B" { effort 8h allocate bob }
EOT

  def schedule
    Dir.mktmpdir('booking-export') do |tmpDir|
      tjpFile = File.join(tmpDir, 'bx.tjp')
      File.write(tjpFile, TJP)
      AppConfig.appName = 'taskjuggler3'
      tj = TaskJuggler.new
      assert(tj.parse([ tjpFile ]), 'Parser failed')
      assert(tj.schedule, 'Scheduler failed')
      yield tj.project, tjpFile
    end
  end

  def test_export_has_version_entries_and_summary
    schedule do |project, _|
      data = TaskJuggler::BookingExport.export(project)
      assert_equal(TaskJuggler::BookingExport::VERSION, data['version'])
      assert_equal('bx', data['project'])
      assert_equal(2, data['bookings'].length)
      assert_equal(2, data['summary']['entries'])
      assert_equal(16.0, data['summary']['hours'])
      assert_equal({ 'a' => 8.0 }, data['summary']['by_task'].slice('a'))
      assert_equal({ 'alice' => 8.0 },
                   data['summary']['by_resource'].slice('alice'))
      assert_equal(%w[task resource start end hours],
                   data['bookings'].first.keys)
    end
  end

  def test_task_and_resource_filters
    schedule do |project, _|
      byTask = TaskJuggler::BookingExport.export(project, task: 'a')
      assert_equal([ 'a' ], byTask['bookings'].map { |b| b['task'] }.uniq)
      assert_equal(8.0, byTask['summary']['hours'])
      assert_equal({ 'a' => 8.0 }, byTask['summary']['by_task'])

      byResource = TaskJuggler::BookingExport.export(project, 'resource' => 'bob')
      assert_equal([ 'bob' ],
                   byResource['bookings'].map { |b| b['resource'] }.uniq)
      assert_equal(8.0, byResource['summary']['hours'])
    end
  end

  def test_period_filter_and_empty_result
    schedule do |project, _|
      day2 = TaskJuggler::BookingExport.export(
        project, start: '2026-01-06', end: '2026-01-08')
      assert_equal([], day2['bookings'])
      assert_equal(0, day2['summary']['entries'])
      assert_equal(0.0, day2['summary']['hours'])

      disjoint = TaskJuggler::BookingExport.export(
        project, start: '2025-01-01', end: '2025-01-04')
      assert_equal([], disjoint['bookings'])
      assert_equal(0, disjoint['summary']['entries'])
    end
  end

  def test_parent_resource_filter
    schedule do |project, _|
      data = TaskJuggler::BookingExport.export(project, resource: 'team')
      assert_equal([ 'alice' ],
                   data['bookings'].map { |booking| booking['resource'] }.uniq)
      assert_equal(8.0, data['summary']['hours'])
    end
  end

  def test_non_aligned_bounds_are_clipped
    schedule do |project, _|
      data = TaskJuggler::BookingExport.export(
        project, resource: 'alice',
        start: '2026-01-05-09:30', end: '2026-01-05-10:30')
      assert_equal(1, data['bookings'].length)
      booking = data['bookings'].first
      assert_equal('2026-01-05T09:30:00+0000', booking['start'])
      assert_equal('2026-01-05T10:30:00+0000', booking['end'])
      assert_equal(1.0, booking['hours'])
    end
  end

  def test_time_objects_as_filter_values
    schedule do |project, _|
      data = TaskJuggler::BookingExport.export(
        project, start: Time.utc(2026, 1, 6), end: Time.utc(2026, 1, 8))
      assert_equal([], data['bookings'])
    end
  end

  def test_unknown_scenario_is_rejected
    schedule do |project, _|
      assert_raise(TaskJuggler::TjException) do
        TaskJuggler::BookingExport.export(project, scenario: 'no-such-scenario')
      end
    end
  end

  def test_scenario_filter
    schedule do |project, _|
      scenario = project.scenario(0).get('id')
      data = TaskJuggler::BookingExport.export(project, scenario: scenario)
      assert_equal(scenario, data['scenario'])
      assert_equal(2, data['summary']['entries'])
    end
  end

  def test_cli_export_to_stdout
    schedule do |_, tjpFile|
      bin = File.expand_path('../bin/possum', __dir__)
      out, err, status = Open3.capture3(
        RbConfig.ruby, bin, '--no-reports',
        '--booking-export', '-', tjpFile)
      assert(status.success?, "CLI failed: #{err}")
      data = JSON.parse(out)
      assert_equal(TaskJuggler::BookingExport::VERSION, data['version'])
      assert_equal(2, data['summary']['entries'])

      _, _, combined = Open3.capture3(
        RbConfig.ruby, bin, '--no-reports', '--booking-summary',
        '--booking-export', '-', tjpFile)
      assert_equal(false, combined.success?,
                   'Two JSON documents on stdout must be rejected')
    end
  end
end
