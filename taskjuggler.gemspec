# -*- coding: utf-8 -*-
#
# = taskjuggler.gemspec -- The TaskJuggler III Project Management Software
#
# Copyright (c) 2006, 2007, 2008, 2009, 2010, 2011, 2025
#               by Chris Schlaeger <chris@linux.com>
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of version 2 of the GNU General Public License as
# published by the Free Software Foundation.
#
# This gemspec file will be used to package the taskjuggler gem. Before you
# use it, the manual and other generated files must have been created!

lib = File.expand_path('../lib', __FILE__)
$:.unshift lib unless $:.include?(lib)

# Get software version number from Tj3Config class.
begin
  $: << 'lib'
  require 'taskjuggler/Tj3Config'
  PROJECT_VERSION = AppConfig.version
  PROJECT_NAME = AppConfig.softwareName
rescue LoadError
  raise "Error: Cannot determine software settings: #{$!}"
end

GEM_SPEC = Gem::Specification.new { |s|
  s.name = 'plan-possum'
  s.version = PROJECT_VERSION
  s.homepage = 'https://planpossum.com'
  s.metadata = { 'source_code_uri' => 'https://git.sr.ht/~jameskupke/plan-possum' }
  s.author = 'James Kupke'
  s.email = 'git@jameskupke.com'
  s.summary = 'A Project Management Software'
  s.description = <<'EOT'
TaskJuggler is a modern and powerful, Free and Open Source Software project
management tool. It's new approach to project planning and tracking is more
flexible and superior to the commonly used Gantt chart editing tools.

TaskJuggler is project management software for serious project managers. It
covers the complete spectrum of project management tasks from the first idea
to the completion of the project. It assists you during project scoping,
resource assignment, cost and revenue planning, risk and communication
management.
EOT
  s.licenses = ['GPL-2.0-only', 'LGPL-2.1-or-later', 'GFDL-1.3-or-later', 'MIT']
  s.require_path = 'lib'
  in_git_repository = `git rev-parse --is-inside-work-tree 2>/dev/null`.strip == 'true'
  source_files = if in_git_repository
                   (`git ls-files -- bin lib data manual examples h2m tasks test spec`).split("\n")
                 else
                   Dir.glob('{bin,lib,data,manual,examples,h2m,tasks,test,spec}/**/*').
                       select { |file| File.file?(file) }
                 end
  s.files = source_files +
            %w( .gemtest taskjuggler.gemspec Rakefile Gemfile Gemfile.lock
                COPYING COPYING.LGPL ) +
            # Generated files, not contained in Git repository.
            %w( data/tjp.vim ) + Dir.glob('manual/html/**/*') + Dir.glob('man/*.1')
  s.files << 'CHANGELOG' if File.file?('CHANGELOG')
  s.files += s.test_files
  s.files.select! { |file| File.file?(file) }

  s.bindir = 'bin'
  s.executables = Dir.glob('bin/*').map { |file| File.basename(file) }
  s.test_files = Dir.glob('test/test_*.rb') +
                 (in_git_repository ? `git ls-files -- spec`.split("\n") : Dir.glob('spec/**/*_spec.rb'))

  s.extra_rdoc_files = %w( README.rdoc COPYING )
  s.extra_rdoc_files << 'CHANGELOG' if File.file?('CHANGELOG')

  s.add_dependency('mail', '~> 2.7', '>= 2.7.1')
  s.add_dependency('webrick', '~> 1.9', '>= 1.9.1')
  s.add_runtime_dependency('term-ansicolor', '~> 1.7', '>= 1.7.1')
  s.add_dependency('base64', '>= 0.2', '< 1')
  s.add_dependency('drb', '>= 2.2', '< 3')
  s.add_development_dependency('rspec', '~> 3.13')
  s.platform = Gem::Platform::RUBY
  s.required_ruby_version  = '>= 3.4.0'
}
