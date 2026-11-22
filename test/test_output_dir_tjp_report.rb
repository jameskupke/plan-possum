#!/usr/bin/env ruby -w
# frozen_string_literal: true
# encoding: UTF-8
#
# = test_output_dir_tjp_report.rb -- The TaskJuggler III Project Management Software
#
# Regression test for audit-7: --output-dir must be honored for TJP-format
# reports (export ... formats tjp).

require 'test/unit'
require 'open3'
require 'rbconfig'
require 'fileutils'
require 'tmpdir'

class TestOutputDirTjpReport < Test::Unit::TestCase
  REPOSITORY = File.expand_path('..', __dir__)

  PROJECT = <<~'TJP'
    project foo "Foo" "1.0" 2024-01-01 +1d { }
    resource dev "Dev"
    task t1 "T1" { effort 1d allocate dev }
  TJP

  EXPORT = <<~'TJP'
    export "project" {
      formats tjp
      definitions tasks
      taskattributes complete
      resourceattributes -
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
    @directory = Dir.mktmpdir('taskjuggler-output-dir-tjp')
    File.write(File.join(@directory, 'proj.tjp'), PROJECT)
    File.write(File.join(@directory, 'exp.tjp'), EXPORT)
    FileUtils.mkdir_p(File.join(@directory, 'out'))
  end

  def teardown
    FileUtils.remove_entry(@directory) if @directory
  end

  def test_tjp_report_honors_output_dir
    stdout, stderr, status = run_tj3(
      @directory, '-o', 'out', 'proj.tjp', 'exp.tjp'
    )
    assert_equal(true, status.success?,
                 "tj3 failed:\n#{stdout}\n#{stderr}")
    assert(File.exist?(File.join(@directory, 'out', 'project.tji')),
           'project.tji must be written into the output directory')
    assert(!File.exist?(File.join(@directory, 'project.tji')),
           'project.tji must not be written into the current directory')
  end

  def test_tjp_report_without_output_dir_stays_in_cwd
    stdout, stderr, status = run_tj3(
      @directory, 'proj.tjp', 'exp.tjp'
    )
    assert_equal(true, status.success?,
                 "tj3 failed:\n#{stdout}\n#{stderr}")
    assert(File.exist?(File.join(@directory, 'project.tji')),
           'project.tji must be written into the current directory')
  end
end
