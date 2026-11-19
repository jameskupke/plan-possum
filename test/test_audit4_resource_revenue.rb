#!/usr/bin/env ruby -w
# frozen_string_literal: true
# encoding: UTF-8
#
# = test_audit4_resource_revenue.rb -- The TaskJuggler III Project Management Software
#
# Copyright (c) 2006 - 2025
#               by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of version 2 of the GNU General Public License as
# published by the Free Software Foundation.
#
# Regression test for audit-4: in a resourcereport revenue column, a parent
# resource must show the aggregated revenue of its whole subtree, not just its
# own (rate-0) turnover. This is the revenue sibling of issue #207's cost fix:
# ResourceScenario#query_revenue must pass includeKids=true to turnover, exactly
# like query_cost does. Covers a 3-level tree (revenue in a grandchild) and a
# 2-level tree (revenue in a direct leaf child).

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'tmpdir'

require 'taskjuggler/Tj3Config'
require 'taskjuggler/TaskJuggler'

class TestAudit4ResourceRevenue < Test::Unit::TestCase
  # 3-level resource tree; the revenue sits in grandchild R3.
  TJP_NESTED = <<'EOT'
project "Audit 4 revenue" 2017-03-01 +1m

account PC "Project Costs" { aggregate resources }
account PI "Project Income" { aggregate resources }
balance PC PI

resource R1 "R1" {
  chargeset PI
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
  columns name, revenue
}
EOT

  # 2-level resource tree; the revenue sits in direct leaf child L.
  TJP_FLAT = <<'EOT'
project "Audit 4 flat" 2017-03-01 +1m

account PC "Project Costs" { aggregate resources }
account PI "Project Income" { aggregate resources }
balance PC PI

resource P "P" {
  chargeset PI
  resource L "L" { rate 1 }
}

task T1 "T1" {
  allocate P
  duration 2d
}

resourcereport rr "resrep" {
  formats html
  columns name, revenue
}
EOT

  def test_nested_resource_revenue_aggregates_subtree
    assertRevenue(TJP_NESTED,
                  { 'R1' => '2,00', 'R2' => '2,00', 'R3' => '2,00' })
  end

  def test_flat_resource_revenue_aggregates_leaf_child
    assertRevenue(TJP_FLAT, { 'P' => '2,00', 'L' => '2,00' })
  end

  private

  def assertRevenue(tjp, expected)
    Dir.mktmpdir('audit4') do |tmpDir|
      file = File.join(tmpDir, 'audit4.tjp')
      File.write(file, tjp)

      ENV['TZ'] = 'Europe/Berlin'
      AppConfig.appName = 'taskjuggler3'
      tj = TaskJuggler.new
      assert(tj.parse([ file ]), 'Parser failed')
      assert(tj.schedule, 'Scheduler failed')
      tj.generateReports(tmpDir)

      revenue = parseRevenue(File.read(File.join(tmpDir, 'resrep.html')))
      assert_equal(expected, revenue)
    end
  end

  # Map resource name -> revenue column text for each report row.
  def parseRevenue(html)
    revenue = {}
    html.split('<tr class="tabline"').each do |row|
      labels = row.scan(/tj_table_cell_label"[^>]*>([^<]*)</).flatten
      revenue[labels[0]] = labels[1] if labels.size >= 2 && labels[0] != 'Name'
    end
    revenue
  end
end
