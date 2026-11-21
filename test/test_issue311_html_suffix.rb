#!/usr/bin/env ruby -w
# frozen_string_literal: true
# encoding: UTF-8
#
# = test_issue311_html_suffix.rb -- The TaskJuggler III Project Management Software
#
# Copyright (c) 2006 - 2026
#               by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify it under
# the terms of version 2 of the GNU General Public License as published by the
# Free Software Foundation.
#
# Regression test for issue #311: the optional second argument of outputdir
# sets the file name suffix of HTML reports and of all internal links to them.

require 'test/unit'
require 'open3'
require 'rbconfig'
require 'fileutils'
require 'tmpdir'

class TestIssue311HtmlSuffix < Test::Unit::TestCase
  REPOSITORY = File.expand_path('..', __dir__)

  # A report set with all internal link surfaces: navigation bar, [[...]]
  # references (with and without anchor) and the reportlink function.
  PROJECT = <<~'TJP'
    project suffix "Suffix" 2026-11-01 +30d {
      timezone "UTC"
      now 2026-11-10-12:00
      outputdir "outdir" SUFFIX
    }
    resource dev "Developer"
    task t1 "T1" {
      effort 5d
      allocate dev
    }
    navigator nav {
      hidereport @none
    }
    textreport frame "" {
      header "<[navigator id='nav']>"
      taskreport plan "Plan" {
        formats html, csv
        headline "See [[Resources]] and <-reportlink id='frame.notes'->"
        columns name
        footer "Jump to [[Notes#Section_One]]."
      }
      resourcereport resources "Resources" {
        formats html
        columns name
      }
      textreport notes "Notes" {
        formats html
        center "
    == Section One ==
    Back to [[Plan]].
    "
      }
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
    @directory = Dir.mktmpdir('taskjuggler-issue311')
    FileUtils.mkdir_p(File.join(@directory, 'outdir'))
  end

  def teardown
    FileUtils.remove_entry(@directory) if @directory
  end

  def write_project(suffixArg)
    File.write(File.join(@directory, 'suffix.tjp'),
               PROJECT.sub('SUFFIX', suffixArg))
  end

  def generate(suffixArg, *args)
    write_project(suffixArg)
    stdout, stderr, status = run_tj3(@directory, *args, 'suffix.tjp')
    assert_equal(true, status.success?,
                 "tj3 failed:\n#{stdout}\n#{stderr}")
    [stdout, stderr]
  end

  def read_report(dir, name)
    File.read(File.join(@directory, dir, name))
  end

  def test_suffix_renames_files_and_flips_all_links
    generate('".aspx"')
    outdir = File.join(@directory, 'outdir')
    %w(Plan.aspx Resources.aspx Notes.aspx Plan.csv).each do |f|
      assert(File.exist?(File.join(outdir, f)), "#{f} must be generated")
    end
    assert_equal([], Dir.glob(File.join(outdir, '*.html')),
                 'No .html report files may remain')

    plan = read_report('outdir', 'Plan.aspx')
    # [[Resources]] reference and <-reportlink-> function.
    assert(plan.include?('href="Resources.aspx"'),
           '[[Resources]] must link to Resources.aspx')
    assert(plan.include?('href="Notes.aspx"'),
           'reportlink must link to Notes.aspx')
    # [[Notes#Section_One]] keeps the anchor after the new suffix.
    assert(plan.include?('href="Notes.aspx#Section_One"'),
           'Anchor reference must link to Notes.aspx#Section_One')
    # The current page stays a non-link span in the navigation bar.
    assert(plan.include?('<span class="navbar_current">Plan</span>'),
           'Current navbar entry must remain a span')
    assert(!plan.include?('.html'), 'No .html links may remain in Plan.aspx')

    notes = read_report('outdir', 'Notes.aspx')
    assert(notes.include?('href="Plan.aspx"'),
           '[[Plan]] must link to Plan.aspx')
    assert(!notes.include?('.html'), 'No .html links may remain in Notes.aspx')

    resources = read_report('outdir', 'Resources.aspx')
    assert(resources.include?('href="Plan.aspx"') &&
           resources.include?('href="Notes.aspx"'),
           'Navbar must link to the renamed files')
  end

  def test_suffix_without_leading_dot_is_normalized
    generate('"aspx"')
    assert(File.exist?(File.join(@directory, 'outdir', 'Plan.aspx')),
           'A missing leading dot must be added')
  end

  def test_default_suffix_is_unchanged
    generate('')
    outdir = File.join(@directory, 'outdir')
    assert(File.exist?(File.join(outdir, 'Plan.html')),
           'Without the suffix argument .html must be used')
    assert_equal([], Dir.glob(File.join(outdir, '*.aspx')))
    assert(read_report('outdir', 'Plan.html').include?('href="Resources.html"'))
  end

  def test_output_dir_option_overrides_dir_but_not_suffix
    FileUtils.mkdir_p(File.join(@directory, 'otherdir'))
    generate('".aspx"', '-o', 'otherdir')
    assert(File.exist?(File.join(@directory, 'otherdir', 'Plan.aspx')),
           '-o must override the directory, not the suffix')
    assert_equal([], Dir.glob(File.join(@directory, 'outdir', '*')))
  end

  def test_invalid_suffixes_are_rejected_before_writing_files
    [ '../evil', 'a/b', 'a\\b', '' ].each do |suffix|
      write_project("\"#{suffix}\"")
      stdout, stderr, status = run_tj3(@directory, 'suffix.tjp')
      assert_equal(false, status.success?,
                   "Suffix '#{suffix}' must be rejected")
      assert(stderr.include?('HTML file suffix'),
             "Error must mention the suffix:\n#{stdout}\n#{stderr}")
      assert_equal([], Dir.glob(File.join(@directory, '**', '*.aspx')),
                   'No report file may be written for an invalid suffix')
      assert_equal([], Dir.glob(File.join(@directory, '**', '*.html')),
                   'No report file may be written for an invalid suffix')
      assert(!File.exist?(File.join(@directory, 'evil.aspx')),
             'The suffix must not escape the output directory')
    end
  end
end
