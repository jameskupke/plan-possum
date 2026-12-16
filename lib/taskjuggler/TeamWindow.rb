#!/usr/bin/env ruby -w
# frozen_string_literal: true
# encoding: UTF-8
#
# = TeamWindow.rb -- The TaskJuggler III Project Management Software
#
# Copyright (c) 2006 - 2026
#               by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of version 2 of the GNU General Public License as
# published by the Free Software Foundation.
#

require 'taskjuggler/TjTime'

class TaskJuggler

  # Opt-in helper for release planning: find exact windows in which a team,
  # or a sequence of teams, is available for the requested working time.
  # This only reads the schedule and calendars; it changes nothing.
  module TeamWindow

    VERSION = 1

    # Find windows between _startDate_ and _endDate_ for _team_ (an Array of
    # Resource objects) that provide _duration_ hours of working time.
    #
    # Options:
    #   :sequence - Array of { :team => [ Resource ], :duration => hours }
    #               phases that must run one after another. Overrides team and
    #               duration.
    #   :penalty  - Proc(startTime, endTime) or Hash of TimeInterval => number
    #               used to rank windows. Lower is better, then earlier start.
    #   :limit    - Maximum number of windows to return (default 20).
    #   :scenario - Scenario id. Defaults to the first scenario.
    def self.find(project, team, startDate, endDate, duration, options = {})
      scenarioId = options[:scenario]
      scenarioIdx = scenarioId ? project.scenarioIdx(scenarioId) : 0
      if scenarioIdx.nil?
        raise TjException.new, "Unknown scenario '#{scenarioId}'"
      end

      phases = normalize_phases(team, duration, options[:sequence])
      startIdx = clamp_index(project, to_time(startDate))
      endIdx = clamp_index(project, to_time(endDate))
      granularity = project['scheduleGranularity'] / 3600.0

      windows = []
      if startIdx < endIdx && granularity > 0
        idx = startIdx
        while idx < endIdx
          unless working?(project, idx)
            idx += 1
            next
          end

          if phase_fits?(project, phases, 0, idx, endIdx, scenarioIdx,
                         granularity)
            totalSlots = phases.sum do |phase|
              slots_for(phase[:duration], granularity)
            end
            endSlot = advance_slots(project, idx, totalSlots, endIdx)
            windows << {
              'start' => date_string(project.idxToDate(idx)),
              'end' => date_string(project.idxToDate(endSlot)),
              'penalty' => penalty_for(project, options[:penalty],
                                       project.idxToDate(idx),
                                       project.idxToDate(endSlot))
            }
            # Windows are non-overlapping.
            idx = endSlot
          else
            idx += 1
          end
        end
      end

      windows.sort_by! { |window| [ window['penalty'], window['start'] ] }
      windows = windows.first(options[:limit] || 20)

      {
        'version' => VERSION,
        'feasible' => !windows.empty?,
        'windows' => windows,
        'reason' => windows.empty? ?
          'No window of the requested sequence fits the period' : nil
      }
    end

    def self.normalize_phases(team, duration, sequence)
      phases = sequence || [ { team: team, duration: duration } ]
      phases.map do |phase|
        { team: Array(phase[:team] || phase['team']),
          duration: (phase[:duration] || phase['duration']).to_f }
      end
    end

    def self.to_time(value)
      value.is_a?(Time) ? value : TjTime.new(value.to_s)
    end

    def self.clamp_index(project, date)
      date = project['start'] if date < project['start']
      date = project['end'] if date > project['end']
      project.dateToIdx(date)
    end

    def self.working?(project, idx)
      project.isWorkingTime(project.idxToDate(idx))
    end

    def self.team_available?(project, team, scenarioIdx, idx)
      team.all? do |resource|
        resource.allLeaves.all? do |leaf|
          leaf.available?(scenarioIdx, idx)
        end
      end
    end

    # Number of consecutive working slots from _idx_ where the team is
    # available, stopping at _needed_ or at the first unavailable slot.
    def self.consecutive_slots(project, team, scenarioIdx, idx, endIdx, needed)
      count = 0
      i = idx
      while i < endIdx && count < needed
        if working?(project, i)
          return count unless team_available?(project, team, scenarioIdx, i)
          count += 1
        end
        i += 1
      end
      count
    end

    # Index after _slots_ working slots, skipping non-working time.
    def self.advance_slots(project, idx, slots, endIdx)
      i = idx
      seen = 0
      while i < endIdx && seen < slots
        seen += 1 if working?(project, i)
        i += 1
      end
      i
    end

    def self.phase_fits?(project, phases, phaseIdx, idx, endIdx, scenarioIdx,
                         granularity)
      return true if phaseIdx >= phases.length

      phase = phases[phaseIdx]
      needed = slots_for(phase[:duration], granularity)
      if needed > 0 &&
         consecutive_slots(project, phase[:team], scenarioIdx, idx, endIdx,
                           needed) < needed
        return false
      end

      phase_fits?(project, phases, phaseIdx + 1,
                  advance_slots(project, idx, needed, endIdx), endIdx,
                  scenarioIdx, granularity)
    end

    def self.slots_for(hours, granularity)
      return 0 if hours <= 0
      (hours / granularity).ceil
    end

    def self.penalty_for(project, penalty, startTime, endTime)
      return 0.0 unless penalty
      if penalty.respond_to?(:call)
        penalty.call(startTime, endTime).to_f
      elsif penalty.is_a?(Hash)
        penalty.sum do |interval, value|
          interval.start < endTime && interval.end > startTime ? value : 0
        end.to_f
      else
        0.0
      end
    end

    def self.date_string(date)
      date.to_s('%Y-%m-%dT%H:%M:%S%z')
    end

  end

end
