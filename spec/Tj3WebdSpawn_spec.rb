#!/usr/bin/env ruby -w
# frozen_string_literal: true
# encoding: UTF-8
#
# = Tj3WebdSpawn_spec.rb -- The TaskJuggler III Project Management Software
#
# Copyright (c) 2006, 2007, 2008, 2009, 2010, 2011, 2012, 2013, 2014
#               by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of version 2 of the GNU General Public License as
# published by the Free Software Foundation.
#
# Regression test: tj3d must convey the broker port (and the URI file for
# port 0) to the tj3webd process it spawns, and webd must hand the URI file
# to the broker connector. Otherwise webd always targets the default 8474.

require 'rubygems'
require 'taskjuggler/apps/Tj3Daemon'
require 'taskjuggler/daemon/WebServer'

RSpec.configure do |config|
  config.expect_with(:rspec) { |c| c.syntax = :should }
end

class TaskJuggler

  describe Tj3Daemon do
    after(:each) do
      File.delete('tj3d.log') if File.exist?('tj3d.log')
      File.delete('tj3client.log') if File.exist?('tj3client.log')
    end

    # Run appMain with a stubbed broker and capture the tj3webd spawn.
    def spawnArgs(port, uriFile = nil)
      app = Tj3Daemon.new
      app.instance_variable_set(:@rc, double('RuntimeConfig', configure: nil))
      app.instance_variable_set(:@webServer, true)
      app.instance_variable_set(:@port, port)
      app.instance_variable_set(:@uriFile, uriFile) if uriFile
      # A pidfile that cannot exist keeps appMain's shutdown path harmless.
      app.instance_variable_set(:@webdPidFile, '/dev/null/no-such.pid')
      app.instance_variable_get(:@mhi).outputLevel = :none
      allow_any_instance_of(ProjectBroker).to receive(:start)
      args = nil
      allow(app).to receive(:system) { |*a| args = a; true }
      app.appMain([]).should == 0
      args
    end

    it 'should forward an explicit broker port to tj3webd' do
      args = spawnArgs(9474)
      args[0].should == 'tj3webd'
      pairs = args.each_cons(2).to_a
      pairs.should include([ '--port', '9474' ])
      pairs.should include([ '--webserver-port', '8080' ])
      pairs.should include([ '--pidfile', '/dev/null/no-such.pid' ])
    end

    it 'should forward port 0 and the URI file to tj3webd' do
      args = spawnArgs(0, '/tmp/audit3-probe.uri')
      pairs = args.each_cons(2).to_a
      pairs.should include([ '--port', '0' ])
      pairs.should include([ '--urifile', '/tmp/audit3-probe.uri' ])
    end

    it 'should forward the default broker port when none was given' do
      args = spawnArgs(nil)
      args.each_cons(2).to_a.should include([ '--port', '8474' ])
    end
  end

  describe WebServer do
    after(:each) do
      File.delete('tj3d.log') if File.exist?('tj3d.log')
      File.delete('tj3client.log') if File.exist?('tj3client.log')
    end

    it 'should pass the URI file to the report servlet for port 0' do
      server = double('WEBrick::HTTPServer')
      allow(WEBrick::HTTPServer).to receive(:new).and_return(server)
      mounts = {}
      allow(server).to receive(:mount) do |path, _servlet, opts|
        mounts[path] = opts
      end
      allow(server).to receive(:start)
      ws = WebServer.new
      ws.daemonize = false
      ws.authKey = 'key'
      ws.port = 0
      ws.uriFile = '/tmp/audit3-probe.uri'
      ws.start
      mounts['/taskjuggler'].should ==
        [ 'key', '127.0.0.1', 0, '/tmp/audit3-probe.uri' ]
    end
  end

end
