#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# = test_issue289_purge_scenario_cost.rb -- The TaskJuggler III Project Management Software
#
# Copyright (c) 2006 - 2025
#               by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of version 2 of the GNU General Public License as
# published by the Free Software Foundation.
#
# Regression test for issue #289: `purge allocate` in a nested task only
# reset the allocation in the first scenario. Derived scenarios kept the
# inherited allocation, so a duration task got resources booked (and costs
# charged) in those scenarios even though it must have none.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'fileutils'
require 'tmpdir'

require 'taskjuggler/Tj3Config'
require 'taskjuggler/TaskJuggler'

class TestIssue289PurgeScenarioCost < Test::Unit::TestCase
  TJP = <<'EOT'
project I144 "Testproject" 2024-02-14 + 20m {
	timezone "Europe/Paris"
	timeformat "%Y-%m-%d"
	numberformat "-" "" "." "," 1
	currencyformat "-" "" "." "," 1
	currency "EUR"
	scenario plan "Plan"
	{
		scenario delayed "Delayed"
	}
}
account costs "Costs"
account rev "Revenue"
resource test "Testing" {
	rate 640
}
task myTask "Meaningful Thing" {
	allocate test
	chargeset costs
	task passingTask "Just some time to pass" {
		duration 3w
		purge allocate
	}
	task someotherthinggoingon "Some other" {
		delayed:limits{dailymax 4h}
		effort 2w
	}
}
balance costs rev
navigator navbar {
  hidereport @none
}
textreport test "test" {
  header -8<-
    == Accounting Software Project ==
    <[navigator id="navbar"]>
  ->8-
  footer "----"
	scenarios plan, delayed
	taskreport overview "Ueberblick" {
		columns bsi { title 'WBS' }, name, start, end, cost, effort
		timeformat "%a %Y-%m-%d"
		hideresource @all
		loadunit days
		caption 'All effort values are in man days.'
		sorttasks tree
		formats html
	}
}
EOT

  def test_purged_task_has_no_cost_in_derived_scenario
    Dir.mktmpdir('issue289') do |tmpDir|
      tjp = File.join(tmpDir, 'i144.tjp')
      File.write(tjp, TJP)

      ENV['TZ'] = 'Europe/Paris'
      AppConfig.appName = 'taskjuggler3'
      tj = TaskJuggler.new
      assert(tj.parse([ tjp ]), 'Parser failed')
      assert(tj.schedule, 'Scheduler failed')
      tj.generateReports(tmpDir)

      htmlFiles = Dir.glob(File.join(tmpDir, '*.html'))
      assert_equal(1, htmlFiles.length, 'Expected one generated report')
      costs = parseCosts(File.read(htmlFiles[0]))

      # The passingTask must not book any resources in any scenario, so its
      # cost must be 0 in both. Before the fix, the delayed scenario showed
      # 4.800,0 (60 booked hours at 640/day).
      assert_equal('0,0', costs['plan'],
                   'passingTask cost in plan scenario must be 0')
      assert_equal('0,0', costs['delayed'],
                   'passingTask cost in delayed scenario must be 0')
    end
  end

  private

  # Return the cost cell of the passingTask row for each scenario. Each leaf
  # task spans one table row per scenario; the row that mentions the task
  # name holds the first scenario, the following row the second one.
  def parseCosts(html)
    rows = html.split('<tr class="tabline"')
    labels = rows.map do |row|
      row.scan(/tj_table_cell_label"[^>]*>([^<]*)</).flatten
    end
    idx = labels.index { |l| l.include?('Just some time to pass') }
    flunk('passingTask row not found in report') unless idx
    # Columns: bsi, name, start, end, cost, effort
    { 'plan' => labels[idx][4], 'delayed' => labels[idx + 1][2] }
  end
end
