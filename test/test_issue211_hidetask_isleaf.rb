#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# = test_issue211_hidetask_isleaf.rb -- The TaskJuggler III Project Management Software
#
# Copyright (c) 2006 - 2026
#               by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of version 2 of the GNU General Public License as
# published by the Free Software Foundation.
#
# Regression test for issue #211: `hidetask ~isleaf()` must hide container
# tasks, but the tree-mode parent re-add in standardFilterOps resurrected
# every container that the hide expression had just removed, so containers
# stayed visible whenever they had a visible child.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'fileutils'
require 'tmpdir'

require 'taskjuggler/Tj3Config'
require 'taskjuggler/TaskJuggler'

class TestIssue211HidetaskIsleaf < Test::Unit::TestCase
  TJP = <<'EOT'
project Issue211 "Issue 211" "1.0" 2026-01-05 +2w {
  timeformat "%Y-%m-%d"
}
resource dev "Dev"
task container "ContainerTask" {
  task leaf "LeafTask" {
    effort 4d
    allocate dev
  }
}
taskreport negated "Neg" {
  columns bsi, name
  hidetask ~isleaf()
  formats html
}
taskreport positive "Pos" {
  columns bsi, name
  hidetask isleaf()
  formats html
}
EOT

  def generate_reports
    Dir.mktmpdir('issue211') do |tmpDir|
      tjp = File.join(tmpDir, 'issue211.tjp')
      File.write(tjp, TJP)
      AppConfig.appName = 'taskjuggler3'
      tj = TaskJuggler.new
      assert(tj.parse([ tjp ]), 'Parser failed')
      assert(tj.schedule, 'Scheduler failed')
      tj.generateReports(tmpDir)
      yield File.read(File.join(tmpDir, 'Neg.html')),
            File.read(File.join(tmpDir, 'Pos.html'))
    end
  end

  def test_negated_isleaf_hides_containers
    generate_reports do |neg, _pos|
      # The container row must be hidden, the leaf row must remain.
      assert(neg.include?('LeafTask'), 'LeafTask must be listed')
      refute(neg.include?('ContainerTask'),
             'ContainerTask must be hidden by hidetask ~isleaf()')
    end
  end

  def test_positive_isleaf_hides_leaves
    generate_reports do |_neg, pos|
      # This already worked before the fix and must keep working.
      assert(pos.include?('ContainerTask'), 'ContainerTask must be listed')
      refute(pos.include?('LeafTask'),
             'LeafTask must be hidden by hidetask isleaf()')
    end
  end
end
