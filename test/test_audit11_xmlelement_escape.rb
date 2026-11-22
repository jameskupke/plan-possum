#!/usr/bin/env ruby -w
# frozen_string_literal: true
#
# = test_audit11_xmlelement_escape.rb -- TaskJuggler III
#
# Regression test for audit-11: XMLElement#escape must not emit a backslash
# before a double quote in attribute values. Backslash is not an escape in
# HTML/XML attribute values; the entity &quot; is required.

$:.unshift File.join(File.dirname(__FILE__), '..', 'lib') if __FILE__ == $0

require 'test/unit'

require 'taskjuggler/XMLElement'

class TestAudit11XMLElementEscape < Test::Unit::TestCase
  def test_double_quote_escaped_as_entity
    x = TaskJuggler::XMLElement.new('span', 'onclick' => 'alert("hi")')
    assert_equal '<span onclick="alert(&quot;hi&quot;)"></span>', x.to_s
  end

  def test_decoded_attribute_value_preserves_quote
    original = 'alert("hi")'
    x = TaskJuggler::XMLElement.new('span', 'onclick' => original)
    escaped = x.to_s[/onclick="([^"]*)"/, 1]
    decoded = escaped.gsub('&quot;', '"').gsub('&gt;', '>').
               gsub('&lt;', '<').gsub('&amp;', '&')
    assert_equal original, decoded
  end

  def test_consistency_ampersand_less_greater
    x = TaskJuggler::XMLElement.new('span', 'title' => 'a&b<c>d')
    assert_equal '<span title="a&amp;b&lt;c&gt;d"></span>', x.to_s
  end

  def test_parses_with_rexml_when_available
    begin
      require 'rexml/document'
    rescue LoadError
      return
    end
    x = TaskJuggler::XMLElement.new('span', 'onclick' => 'alert("hi")')
    doc = REXML::Document.new(x.to_s)
    assert_equal 'alert("hi")', doc.root.attributes['onclick']
  end
end

