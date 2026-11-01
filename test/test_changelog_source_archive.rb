#!/usr/bin/env ruby -w
# frozen_string_literal: true
# encoding: UTF-8

require 'test/unit'
require 'tmpdir'
require 'fileutils'
require 'open3'
require 'rbconfig'

class TestChangelogSourceArchive < Test::Unit::TestCase
  REPOSITORY = File.expand_path('..', __dir__)

  def test_changelog_task_fails_without_git_or_archived_changelog
    Dir.mktmpdir('taskjuggler-missing-changelog') do |directory|
      script = <<~'RUBY'
        require 'rake'
        require 'rake/clean'
        load File.join(ENV.fetch('TASKJUGGLER_REPOSITORY'), 'tasks/changelog.rake')
        Rake::Task[:clobber].invoke
        Rake::Task[:changelog].invoke
      RUBY

      _stdout, stderr, status = Open3.capture3(
        { 'TASKJUGGLER_REPOSITORY' => REPOSITORY },
        RbConfig.ruby, '-e', script,
        chdir: directory
      )

      assert_not_predicate status, :success?
      assert_match(/CHANGELOG/, stderr)
    end
  end

  def test_changelog_task_uses_archived_changelog_without_git_metadata
    Dir.mktmpdir('taskjuggler-changelog') do |directory|
      changelog = "= Existing release\n\nRecorded release notes.\n"
      File.write(File.join(directory, 'CHANGELOG'), changelog)
      script = <<~'RUBY'
        require 'rake'
        require 'rake/clean'
        load File.join(ENV.fetch('TASKJUGGLER_REPOSITORY'), 'tasks/changelog.rake')
        Rake::Task[:clobber].invoke
        Rake::Task[:changelog].invoke
      RUBY

      _stdout, stderr, status = Open3.capture3(
        { 'TASKJUGGLER_REPOSITORY' => REPOSITORY },
        RbConfig.ruby, '-e', script,
        chdir: directory
      )

      assert_predicate status, :success?, stderr
      assert_equal changelog, File.read(File.join(directory, 'CHANGELOG'))
    end
  end
end
