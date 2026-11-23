#!/usr/bin/env ruby -w
# frozen_string_literal: true
# encoding: UTF-8
#
# = ProjectBroker_spec.rb -- The TaskJuggler III Project Management Software
#
# Copyright (c) 2006, 2007, 2008, 2009, 2010, 2011, 2012, 2013, 2014
#               by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of version 2 of the GNU General Public License as
# published by the Free Software Foundation.
#

require 'tmpdir'
require 'taskjuggler/daemon/ProjectBroker'

require 'support/spec_helper'

RSpec.configure do |config|
  config.expect_with(:rspec) { |c| c.syntax = :should }
end

class TaskJuggler

  def TaskJuggler::runBroker(pb, key)
    pb.authKey = key
    pb.daemonize = false
    pb.logStdIO = false
    pb.port = 0
    # Don't generate any debug or info messages
    mh = MessageHandlerInstance.instance
    mh.outputLevel = 1
    mh.logLevel = 1
    t = Thread.new { pb.start }
    yield
    pb.stop
    t.join
  end

  describe ProjectBroker, :ruby => 1.9  do

    it "can be started and stopped" do
      @pb = ProjectBroker.new
      @authKey = 'secret'
      TaskJuggler::runBroker(@pb, @authKey) do
        true
      end
    end

  end

  # Regression test for issue #255: SIGHUP must not kill the broker. The
  # broker runs in a forked child so the signal cannot hit the test suite.
  # Untagged so it runs on all supported Ruby versions.
  describe ProjectBroker do

    it 'should keep serving after SIGHUP' do
      Dir.mktmpdir('tj3d-sighup') do |dir|
        uriFile = File.join(dir, 'broker.uri')
        pid = fork do
          pb = ProjectBroker.new
          pb.authKey = 'secret'
          pb.daemonize = false
          pb.logStdIO = false
          pb.port = 0
          pb.uriFile = uriFile
          mh = MessageHandlerInstance.instance
          mh.outputLevel = 1
          mh.logLevel = 1
          pb.start
          exit! 0
        end
        begin
          i = 0
          until File.exist?(uriFile)
            raise 'Broker did not start' if (i += 1) > 100
            sleep 0.1
          end
          DRb.start_service('druby://127.0.0.1:0')
          pbi = DRbObject.new_with_uri(File.read(uriFile).chomp)
          pbi.command('secret', :status, []).should match(/No projects registered/)

          Process.kill('HUP', pid)
          # Without a HUP handler the broker dies here within milliseconds.
          sleep 1
          Process.waitpid(pid, Process::WNOHANG).should be_nil
          pbi.command('secret', :status, []).should match(/No projects registered/)

          pbi.command('secret', :stop, [])
          deadline = Time.now + 10
          until Process.waitpid(pid, Process::WNOHANG)
            raise 'Broker did not terminate' if Time.now > deadline
            sleep 0.1
          end
        ensure
          DRb.stop_service
          begin
            Process.kill('KILL', pid)
            Process.waitpid(pid)
          rescue Errno::ESRCH, Errno::ECHILD
          end
        end
      end
    end

  end

  # Regression test for issue #284: SIGTERM is a graceful shutdown request,
  # not a crash. The broker runs in a forked child so the signal cannot hit
  # the test suite. Untagged so it runs on all supported Ruby versions.
  describe ProjectBroker do

    it 'should shut down gracefully on SIGTERM' do
      Dir.mktmpdir('tj3d-sigterm') do |dir|
        uriFile = File.join(dir, 'broker.uri')
        logFile = File.join(dir, 'tj3d.log')
        pid = fork do
          pb = ProjectBroker.new
          pb.authKey = 'secret'
          pb.daemonize = false
          pb.logStdIO = false
          pb.port = 0
          pb.uriFile = uriFile
          mh = MessageHandlerInstance.instance
          mh.outputLevel = 1
          mh.logLevel = 1
          mh.logFile = logFile
          pb.start
          exit! 0
        end
        begin
          i = 0
          until File.exist?(uriFile)
            raise 'Broker did not start' if (i += 1) > 100
            sleep 0.1
          end
          DRb.start_service('druby://127.0.0.1:0')
          pbi = DRbObject.new_with_uri(File.read(uriFile).chomp)
          pbi.command('secret', :status, []).should match(/No projects registered/)

          Process.kill('TERM', pid)
          deadline = Time.now + 10
          status = nil
          until status
            raise 'Broker did not terminate' if Time.now > deadline
            _, status = Process.waitpid2(pid, Process::WNOHANG)
            sleep 0.1 unless status
          end
          # Graceful means exit 0 without a crash report, like tj3client
          # terminate does.
          status.exitstatus.should == 0
          log = File.exist?(logFile) ? File.read(logFile) : ''
          log.should_not match(/fatal/)
          log.should_not match(/triggered a bug/)
          File.exist?(uriFile).should be false
        ensure
          DRb.stop_service
          begin
            Process.kill('KILL', pid)
            Process.waitpid(pid)
          rescue Errno::ESRCH, Errno::ECHILD
          end
        end
      end
    end

    it 'should terminate its ProjectServer children on SIGTERM' do
      Dir.mktmpdir('tj3d-sigterm-prj') do |dir|
        uriFile = File.join(dir, 'broker.uri')
        logFile = File.join(dir, 'tj3d.log')
        File.write(File.join(dir, 'p1.tjp'), <<~TJP)
          project p1 "Probe One" "1.0" 2026-01-01 +1m
          task t1 "Task One" { duration 1d }
        TJP
        pid = fork do
          pb = ProjectBroker.new
          pb.authKey = 'secret'
          pb.daemonize = false
          pb.logStdIO = false
          pb.port = 0
          pb.uriFile = uriFile
          pb.projectFiles = [[ dir, 'p1.tjp' ]]
          mh = MessageHandlerInstance.instance
          mh.outputLevel = 1
          mh.logLevel = 1
          mh.logFile = logFile
          pb.start
          exit! 0
        end
        childPids = []
        begin
          i = 0
          until File.exist?(uriFile)
            raise 'Broker did not start' if (i += 1) > 100
            sleep 0.1
          end
          DRb.start_service('druby://127.0.0.1:0')
          pbi = DRbObject.new_with_uri(File.read(uriFile).chomp)
          deadline = Time.now + 30
          until pbi.command('secret', :status, []) =~ /ready/
            raise 'Project did not become ready' if Time.now > deadline
            sleep 0.2
          end
          psUri, psKey = pbi.getProject('secret', 'p1')
          psUri.should_not be_nil
          # Remember the children so the ensure block can kill orphans left
          # behind by a failing (unfixed) broker.
          childPids = `ps -o pid= --ppid #{pid}`.split.map(&:to_i)

          Process.kill('TERM', pid)
          deadline = Time.now + 10
          status = nil
          until status
            raise 'Broker did not terminate' if Time.now > deadline
            _, status = Process.waitpid2(pid, Process::WNOHANG)
            sleep 0.1 unless status
          end
          status.exitstatus.should == 0
          log = File.exist?(logFile) ? File.read(logFile) : ''
          log.should_not match(/fatal/)
          log.should_not match(/triggered a bug/)
          File.exist?(uriFile).should be false

          # The ProjectServer child must be terminated, not orphaned.
          ps = DRbObject.new_with_uri(psUri)
          deadline = Time.now + 10
          alive = true
          while Time.now < deadline
            begin
              ps.ping(psKey)
              sleep 0.1
            rescue DRb::DRbError
              alive = false
              break
            end
          end
          alive.should be false
        ensure
          DRb.stop_service
          (childPids + [pid]).each do |p|
            begin
              Process.kill('KILL', p)
            rescue Errno::ESRCH
            end
          end
          begin
            Process.waitpid(pid)
          rescue Errno::ECHILD
          end
        end
      end
    end

  end

  describe ProjectBrokerIface, :ruby => 1.9 do

    before do
      @pb = ProjectBroker.new
      @pbi = ProjectBrokerIface.new(@pb)
      @authKey = 'secret'
    end

    describe "apiVersion" do

      it "should fail with bad authentication key" do
        TaskJuggler::runBroker(@pb, @authKey) do
          @pbi.apiVersion('bad key', 1).should == 0
        end
      end

      it "should pass with correct authentication key" do
        TaskJuggler::runBroker(@pb, @authKey) do
          @pbi.apiVersion(@authKey, 1).should == 1
        end
      end

      it "should fail with wrong API version", :ruby => 1.9 do
        TaskJuggler::runBroker(@pb, @authKey) do
          @pbi.apiVersion(@authKey, 0).should == -1
        end
      end

    end

    describe "command" do

      it "should fail with bad authentication key" do
        TaskJuggler::runBroker(@pb, @authKey) do
          @pbi.command('bad key', :status, []).should be false
        end
      end

      it "should support 'status'" do
        TaskJuggler::runBroker(@pb, @authKey) do
          @pbi.command(@authKey, :status, []).should match \
            /.*No projects registered.*/
        end
      end

      it "should support 'terminate'" do
        TaskJuggler::runBroker(@pb, @authKey) do
          @pbi.command(@authKey, :stop, []).should be_nil
        end
      end

      it "should support 'add' and 'remove'" do
        TaskJuggler::runBroker(@pb, @authKey) do
          stdIn = StringIO.new("project foo 'foo' 2011-01-04 +1w task 'foo'")
          stdOut = StringIO.new
          stdErr = StringIO.new
          args = [ Dir.getwd, [ '.' ], stdOut, stdErr, stdIn, true ]
          @pbi.command(@authKey, :addProject, args).should be true
          stdErr.string.should be_empty

          # Can't remove non-existing project bar
          @pbi.command(@authKey, :removeProject, 'bar').should be false
          @pbi.command(@authKey, :removeProject, 'foo').should be true
          # Can't remove foo twice
          @pbi.command(@authKey, :removeProject, 'foo').should be false
        end
      end

    end

    describe "updateState" do

      it "should fail with bad authentication key" do
        TaskJuggler::runBroker(@pb, @authKey) do
          @pbi.updateState('bad key', 'foo', 'foo', :status, true).should \
            be false
        end
      end

    end

  end

  # Regression test for issue #161: removing a project by its status-table
  # index crashed the broker with "undefined method 'state' for nil" because
  # the index branch read an unassigned variable. Unit-level: records are
  # injected directly, so no ProjectServer or live daemon is needed.
  describe ProjectBroker, 'removeProject by index (#161)' do

    before do
      @pb = ProjectBroker.new
      @record = ProjectRecord.new(42)
      @record.id = 'foo'
      @record.state = :ready
      @pb.instance_variable_get(:@projects) << @record
    end

    it 'should remove a ready project by index' do
      @pb.removeProject('1').should be true
      @record.state.should == :obsolete
    end

    it 'should remove a loading project by index' do
      @record.state = :loading
      @pb.removeProject('1').should be true
      @record.state.should == :obsolete
    end

    it 'should return false on a double remove by index' do
      @pb.removeProject('1').should be true
      @pb.removeProject('1').should be false
    end

    it 'should return false for out-of-range indices and empty lists' do
      @pb.removeProject('0').should be false
      @pb.removeProject('5').should be false
      @pb.instance_variable_get(:@projects).clear
      @pb.removeProject('1').should be false
    end

    it 'should still remove by project ID' do
      @pb.removeProject('foo').should be true
      @record.state.should == :obsolete
      @pb.removeProject('foo').should be false
    end

  end

  # Regression test for issue audit-14: SIGINT must be a graceful shutdown
  # request, not a crash (#284 family). Untagged so it runs on all Ruby.
  describe ProjectBroker do

    it 'should shut down gracefully on SIGINT' do
      Dir.mktmpdir('tj3d-sigint') do |dir|
        uriFile = File.join(dir, 'broker.uri')
        logFile = File.join(dir, 'tj3d.log')
        pid = fork do
          pb = ProjectBroker.new
          pb.authKey = 'secret'
          pb.daemonize = false
          pb.logStdIO = false
          pb.port = 0
          pb.uriFile = uriFile
          mh = MessageHandlerInstance.instance
          mh.outputLevel = 1
          mh.logLevel = 1
          mh.logFile = logFile
          pb.start
          exit! 0
        end
        begin
          i = 0
          until File.exist?(uriFile)
            raise 'Broker did not start' if (i += 1) > 100
            sleep 0.1
          end
          DRb.start_service('druby://127.0.0.1:0')
          pbi = DRbObject.new_with_uri(File.read(uriFile).chomp)
          pbi.command('secret', :status, []).should match(/No projects registered/)

          Process.kill('INT', pid)
          deadline = Time.now + 10
          status = nil
          until status
            raise 'Broker did not terminate' if Time.now > deadline
            _, status = Process.waitpid2(pid, Process::WNOHANG)
            sleep 0.1 unless status
          end
          # Graceful means exit 0 without a crash report, like tj3client
          # terminate does.
          status.exitstatus.should == 0
          log = File.exist?(logFile) ? File.read(logFile) : ''
          log.should_not match(/fatal/)
          log.should_not match(/triggered a bug/)
          File.exist?(uriFile).should be false
        ensure
          DRb.stop_service
          begin
            Process.kill('KILL', pid)
            Process.waitpid(pid)
          rescue Errno::ESRCH, Errno::ECHILD
          end
        end
      end
    end

    it 'should terminate its ProjectServer children on SIGINT' do
      Dir.mktmpdir('tj3d-sigint-prj') do |dir|
        uriFile = File.join(dir, 'broker.uri')
        logFile = File.join(dir, 'tj3d.log')
        File.write(File.join(dir, 'p1.tjp'), <<~TJP)
          project p1 "Probe One" "1.0" 2026-01-01 +1m
          task t1 "Task One" { duration 1d }
        TJP
        pid = fork do
          pb = ProjectBroker.new
          pb.authKey = 'secret'
          pb.daemonize = false
          pb.logStdIO = false
          pb.port = 0
          pb.uriFile = uriFile
          pb.projectFiles = [[ dir, 'p1.tjp' ]]
          mh = MessageHandlerInstance.instance
          mh.outputLevel = 1
          mh.logLevel = 1
          mh.logFile = logFile
          pb.start
          exit! 0
        end
        childPids = []
        begin
          i = 0
          until File.exist?(uriFile)
            raise 'Broker did not start' if (i += 1) > 100
            sleep 0.1
          end
          DRb.start_service('druby://127.0.0.1:0')
          pbi = DRbObject.new_with_uri(File.read(uriFile).chomp)
          deadline = Time.now + 30
          until pbi.command('secret', :status, []) =~ /ready/
            raise 'Project did not become ready' if Time.now > deadline
            sleep 0.2
          end
          psUri, psKey = pbi.getProject('secret', 'p1')
          psUri.should_not be_nil
          # Remember the children so the ensure block can kill orphans left
          # behind by a failing (unfixed) broker.
          childPids = `ps -o pid= --ppid #{pid}`.split.map(&:to_i)

          Process.kill('INT', pid)
          deadline = Time.now + 10
          status = nil
          until status
            raise 'Broker did not terminate' if Time.now > deadline
            _, status = Process.waitpid2(pid, Process::WNOHANG)
            sleep 0.1 unless status
          end
          status.exitstatus.should == 0
          log = File.exist?(logFile) ? File.read(logFile) : ''
          log.should_not match(/fatal/)
          log.should_not match(/triggered a bug/)
          File.exist?(uriFile).should be false

          # The ProjectServer child must be terminated, not orphaned.
          ps = DRbObject.new_with_uri(psUri)
          deadline = Time.now + 10
          alive = true
          while Time.now < deadline
            begin
              ps.ping(psKey)
              sleep 0.1
            rescue DRb::DRbError
              alive = false
              break
            end
          end
          alive.should be false
        ensure
          DRb.stop_service
          (childPids + [pid]).each do |p|
            begin
              Process.kill('KILL', p)
            rescue Errno::ESRCH
            end
          end
          begin
            Process.waitpid(pid)
          rescue Errno::ECHILD
          end
        end
      end
    end

  end

end
