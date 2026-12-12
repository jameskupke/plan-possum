#!/usr/bin/env ruby -w
# frozen_string_literal: true
# encoding: UTF-8

require 'test/unit'
require 'rubygems'
require 'tmpdir'
require 'fileutils'
require 'open3'
require 'rbconfig'
require 'json'

class TestPackageManifest < Test::Unit::TestCase
  REPOSITORY = File.expand_path('..', __dir__)

  def test_distro_data_paths_follow_the_gem_name_not_the_config_name
    spec = Gem::Specification.load(File.join(REPOSITORY, 'taskjuggler.gemspec'))
    assert_equal 'taskjuggler', AppConfig.packageName
    assert_equal 2, AppConfig.dataSearchDirs('data/css').count { |path|
      path.end_with?("/gems/#{spec.full_name}/data/css/")
    }
  end

  def test_fedora_example_does_not_include_the_fedora_trademark_logo
    report = File.join(REPOSITORY, 'examples/Fedora-20/reports.planinc')
    logo = File.join(REPOSITORY, 'examples/Fedora-20/icons/fedoralogo.png')

    assert_not_include File.read(report), 'fedoralogo.png'
    assert_false File.exist?(logo)
  end

  def test_report_icons_are_the_project_replacement_set
    icon_dir = File.join(REPOSITORY, 'data/icons')
    icons = %w(details.png flag-green.png flag-red.png flag-yellow.png
               resource.png resourcegroup.png task.png taskgroup.png
               trend-down.png trend-flat.png trend-up.png)

    actual_icons = Dir.glob(File.join(icon_dir, '*.png')).map do |path|
      File.basename(path)
    end.sort
    assert_equal icons.sort, actual_icons
    icons.each do |name|
      png = File.binread(File.join(icon_dir, name))
      size = png[16, 8].unpack('N2')
      expected_size = name.start_with?('task') ? [18, 15] : [15, 15]
      assert_equal expected_size, size
    end
  end

  def test_gem_manifest_lists_bundled_component_licenses
    spec = Gem::Specification.load(File.join(REPOSITORY, 'taskjuggler.gemspec'))

    assert_equal ['GPL-2.0-only', 'LGPL-2.1-or-later', 'GFDL-1.3-or-later', 'MIT'], spec.licenses
    lgpl = File.read(File.join(REPOSITORY, 'COPYING.LGPL'))
    assert_include lgpl, 'RubyGems metadata identifies `GPL-2.0-only` as the primary project license.'
    assert_include lgpl, 'not establish their legal compatibility'
    assert_include lgpl, 'END OF TERMS AND CONDITIONS'
    assert_operator lgpl.bytesize, :>, 25_000

    %w[README.md COPYING COPYING.LGPL manual/fdl].each do |path|
      assert_include spec.files, path
      assert(File.file?(File.join(REPOSITORY, path)), "missing #{path}")
    end
  end

  def test_source_archive_manifest_keeps_build_and_test_inputs
    Dir.mktmpdir('taskjuggler-source-manifest') do |directory|
      stdout, stderr, status = Open3.capture3(
        RbConfig.ruby, '-e', <<~'RUBY', chdir: REPOSITORY
          require 'json'
          if `git rev-parse --is-inside-work-tree 2>/dev/null`.strip == 'true'
            files = `git ls-files -- bin lib data manual examples h2m tasks test spec`.split("\n")
          else
            files = Dir.glob('{bin,lib,data,manual,examples,h2m,tasks,test,spec}/**/*').
                        select { |file| File.file?(file) }
          end
          files += %w(.gemtest Gemfile Gemfile.lock Rakefile taskjuggler.gemspec .builds/freebsd.yml)
          files += Dir.glob('manual/html/**/*') + Dir.glob('man/*.1')
          print JSON.generate(files)
        RUBY
      )
      assert_predicate status, :success?, stderr

      tracked_files = JSON.parse(stdout)
      tracked_files << 'bin/tj3'
      tracked_files.each do |path|
        source = File.join(REPOSITORY, path)
        next unless File.file?(source)

        destination = File.join(directory, path)
        FileUtils.mkdir_p(File.dirname(destination))
        FileUtils.cp(source, destination)
      end

      Dir.chdir(directory) do
        $LOAD_PATH.unshift(File.join(directory, 'lib'))
        specification = Gem::Specification.load(File.join(directory, 'taskjuggler.gemspec'))
        assert_not_nil specification, 'gemspec should load without Git metadata'
        %w[h2m/tj3.h2m test/test_build_safety.rb test/test_changelog_tags.rb
           test/test_dependency_constraints.rb test/test_package_manifest.rb
           examples/Shed/shed.plan examples/Shed/crew.planinc
           examples/Fedora-20/f-20.plan examples/Fedora-20/reports.planinc
           tasks/gem.rake Gemfile.lock .builds/freebsd.yml].each do |path|
          assert_include specification.files, path
        end
        assert_include specification.executables, 'tj3'
        assert_include specification.executables, 'possum'
      ensure
        $LOAD_PATH.shift if $LOAD_PATH.first == File.join(directory, 'lib')
      end
    end
  end
end
