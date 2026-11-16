#!/usr/bin/env ruby -w
# frozen_string_literal: true
# encoding: UTF-8
#
# = test_SheetHandlerBase.rb -- The TaskJuggler III Project Management Software
#
# Copyright (c) 2026 by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of version 2 of the GNU General Public License as
# published by the Free Software Foundation.
#

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'tmpdir'
require 'test/unit'

require 'taskjuggler/MessageHandler'
require 'taskjuggler/SheetHandlerBase'

class TaskJuggler

class TestSheetHandlerBase < Test::Unit::TestCase

  class Handler < SheetHandlerBase
    def initialize(scmCommand)
      super('test')
      @scmCommand = scmCommand
      @outputLevel = 0
      @logLevel = 0
    end
  end

  def test_metacharacters_stay_arguments
    Dir.mktmpdir do |dir|
      out = File.join(dir, 'args')
      marker = File.join(dir, 'pwned')
      cmd = %q(ruby -e 'File.write(ARGV.shift, ARGV.join(" "))') +
            " #{out} %m %f"
      Handler.new(cmd).addToScm("me`sage`", "a b; touch #{marker}")
      # The placeholders reached the command as single literal arguments.
      assert_equal("me`sage` a b; touch #{marker}", File.read(out))
      # And the shell never executed the injected part.
      assert(!File.exist?(marker))
    end
  end

  def test_failed_command_raises
    assert_raises(TjRuntimeError) do
      Handler.new('false %f').addToScm('msg', 'ignored')
    end
  end

end

end
