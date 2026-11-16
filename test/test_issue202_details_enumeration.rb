#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# = test_issue202_details_enumeration.rb -- The TaskJuggler III Project Management Software
#
# Copyright (c) 2006 - 2026
#               by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of version 2 of the GNU General Public License as
# published by the Free Software Foundation.
#
# Regression test for issue #202: the reporter claimed that '#' lines in a
# status details text are stripped as TJP comments, making rich-text
# enumerations ('# item') impossible. They are not: comment stripping only
# happens in the :tjp scanner mode, while string content ('"..."', '-8<-
# ... ->8-') is scanned in string modes where no comment rule exists. The
# '#' lines reach the rich-text parser and become enumerations, exactly as
# documented in the manual (Rich Text Attributes, Block Markups).

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'tmpdir'

require 'taskjuggler/TaskJuggler'

class TestIssue202DetailsEnumeration < Test::Unit::TestCase
  TJP = <<'EOT'
project Issue202 "Issue 202" "1.0" 2026-01-05 +4w {
  scenario plan "Plan"
  trackingscenario plan
}

resource r1 "R1"

task t1 "Task1" {
  effort 1h
  allocate r1
}

statussheet r1 2026-01-05 +2w {
  task t1 {
    status green "All fine" {
      details -8<-
# Enum item one
# Enum item two
->8-
    }
  }
}
EOT

  def details_html
    Dir.mktmpdir('issue202') do |tmpDir|
      tjp = File.join(tmpDir, 'issue202.tjp')
      File.write(tjp, TJP)
      AppConfig.appName = 'taskjuggler3'
      tj = TaskJuggler.new
      assert(tj.parse([ tjp ]), 'Parser failed')
      je = tj.project['journal'].entries.first
      assert_not_nil(je, 'No journal entry created')
      assert_not_nil(je.details, 'No details text')
      je.details.to_html.to_s
    end
  end

  def test_enumeration_survives_in_details
    html = details_html
    # The two '#' lines must become an ordered list, not be eaten as
    # comments nor degrade to plain text.
    assert(html.include?('<ol>'), "Expected <ol> in details HTML: #{html}")
    assert_equal(2, html.scan('<li>').length,
                 "Expected 2 list items in details HTML: #{html}")
  end
end
