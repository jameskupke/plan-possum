#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# Tests for the opt-in team-window helper (FY28 handover P1 release
# planner). The helper only reads the schedule and calendars.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'tmpdir'
require 'timeout'

require 'taskjuggler/Tj3Config'
require 'taskjuggler/TaskJuggler'

class TestTeamWindow < Test::Unit::TestCase
  def schedule(resources)
    tjp = <<~EOT
      project tw "Team Window" 2026-01-05 +2w {
        timezone "UTC"
        workinghours mon - fri 09:00 - 17:00
        now 2026-01-05
      }
      #{resources}
      resource z "Z"
      task filler "Filler" { effort 1h allocate z }
    EOT
    Dir.mktmpdir('team-window') do |tmpDir|
      tjpFile = File.join(tmpDir, 'tw.tjp')
      File.write(tjpFile, tjp)
      AppConfig.appName = 'taskjuggler3'
      tj = TaskJuggler.new
      assert(tj.parse([ tjpFile ]), 'Parser failed')
      assert(tj.schedule, 'Scheduler failed')
      yield tj.project
    end
  end

  def test_skips_leave_and_returns_exact_window
    resources = <<~EOT
      resource a "A"
      resource b "B" { leaves annual "l1" 2026-01-05 + 1d }
    EOT
    schedule(resources) do |project|
      result = TaskJuggler::TeamWindow.find(
        project, [ project.resource('a'), project.resource('b') ],
        '2026-01-05', '2026-01-09', 8)
      assert_equal(true, result['feasible'])
      assert_equal('2026-01-06T09:00:00+0000', result['windows'].first['start'])
      assert_equal('2026-01-06T17:00:00+0000', result['windows'].first['end'])
    end
  end

  def test_sequence_of_teams
    resources = <<~EOT
      resource a "A"
      resource b "B"
    EOT
    schedule(resources) do |project|
      result = TaskJuggler::TeamWindow.find(
        project, [], '2026-01-05', '2026-01-09', 0,
        sequence: [ { team: [ project.resource('a') ], duration: 4 },
                    { team: [ project.resource('b') ], duration: 4 } ])
      assert_equal(true, result['feasible'])
      assert_equal('2026-01-05T09:00:00+0000', result['windows'].first['start'])
      assert_equal('2026-01-05T17:00:00+0000', result['windows'].first['end'])
    end
  end

  def test_penalty_orders_windows
    resources = <<~EOT
      resource a "A"
    EOT
    schedule(resources) do |project|
      penalty = lambda do |startDate, _|
        startDate.day == 5 ? 10 : 0
      end
      result = TaskJuggler::TeamWindow.find(
        project, [ project.resource('a') ],
        '2026-01-05', '2026-01-09', 8, penalty: penalty)
      assert_equal(true, result['feasible'])
      assert_equal('2026-01-06T09:00:00+0000', result['windows'].first['start'])
    end
  end

  def test_no_fit
    resources = <<~EOT
      resource a "A"
    EOT
    schedule(resources) do |project|
      result = TaskJuggler::TeamWindow.find(
        project, [ project.resource('a') ],
        '2026-01-05', '2026-01-09', 100)
      assert_equal(false, result['feasible'])
      assert_equal([], result['windows'])
      assert_not_nil(result['reason'])
    end
  end

  def test_zero_duration_and_empty_sequence_terminate
    resources = <<~EOT
      resource a "A"
    EOT
    schedule(resources) do |project|
      Timeout.timeout(5) do
        zero = TaskJuggler::TeamWindow.find(
          project, [ project.resource('a') ], '2026-01-05', '2026-01-09', 0)
        assert_equal(false, zero['feasible'])
        empty = TaskJuggler::TeamWindow.find(
          project, [], '2026-01-05', '2026-01-09', 8, sequence: [])
        assert_equal(false, empty['feasible'])
      end
    end
  end

  def test_time_input
    resources = <<~EOT
      resource a "A"
    EOT
    schedule(resources) do |project|
      result = TaskJuggler::TeamWindow.find(
        project, [ project.resource('a') ],
        Time.new(2026, 1, 5), Time.new(2026, 1, 9), 8)
      assert_equal(true, result['feasible'])
    end
  end

  def test_tentative_limit_usage
    resources = <<~EOT
      resource a "A" { limits { dailymax 4h } }
    EOT
    schedule(resources) do |project|
      result = TaskJuggler::TeamWindow.find(
        project, [ project.resource('a') ], '2026-01-05', '2026-01-06', 8)
      assert_equal(false, result['feasible'],
                   'An 8 h window must not fit a 4 h daily limit')
    end
  end

  def test_penalty_searches_overlapping_starts
    resources = <<~EOT
      resource a "A"
      task busy "Busy" { effort 3h allocate a booking a 2026-01-05-14:00 + 3h }
    EOT
    schedule(resources) do |project|
      penalty = lambda do |startTime, _|
        startTime.hour == 9 ? 100 : 0
      end
      result = TaskJuggler::TeamWindow.find(
        project, [ project.resource('a') ],
        '2026-01-05', '2026-01-06', 4, penalty: penalty)
      assert_equal(true, result['feasible'])
      assert_equal('2026-01-05T10:00:00+0000',
                   result['windows'].first['start'])
    end
  end

  def test_zero_limit_still_reports_feasible
    resources = <<~EOT
      resource a "A"
    EOT
    schedule(resources) do |project|
      result = TaskJuggler::TeamWindow.find(
        project, [ project.resource('a') ], '2026-01-05', '2026-01-09', 8,
        limit: 0)
      assert_equal(true, result['feasible'])
      assert_equal([], result['windows'])
    end
  end
end
