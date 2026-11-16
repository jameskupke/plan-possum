#!/usr/bin/env ruby -w
# frozen_string_literal: true
# encoding: UTF-8
#
# = test_issue207_resource_cost.rb -- The TaskJuggler III Project Management Software
#
# Copyright (c) 2006 - 2025
#               by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of version 2 of the GNU General Public License as
# published by the Free Software Foundation.
#
# Regression test for issue #207: in a resourcereport cost column, a parent
# resource must show the aggregated cost of its whole subtree, not just its
# direct (non-container) children.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'fileutils'
require 'tmpdir'

require 'taskjuggler/Tj3Config'
require 'taskjuggler/TaskJuggler'

class TestIssue207ResourceCost < Test::Unit::TestCase
  TJP = <<'EOT'
project "My project" 2017-03-01 +1m

account PC "Project Costs" { aggregate resources }
account PI "Project Income"
balance PC PI

resource R1 "R1" {
  chargeset PC
  resource R2 "R2" {
    resource R3 "R3" { rate 1 }
  }
}

task T1 "T1" {
  allocate R1
  duration 2d
}

resourcereport rr "resrep" {
  formats html
  columns name, cost
}
EOT

  def test_parent_resource_cost_aggregates_subtree
    Dir.mktmpdir('issue207') do |tmpDir|
      tjp = File.join(tmpDir, 'issue207.tjp')
      File.write(tjp, TJP)

      ENV['TZ'] = 'Europe/Berlin'
      AppConfig.appName = 'taskjuggler3'
      tj = TaskJuggler.new
      assert(tj.parse([ tjp ]), 'Parser failed')
      assert(tj.schedule, 'Scheduler failed')
      tj.generateReports(tmpDir)

      costs = parseCosts(File.read(File.join(tmpDir, 'resrep.html')))
      assert_equal({ 'R1' => '2,00', 'R2' => '2,00', 'R3' => '2,00' }, costs)
    end
  end

  private

  # Map resource name -> cost column text for each report row.
  def parseCosts(html)
    costs = {}
    html.split('<tr class="tabline"').each do |row|
      labels = row.scan(/tj_table_cell_label"[^>]*>([^<]*)</).flatten
      costs[labels[0]] = labels[1] if labels.size >= 2 && labels[0] != 'Name'
    end
    costs
  end
end
