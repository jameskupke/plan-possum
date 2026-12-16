#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# Regression test for the FY28 handover finding B1: a mandatory allocation
# could be booked partially. A mandatory resource group must book all of its
# leaves or none, and mandatory allocations must get distinct resources.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'tmpdir'
require 'open3'
require 'rbconfig'

require 'taskjuggler/Tj3Config'
require 'taskjuggler/TaskJuggler'

class TestMandatoryAllocationAtomicity < Test::Unit::TestCase
  DEFAULT_RESOURCES = <<~EOT
    resource a "A"
    resource b "B"
    resource c "C"
    resource duo "Pair" {
      resource a2 "A2"
      resource b2 "B2"
    }
  EOT

  def schedule(allocations, resources = DEFAULT_RESOURCES)
    tjp = <<~EOT
      project b1 "B1" 2026-01-05 +1d {
        timezone "UTC"
        timingresolution 60min
        workinghours mon - fri 09:00 - 17:00
        now 2026-01-05
      }
      #{resources}
      task t "T" { effort 2h #{allocations} }
    EOT
    Dir.mktmpdir('b1') do |tmpDir|
      tjpFile = File.join(tmpDir, 'b1.tjp')
      File.write(tjpFile, tjp)
      AppConfig.appName = 'taskjuggler3'
      tj = TaskJuggler.new
      assert(tj.parse([ tjpFile ]), 'Parser failed')
      assert(tj.schedule, 'Scheduler failed')
      project = tj.project
      result = {}
      %w[a b c].each do |id|
        result[id] = project.resource(id).bookedEffort(0)
      end
      duo = project.resource('duo')
      result['duo_a'], result['duo_b'] = duo.kids.map do |resource|
        resource.bookedEffort(0)
      end
      result
    end
  end

  def test_mandatory_group_is_all_or_nothing
    # B2 is on leave, so the mandatory group A2+B2 cannot be satisfied.
    # The alternative C must get the whole effort and nothing is booked
    # half-way into the group.
    resources = <<~EOT
      resource a "A"
      resource b "B"
      resource c "C"
      resource duo "Pair" {
        resource a2 "A2"
        resource b2 "B2" { leaves annual 2026-01-05 - 2026-01-06 }
      }
    EOT
    result = schedule('allocate duo { alternative c mandatory }', resources)
    assert_equal(2, result['c'])
    assert_equal(0, result['duo_a'])
    assert_equal(0, result['duo_b'])
  end

  def test_overlapping_alternatives_get_distinct_resources
    allocations = 'allocate a { alternative b mandatory } ' +
                  'allocate a { mandatory }'
    # A and B share one slot's worth of work instead of double-booking A.
    assert_equal(1, schedule(allocations)['a'])
    assert_equal(1, schedule(allocations)['b'])

    reversed = 'allocate b { alternative a mandatory } ' +
               'allocate a { mandatory }'
    assert_equal(1, schedule(reversed)['a'])
    assert_equal(1, schedule(reversed)['b'])
  end

  def test_mandatory_respects_task_limits
    tjp = <<~EOT
      project b1 "B1" 2026-01-05 +1d {
        timezone "UTC"
        timingresolution 60min
        workinghours mon - fri 09:00 - 17:00
        now 2026-01-05
      }
      #{DEFAULT_RESOURCES}
      task t "T" {
        effort 4h
        limits { dailymax 3h }
        allocate a { mandatory }
        allocate b { mandatory }
      }
    EOT
    Dir.mktmpdir('b1') do |tmpDir|
      tjpFile = File.join(tmpDir, 'b1.tjp')
      File.write(tjpFile, tjp)
      bin = File.expand_path('../bin/possum', __dir__)
      _, _, status = Open3.capture3(
        RbConfig.ruby, bin, '--silent', '--no-reports', tjpFile)
      assert_equal(false, status.success?,
                   'Two mandatory resources per slot must not exceed the ' +
                   'task limit and silently overbook')
    end
  end
end
