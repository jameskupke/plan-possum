#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# = test_audit10_propertylist_sort_fatal.rb -- TaskJuggler III
#
# Regression test for audit-10: PropertyList#sortInternal called
# MessageHandler#fatal with one argument, causing an ArgumentError
# ("wrong number of arguments") that masked the real sort error.

require 'test/unit'
require 'open3'
require 'rbconfig'
require 'tmpdir'

class TestAudit10PropertyListSortFatal < Test::Unit::TestCase
  TJP = <<~'EOT'
    project issue125 "Issue" 2013-11-01 +2m {
      timeformat "%Y-%m-%d"
      extend task { date Due "Due" }
    }
    task test_project "Test Project" {
      task t1 "Task 1 Unset" { }
      task t2 "Task 2 Set" { Due 2013-12-01 }
    }
    taskreport sortdown "SortDown" {
      formats html
      columns name, Due
      sorttasks Due.down
    }
  EOT

  def test_sort_by_unset_extended_date_reports_underlying_error
    Dir.mktmpdir('audit10') do |dir|
      tjp = File.join(dir, 'date.tjp')
      File.write(tjp, TJP)
      output, status = Open3.capture2e(RbConfig.ruby,
                                     File.expand_path('../bin/tj3', __dir__),
                                     '--silent', tjp, chdir: dir)
      assert_equal(1, status.exitstatus,
                   "tj3 must exit 1 on sort failure:\n#{output}")
      assert_match(/Fatal:.*List sort failed:.*Attribute 'Due' of property 'test_project(\.t1)?' has undefined value\./m,
                   output,
                   "underlying sort error must be reported:\n#{output}")
      refute_match(/wrong number of arguments/i, output,
                  "must not mask with ArgumentError:\n#{output}")
      refute_match(/bug in TaskJuggler/i, output,
                  "must not trigger crash trap:\n#{output}")
      assert_equal(1, output.scan(/Fatal:/).size,
                   "exactly one Fatal line expected:\n#{output}")
    end
  end
end