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
  #
  # Windows are searched inside the project's working time. Resources must
  # also be on shift and below their upper limits for every slot they use.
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
      scenarioId = options[:scenario] || options['scenario']
      scenarioIdx = scenarioId ? project.scenarioIdx(scenarioId) : 0
      if scenarioIdx.nil?
        raise TjException.new, "Unknown scenario '#{scenarioId}'"
      end

      phases = normalize_phases(team, duration, options[:sequence])
      granularity = project['scheduleGranularity'] / 3600.0
      totalSlots = phases.sum do |phase|
        slots_for(phase[:duration], granularity)
      end
      if phases.empty? || totalSlots <= 0 || granularity <= 0
        return result(false, [],
                      'The requested sequence contains no working time')
      end

      startIdx = clamp_index(project, to_time(startDate))
      endIdx = clamp_index(project, to_time(endDate))
      candidates = []
      if startIdx < endIdx
        idx = startIdx
        while idx < endIdx
          if working?(project, idx)
            added = {}
            endSlot = sequence_end(project, phases, idx, endIdx, scenarioIdx,
                                   granularity, added)
            if endSlot
              startTime = project.idxToDate(idx)
              endTime = project.idxToDate(endSlot)
              candidates << [
                penalty_for(options[:penalty], startTime, endTime),
                idx, endSlot,
                { 'start' => date_string(startTime),
                  'end' => date_string(endTime),
                  'penalty' => penalty_for(options[:penalty], startTime,
                                           endTime) }
              ]
            end
          end
          idx += 1
        end
      end

      feasible = !candidates.empty?
      # Rank first, then keep non-overlapping windows. Scanning every start
      # means a slightly later, penalty-free window is not lost just because
      # an earlier penalized one matched first.
      candidates.sort_by! { |penalty, startIdx_, _, _| [ penalty, startIdx_ ] }
      selected = []
      limit = if options.key?(:limit)
                options[:limit]
              else
                options['limit'] || 20
              end
      candidates.each do |_, startIdx_, endSlot, window|
        break if selected.length >= limit
        next if selected.any? do |_, selectedStart, selectedEnd, _|
          startIdx_ < selectedEnd && endSlot > selectedStart
        end
        selected << [ window['penalty'], startIdx_, endSlot, window ]
      end

      result(feasible, selected.map(&:last),
             feasible ? nil :
               'No window of the requested sequence fits the period')
    end

    def self.result(feasible, windows, reason)
      { 'version' => VERSION, 'feasible' => feasible, 'windows' => windows,
        'reason' => reason }
    end

    def self.normalize_phases(team, duration, sequence)
      phases = sequence || [ { team: team, duration: duration } ]
      phases.map do |phase|
        { team: Array(phase[:team] || phase['team']),
          duration: (phase[:duration] || phase['duration']).to_f }
      end
    end

    def self.to_time(value)
      return value if value.is_a?(TjTime)
      return TjTime.new(value) if value.is_a?(Time)

      TjTime.new(value.to_s)
    end

    def self.clamp_index(project, date)
      date = project['start'] if date < project['start']
      date = project['end'] if date > project['end']
      project.dateToIdx(date)
    end

    def self.working?(project, idx)
      project.isWorkingTime(idx)
    end

    def self.team_available?(project, team, scenarioIdx, idx, added)
      team.all? do |resource|
        resource.allLeaves.all? do |leaf|
          leaf.onShift?(scenarioIdx, idx) &&
            leaf.available?(scenarioIdx, idx) &&
            leaf_limits_ok?(leaf, scenarioIdx, idx, added)
        end
      end
    end

    def self.leaf_limits_ok?(leaf, scenarioIdx, idx, added)
      leaf.upperLimitUsage(scenarioIdx, idx).all? do |limit, used|
        key = [ limit.object_id, limit.sbIndex(idx) ]
        used + added.fetch(key, 0) < limit.value
      end
    end

    def self.record_limits(leaf, scenarioIdx, idx, added)
      leaf.upperLimitUsage(scenarioIdx, idx).each do |limit, _|
        key = [ limit.object_id, limit.sbIndex(idx) ]
        added[key] = added.fetch(key, 0) + 1
      end
    end

    # Number of consecutive working slots from _idx_ where the team is
    # available. Returns [ count, added ] where _added_ only contains the
    # tentative usage when the whole run fit.
    def self.consecutive_slots(project, team, scenarioIdx, idx, endIdx, needed,
                               added)
      local = added.dup
      count = 0
      i = idx
      while i < endIdx && count < needed
        if working?(project, i)
          return [ count, added ] unless team_available?(
            project, team, scenarioIdx, i, local)
          team.each do |resource|
            resource.allLeaves.each do |leaf|
              record_limits(leaf, scenarioIdx, i, local)
            end
          end
          count += 1
        end
        i += 1
      end
      [ count, count == needed ? local : added ]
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

    # End slot of the whole sequence starting at _idx_, or nil.
    def self.sequence_end(project, phases, idx, endIdx, scenarioIdx,
                          granularity, added)
      current = idx
      phases.each do |phase|
        needed = slots_for(phase[:duration], granularity)
        count, newAdded = consecutive_slots(project, phase[:team], scenarioIdx,
                                            current, endIdx, needed, added)
        return nil if count < needed
        added.replace(newAdded)
        current = advance_slots(project, current, needed, endIdx)
      end
      current
    end

    def self.slots_for(hours, granularity)
      return 0 if hours <= 0
      (hours / granularity).ceil
    end

    def self.penalty_for(penalty, startTime, endTime)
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
