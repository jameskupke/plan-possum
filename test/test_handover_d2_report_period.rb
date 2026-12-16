#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# Regression test for the FY28 handover finding D2: a report period that is
# explicitly set to the project bounds was treated as if it had not been set,
# so the weekly column auto-fit could add weeks outside the requested period.
# Explicit bounds must be honoured; auto-fit is only for unspecified bounds.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'tmpdir'

require 'taskjuggler/Tj3Config'
require 'taskjuggler/TaskJuggler'

class TestReportPeriodBounds < Test::Unit::TestCase
  TJP = <<'EOT'
project d2 "D2" 2027-01-04 - 2027-04-26 {
  timezone "UTC"
  workinghours mon - fri 09:00 - 17:00
  now 2027-01-04
}
resource a "Alpha"
task t "Work" { effort 8h allocate a }
resourcereport "auto" {
  formats csv
  loadunit hours
  hidetask 0
  period 2027-01-04 - 2027-04-26
  columns name, effort, weekly
}
resourcereport "explicit" {
  formats csv
  loadunit hours
  hidetask 0
  columns name, effort, weekly { period 2027-01-04 - 2027-04-26 }
}
textreport "outer" {
  formats html
  period 2027-02-01 - 2027-03-01
  resourcereport "inner" {
    formats csv
    loadunit hours
    hidetask 0
    columns name, effort, weekly
  }
}
EOT

  def generate_reports
    Dir.mktmpdir('d2') do |tmpDir|
      tjpFile = File.join(tmpDir, 'd2.tjp')
      File.write(tjpFile, TJP)
      AppConfig.appName = 'taskjuggler3'
      tj = TaskJuggler.new
      assert(tj.parse([ tjpFile ]), 'Parser failed')
      assert(tj.schedule, 'Scheduler failed')
      assert(tj.generateReports(tmpDir), 'Report generation failed')
      yield tmpDir
    end
  end

  def weekly_headings(file)
    header = read_csv(file).first
    # name, effort, then one cell per week
    header.drop(2)
  end

  def read_csv(file)
    File.readlines(file, chomp: true).reject(&:empty?).map do |line|
      line.split(';', -1).map { |value| value.strip.sub(/\A"/, '').sub(/"\z/, '') }
    end
  end

  def test_explicit_project_bounds_are_not_auto_fitted
    generate_reports do |dir|
      auto = weekly_headings(File.join(dir, 'auto.csv'))
      explicit = weekly_headings(File.join(dir, 'explicit.csv'))

      assert_equal(explicit, auto,
                   'A report period equal to the project bounds must behave ' +
                   'like an explicitly requested weekly period')
      assert_equal('2027-01-04', auto.first)
      assert_equal(16, auto.length)
    end
  end

  def test_nested_report_inherits_the_parent_period
    generate_reports do |dir|
      inner = weekly_headings(File.join(dir, 'inner.csv'))
      assert_equal('2027-02-01', inner.first,
                   'A nested report must not auto-fit outside the period ' +
                   'provided by its enclosing report')
      assert_equal(4, inner.length)
    end
  end
end
