#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# = test_issue199_leading_space_resource_name.rb -- The TaskJuggler III Project Management Software
#
# Copyright (c) 2006 - 2026
#               by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of version 2 of the GNU General Public License as
# published by the Free Software Foundation.
#
# Regression test for issue #199: a quoted resource name with a leading
# space, rendered through a taskreport 'resources' column, produced
# "Unexpected token ' '" during rich-text parsing and aborted report
# generation. The leading space becomes a top-level SPACE token inside the
# <nowiki> wrapper that query_resources emits; the rich-text grammar must
# accept leading blanks.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'tmpdir'

require 'taskjuggler/Tj3Config'
require 'taskjuggler/TaskJuggler'

class TestIssue199LeadingSpaceResourceName < Test::Unit::TestCase
  TJP = <<'EOT'
project Issue199 "Issue 199" 2016-10-19 - 2016-11-30

resource r1 " Lead dev "
task t1 "Task one" {
  allocate r1
  duration 2d
}

taskreport tr "tr" {
  formats html
  columns name, resources
}
EOT

  def generate_html
    Dir.mktmpdir('issue199') do |tmpDir|
      tjp = File.join(tmpDir, 'issue199.tjp')
      File.write(tjp, TJP)
      AppConfig.appName = 'taskjuggler3'
      mh = TaskJuggler::MessageHandlerInstance.instance
      mh.reset
      mh.outputLevel = :none
      mh.trapSetup = true
      begin
        tj = TaskJuggler.new
        assert(tj.parse([ tjp ]), 'Parser failed')
        assert(tj.schedule, 'Scheduler failed')
        begin
          ok = tj.generateReports(tmpDir)
        rescue TaskJuggler::TjRuntimeError
          ok = false
        end
        assert(ok, 'Report generation failed (rich-text parse error)')
        File.read(File.join(tmpDir, 'tr.html'))
      ensure
        mh.trapSetup = false
      end
    end
  end

  def test_leading_space_resource_name_renders
    html = generate_html
    assert(html.include?('Lead dev'),
           "Report must contain the resource name, got: #{html}")
  end
end
