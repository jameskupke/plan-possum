#!/usr/bin/env ruby -w
# frozen_string_literal: true
# encoding: UTF-8

require 'test/unit'
require 'open3'
require 'fileutils'
require 'rbconfig'
require 'tmpdir'

class TestBuildSafety < Test::Unit::TestCase
  REPOSITORY = File.expand_path('..', __dir__)

  def test_loaded_local_task_graph_has_no_publish_or_permission_tasks
    script = <<~'RUBY'
      require 'rake'
      load File.join(ENV.fetch('TASKJUGGLER_REPOSITORY'), 'Rakefile')
      puts "tasks=#{Rake::Task.tasks.map(&:name).sort.join(',')}"
      puts "release_prerequisites=#{Rake::Task[:release].prerequisites.join(',')}"
      puts "permissions=#{Rake::Task.task_defined?(:permissions)}"
      puts "build_dependencies=#{Rake::Task[:build].all_prerequisite_tasks.map(&:name).join(',')}"
      puts "release_dependencies=#{Rake::Task[:release].all_prerequisite_tasks.map(&:name).join(',')}"
      puts "gem_dependencies=#{Rake::Task[:gem].all_prerequisite_tasks.map(&:name).join(',')}"
    RUBY

    Dir.mktmpdir('taskjuggler-build-safety') do |directory|
      git_file = File.join(directory, '.git', 'config')
      unrelated_file = File.join(directory, 'local-untracked-file')
      FileUtils.mkdir_p(File.dirname(git_file))
      File.write(git_file, 'git metadata')
      File.write(unrelated_file, 'local data')
      File.chmod(0600, git_file)
      File.chmod(0600, unrelated_file)

      stdout, stderr, status = Open3.capture3(
        { 'TASKJUGGLER_REPOSITORY' => REPOSITORY },
        RbConfig.ruby, '-e', script,
        chdir: REPOSITORY
      )

      assert_predicate status, :success?, stderr
      assert_match(/release_prerequisites=$/, stdout)
      assert_match(/permissions=false/, stdout)
      refute_match(/source_control_push|rubygem_push|git_push|gem_push/, stdout)
      refute_match(/tag|push/, stdout.match(/build_dependencies=(.*)/)[1])
      refute_match(/tag|push/, stdout.match(/release_dependencies=(.*)/)[1])
      refute_match(/tag|push/, stdout.match(/gem_dependencies=(.*)/)[1])
      assert_equal 0600, File.stat(git_file).mode & 0777
      assert_equal 0600, File.stat(unrelated_file).mode & 0777
    end
  end
end
