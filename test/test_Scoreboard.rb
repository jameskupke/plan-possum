#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# Regression tests for the FY28 handover findings B5 and B6 in Scoreboard.
# B5: an interval starting at slot 0 lost its first slot because 0 was used as
# both 'unset' and a valid start index. B6: the opt-in index clamping read an
# undefined variable and raised NameError for every index.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'

require 'taskjuggler/Scoreboard'
require 'taskjuggler/TjTime'
require 'taskjuggler/Interval'

class TestScoreboard < Test::Unit::TestCase
  RESOLUTION = 15 * 60
  START = TaskJuggler::TjTime.new(Time.utc(2026, 1, 5, 9).to_i)

  def setup
    # Two hours, 9 slots (0..8), slot 8 starts exactly at the project end.
    @sb = TaskJuggler::Scoreboard.new(START, START + 2 * 60 * 60, RESOLUTION)
  end

  def full_interval
    TaskJuggler::Interval.new(START, START + 2 * 60 * 60)
  end

  def intervals(min_duration)
    @sb.collectIntervals(full_interval, min_duration) { |value| value }
  end

  def mark(slots)
    slots.each { |idx| @sb[idx] = true }
  end

  # B6: clamped indices are forced into the project range, including the end.
  def test_idx_to_date_clamped
    { -1 => 0, 0 => 0, 2 => 1800, 8 => 7200, 9 => 7200 }.each do |idx, offset|
      assert_equal(START + offset, @sb.idxToDate(idx, true), "Index #{idx}")
    end
  end

  # B6: strict mode keeps rejecting out-of-range indices.
  def test_idx_to_date_strict
    assert_raise(RuntimeError) { @sb.idxToDate(-1) }
    assert_raise(RuntimeError) { @sb.idxToDate(9) }
    assert_equal(START + 1800, @sb.idxToDate(2))
  end

  # B6: the project end must survive the date -> index -> date round trip.
  def test_project_end_round_trip
    idx = @sb.dateToIdx(@sb.endDate)
    assert_equal(@sb.endDate, @sb.idxToDate(idx))
    assert_equal(@sb.endDate, @sb.idxToDate(idx, true))
  end

  # B5: a run that starts at slot 0 keeps slot 0 as its start.
  def test_interval_starting_at_slot_zero
    mark(0..3)
    list = intervals(60 * 60)
    assert_equal(1, list.length)
    assert_equal(START, list[0].start)
    assert_equal(START + 60 * 60, list[0].end)
  end

  # B5: a single matching slot at index 0 is a valid one-slot run.
  def test_single_slot_at_zero
    mark([ 0 ])
    list = intervals(RESOLUTION)
    assert_equal(1, list.length)
    assert_equal(START, list[0].start)
    assert_equal(START + RESOLUTION, list[0].end)
  end

  # B5: separated runs stay separate and keep their own starts.
  def test_separated_runs
    mark(0..1)
    mark(3..5)
    list = intervals(RESOLUTION)
    assert_equal(2, list.length)
    assert_equal([ START, START + 3 * RESOLUTION ],
                 list.map { |iv| iv.start })
    assert_equal([ START + 2 * RESOLUTION, START + 6 * RESOLUTION ],
                 list.map { |iv| iv.end })
  end

  # B5: a run starting before the query is clipped to the query start.
  def test_nonzero_query_start_clips_run
    mark(1..4)
    iv = TaskJuggler::Interval.new(START + 2 * RESOLUTION,
                                   START + 2 * 60 * 60)
    list = @sb.collectIntervals(iv, RESOLUTION) { |value| value }
    assert_equal(1, list.length)
    assert_equal(START + 2 * RESOLUTION, list[0].start)
    assert_equal(START + 5 * RESOLUTION, list[0].end)
  end

  # B5: a run longer than the query is clipped to the query end.
  def test_run_clipped_to_query_end
    mark(0..7)
    iv = TaskJuggler::Interval.new(START + 2 * RESOLUTION,
                                   START + 5 * RESOLUTION)
    list = @sb.collectIntervals(iv, RESOLUTION) { |value| value }
    assert_equal(1, list.length)
    assert_equal(START + 2 * RESOLUTION, list[0].start)
    assert_equal(START + 5 * RESOLUTION, list[0].end)
  end

  # B5: a run reaching the last scoreboard slot ends at the project end.
  def test_run_ending_at_project_boundary
    mark(0..8)
    list = intervals(RESOLUTION)
    assert_equal(1, list.length)
    assert_equal(START, list[0].start)
    assert_equal(START + 2 * 60 * 60, list[0].end)
  end

  # B5: runs clipped away by the query must not become zero-length intervals.
  def test_runs_outside_query_are_dropped
    mark(0..1)
    mark(5..6)
    iv = TaskJuggler::Interval.new(START + 2 * RESOLUTION,
                                   START + 5 * RESOLUTION)
    list = @sb.collectIntervals(iv, RESOLUTION) { |value| value }
    assert_equal([], list)
  end

  # B5: the slot at the project end is a sentinel, not a real slot.
  def test_sentinel_slot_is_not_reported
    mark([ 7 ])
    mark([ @sb.size - 1 ])
    list = intervals(RESOLUTION)
    assert_equal(1, list.length)
    assert_equal(START + 7 * RESOLUTION, list[0].start)
    assert_equal(START + 8 * RESOLUTION, list[0].end)
  end

  # B6: a project span that is not a multiple of the resolution still clamps
  # to the project end and stays monotonic.
  def test_clamp_with_unaligned_project_end
    sb = TaskJuggler::Scoreboard.new(START, START + 7500, RESOLUTION)
    assert_equal(sb.endDate, sb.idxToDate(sb.size - 1, true))
    assert_equal(sb.endDate, sb.idxToDate(sb.size, true))
    assert_operator(sb.idxToDate(sb.size - 2, true), :<=, sb.endDate)
  end

  # B5: runs shorter than the minimum are still dropped.
  def test_short_run_is_dropped
    mark(0..1)
    assert_equal([], intervals(60 * 60))
  end
end
