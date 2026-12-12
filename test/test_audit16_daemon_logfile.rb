#!/usr/bin/env ruby -w
# frozen_string_literal: true
# encoding: UTF-8

# = test_audit16_daemon_logfile.rb -- TaskJuggler III
#
# Regression test for audit-16: a Tj3Daemon instantiated after Tj3Client has
# been loaded must still log to tj3d.log, not tj3client.log. Tj3Client sets
# AppConfig.appName at load time; Tj3Daemon must not read that mutable global
# when building its log file name.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'

# Load order mirrors spec/support/DaemonControl.rb: Tj3Daemon first, then
# Tj3Client, so AppConfig.appName ends up as 'tj3client' on the unfixed code.
require 'taskjuggler/apps/Tj3Daemon'
require 'taskjuggler/apps/Tj3Client'

class TestAudit16DaemonLogFile < Test::Unit::TestCase
  def test_group_mixed_project_and_include_names_without_starting_daemon
    files = %w[shed.plan crew.tji /projects/old.tjp crew.planinc]
    assert_equal [[Dir.pwd, 'shed.plan', 'crew.tji'], ['/projects', 'old.tjp', 'crew.planinc']],
                 TaskJuggler::Tj3Daemon.new.send(:sortInputFiles, files)
  end

  def test_daemon_logfile_is_tj3d_not_tj3client
    app = TaskJuggler::Tj3Daemon.new
    mhi = app.instance_variable_get(:@mhi)
    assert_equal File.join(Dir.getwd, '/tj3d.log'), mhi.logFile
  end
end
