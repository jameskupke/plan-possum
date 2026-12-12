#!/usr/bin/env ruby -w
# frozen_string_literal: true
# encoding: UTF-8
#
# = Tj3Config.rb -- The TaskJuggler III Project Management Software
#
# Copyright (c) 2006 - 2025
#               by Chris Schlaeger <cs@taskjuggler.org>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of version 2 of the GNU General Public License as
# published by the Free Software Foundation.
#

require 'taskjuggler/UTF8String'
require 'taskjuggler/AppConfig'
require 'taskjuggler/version'

AppConfig.version = VERSION
AppConfig.packageName = 'taskjuggler' # drives config-file lookup; keeps taskjuggler.rc compatibility
AppConfig.softwareName = 'Plan Possum'
AppConfig.packageInfo = 'Project scheduling from plain-text files'
AppConfig.copyright = '2006 - 2026'
AppConfig.authors = [ 'Chris Schlaeger', 'James Kupke <git@jameskupke.com>' ]
AppConfig.contact = 'https://planpossum.com'
AppConfig.license = <<'EOT'
This program is free software; you can redistribute it and/or modify it under
the terms of version 2 of the GNU General Public License as published by the
Free Software Foundation.
EOT

