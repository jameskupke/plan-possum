#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# = test_issue268_tutorial_depends.rb -- The TaskJuggler III Project Management Software
#
# Copyright (c) 2006 - 2026
#               by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of version 2 of the GNU General Public License as
# published by the Free Software Foundation.
#
# Regression test for issue #268: the Tutorial manual claimed the database
# task carries a depends attribute with a two-exclamation-mark relative ID,
# but the included example snippets showed no depends declaration at all.
# The dependency is actually declared once in the enclosing software task
# ('depends !spec') and inherited by all its subtasks. The declaration must
# be visible in the rendered 'software' snippet and the prose must describe
# that mechanism with the correct relative-ID scoping.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'

require 'taskjuggler/TjpExample'

class TestIssue268TutorialDepends < Test::Unit::TestCase
  def setup
    root = File.join(File.dirname(__FILE__), '..')
    @example = TaskJuggler::TjpExample.new
    @example.open(File.join(root, 'test', 'TestSuite', 'Syntax', 'Correct',
                            'tutorial.tjp'))
    @manual = File.read(File.join(root, 'manual', 'Tutorial'))
  end

  def test_depends_declaration_visible_in_software_snippet
    assert_match(/^\s*depends !spec\s*$/, @example.to_s('software'),
                 'The container-level dependency must be visible in the ' +
                 'rendered software snippet')
    # The database task itself has no depends; it inherits the container's.
    assert_no_match(/^\s*depends\b/, @example.to_s('database'))
  end

  def test_prose_describes_container_dependency
    prose = @manual.split('<[example file="tutorial" tag="database"]>')[1]
    assert_not_nil(prose)
    prose = prose.split('<[example file="tutorial" tag="gui"]>')[0]
    prose = prose.gsub(/\s+/, ' ')
    assert_no_match(/two exclamation marks/, prose)
    assert_match(/inherit/, prose)
    assert_match(/(single|one) exclamation mark/, prose)
    assert_match(/AcSo/, prose)
  end

  def test_relative_id_prose_not_regressed
    assert_match(/''''!deliveries\.start'''' is expanded to ''''AcSo\.deliveries\.start''''/,
                 @manual.gsub(/\s+/, ' '))
  end
end
