#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# Regression test for the FY28 handover finding D3: 'freework' ignores the
# resource's upper allocation limits, so a resource whose weekly limit is
# already used still reports a full week of free work. Keep 'freework' as-is
# for compatibility and provide a separately named limit-aware column.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'tmpdir'

require 'taskjuggler/Tj3Config'
require 'taskjuggler/TaskJuggler'

class TestLimitAwareFreeWork < Test::Unit::TestCase
  TJP = <<'EOT'
project d3 "D3" 2026-01-05 +1w {
  timezone "UTC"
  workinghours mon - fri 09:00 - 17:00
  now 2026-01-05
}
resource capped "Capped" { limits { weeklymax 8h } }
resource normal "Normal"
task load "Load" { effort 8h allocate capped }
resourcereport "limits" {
  formats csv
  loadunit hours
  period 2026-01-05 - 2026-01-12
  columns name, effort, freework, workablefreework
}
EOT

  def generate_report
    Dir.mktmpdir('d3') do |tmpDir|
      tjpFile = File.join(tmpDir, 'd3.tjp')
      File.write(tjpFile, TJP)
      AppConfig.appName = 'taskjuggler3'
      tj = TaskJuggler.new
      assert(tj.parse([ tjpFile ]), 'Parser failed')
      assert(tj.schedule, 'Scheduler failed')
      assert(tj.generateReports(tmpDir), 'Report generation failed')
      rows = read_csv(File.join(tmpDir, 'limits.csv'))
      header = rows.shift.map(&:strip)
      rows.map { |row| [ header, row.map(&:strip) ].transpose.to_h }
    end
  end

  def read_csv(file)
    File.readlines(file, chomp: true).reject(&:empty?).map do |line|
      line.split(';', -1).map { |value| value.strip.sub(/\A"/, '').sub(/"\z/, '') }
    end
  end

  def test_limit_aware_free_work_column
    rows = generate_report
    capped = rows.find { |row| row['Name'] == 'Capped' }
    normal = rows.find { |row| row['Name'] == 'Normal' }

    assert_equal('8.0', capped['Effort'])
    # Legacy value stays unchanged: 32 h of free slots remain in the week.
    assert_equal('32.0', capped['Free Work'])
    # The weekly limit is already used, so none of those slots is workable.
    assert_equal('0.0', capped['Workable Free Work'])

    assert_equal('40.0', normal['Free Work'])
    assert_equal('40.0', normal['Workable Free Work'])
  end

  def run_tjp(tjp)
    Dir.mktmpdir('d3') do |tmpDir|
      tjpFile = File.join(tmpDir, 'd3.tjp')
      File.write(tjpFile, tjp)
      AppConfig.appName = 'taskjuggler3'
      tj = TaskJuggler.new
      assert(tj.parse([ tjpFile ]), 'Parser failed')
      assert(tj.schedule, 'Scheduler failed')
      assert(tj.generateReports(tmpDir), 'Report generation failed')
      yield tmpDir
    end
  end

  def workable(tmpDir, name)
    rows = read_csv(File.join(tmpDir, 'limits.csv'))
    header = rows.shift.map(&:strip)
    row = rows.find { |values| values.first.strip == name }
    header.zip(row.map(&:strip)).to_h['Workable Free Work']
  end

  def base(tasks, limits = '')
    <<~EOT
      project d3 "D3" 2026-01-05 +1w {
        timezone "UTC"
        workinghours mon - fri 09:00 - 17:00
        now 2026-01-05
      }
      resource capped "Capped" { limits { #{limits} } }
      resource other "Other"
      #{tasks}
      task idle "Idle" { effort 1h allocate other }
      resourcereport "limits" {
        formats csv
        loadunit hours
        period 2026-01-05 - 2026-01-12
        columns name, effort, freework, workablefreework
      }
    EOT
  end

  def test_later_booking_in_same_limit_period
    tjp = base('task load "Load" { effort 8h allocate capped ' +
               'booking capped 2026-01-06-09:00 + 8h }', 'weeklymax 8h')
    run_tjp(tjp) do |dir|
      # Monday is free, but Tuesday's booking already consumes the week.
      assert_equal('0.0', workable(dir, 'Capped'))
    end
  end

  def test_report_period_narrower_than_limit_period
    tjp = base('task load "Load" { effort 8h allocate capped ' +
               'booking capped 2026-01-05-09:00 + 8h }', 'weeklymax 8h').
          sub('period 2026-01-05 - 2026-01-12',
              'period 2026-01-06 - 2026-01-09')
    run_tjp(tjp) do |dir|
      assert_equal('0.0', workable(dir, 'Capped'))
    end
  end

  def test_multiple_upper_limits
    tjp = base('', 'dailymax 4h weeklymax 8h')
    run_tjp(tjp) do |dir|
      # Four hours per day, but only eight hours in the whole week.
      assert_equal('8.0', workable(dir, 'Capped'))
    end
  end
end
