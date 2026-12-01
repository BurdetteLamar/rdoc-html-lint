# frozen_string_literal: true

require 'fileutils'
require 'rexml/document'
require 'rexml/formatters/pretty'

require "test_helper"

class Rdoc::Html::TestLint < Minitest::Test

  def setup
    options = {
      evaluate: true,
      report: true,
      snapshot_dirpath: 'test'
    }
    Rdoc::Html::Lint::Checker.new(options)
  end

  def teardown
    FileUtils.rm_rf(%w[evaluation report])
  end

  def test_ids_evaluation
    evaluation_dirpath = File.join('test', 'evaluation')
    id_filepath = File.join(evaluation_dirpath, 'ids.json')
    evaluation = JSON.parse(File.read(id_filepath))
    keys = %w[path links headings ids]
    assert_equal(keys, evaluation.keys)
    assert_equal('ids.html', evaluation['path'])
    assert_equal([], evaluation['links'])
    assert_equal([], evaluation['headings'])
    expected_ids = [
      {"lineno" => 3, "name" => "id", "value" => "Id", "errors" => []},
      {"lineno" => 4, "name" => "id", "value" => "", "errors" => ["Value is empty."]},
      {"lineno" => 5, "name" => "id", "value" => "Duplicate", "errors" => ["Value 'Duplicate' appears 2 times at linenos [5, 6]."]},
      {"lineno" => 6, "name" => "id", "value" => "Duplicate", "errors" => ["Value 'Duplicate' appears 2 times at linenos [5, 6]."]}
    ]
    actual_ids = evaluation['ids']
    assert_equal(expected_ids.size, actual_ids.size)
    expected_ids.each_with_index do |expected_id, index|
      assert_equal(expected_ids[index], actual_ids[index])
    end
  end

  def test_headings_evaluation
    evaluation_dirpath = File.join('test', 'evaluation')
    id_filepath = File.join(evaluation_dirpath, 'headings.json')
    evaluation = JSON.parse(File.read(id_filepath))
    keys = %w[path links headings ids]
    assert_equal(keys, evaluation.keys)
    assert_equal('headings.html', evaluation['path'])
    assert_equal([], evaluation['links'])
    assert_equal([], evaluation['ids'])
    expected_headings = [
      {"lineno" => 3, "level" => "2", "text" => "Should be h1", "errors" => ["First heading should be level 1, not 2.", "Bad jump: 0 to 2."]},
      {"lineno" => 4, "level" => "2", "text" => "", "errors" => ["Text should not be empty."]},
      {"lineno" => 5, "level" => "4", "text" => "Bad Jump", "errors" => ["Bad jump: 2 to 4."]},
      {"lineno" => 6, "level" => "1", "text" => "H1", "errors" => []},
      {"lineno" => 7, "level" => "2", "text" => "H2", "errors" => []},
      {"lineno" => 8, "level" => "3", "text" => "H3", "errors" => []},
      {"lineno" => 9, "level" => "4", "text" => "H4", "errors" => []},
      {"lineno" => 10, "level" => "5", "text" => "H5", "errors" => []},
      {"lineno" => 11, "level" => "6", "text" => "H6", "errors" => []},
      {"lineno" => 12, "level" => "6", "text" => "H6", "errors" => []},
      {"lineno" => 13, "level" => "5", "text" => "H5", "errors" => []},
      {"lineno" => 14, "level" => "4", "text" => "H4", "errors" => []},
      {"lineno" => 15, "level" => "3", "text" => "H3", "errors" => []},
      {"lineno" => 16, "level" => "2", "text" => "H2", "errors" => []},
      {"lineno" => 17, "level" => "1", "text" => "H1", "errors" => []}
    ]
    actual_headings = evaluation['headings']
    assert_equal(expected_headings.size, actual_headings.size)
    expected_headings.each_with_index do |expected_id, index|
      assert_equal(expected_headings[index], actual_headings[index])
    end
  end

  # Test the main elements of the report.
  def test_report
    report_dirpath = File.join('test', 'report')
    report_dirpath = File.join(report_dirpath, 'Report.html')
    doc = REXML::Document.new(File.read(report_dirpath))

    assert_equal('html', doc.root.name)

    elements = doc.root.elements.to_a
    expected_element_names = %w[head body]
    actual_element_names = elements.map(&:name)
    assert_equal(expected_element_names, actual_element_names)

    head, body = *doc.root.elements.to_a

    elements = head.elements.to_a
    expected_element_names = %w[title style]
    actual_element_names = elements.map(&:name)
    assert_equal(expected_element_names, actual_element_names)

    expected_title = 'RDoc HTML Lint Report'
    actual_title = elements.first.text
    assert_equal(expected_title, actual_title)

    elements = body.elements.to_a
    expected_element_names = %w[div div]
    actual_element_names = elements.map {|element| element.name }
    assert_equal(expected_element_names, actual_element_names)

    expected_element_classes = %w[summary details]
    actual_element_classes = elements.map {|element| element.attributes['class'] }
    assert_equal(expected_element_classes, actual_element_classes)
  end

  def test_report_summary
    report_dirpath = File.join('test', 'report')
    report_dirpath = File.join(report_dirpath, 'Report.html')
    doc = REXML::Document.new(File.read(report_dirpath))
    body = REXML::XPath.first(doc, '/html/body')
    summary = body.elements.to_a[0]
    assert_equal('div', summary.name)
    assert_equal('summary', summary.attributes['class'])
  end

  def test_report_details
    report_dirpath = File.join('test', 'report')
    report_dirpath = File.join(report_dirpath, 'Report.html')
    doc = REXML::Document.new(File.read(report_dirpath))
    body = REXML::XPath.first(doc, '/html/body')
    details = body.elements.to_a[1]
    assert_equal('div', details.name)
    assert_equal('details', details.attributes['class'])
  end

  def zzz_test_report_ids
    report_dirpath = File.join('test', 'report')
    report_dirpath = File.join(report_dirpath, 'Report.html')
    doc = REXML::Document.new(File.read(report_dirpath))
    body = doc.elements['//body']
    expected_element_names = %w[h2 table table table h2 table table table]
    elements = body.elements.to_a
    actual_element_names = elements.map {|element| element.name }
    assert_equal(expected_element_names, actual_element_names)
    h2 = elements[4]
    assert_equal('ids.html', h2.text)
    tables = elements.values_at(5, 6, 7)
    tables.each do |table|
      trs = table.elements.to_a
      p trs.first.elements.first.name
      # assert_equal('Id', trs[0].text)
    end
  end

end
