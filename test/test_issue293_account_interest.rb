#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# = test_issue293_account_interest.rb -- The TaskJuggler III Project Management Software
#
# Copyright (c) 2006 - 2025
#               by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of version 2 of the GNU General Public License as
# published by the Free Software Foundation.
#
# Regression test for issue #293: accounts could not grow money by a
# percentage rate. The new `interest <rate>% permonth|peryear` account
# attribute applies the rate to the accumulated balance at the start of
# every calendar month/year, so interest itself earns interest in later
# periods (compound interest). `interest 12% peryear` is 12% APY with
# annual compounding; `interest 1% permonth` is a 12% nominal annual rate
# compounded monthly.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'
require 'fileutils'
require 'tmpdir'

require 'taskjuggler/Tj3Config'
require 'taskjuggler/TaskJuggler'

class TestIssue293AccountInterest < Test::Unit::TestCase
  # 13 months so the monthly columns include 2025-01-01, where the 12th
  # compounding period of a 2024-01-01 deposit completes.
  FRAME_13M = <<'EOT'
project p293 "Interest" "1.0" 2024-01-01 +13m {
  timezone "UTC"
  currency "USD"
  currencyformat "(" ")" "," "." 2
}
EOT
  # 25 months so two annual compounding boundaries (2025-01-01 and
  # 2026-01-01) fall into the report.
  FRAME_25M = <<'EOT'
project p293 "Interest" "1.0" 2024-01-01 +25m {
  timezone "UTC"
  currency "USD"
  currencyformat "(" ")" "," "." 2
}
EOT
  REPORT = <<'EOT'
task dummy "Dummy" { start 2024-01-01 duration 1d }
accountreport "Bal" {
  formats csv
  columns name, monthly
}
EOT
  # The issue #293 P8 probe project: a static deposit without interest.
  CONTROL_TJP = <<'EOT'
project p293 "Probe" "1.0" 2024-01-01 +1y {
  timezone "UTC"
  currency "USD"
  currencyformat "(" ")" "," "." 0
}
account savings "Savings" {
  credits 2024-01-01 "deposit" 1000.0
}
task dummy "Dummy" { start 2024-01-01 duration 1d }
accountreport "Bal" {
  formats csv
  columns name, monthly
}
EOT
  CONTROL_CSV = <<'EOT'
"Name";"2024-01-01";"2024-02-01";"2024-03-01";"2024-04-01";"2024-05-01";"2024-06-01";"2024-07-01";"2024-08-01";"2024-09-01";"2024-10-01";"2024-11-01";"2024-12-01"
"Savings";0;"1,000";"1,000";"1,000";"1,000";"1,000";"1,000";"1,000";"1,000";"1,000";"1,000";"1,000"
EOT

  # 1000 at 1% per month: balance at month start k is 1000 * 1.01^k.
  # After 12 months this is the 12% nominal/yr compounded monthly anchor
  # 1000 * (1 + 0.12/12)^12 = 1126.825... -> 1,126.83.
  def test_monthly_compound_interest
    csv = runProject(FRAME_13M + <<'EOT' + REPORT)
account savings "Savings" {
  credits 2024-01-01 "deposit" 1000.0
  interest 1% permonth
}
EOT
    cells = dataCells(csv)
    assert_equal(13, cells.length, 'Expected 13 monthly columns')
    assert_equal(0.0, cellValue(cells[0]), 'Balance at deposit date is 0')
    (1..12).each do |k|
      assert_in_delta(1000.0 * 1.01**k, cellValue(cells[k]), 0.005,
                      "Balance at month start #{k} must be 1000*1.01^#{k}")
    end
    assert_equal('1,126.83', cells[12].delete('"'),
                 '12% nominal/yr compounded monthly anchor after 12 months')
  end

  # 1000 at 12% APY compounded annually: 1120.00 after 1 year and
  # 1000 * 1.12^2 = 1254.40 after 2 years (interest on interest).
  def test_annual_apy_compound_interest
    csv = runProject(FRAME_25M + <<'EOT' + REPORT)
account savings "Savings" {
  credits 2024-01-01 "deposit" 1000.0
  interest 12% peryear
}
EOT
    cells = dataCells(csv)
    assert_equal(25, cells.length, 'Expected 25 monthly columns')
    assert_equal(0.0, cellValue(cells[0]))
    (1..11).each do |k|
      assert_equal(1000.0, cellValue(cells[k]),
                   'No annual boundary before 2025-01-01')
    end
    assert_equal('1,120.00', cells[12].delete('"'),
                 '12% APY anchor after 1 year')
    (13..23).each do |k|
      assert_equal(1120.0, cellValue(cells[k]))
    end
    assert_equal('1,254.40', cells[24].delete('"'),
                 'Annual compounding must earn interest on interest')
  end

  # CONTROL: without the interest attribute the P8 static balance must
  # stay byte-identical. A 0% rate must be a no-op as well.
  def test_control_static_balance_byte_identical
    assert_equal(CONTROL_CSV, runProject(CONTROL_TJP),
                 'Account without interest must keep the static P8 balance')
    zeroRate = CONTROL_TJP.sub('credits 2024-01-01 "deposit" 1000.0',
                               "credits 2024-01-01 \"deposit\" 1000.0\n" \
                               '  interest 0% permonth')
    assert_equal(CONTROL_CSV, runProject(zeroRate),
                 'A 0% interest rate must not change the output')
  end

  # Interest must also compound on turnover from task charges, and a
  # charge landing exactly on a period boundary must not earn interest
  # for the period that just ended.
  def test_interest_compounds_on_task_charges
    csv = runProject(FRAME_13M + <<'EOT' + REPORT)
