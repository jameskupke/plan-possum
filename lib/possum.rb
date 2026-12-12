# frozen_string_literal: true
# SPDX-License-Identifier: GPL-2.0-only

commands = {
  'man' => 'Tj3Man', 'client' => 'Tj3Client',
  'daemon' => 'Tj3Daemon', 'web' => 'Tj3WebD',
  'ss-receiver' => 'Tj3SsReceiver', 'ss-sender' => 'Tj3SsSender',
  'ts-receiver' => 'Tj3TsReceiver', 'ts-sender' => 'Tj3TsSender',
  'ts-summary' => 'Tj3TsSummary'
}

# Load just one application: each sets its own logging and runtime identity.
command = ARGV.shift if commands.key?(ARGV.first)
name = commands.fetch(command, 'Tj3')
require "taskjuggler/apps/#{name}"
app = TaskJuggler.const_get(name, false).new
app.commandName = command ? "possum #{command}" : 'possum'
app.subcommands = commands.keys unless command
exit app.main(ARGV)
