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

      startTime = filter(filters, :start)
      endTime = filter(filters, :end)
      startTime = startTime ? to_time(startTime) : project['start']
      endTime = endTime ? to_time(endTime) : project['end']
      startTime = project['start'] if startTime < project['start']
      endTime = project['end'] if endTime > project['end']
      if startTime >= endTime
        raise TjException.new, 'The booking export interval is empty'
      end

      taskPattern = filter(filters, :task)
      resourcePattern = filter(filters, :resource)
      iv = TimeInterval.new(startTime, endTime)

      entries = []
      seen = {}
      project.resources.each do |resource|
        next unless resource.leaf?
        next if seen[resource.fullId]
        seen[resource.fullId] = true
        next unless id_matches?(resourcePattern, resource.fullId)

        resource.getBookings(scenarioIdx, iv, false).each do |booking|
          next unless id_matches?(taskPattern, booking.task.fullId)

          booking.intervals.each do |interval|
            next unless interval.start < iv.end && interval.end > iv.start

            entries << {
              'task' => booking.task.fullId,
              'resource' => resource.fullId,
              'start' => interval.start.to_s('%Y-%m-%dT%H:%M:%S%z'),
              'end' => interval.end.to_s('%Y-%m-%dT%H:%M:%S%z'),
              'hours' => round((interval.end - interval.start) / 3600.0)
            }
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
          'start' => iv.start.to_s('%Y-%m-%dT%H:%M:%S%z'),
          'end' => iv.end.to_s('%Y-%m-%dT%H:%M:%S%z'),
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
      value = value.to_s
      value.empty? ? nil : value
    end

    def self.to_time(value)
      return value if value.is_a?(Time)

      TjTime.new(value.to_s)
    end

    # Match an id against a glob. A pattern also matches any ancestor of the
    # id, so 'team' selects 'team.alice' as well.
    def self.id_matches?(pattern, id)
      return true if pattern.nil?

      parts = id.split('.')
      (0...parts.length).any? do |i|
        File.fnmatch?(pattern, parts[0, i + 1].join('.'))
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
