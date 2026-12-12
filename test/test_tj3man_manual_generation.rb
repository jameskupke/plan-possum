#!/usr/bin/env ruby -w
# frozen_string_literal: true
# encoding: UTF-8

require 'test/unit'
require 'open3'
require 'rbconfig'
require 'fileutils'
require 'tmpdir'

class TestTj3ManManualGeneration < Test::Unit::TestCase
  REPOSITORY = File.expand_path('..', __dir__)

  def run_tj3man(*args, chdir: nil)
    env = { 'RUBYOPT' => nil }
    cmd = [RbConfig.ruby, '-I', File.join(REPOSITORY, 'lib'),
           File.join(REPOSITORY, 'bin', 'tj3man'), *args]
    if chdir
      Open3.capture3(env, *cmd, chdir: chdir)
    else
      Open3.capture3(env, *cmd)
    end
  end

  def test_missing_directory_is_created
    base = Dir.mktmpdir('taskjuggler-tj3man')
    out = File.join(base, 'a', 'b', 'c')
    begin
      stdout, stderr, status = run_tj3man('-m', '-d', out)
      assert(status.success?,
             "tj3man failed:\n#{stdout}\n#{stderr}")
      assert(File.exist?(File.join(out, 'index.html')),
             'index.html must be generated')
      assert(File.exist?(File.join(out, 'css', 'tjmanual.css')),
             'manual css must be copied')
      intro = File.read(File.join(out, 'Intro.html'))
      assert_include intro, 'href="https://planpossum.com">Plan Possum</a>'
      assert_not_include intro, 'href="https://planpossum.com">TaskJuggler</a>'
      assert(!stderr.include?('triggered a bug'),
             'no bug banner expected')
    ensure
      FileUtils.remove_entry(base)
    end
  end

  def test_existing_directory_still_works
    base = Dir.mktmpdir('taskjuggler-tj3man')
    out = File.join(base, 'out')
    FileUtils.mkdir_p(out)
    begin
      stdout, stderr, status = run_tj3man('-m', '-d', out)
      assert(status.success?,
             "tj3man failed:\n#{stdout}\n#{stderr}")
      assert(File.exist?(File.join(out, 'index.html')),
             'index.html must be generated')
    ensure
      FileUtils.remove_entry(base)
    end
  end

  def test_default_directory_works
    base = Dir.mktmpdir('taskjuggler-tj3man')
    begin
      stdout, stderr, status = run_tj3man('-m', chdir: base)
      assert(status.success?,
             "tj3man failed:\n#{stdout}\n#{stderr}")
      assert(File.exist?(File.join(base, 'index.html')),
             'index.html must be generated into current directory')
    ensure
      FileUtils.remove_entry(base)
    end
  end
end
