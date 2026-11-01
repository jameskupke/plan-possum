#!/usr/bin/env ruby -w
# frozen_string_literal: true
# encoding: UTF-8

require 'test/unit'
require 'tmpdir'
require 'open3'
require 'rbconfig'

class TestChangelogTags < Test::Unit::TestCase
  REPOSITORY = File.expand_path('..', __dir__)

  def test_changelog_includes_v_prefixed_upstream_release_tags
    Dir.mktmpdir('taskjuggler-changelog-tags') do |directory|
      git('init', '-q', chdir: directory)
      File.write(File.join(directory, 'source.txt'), 'first release\n')
      git('add', 'source.txt', chdir: directory)
      commit(directory, 'New: first tagged release')
      git('tag', 'release-3.7.2', chdir: directory)

      File.write(File.join(directory, 'source.txt'), "second release\n")
      git('add', 'source.txt', chdir: directory)
      commit(directory, 'Fix: second tagged release')
      git('tag', 'v3.8.4', chdir: directory)

      script = <<~'RUBY'
        require 'rake'
        require 'rake/clean'
        load File.join(ENV.fetch('TASKJUGGLER_REPOSITORY'), 'tasks/changelog.rake')
        Rake::Task[:changelog].invoke
      RUBY
      _stdout, stderr, status = Open3.capture3(
        { 'TASKJUGGLER_REPOSITORY' => REPOSITORY },
        RbConfig.ruby, '-e', script,
        chdir: directory
      )

      assert_predicate status, :success?, stderr
      changelog = File.read(File.join(directory, 'CHANGELOG'))
      assert_match(/^= Release 3\.7\.2 \(/, changelog)
      assert_match(/^= Release 3\.8\.4 \(/, changelog)
      assert_operator changelog.index('= Release 3.8.4'), :<,
                      changelog.index('= Release 3.7.2')
    end
  end

  private

  def git(*arguments, chdir:)
    stdout, stderr, status = Open3.capture3('git', *arguments, chdir: chdir)
    assert_predicate status, :success?, stderr
    stdout
  end

  def commit(directory, message)
    stdout, stderr, status = Open3.capture3(
      'git', '-c', 'user.name=Archive Test', '-c',
      'user.email=archive-test@example.invalid', 'commit', '-q', '-m', message,
      chdir: directory
    )
    assert_predicate status, :success?, stderr
    stdout
  end
end
