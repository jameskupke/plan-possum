#!/usr/bin/env ruby -w
# frozen_string_literal: true
# encoding: UTF-8
#
# = BookingExport.rb -- The TaskJuggler III Project Management Software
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

  # Versioned, filterable export of the scheduled bookings. This is a
  # read-only view on the scoreboards; it never changes a schedule.
  module BookingExport

    # Bump this when the shape of the returned data changes.
    VERSION = 1

    # Return a Hash with the schema version, the applied filters, one entry
    # per booking interval and a compact summary.
    #
    # Supported filters (Symbol or String keys):
    #   :task     - task id glob. Parent ids also match their children.
    #   :resource - resource id glob. Parent ids also match their children.
    #   :start    - start date/time of the reported interval.
    #   :end      - end date/time of the reported interval.
    #   :scenario - scenario id. Defaults to the first scenario.
    def self.export(project, filters = {})
      scenarioId = filter(filters, :scenario)
      scenarioIdx = scenarioId ? project.scenarioIdx(scenarioId) : 0
      if scenarioIdx.nil?
        raise TjException.new, "Unknown scenario '#{scenarioId}'"
      end

      taskPattern = filter(filters, :task)
      resourcePattern = filter(filters, :resource)

      requestedStart = filter(filters, :start)
      requestedEnd = filter(filters, :end)
      rawStart = requestedStart ? to_time(requestedStart) : project['start']
      rawEnd = requestedEnd ? to_time(requestedEnd) : project['end']
      if rawStart >= rawEnd
        raise TjException.new, 'The booking export interval is empty'
      end

      startTime = [ rawStart, project['start'] ].max
      endTime = [ rawEnd, project['end'] ].min
      empty = startTime >= endTime
      if empty
        filterStart = rawStart
        filterEnd = rawEnd
      else
        filterStart = startTime
        filterEnd = endTime
      end

      entries = []
      unless empty
        iv = TimeInterval.new(startTime, endTime)
        # Include the slot that contains a non-aligned end so no booking is
        # lost; the emitted intervals are clipped to the requested range.
        queryEnd = [ endTime + project['scheduleGranularity'],
                     project['end'] ].min
        queryIv = TimeInterval.new(startTime, queryEnd)

        seen = {}
        project.resources.each do |resource|
          next unless resource.leaf?
          next if seen[resource.fullId]
          seen[resource.fullId] = true
          next unless property_matches?(resourcePattern, resource)

          resource.getBookings(scenarioIdx, queryIv, false).each do |booking|
            next unless property_matches?(taskPattern, booking.task)

            booking.intervals.each do |interval|
              intervalStart = [ interval.start, iv.start ].max
              intervalEnd = [ interval.end, iv.end ].min
              next if intervalStart >= intervalEnd

              entries << {
                'task' => booking.task.fullId,
                'resource' => resource.fullId,
                'start' => intervalStart.to_s('%Y-%m-%dT%H:%M:%S%z'),
                'end' => intervalEnd.to_s('%Y-%m-%dT%H:%M:%S%z'),
                'hours' => round((intervalEnd - intervalStart) / 3600.0)
              }
            end
          end
        end
      end
      entries.sort_by! { |entry| [ entry['start'], entry['task'],
                                   entry['resource'] ] }

      {
        'version' => VERSION,
        'project' => project['projectid'],
        'scenario' => project.scenario(scenarioIdx).get('id'),
        'filters' => {
          'task' => taskPattern,
          'resource' => resourcePattern,
          'start' => filterStart.to_s('%Y-%m-%dT%H:%M:%S%z'),
          'end' => filterEnd.to_s('%Y-%m-%dT%H:%M:%S%z'),
          'scenario' => project.scenario(scenarioIdx).get('id')
        },
        'bookings' => entries,
        'summary' => summarize(entries)
      }
    end

    # Compact aggregate of an export's booking entries.
    def self.summarize(entries)
      byTask = Hash.new(0.0)
      byResource = Hash.new(0.0)
      entries.each do |entry|
        byTask[entry['task']] += entry['hours']
        byResource[entry['resource']] += entry['hours']
      end

      {
        'entries' => entries.length,
        'hours' => round(entries.sum { |entry| entry['hours'] }),
        'by_task' => sorted_rounded(byTask),
        'by_resource' => sorted_rounded(byResource)
      }
    end

    def self.filter(filters, key)
      value = filters[key] || filters[key.to_s]
      return nil if value.nil?
      return nil if value.respond_to?(:empty?) && value.empty?
      # Keep Time/TjTime values intact for the date filters.
      return value if key == :start || key == :end

      value.to_s
    end

    def self.to_time(value)
      return value if value.is_a?(TjTime)
      return TjTime.new(value) if value.is_a?(Time)

      TjTime.new(value.to_s)
    end

    # Match a property against a glob. A pattern also matches any ancestor,
    # so 'team' selects 'team.alice' and a flat-namespace child 'alice' whose
    # parent is 'team'.
    def self.property_matches?(pattern, property)
      return true if pattern.nil?

      ([ property ] + property.ancestors(true)).any? do |node|
        File.fnmatch?(pattern, node.fullId)
      end
    end

    def self.round(value)
      value.round(6)
    end

    def self.sorted_rounded(hash)
      hash.keys.sort.each_with_object({}) do |key, result|
        result[key] = round(hash[key])
      end
    end

  end

end
