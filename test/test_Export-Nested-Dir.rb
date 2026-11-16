#!/usr/bin/env ruby -w
# frozen_string_literal: true
# encoding: UTF-8
#
# = test_Export-Nested-Dir.rb -- The TaskJuggler III Project Management Software
#
# Regression test for issue #299: writing a report into a not yet existing
# (nested) directory must create the directory instead of failing with
# "Cannot write to file ...".
#

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0
$:.unshift File.dirname(__FILE__)

require 'tmpdir'
require 'fileutils'
require 'test/unit'

require 'MessageChecker'
require 'taskjuggler/TaskJuggler'

class TaskJuggler

  class TestExportNestedDir < Test::Unit::TestCase

    include MessageChecker

    PROJECT = <<'EOT'
project foo "Foo" "1.0" 2024-01-01 +1d { }
resource dev "Dev"
task t1 "T1" { effort 1d allocate dev }
EOT

    EXPORT = <<'EOT'
export "Internal/project" {
  formats tjp
  definitions tasks
  taskattributes complete, flags, note, booking
  resourceattributes -
}
EOT

    def test_ExportIntoNonExistingDirectory
      Dir.mktmpdir('tj3_test_nested_dir') do |dir|
        projectFile = File.join(dir, 'project.tjp')
        File.write(projectFile, PROJECT)
        reportFile = File.join(dir, 'export.tjp')
        File.write(reportFile, EXPORT)

        (mh = TaskJuggler::MessageHandlerInstance.instance).reset
        mh.outputLevel = :none
        mh.trapSetup = true
        # Generate the report from within the temp dir so that the relative
        # report file name 'Internal/project' resolves there.
        oldDir = Dir.pwd
        Dir.chdir(dir)
        begin
          tj = TaskJuggler.new
          assert(tj.parse([projectFile, reportFile]), 'Parser failed')
          assert(tj.schedule, 'Scheduler failed')
          tj.project.reports.each do |report|
            begin
              assert(tj.generateReport(report.fullId, false),
                     "Report generation failed for #{report.fullId}")
            rescue TaskJuggler::TjRuntimeError
              flunk("Writing report #{report.fullId} failed: " +
                    mh.messages.map(&:to_s).join('; '))
            end
          end
          result = File.join(dir, 'Internal', 'project.tji')
          assert(File.file?(result), "#{result} was not created")
          assert_match(/task t1/, File.read(result),
                       "#{result} does not contain the exported tasks")
          assert(mh.messages.empty?, 'Unexpected error or warning messages')
        ensure
          Dir.chdir(oldDir)
          mh.trapSetup = false
        end
      end
    end

  end

end
