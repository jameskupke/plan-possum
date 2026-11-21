#!/usr/bin/env ruby -w
# frozen_string_literal: true
# encoding: UTF-8
#
# = AccountScenario.rb -- The TaskJuggler III Project Management Software
#
# Copyright (c) 2006, 2007, 2008, 2009, 2010, 2011, 2012, 2013, 2014
#               by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of version 2 of the GNU General Public License as
# published by the Free Software Foundation.
#

require 'taskjuggler/ScenarioData'

class TaskJuggler

  # This class handles the scenario specific features of a Account object.
  class AccountScenario < ScenarioData

    def initialize(account, scenarioIdx, attributes)
      super
      %w( credits interest interestperiod ).each do |attr|
        @property[attr, @scenarioIdx]
      end
    end

    def query_balance(query)
      # The account balance is the turnover from project start (index 0) to
      # the start of the query period. It's the start because that's what the
      # label in the column header says.
      startIdx = 0
      endIdx = @project.dateToIdx(query.start)

      query.sortable = query.numerical = amount = turnover(startIdx, endIdx)
      query.string = query.currencyFormat.format(amount)
    end

    def query_turnover(query)
      startIdx = @project.dateToIdx(query.start)
      endIdx = @project.dateToIdx(query.end)

      query.sortable = query.numerical = amount = turnover(startIdx, endIdx)
      query.string = query.currencyFormat.format(amount)
    end

    def turnover(startIdx, endIdx)
      return rawTurnover(startIdx, endIdx) if @interest == 0.0

      # Interest credits are turnover too, so the turnover of an interval
      # is the difference of the compound balances at its endpoints.
      interestBalance(endIdx) - interestBalance(startIdx)
    end

    private

    # Balance at scoreboard index _idx_ including compound interest. The
    # rate is applied to the balance accumulated so far at the start of
    # each calendar month/year, so interest earns interest in later
    # periods. The per-boundary balances are computed once and cached.
    def interestBalance(idx)
      unless @interestIdxs
        nextPeriod = @interestperiod == :permonth ? :sameTimeNextMonth :
                                                  :sameTimeNextYear
        b = @interestperiod == :permonth ? @project['start'].beginOfMonth :
                                           @project['start'].beginOfYear
        b = b.send(nextPeriod) while b <= @project['start']
        idxs = []
        balances = []
        prevIdx = 0
        balance = 0.0
        # shortcut: partial first/last periods get the full rate, upgrade
        # to day-count proration if bank-exact interest is ever needed.
        while b <= @project['end']
          bIdx = @project.dateToIdx(b)
          balance = (balance + rawTurnover(prevIdx, bIdx)) * (1.0 + @interest)
          idxs << bIdx
          balances << balance
          prevIdx = bIdx
          b = b.send(nextPeriod)
        end
        # Publish the guard variable last so concurrent readers never see
        # a partially filled cache.
        @interestBalances = balances
        @interestIdxs = idxs
      end
      i = @interestIdxs.rindex { |bIdx| bIdx <= idx }
      if i
        @interestBalances[i] + rawTurnover(@interestIdxs[i], idx)
      else
        rawTurnover(0, idx)
      end
    end

    # Compute the turnover for the period between _startIdx_ end _endIdx_.
    # TODO: This method is horribly inefficient!
    def rawTurnover(startIdx, endIdx)
      amount = 0.0

      # Accumulate the amounts that were directly credited to the account
      # during the given interval.
      unless @credits.empty?
        # For this, we need the real dates again. Conver the indices back to
        # dates.
        startDate = @project.idxToDate(startIdx)
        endDate = @project.idxToDate(endIdx)

        @credits.each do |credit|
          if startDate <= credit.date && credit.date < endDate
            amount += credit.amount
          end
        end
      end

      if @property.container?
        if @property.adoptees.empty?
          # Normal case. Accumulate turnover of child accounts.
          @property.children.each do |child|
            amount += child.turnover(@scenarioIdx, startIdx, endIdx)
          end
        else
          # Special case for meta account that is used to calculate a balance.
          # The first adoptee is the top-level cost account, the second the
          # top-level revenue account.
          amount +=
            -@property.adoptees[0].turnover(@scenarioIdx, startIdx, endIdx) +
            @property.adoptees[1].turnover(@scenarioIdx, startIdx, endIdx)
        end
      else
        case @property.get('aggregate')
        when :tasks
          @project.tasks.each do |task|
            amount += task.turnover(@scenarioIdx, startIdx, endIdx, @property,
                                    nil, false)
          end
        when :resources
          @project.resources.each do |resource|
            next unless resource.leaf?

            amount += resource.turnover(@scenarioIdx, startIdx, endIdx,
                                        @property, nil, false)
          end
        else
          raise "Unknown aggregation type #{@property.get('aggregate')}"
        end
      end
      amount
    end

  end

end
