# frozen_string_literal: true
# SPDX-License-Identifier: GPL-2.0-only

require 'test/unit'
require 'open3'
require 'rbconfig'
require 'tmpdir'

class TestPossum < Test::Unit::TestCase
  def cli(*args)
    Open3.capture3(RbConfig.ruby, File.expand_path('../bin/possum', __dir__), *args)
  end

  def test_commands_identify_themselves
    %w[man client daemon web ss-receiver ss-sender ts-receiver ts-sender ts-summary].each do |name|
      out, err, status = cli(name, '--version')
      assert_predicate status, :success?, err
      assert_match(/^possum #{name} \(Plan Possum\) /, out)
    end
    out, err, status = cli('--help')
    assert_predicate status, :success?, err
    assert_include out, 'Usage: possum '
    assert_include out, 'possum man'
  end

  def test_scheduler_and_keyword_help
    Dir.mktmpdir do |dir|
      file = File.join(dir, 'man.tjp')
      File.write(file, "project p \"Demo\" 2027-03-01 +2w\ntask t \"Work\" { duration 1d }\n")
      _, err, status = cli('--silent', '--check-syntax', file)
      assert_predicate status, :success?, err
      _, _, status = cli('--silent', '--check-syntax', file + '.missing')
      assert_false status.success?
    end
    out, err, status = cli('man', '--silent', 'task')
    assert_predicate status, :success?, err
    assert_match(/task/, out)
  end
end
