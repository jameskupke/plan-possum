#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# = test_multicore_report_generation.rb -- The TaskJuggler III Project Management Software
#
# Copyright (c) 2006 - 2026
#               by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of version 2 of the GNU General Public License as
# published by the Free Software Foundation.
#
# Regression test: report generation with multiple CPU cores (-c N, N > 1)
# crashed with "undefined method 'signaled?' for an instance of Integer".
# Project#generateReports treated JobInfo#retVal as a Process::Status, but
# BatchProcessor stores the Integer exit status (nil when signal-killed).
# A report job that exited without sending EOT also deadlocked the wait.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'tmpdir'
require 'tempfile'

require 'taskjuggler/Tj3Config'
require 'taskjuggler/TaskJuggler'

class TestMulticoreReportGeneration < Test::Unit::TestCase
  TJP = <<'EOT'
project p "P" "1.0" 2013-07-01 +1m {
 timezone "America/Chicago"
}
resource r "R"
task t "T" { start 2013-07-01 effort 2d allocate r }
taskreport rep "Rep" { formats html columns name, start, end }
EOT

  def setup
    # Bound the run: on the unfixed base a failing report job deadlocks the
    # BatchProcessor wait instead of raising.
    @watchdog = Thread.new do
      sleep 30
      assert(false, 'Test timed out')
    end
    # Make error() raise TjRuntimeError instead of exiting the test process,
    # and print errors: earlier tests may have silenced the MessageHandler.
    mh = TaskJuggler::MessageHandlerInstance.instance
    mh.outputLevel = 4
    mh.trapSetup = true
  end

  def teardown
    @watchdog.kill
    # An error raised in the wait() block leaves the batch helper threads
    # behind; their receiver would reap the next test's children.
    Thread.list.each do |t|
      next if t == Thread.current || !t.alive?
      if (t.backtrace || []).any? { |l| l.include?('BatchProcessor.rb') }
        t.kill
        t.join(1)
      end
    end
    TaskJuggler::MessageHandlerInstance.instance.trapSetup = false
  end

  def test_single_core_generates_report
    run_project(1) do |tj, dir|
      assert(tj.generateReports(dir), 'Report generation failed')
      assert_rep_html(dir)
    end
  end

  def test_multicore_generates_reports
    [ 2, 4 ].each do |cores|
      run_project(cores) do |tj, dir|
        assert(tj.generateReports(dir),
               "Report generation failed with #{cores} cores")
        assert_rep_html(dir)
      end
    end
  end

  def test_nonzero_exit_raises_rg_abort
    with_stubbed_generate(->(requestedFormats = nil) { 3 }) do
      run_project(2) do |tj, dir|
        assert_raise(TaskJuggler::TjRuntimeError) { tj.generateReports(dir) }
        assert_message(:error, 'rg_abort')
      end
    end
  end

  def test_signal_kill_raises_rg_signal
    stub = ->(requestedFormats = nil) do
      Signal.trap('TERM', 'DEFAULT')
      Process.kill('TERM', Process.pid)
      sleep 5
    end
    with_stubbed_generate(stub) do
      run_project(2) do |tj, dir|
        assert_raise(TaskJuggler::TjRuntimeError) { tj.generateReports(dir) }
        assert_message(:error, 'rg_signal')
      end
    end
  end

  def test_failing_report_surfaces_real_error
    tjp = TJP.sub('taskreport rep "Rep"', 'taskreport rep ""')
    run_project(2, tjp) do |tj, dir|
      err = capture_stderr do
        assert_raise(TaskJuggler::TjRuntimeError) { tj.generateReports(dir) }
      end
      assert(err.include?('file name is empty'),
             "The report's real error must surface, got: #{err}")
      assert_message(:error, 'rg_abort')
    end
  end

  private

  def run_project(cores, tjp = TJP)
    Dir.mktmpdir('multicore') do |dir|
      file = File.join(dir, 'project.tjp')
      File.write(file, tjp)
      AppConfig.appName = 'taskjuggler3'
      tj = TaskJuggler.new
      assert(tj.parse([ file ]), 'Parser failed')
      assert(tj.schedule, 'Scheduler failed')
      tj.maxCpuCores = cores
      yield tj, dir
    end
  end

  def assert_rep_html(dir)
    html = File.join(dir, 'Rep.html')
    assert(File.exist?(html), 'Rep.html was not written')
    assert(File.size(html) > 0, 'Rep.html is empty')
  end

  def assert_message(type, id)
    msgs = TaskJuggler::MessageHandlerInstance.instance.messages
    assert(msgs.any? { |m| m.type == type && m.id == id },
           "Expected #{type} '#{id}' in #{msgs.map(&:id).inspect}")
  end

  # Capture $stderr into a real file: the forked report jobs reopen $stderr
  # onto a pipe, which only works on a real IO (not a StringIO).
  def capture_stderr
    tmp = Tempfile.new('tj_stderr')
    saved = $stderr.dup
    $stderr.reopen(tmp.path, 'w')
    # reopen resets sync; without this, writes flush only after the read.
    $stderr.sync = true
    yield
    File.read(tmp.path)
  ensure
    $stderr.reopen(saved)
    saved.close
    tmp.close!
  end

  # Replace Report#generate for the forked report jobs; the stub is inherited
  # by the child processes.
  def with_stubbed_generate(stub)
    TaskJuggler::Report.class_eval do
      alias_method :generate_without_stub, :generate
      remove_method :generate
      define_method(:generate, stub)
    end
    yield
  ensure
    TaskJuggler::Report.class_eval do
      remove_method :generate
      alias_method :generate, :generate_without_stub
      remove_method :generate_without_stub
    end
  end
end
