#!/usr/bin/env ruby -w
# frozen_string_literal: true
# encoding: UTF-8
#
# = test_ReportServlet.rb -- The TaskJuggler III Project Management Software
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
require 'drb'
require 'stringio'

require 'taskjuggler/daemon/ReportServlet'
require 'taskjuggler/AppConfig'

# Test double for the ProjectServer/ReportServer that the ReportServlet
# talks to via DRb. Report generation is emulated the way ReportServer does
# it in production: ProcessIntercom#connect reroutes $stdout/$stderr to the
# buffers provided by the servlet and the report is written to $stdout as
# a '.' file (see Report#generateHTML / XMLDocument#write).
class FakeReportServers
  # ProjectServer role
  def getProjectName(_authKey)
    'Accounting Software'
  end

  def getReportList(_authKey)
    [ %w( frame.index Overview ) ]
  end

  def getReportServer(_authKey)
    # The ReportServer lives on the same DRb service as this front object.
    [DRb.uri, 'report-server-key']
  end

  # ReportServer role
  def connect(_authKey, stdout, stderr, _stdin, _silent)
    @saved_stdout = $stdout
    @saved_stderr = $stderr
    $stdout = stdout if stdout
    $stderr = stderr if stdout
    true
  end

  def generateReport(_authKey, _reportId, _regExpMode, _formats, _attributes)
    begin
      doc = TaskJuggler::XMLDocument.new
      doc << TaskJuggler::XMLElement.new('body')
      doc.write('.')
      true
    ensure
      # Protect the test process output from the rerouted IO.
      $stdout = @saved_stdout if @saved_stdout
      $stderr = @saved_stderr if @saved_stderr
    end
  end

  def disconnect(_authKey)
    true
  end

  def terminate(_authKey)
    true
  end
end

# Minimal stand-in for the WEBrick HTTPResponse.
class FakeResponse
  attr_accessor :status, :body

  def initialize
    @headers = {}
  end

  def [](key)
    @headers[key]
  end

  def []=(key, value)
    @headers[key] = value
  end
end

class TestReportServlet < Test::Unit::TestCase

  def setup
    # HTMLDocument reads the AppConfig values in its constructor.
    AppConfig.new
    # Hosts the fake ProjectServer/ReportServer and receives the DRbUndumped
    # stdout/stderr buffers of the servlet.
    @server = DRb.start_service('druby://127.0.0.1:0', FakeReportServers.new)
    mh = TaskJuggler::MessageHandlerInstance.instance
    # Report errors must raise in-process instead of calling exit(1).
    mh.trapSetup = true
    mh.outputLevel = 0
  end

  def teardown
    DRb.stop_service
  end

  # The servlet hands two StringIO buffers to the report server via DRb. The
  # report server generates the report into its $stdout and the servlet must
  # return the buffer content as the response body. With a frozen '' literal
  # the buffers were opened read-only and the report server crashed with
  # IOError 'not opened for writing' (HTTP 412).
  def test_generate_report_delivers_report_via_stdout_buffer
    servlet, res = makeServlet

    crashed = false
    begin
      servlet.send(:generateReport, 'acso', 'frame.index', '')
    rescue TaskJuggler::TjRuntimeError
      crashed = true
    end

    refute(crashed, "Report server crashed: #{res.body}")
    assert_nil(res.status, 'The report page must be served with HTTP 200')
    assert_equal("<body></body>\n", res.body,
                 'The report generated into the $stdout buffer must be ' +
                 'returned as response body')
  end

  # The project welcome page lists the reports of the project. The page text
  # is built by appending to a String literal which must not be frozen.
  def test_generate_welcome_page_lists_project_reports
    servlet, res = makeServlet

    servlet.send(:generateWelcomePage, 'acso')

    assert_nil(res.status, 'The project welcome page must be served')
    assert_match(/frame\.index/, res.body,
                 'The project welcome page must list the project reports')
  end

  private

  def makeServlet
    servlet = TaskJuggler::ReportServlet.new(
      {}, [ 'auth-key', '127.0.0.1', 0, nil ])
    fake_broker = Object.new
    ps_uri = DRb.uri
    fake_broker.define_singleton_method(:getProject) { |_id| [ps_uri, 'ps-key'] }
    fake_broker.define_singleton_method(:getProjectList) { ['acso'] }
    fake_broker.define_singleton_method(:disconnect) {}
    servlet.define_singleton_method(:connectToBroker) { fake_broker }
    res = FakeResponse.new
    servlet.instance_variable_set(:@res, res)
    [servlet, res]
  end

end
