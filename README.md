# Plan Possum

[Plan Possum](https://planpossum.com) is a command-line project scheduler.
Write tasks, dependencies and people's availability in a plain-text file.
Plan Possum calculates dates and produces Gantt charts, HTML reports
or CSV tables. Keep the file in version control to review changes to the plan.

## Install from RubyGems

Use Ruby 3.4 or later and RubyGems. Linux is the primary development platform;
the test suite also runs on FreeBSD.

    gem install plan-possum
    tj3 --version

The published 3.8.4 gem uses `tj3`. The version line should say
`(Plan Possum)`. To try the new `possum` command from source,
see Development and support below. The upstream `taskjuggler` gem also
installs `tj3`. If you need both, use separate Ruby environments
rather than overwriting the existing executables. Keep your `.taskjugglerrc`
or `taskjuggler.rc` configuration.

## Schedule your first project

Save this as `shed.tjp` in a new directory:

    project shed "Community tool shed" 2027-03-01 +2w
    resource crew "Garden crew"

    task frame "Build the frame" { effort 2d allocate crew }
    task roof "Fit the roof" { depends frame effort 2d allocate crew }
    task paint "Paint the shed" { depends roof effort 1d allocate crew }

    taskreport "schedule" {
      formats html
      columns name, start, end, chart
    }

Run the scheduler from that directory:

    tj3 shed.tjp

Open `schedule.html` in a browser. Painting starts on Friday, March 5.
Change the roof effort from `2d` to `3d` and run the command again.
Painting moves to Monday, March 8, because the crew has weekends off.
Keep the generated asset directories alongside the report.

For keyword help, run `tj3man task`. To generate the whole manual,
run `tj3man -m -d docs` and open `docs/index.html`.

## Why a fork?

Plan Possum maintains the project language and tools from
[TaskJuggler](https://www.taskjuggler.org) 3.8.4 on current Ruby versions.
It preserves upstream history and adds scheduling fixes, deterministic
report ordering and explicit runtime dependencies. This is an independent
project, not an official TaskJuggler release.

## Development and support

    git clone https://git.sr.ht/~jameskupke/plan-possum
    cd plan-possum
    bundle install
    bundle exec rake test
    bundle exec bin/possum --version
    bundle exec bin/possum man task

To schedule the example above from source, save `shed.tjp` in the checkout
and run `bundle exec bin/possum shed.tjp`.

The new command runs the same tools with the same flags. No project or
configuration changes are needed. The original commands remain available:

    New command           Compatible command
    possum project.tjp    tj3 project.tjp
    possum man task       tj3man task
    possum client         tj3client
    possum daemon         tj3d
    possum web            tj3webd
    possum ss-receiver    tj3ss_receiver
    possum ss-sender      tj3ss_sender
    possum ts-receiver    tj3ts_receiver
    possum ts-sender      tj3ts_sender
    possum ts-summary     tj3ts_summary

Put the subcommand first, e.g. `possum client --help`.

With `help2man`, `tar` and `gzip` installed, `bundle exec rake build`
creates the gem and source archive in `pkg/` without publishing them.

Send questions and bug reports to git@jameskupke.com with the command,
`tj3` and Ruby versions, expected and actual results, and a small example
with private data removed.

## Copyright and License

Plan Possum modifications © 2026 James Kupke.

TaskJuggler is (c) 2006, 2007, 2008, 2009, 2010, 2011 by Chris Schlaeger <chris@linux.com>

This program is free software; you can redistribute it and/or modify
it under the terms of
[version 2 of the GNU General Public License](https://www.gnu.org/licenses/old-licenses/gpl-2.0.html) as
published by the Free Software Foundation. You accept the terms of
this license by distributing or using this software.

[TaskJuggler](https://www.taskjuggler.org) is a trademark of Chris Schlaeger.
See COPYING and COPYING.LGPL for the license and bundled component notices.