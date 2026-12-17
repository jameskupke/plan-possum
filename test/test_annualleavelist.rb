#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# Regression tests for the FY28 handover finding B4: annualleavelist silently
# dropped short absences because it asked the scoreboard for intervals of at
# least one hour. The numeric annualleave total was correct, the list was not.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'tmpdir'
require 'open3'
require 'rbconfig'

require 'taskjuggler/Tj3Config'
require 'taskjuggler/TaskJuggler'
require 'taskjuggler/Query'

class TestAnnualLeaveList < Test::Unit::TestCase
  def project_source(resolution, durations)
    leaves = durations.each_with_index.map do |minutes, i|
      "annual 2026-01-0#{i + 5}-09:00 +#{minutes}min"
    end.join(",\n         ")
    <<~EOT
      project leave "Leave" 2026-01-05 +2w {
        timezone "UTC"
        timingresolution #{resolution}min
        now 2026-01-05
        workinghours mon - fri 09:00 - 17:00
      }
      resource worker "Worker" {
        leaves #{leaves}
      }
      task dummy "Dummy"
    EOT
  end

  def schedule(source)
    Dir.mktmpdir('leave') do |tmpDir|
      tjpFile = File.join(tmpDir, 'leave.tjp')
      File.write(tjpFile, source)
      AppConfig.appName = 'taskjuggler3'
      tj = TaskJuggler.new
      assert(tj.parse([ tjpFile ]), 'Parser failed')
      assert(tj.schedule, 'Scheduler failed')
      yield tj.project, tjpFile
    end
  end

  def leave_list(project, start_date = project['start'],
                 end_date = project['end'])
    query = TaskJuggler::Query.new(
      'project' => project,
      'start' => start_date,
      'end' => end_date,
      'numberFormat' => project['numberFormat'])
    project.resource('worker').query_annualleavelist(0, query)
    query.to_s
  end

  # All five absences must be listed, in order, and a 15 minute absence must
  # not be rendered as 0.0 of a working day.
  def test_short_absences_are_listed
    schedule(project_source(15, [ 15, 30, 45, 60, 120 ])) do |project, _|
      list = leave_list(project)
      items = list.split(', ')
      assert_equal(5, items.length, list)
      %w[2026-01-05 2026-01-06 2026-01-07 2026-01-08 2026-01-09].each_with_index do |day, i|
        assert(items[i].start_with?(day), "Item #{i}: #{list}")
      end
      assert_match(/2026-01-05 \(0\.0\d*[1-9]\)/, list,
                   '15min of an 8h day must not render as 0.0')
    end
  end

  # The same five absences at coarser resolutions with aligned inputs.
  def test_aligned_resolutions
    { 5 => [ 5, 10, 15, 20, 30 ],
      10 => [ 10, 20, 30, 40, 60 ],
      15 => [ 15, 30, 45, 60, 120 ],
      20 => [ 20, 40, 60, 80, 100 ],
      30 => [ 30, 60, 90, 120, 150 ],
      60 => [ 60, 120, 180, 240, 300 ] }.each do |resolution, durations|
      schedule(project_source(resolution, durations)) do |project, _|
        list = leave_list(project)
        assert_equal(5, list.split(', ').length,
                     "#{resolution}min: #{list}")
        assert_not_match(/\(0\.0\)/, list, "#{resolution}min: #{list}")
      end
    end
  end

  # Two absences with a gap on the same day stay two entries.
  def test_distinct_gaps_within_one_day
    source = <<~EOT
      project leave "Leave" 2026-01-05 +1w {
        timezone "UTC"
        timingresolution 15min
        now 2026-01-05
        workinghours mon - fri 09:00 - 18:00
      }
      resource worker "Worker" {
        leaves annual 2026-01-05-09:00 +15min,
               annual 2026-01-05-10:00 +30min
      }
      task dummy "Dummy"
    EOT
    schedule(source) do |project, _|
      list = leave_list(project)
      assert_equal(2, list.split(', ').length, list)
      assert_equal(2, list.scan(/2026-01-05 \(0\.\d*[1-9]\)/).length,
                   "Both entries must be non-zero: #{list}")
    end
  end

  # Leaves just outside the report window must not leak in as zero-length
  # entries at the window boundaries.
  def test_report_window_excludes_adjacent_leaves
    source = <<~EOT
      project leave "Leave" 2026-01-05 +1w {
        timezone "UTC"
        timingresolution 15min
        now 2026-01-05
        workinghours mon - fri 09:00 - 17:00
      }
      resource worker "Worker" {
        leaves annual 2026-01-05-09:00 +15min,
               annual 2026-01-06-09:00 +30min,
               annual 2026-01-07-09:00 +15min
      }
      task dummy "Dummy"
    EOT
    schedule(source) do |project, _|
      list = leave_list(project,
                        TaskJuggler::TjTime.new('2026-01-05-09:15'),
                        TaskJuggler::TjTime.new('2026-01-07-09:00'))
      assert_equal(1, list.split(', ').length, list)
      assert_match(/2026-01-06/, list)
      assert_not_match(/2026-01-05|2026-01-07/, list)
      assert_not_match(/\(0\.0\)/, list)
    end
  end

  # A leave starting at the very first project slot is listed once.
  def test_leave_at_project_slot_zero
    source = <<~EOT
      project leave "Leave" 2026-01-05-09:00 +1w {
        timezone "UTC"
        timingresolution 15min
        now 2026-01-05-09:00
        workinghours mon - fri 09:00 - 17:00
      }
      resource worker "Worker" {
        leaves annual 2026-01-05-09:00 +15min
      }
      task dummy "Dummy"
    EOT
    schedule(source) do |project, _|
      list = leave_list(project)
      assert_equal(1, list.split(', ').length, list)
      assert_match(/2026-01-05 \(0\.0\d*[1-9]\)/, list)
    end
  end

  # HTML and CSV reports both carry the complete list.
  def test_html_and_csv_reports
    source = project_source(15, [ 15, 30, 45, 60, 120 ]) + <<~EOT
      resourcereport "htmllist" {
        formats html
        columns annualleavelist
      }
      resourcereport "csvlist" {
        formats csv
        columns annualleavelist
      }
    EOT
    schedule(source) do |_, tjpFile|
      Dir.mktmpdir('leave-reports') do |outDir|
        bin = File.expand_path('../bin/possum', __dir__)
        _out, err, status = Open3.capture3(
          RbConfig.ruby, bin, '--output-dir', outDir, tjpFile)
        assert(status.success?, "CLI failed: #{err}")
        html = File.read(File.join(outDir, 'htmllist.html'))
        csv = File.read(File.join(outDir, 'csvlist.csv'))
        [ html, csv ].each do |output|
          assert_not_match(/\(0\.0\)/, output,
                           'A real absence must not render as 0.0')
          assert_match(/2026-01-05 \(0\.0\d*[1-9]\)/, output)
          (5..9).each do |day|
            date = format('2026-01-%02d', day)
            assert_match(/#{date}/, output, "Missing #{date}")
          end
        end
      end
    end
  end
end
