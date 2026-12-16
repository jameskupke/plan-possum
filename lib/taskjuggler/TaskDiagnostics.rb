#!/usr/bin/env ruby -w
# frozen_string_literal: true
# encoding: UTF-8
#
# = TaskDiagnostics.rb -- The TaskJuggler III Project Management Software
#
# Copyright (c) 2006 - 2026
#               by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of version 2 of the GNU General Public License as
# published by the Free Software Foundation.
#

class TaskJuggler

  # Read-only explanation of why a task started later than its own
  # constraints would allow. It never changes the schedule.
  module TaskDiagnostics

    VERSION = 1

    def self.explain(task, scenarioIdx = 0)
      { 'version' => VERSION }.merge(task.explainDelay(scenarioIdx))
    end

  end

end
