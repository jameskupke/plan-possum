# frozen_string_literal: true
# SPDX-License-Identifier: GPL-2.0-only

require 'test/unit'
require 'open3'
require 'rbconfig'
require 'tmpdir'

class TestPossum < Test::Unit::TestCase
  def cli(*args, **options)
    Open3.capture3(RbConfig.ruby, File.expand_path('../bin/possum', __dir__), *args, **options)
  end

  def test_library_entry_point_generates_the_bundled_schedule
    project = File.expand_path('../examples/Shed/shed.plan', __dir__)
    Dir.mktmpdir do |dir|
      _, err, status = Open3.capture3(RbConfig.ruby, '-I', File.expand_path('../lib', __dir__),
                                     '-e', <<~'RUBY', project, chdir: dir)
        require 'plan-possum'
        require 'taskjuggler/TaskJuggler'
        abort unless PlanPossum.equal?(TaskJuggler)
        plan = PlanPossum.new
        abort unless plan.parse(ARGV) && plan.schedule && plan.generateReports
      RUBY
      assert_predicate status, :success?, err
      assert_include File.read(File.join(dir, 'schedule.html')), 'Paint the shed'
    end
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
    %w[.plan .planinc .tjp .tji].each { |suffix| assert_include out, suffix }
  end

  def test_exports_and_freeze_follow_the_master_not_the_include
    [%w[plan planinc crew.tji], %w[tjp tji crew.planinc]].each do |master, ext, crew|
      Dir.mktmpdir do |dir|
        Dir.chdir(dir) do
          file = "shed.1.#{master}"

          File.write(crew, "resource crew \"Crew\"\n")
          File.write(file, <<~PLAN)
            project shed "Shed" 2027-03-01 +2w {
              scenario plan "Plan"
              trackingscenario plan
            }
            include "#{crew}"
            task frame "Frame" { effort 1d allocate crew }
            export "full" {}
            export "part" { definitions tasks }
            timesheetreport "sheet" { period 2027-03-01 +1w }
            statussheetreport "status" { period 2027-03-01 +1w }
          PLAN
          _, err, status = cli('--silent', '--freeze', '--freezedate', '2027-03-05', file)
          assert_predicate status, :success?, err
          assert_equal [file, crew, "full.#{master}", "part.#{ext}", 'sheet.tji', 'status.tji',
                        "shed.1-header.#{ext}", "shed.1-bookings.#{ext}"].sort,
                       Dir.children('.').sort
        end
      end
    end
  end

  def test_stdin_keeps_legacy_export_names
    Dir.mktmpdir do |dir|
      _, err, status = cli('--silent', '-o', dir, '.', stdin_data: <<~PLAN)
        project p "Demo" 2027-03-01 +2w
        task t "Build" { duration 1d }
        export "copy"
        export "partial" { definitions tasks }
      PLAN
      assert_predicate status, :success?, err
      assert_equal %w[copy.tjp partial.tji], Dir.children(dir).sort
    end
  end

  def test_project_and_include_suffixes_are_not_interchangeable
    Dir.mktmpdir do |dir|
      file = File.join(dir, 'shed.plan')
      File.write(file, "project shed \"Shed\" 2027-03-01 +2w\ninclude \"crew.plan\"\n")
      File.write(File.join(dir, 'crew.plan'), "resource crew \"Crew\"\n")
      _, err, status = cli('--silent', '--check-syntax', file)
      assert_false status.success?
      assert_include err, '.planinc or .tji'
      File.rename(file, file + 'inc')
      _, err, status = cli('--silent', '--check-syntax', file + 'inc')
      assert_false status.success?
      assert_include err, '.plan or .tjp'
    end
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
