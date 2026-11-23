#!/usr/bin/env ruby -w
# frozen_string_literal: true
# encoding: UTF-8
#
# = test_Daemon.rb -- The TaskJuggler III Project Management Software
#
# Copyright (c) 2006, 2007, 2008, 2009, 2010, 2011, 2012, 2013, 2014
#               by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of version 2 of the GNU General Public License as
# published by the Free Software Foundation.
#

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'tmpdir'

require 'taskjuggler/daemon/Daemon'

class TestDaemon < Test::Unit::TestCase

  # Daemon#start double-forks and kills the intermediate processes with
  # Kernel#exit!, so it must run in a forked child to protect the test
  # suite. The detached grand child writes a marker file after start()
  # has returned; a crash during daemonization is reported via a second
  # file so the failure shows up immediately instead of as a timeout.
  def test_start_daemonize_completes
    Dir.mktmpdir('tj3d-test') do |dir|
      ok_file = File.join(dir, 'ok')
      err_file = File.join(dir, 'err')
      pid_file = File.join(dir, 'daemon.pid')

      child = fork do
        begin
          daemon = TaskJuggler::Daemon.new
          daemon.daemonize = true
          daemon.pidFile = pid_file
          daemon.start
          File.write(ok_file, 'ok')
        rescue Object => e
          File.write(err_file, "#{e.class}: #{e.message}\n" +
                               e.backtrace.join("\n"))
        ensure
          exit! 0
        end
      end
      Process.detach(child)

      status = nil
      100.times do
        if File.exist?(ok_file)
          status = :ok
          break
        elsif File.exist?(err_file)
          status = :error
          break
        end
        sleep 0.1
      end

      assert_equal(:ok, status, <<~MSG)
        Daemon#start did not complete successfully.
        #{status == :error ? File.read(err_file) : 'Timed out waiting for the daemonized child.'}
      MSG
      assert(File.exist?(pid_file), 'PID file was not created')
      assert_match(/\A\d+\z/, File.read(pid_file).strip,
                   'PID file does not contain a PID')
    end
  end

  # Foreground stop with an rc-configured pidFile must not warn
  # cannot_delete_pidfile: start() never creates the file in that mode.
  def test_stop_foreground_no_spurious_pidfile_warning
    mhi = TaskJuggler::MessageHandlerInstance.instance
    mhi.clear
    daemon = TaskJuggler::Daemon.new
    daemon.daemonize = false
    daemon.pidFile = File.join(Dir.tmpdir,
                              "tj3d-audit18-#{Process.pid}.pid")
    daemon.stop
    assert(mhi.messages.none? { |msg| msg.id == 'cannot_delete_pidfile' },
           "spurious cannot_delete_pidfile on foreground stop")
    assert(mhi.messages.none? { |msg| msg.message.to_s.include?('Cannote') },
           "typo 'Cannote' must not appear")
  end

end