account savings "Savings" {
  interest 1% permonth
}
task t "T" {
  start 2024-01-01
  duration 60d
  chargeset savings
  charge 1000 onend
}
EOT
    cells = dataCells(csv)
    # The task ends 2024-03-01 (2024 is a leap year), so the charge lands
    # exactly on the boundary. Like the P8 deposit, it only shows up in
    # the balance from the next column on, and it earns interest for the
    # first time at the 2024-04-01 boundary.
    assert_equal(0.0, cellValue(cells[2]),
                 'Balance at the charge instant excludes the charge')
    assert_equal(1010.0, cellValue(cells[3]),
                 'Charge plus first monthly interest at 2024-04-01')
    assert_in_delta(1000.0 * 1.01**10, cellValue(cells[12]), 0.005,
                    '10 compounding periods between 2024-04-01 and 2025-01-01')
  end

  # In balance mode the report creates a temporary Total account at
  # report generation time. Its attributes must be initialized just like
  # for parsed accounts, and container accounts must roll up the
  # compound balances of their children.
  def test_balance_mode_rollup_with_interest
    csv = runProject(FRAME_13M + <<'EOT' + REPORT)
account costs "Costs" {
  account fees "Fees" {
    credits 2024-01-01 "fee" 100.0
    interest 1% permonth
  }
}
account rev "Revenue" {
  credits 2024-01-01 "income" 2000.0
  interest 1% permonth
}
balance costs rev
EOT
    rows = csv.split("\n")
    assert_equal(5, rows.length, 'Header plus Costs, Fees, Revenue, Total')
    assert(rows[1].start_with?('"Costs"'), 'Unexpected row order')
    assert(rows[2].start_with?('"  Fees"'), 'Unexpected row order')
    assert(rows[3].start_with?('"Revenue"'), 'Unexpected row order')
    assert(rows[4].start_with?('"Total"'), 'Unexpected row order')
    fees = rows[2].split(';')[1..-1]
    costs = rows[1].split(';')[1..-1]
    revenue = rows[3].split(';')[1..-1]
    total = rows[4].split(';')[1..-1]
    assert_equal(fees, costs, 'Container must roll up the child balance')
    assert_in_delta(100.0 * 1.01**12, cellValue(fees[12]), 0.005)
    assert_in_delta(2000.0 * 1.01**12, cellValue(revenue[12]), 0.005)
    assert_in_delta(1900.0 * 1.01**12, cellValue(total[12]), 0.005,
                    'Total must be revenue minus cost, both compounded')
  end

  # TJP numbers are unsigned, so a negative interest rate must not parse.
  # The error must point at the '-' sign, not at the interest keyword.
  def test_negative_rate_rejected
    tjp = FRAME_13M + <<'EOT' + REPORT
account savings "Savings" {
  interest -100% permonth
}
EOT
    Dir.mktmpdir('issue293') do |tmpDir|
      file = File.join(tmpDir, 'p293.tjp')
      File.write(file, tjp)
      ENV['TZ'] = 'UTC'
      AppConfig.appName = 'taskjuggler3'
      (mh = TaskJuggler::MessageHandlerInstance.instance).reset
      mh.outputLevel = :none
      mh.trapSetup = true
      tj = TaskJuggler.new
      begin
        assert(!tj.parse([ file ]), 'Parser accepted a negative interest rate')
      rescue TaskJuggler::TjRuntimeError
      end
      assert(mh.messages.any? { |m| m.to_s.include?("token '-'") },
             'Expected a syntax error at the minus sign, got: ' +
             mh.messages.map(&:to_s).join('; '))
    end
  end

  private

  # Parse, schedule and generate the CSV report; return Bal.csv content.
  def runProject(tjp)
    Dir.mktmpdir('issue293') do |tmpDir|
      file = File.join(tmpDir, 'p293.tjp')
      File.write(file, tjp)
      ENV['TZ'] = 'UTC'
      AppConfig.appName = 'taskjuggler3'
      (mh = TaskJuggler::MessageHandlerInstance.instance).reset
      mh.outputLevel = :none
      mh.trapSetup = true
      tj = TaskJuggler.new
      begin
        assert(tj.parse([ file ]), 'Parser failed')
        assert(tj.schedule, 'Scheduler failed')
      rescue TaskJuggler::TjRuntimeError
        flunk('Parser/scheduler failed: ' + mh.messages.map(&:to_s).join('; '))
      end
      tj.generateReports(tmpDir)
      return File.read(File.join(tmpDir, 'Bal.csv'))
    end
  end

  # The data row cells of the accountreport CSV (without the name cell).
  def dataCells(csv)
    rows = csv.split("\n")
    assert_equal(2, rows.length, 'Expected header and one account row')
    rows[1].split(';')[1..-1]
  end

  # Convert a CSV cell like "1,126.83" or (1,126.83) to a Float.
  def cellValue(cell)
    c = cell.delete('"').delete(',')
    c.start_with?('(') ? -c[1..-2].to_f : c.to_f
  end
end