#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# Pins the documented difference between the default per-slot selection and
# 'persistent' (FY28 handover finding D1): minloaded re-evaluates every slot
# and alternates between equally loaded alternatives; persistent keeps one.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'tmpdir'

require 'taskjuggler/Tj3Config'
require 'taskjuggler/TaskJuggler'

class TestMinLoadedPersistence < Test::Unit::TestCase
  def schedule(allocation)
    tjp = <<~EOT
      project d1 "D1" 2026-01-05 +1d {
        timezone "UTC"
        timingresolution 60min
        workinghours mon - fri 09:00 - 17:00
        now 2026-01-05
      }
      resource a "A"
      resource b "B"
      task t "T" { effort 4h allocate a { alternative b select minloaded #{allocation} } }
    EOT
    Dir.mktmpdir('d1') do |tmpDir|
      tjpFile = File.join(tmpDir, 'd1.tjp')
      File.write(tjpFile, tjp)
      AppConfig.appName = 'taskjuggler3'
      tj = TaskJuggler.new
      assert(tj.parse([ tjpFile ]), 'Parser failed')
      assert(tj.schedule, 'Scheduler failed')
      project = tj.project
      # One booked slot is one hour at this resolution.
      %w[a b].map { |id| project.resource(id).bookedEffort(0) }
    end
  end

  def test_minloaded_alternates_without_persistent
    assert_equal([ 2.0, 2.0 ], schedule(''))
  end

  def test_persistent_keeps_one_resource
    assert_equal([ 4.0, 0.0 ], schedule('persistent'))
  end
end
