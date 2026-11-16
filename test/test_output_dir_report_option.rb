#!/usr/bin/env ruby -w
# frozen_string_literal: true
# encoding: UTF-8
#
# = test_output_dir_report_option.rb -- The TaskJuggler III Project Management Software
#
# Copyright (c) 2006 - 2025
#               by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify it under
# the terms of version 2 of the GNU General Public License as published by the
# Free Software Foundation.
#
# Regression test for issue #209: --output-dir must be honored when --report
# selects specific reports.

require 'test/unit'
require 'open3'
require 'rbconfig'
require 'fileutils'
require 'tmpdir'

class TestOutputDirReportOption < Test::Unit::TestCase
  REPOSITORY = File.expand_path('..', __dir__)

  PROJECT = <<~'TJP'
    project test "Test" 2024-01-01 +1d {
    }
    resource dev "Dev"
    task t1 "T1" {
      effort 1d
      allocate dev
    }
    taskreport overview "Overview" {
      formats html
      columns name
    }
    taskreport csvreport "CSV Report" {
      formats csv
      columns name
    }
  TJP

  def run_tj3(directory, *args)
    Open3.capture3(
      { 'RUBYOPT' => nil },
      RbConfig.ruby,
      '-I', File.join(REPOSITORY, 'lib'),
      File.join(REPOSITORY, 'bin', 'tj3'),
      *args,
      chdir: directory
    )
  end

  def setup
    @directory = Dir.mktmpdir('taskjuggler-output-dir')
    File.write(File.join(@directory, 'cli.tjp'), PROJECT)
    FileUtils.mkdir_p(File.join(@directory, 'outdir'))
  end

  def teardown
    FileUtils.remove_entry(@directory) if @directory
  end

  def test_report_option_honors_output_dir
    stdout, stderr, status = run_tj3(
      @directory, '--report', 'overview', '--output-dir', 'outdir', 'cli.tjp'
    )
    assert_equal(true, status.success?,
                 "tj3 failed:\n#{stdout}\n#{stderr}")
    assert(File.exist?(File.join(@directory, 'outdir', 'Overview.html')),
           'Overview.html must be written into the output directory')
    assert(!File.exist?(File.join(@directory, 'Overview.html')),
           'Overview.html must not be written into the current directory')
  end

  def test_report_option_honors_output_dir_for_all_formats
    stdout, stderr, status = run_tj3(
      @directory, '--reports', '.*', '--output-dir', 'outdir', 'cli.tjp'
    )
    assert_equal(true, status.success?,
                 "tj3 failed:\n#{stdout}\n#{stderr}")
    assert(File.exist?(File.join(@directory, 'outdir', 'Overview.html')),
           'Overview.html must be written into the output directory')
    assert(File.exist?(File.join(@directory, 'outdir', 'CSV Report.csv')),
           'CSV Report.csv must be written into the output directory')
    assert(!File.exist?(File.join(@directory, 'Overview.html')),
           'Overview.html must not be written into the current directory')
    assert(!File.exist?(File.join(@directory, 'CSV Report.csv')),
           'CSV Report.csv must not be written into the current directory')
  end

  def test_without_report_option_still_honors_output_dir
    stdout, stderr, status = run_tj3(
      @directory, '--output-dir', 'outdir', 'cli.tjp'
    )
    assert_equal(true, status.success?,
                 "tj3 failed:\n#{stdout}\n#{stderr}")
    assert(File.exist?(File.join(@directory, 'outdir', 'Overview.html')),
           'Overview.html must be written into the output directory')
    assert(!File.exist?(File.join(@directory, 'Overview.html')),
           'Overview.html must not be written into the current directory')
  end
end
