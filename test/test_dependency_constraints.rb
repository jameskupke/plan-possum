#!/usr/bin/env ruby -w
# frozen_string_literal: true
# encoding: UTF-8

require 'test/unit'
require 'rubygems'
require 'yaml'

class TestDependencyConstraints < Test::Unit::TestCase
  def test_base64_is_declared_for_ruby_versions_where_it_is_not_default
    gemspec = Gem::Specification.load(File.expand_path('../taskjuggler.gemspec', __dir__))
    dependency = gemspec.runtime_dependencies.find { |item| item.name == 'base64' }

    assert_not_nil dependency
    assert_true dependency.requirement.satisfied_by?(Gem::Version.new('0.2.0'))
  end

  def test_drb_is_declared_as_a_runtime_dependency
    gemspec = Gem::Specification.load(File.expand_path('../taskjuggler.gemspec', __dir__))
    drb_dependency = gemspec.runtime_dependencies.find { |dependency| dependency.name == 'drb' }

    assert_not_nil drb_dependency
    assert_true drb_dependency.requirement.satisfied_by?(Gem::Version.new('2.2.0'))
  end

  def test_installation_guides_install_the_fork
    %w[README.rdoc manual/Installation].each do |path|
      guide = File.read(File.expand_path("../#{path}", __dir__))
      assert_match(/^ +gem install plan-possum$/, guide, path)
      assert_not_match(/gem (install|update|contents) taskjuggler\b/, guide, path)
    end
  end

  def test_installation_manual_documents_supported_ruby_floor
    installation = File.read(File.expand_path('../manual/Installation', __dir__))
    repository_notes = File.read(File.expand_path('../README.rdoc', __dir__))

    assert_include installation, 'Ruby 3.4 or later'
    assert_include installation, 'Ruby versions are supported when they are covered by the project\'s test matrix.'
    assert_not_include installation, 'Ruby 1.8.9'
    assert_not_include installation, 'gem19 install'
    assert_not_include installation, 'Ruby 1.9.2 or later'
    assert_not_include installation, 'ruby19'
    assert_not_include installation, 'gem19'
    assert_include installation, 'it may publish artifacts'
    assert_not_include repository_notes, 'Runs on all Linux, Unix, Windows, MacOS and several other operating systems'
  end

  def test_sourcehut_freebsd_manifest_uses_available_ruby_package_names
    manifest = File.read(File.expand_path('../.builds/freebsd.yml', __dir__))

    assert_match(/^  - ruby$/, manifest)
    assert_match(/^  - ruby34-gems$/, manifest)
    assert_not_match(/^  - ruby34$/, manifest)
    assert_equal ['https://git.sr.ht/~jameskupke/plan-possum'], YAML.safe_load(manifest)['sources']
  end


  def test_supported_ruby_floor_matches_selected_matrix
    gemspec = Gem::Specification.load(File.expand_path('../taskjuggler.gemspec', __dir__))

    assert_true gemspec.required_ruby_version.satisfied_by?(Gem::Version.new('3.4.0'))
    assert_true gemspec.required_ruby_version.satisfied_by?(Gem::Version.new('4.0.0'))
    assert_false gemspec.required_ruby_version.satisfied_by?(Gem::Version.new('3.3.12'))
  end

  def test_rspec_dependency_allows_supported_rspec_3_series
    gemspec = Gem::Specification.load(File.expand_path('../taskjuggler.gemspec', __dir__))
    rspec_dependency = gemspec.development_dependencies.find { |dependency| dependency.name == 'rspec' }

    assert_true rspec_dependency.requirement.satisfied_by?(Gem::Version.new('3.13.0'))
    assert_true rspec_dependency.requirement.satisfied_by?(Gem::Version.new('3.14.0'))
    assert_false rspec_dependency.requirement.satisfied_by?(Gem::Version.new('4.0.0'))
  end
end
