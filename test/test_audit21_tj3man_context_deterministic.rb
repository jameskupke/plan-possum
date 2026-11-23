#!/usr/bin/env ruby -w
# frozen_string_literal: true
# encoding: UTF-8

require 'test/unit'
require 'open3'
require 'rbconfig'
require 'fileutils'
require 'tmpdir'

class TestAudit21Tj3ManContextDeterministic < Test::Unit::TestCase
  REPOSITORY = File.expand_path('..', __dir__)

  def context_cells(dir)
    cells = {}
    Dir.glob(File.join(dir, '*.html')).each do |path|
      html = File.read(path)
      match = html.match(/Context<\/td>\s*<td[^>]*>(.*?)<\/td>/m)
      cells[File.basename(path)] = match ? match[1].strip : ''
    end
    cells
  end

  def run_tj3man(mode, out_dir)
    lib = File.join(REPOSITORY, 'lib')
    script = File.join(REPOSITORY, 'bin', 'tj3man')
    if mode == :bundle
      Open3.capture3('bundle', 'exec', 'ruby', '-I', lib, script,
                     '-m', '-d', out_dir, chdir: REPOSITORY)
    else
      Open3.capture3(RbConfig.ruby, '-I', lib, script,
                     '-m', '-d', out_dir)
    end
  end

  def test_context_lists_identical_between_invocation_modes
    base = Dir.mktmpdir('taskjuggler-audit21')
    bundle_dir = File.join(base, 'bundle')
    plain_dir = File.join(base, 'plain')
    FileUtils.mkdir_p(bundle_dir)
    FileUtils.mkdir_p(plain_dir)
    begin
      _o, e, s = run_tj3man(:bundle, bundle_dir)
      assert(s.success?, "bundle exec tj3man failed:\n#{e}")
      _o, e, s = run_tj3man(:plain, plain_dir)
      assert(s.success?, "plain ruby tj3man failed:\n#{e}")

      bundle_cells = context_cells(bundle_dir)
      plain_cells = context_cells(plain_dir)

      assert_equal(bundle_cells.keys.sort, plain_cells.keys.sort,
                   'generated file sets differ between invocation modes')

      first_diff = nil
      bundle_cells.each do |file, value|
        next if value == plain_cells[file]
        first_diff = [file, value, plain_cells[file]]
        break
      end
      assert_nil(first_diff,
                 "Context lists differ for #{first_diff&.first}:\n" \
                 "bundle: #{first_diff&.[](1)}\n" \
                 "plain:  #{first_diff&.[](2)}")
    ensure
      FileUtils.remove_entry(base)
    end
  end
end
