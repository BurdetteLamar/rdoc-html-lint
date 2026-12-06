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
      snapshot_dirpath: 'test',
      quiet: true,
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
    assert_equal(keys, evaluation.keys, 'Evaluation keys')
    assert_equal('ids.html', evaluation['path'], 'Evaluation path')
    assert_equal([], evaluation['links'], 'Evaluation links')
    assert_equal([], evaluation['headings'], 'Evaluation headings')
    expected_ids = [
      {"lineno" => 4, "name" => "id", "value" => "", "errors" => ["Value is empty."]},
      {"lineno" => 5, "name" => "id", "value" => " ", "errors" => ["Value contains whitespace."]},
      {"lineno" => 6, "name" => "id", "value" => "Id with whitespace", "errors" => ["Value contains whitespace."]},
      {"lineno" => 7, "name" => "id", "value" => "xyzzy", "errors" => ["Value 'xyzzy' appears 2 times at linenos [7, 8]."]},
      {"lineno" => 8, "name" => "id", "value" => "xyzzy", "errors" => ["Value 'xyzzy' appears 2 times at linenos [7, 8]."]},
      {"lineno" => 10, "name" => "id", "value" => "Id", "errors" => []},
    ]
    actual_ids = evaluation['ids']
    assert_equal(expected_ids.size, actual_ids.size, 'Id count')
    expected_ids.each_with_index do |expected_id, index|
      expected_id =expected_ids[index]
      actual_id = actual_ids[index]
      expected_id.each_pair do |key, value|
        assert_equal(value, actual_id[key], key)
      end
    end
  end

  def test_headings_evaluation
    evaluation_dirpath = File.join('test', 'evaluation')
    id_filepath = File.join(evaluation_dirpath, 'headings.json')
    evaluation = JSON.parse(File.read(id_filepath))
    keys = %w[path links headings ids]
    assert_equal(keys, evaluation.keys, 'Evaluation keys')
    assert_equal('headings.html', evaluation['path'], 'Evaluation path')
    assert_equal([], evaluation['links'], 'Evaluation links')
    assert_equal([], evaluation['ids'],  'Evaluation ids')
    expected_headings = [
      {"lineno" => 4, "level" => "2", "text" => "First heading should be h1", "errors" => ["First heading should be level 1, not 2.", "Bad jump: 0 to 2."]},
      {"lineno" => 5, "level" => "2", "text" => "", "errors" => ["Text should not be empty."]},
      {"lineno" => 6, "level" => "4", "text" => "Bad jump", "errors" => ["Bad jump: 2 to 4."]},
      {"lineno" => 8, "level" => "1", "text" => "H1", "errors" => []},
      {"lineno" => 9, "level" => "2", "text" => "H2", "errors" => []},
      {"lineno" => 10, "level" => "3", "text" => "H3", "errors" => []},
      {"lineno" => 11, "level" => "4", "text" => "H4", "errors" => []},
      {"lineno" => 12, "level" => "5", "text" => "H5", "errors" => []},
      {"lineno" => 13, "level" => "6", "text" => "H6", "errors" => []},
      {"lineno" => 14, "level" => "6", "text" => "H6", "errors" => []},
      {"lineno" => 15, "level" => "5", "text" => "H5", "errors" => []},
      {"lineno" => 16, "level" => "4", "text" => "H4", "errors" => []},
      {"lineno" => 17, "level" => "3", "text" => "H3", "errors" => []},
      {"lineno" => 18, "level" => "2", "text" => "H2", "errors" => []},
      {"lineno" => 19, "level" => "1", "text" => "H1", "errors" => []}
    ]
    actual_headings = evaluation['headings']
    assert_equal(expected_headings.size, actual_headings.size, 'Heading count')
    expected_headings.each_with_index do |expected_heading, index|
      expected_heading = expected_headings[index]
      actual_heading = actual_headings[index]
      expected_heading.each_pair do |key, value|
        assert_equal(value, actual_heading[key], key)
      end
    end
  end

  def test_links_evaluation
    evaluation_dirpath = File.join('test', 'evaluation')
    id_filepath = File.join(evaluation_dirpath, 'links.json')
    evaluation = JSON.parse(File.read(id_filepath))
    keys = %w[path links headings ids]
    assert_equal(keys, evaluation.keys, 'Evaluation keys')
    assert_equal('links.html', evaluation['path'], 'Evaluation path')
    assert_equal([], evaluation['headings'], 'Evaluation heading')
    assert_equal([], evaluation['ids'],  'Evaluation ids')
    expected_links = [
      { "lineno" => 6,
        "href" => "https://docs.ruby-lang.org/en/master",
        "text" => "Offsite",
        "type" => "offsite",
        "errors" => [],
        "warnings" => []},
      # {"lineno" => 5, "level" => "2", "text" => "", "errors" => ["Text should not be empty."]},
      # {"lineno" => 6, "level" => "4", "text" => "Bad jump", "errors" => ["Bad jump: 2 to 4."]},
      # {"lineno" => 8, "level" => "1", "text" => "H1", "errors" => []},
      # {"lineno" => 9, "level" => "2", "text" => "H2", "errors" => []},
      # {"lineno" => 10, "level" => "3", "text" => "H3", "errors" => []},
      # {"lineno" => 11, "level" => "4", "text" => "H4", "errors" => []},
      # {"lineno" => 12, "level" => "5", "text" => "H5", "errors" => []},
      # {"lineno" => 13, "level" => "6", "text" => "H6", "errors" => []},
      # {"lineno" => 14, "level" => "6", "text" => "H6", "errors" => []},
      # {"lineno" => 15, "level" => "5", "text" => "H5", "errors" => []},
      # {"lineno" => 16, "level" => "4", "text" => "H4", "errors" => []},
      # {"lineno" => 17, "level" => "3", "text" => "H3", "errors" => []},
      # {"lineno" => 18, "level" => "2", "text" => "H2", "errors" => []},
      # {"lineno" => 19, "level" => "1", "text" => "H1", "errors" => []}
    ]
    actual_links = evaluation['links']
    assert_equal(expected_links.size, actual_links.size, 'Link count')
    expected_links.each_with_index do |expected_link, index|
      expected_link = expected_links[index]
      actual_link = actual_links[index]
      expected_link.each_pair do |key, value|
        assert_equal(value, actual_link[key], key)
      end
    end
  end

    # Test the main elements of the report.
  def zzz_test_report
    doc = report_doc
    assert_equal('html', doc.root.name, 'Root name')

    elements = doc.root.elements.to_a
    expected_element_names = %w[head body]
    actual_element_names = elements.map(&:name)
    assert_equal(expected_element_names, actual_element_names, 'Element names')

    head, body = *doc.root.elements.to_a

    elements = head.elements.to_a
    expected_element_names = %w[title style]
    actual_element_names = elements.map(&:name)
    assert_equal(expected_element_names, actual_element_names, 'Element names')

    expected_title = 'RDoc HTML Lint Report'
    actual_title = elements.first.text
    assert_equal(expected_title, actual_title, 'Title')

    elements = body.elements.to_a
    expected_element_names = %w[div div]
    actual_element_names = elements.map {|element| element.name }
    assert_equal(expected_element_names, actual_element_names, 'Element names')

    expected_element_classes = %w[summary details]
    actual_element_classes = elements.map {|element| element.attributes['class'] }
    assert_equal(expected_element_classes, actual_element_classes, 'Element classes')
  end

  # Test the main elements of the summary.
  def zzz_test_summary_report
    doc = report_doc
    body = REXML::XPath.first(doc, '/html/body')
    summary = body.elements.to_a[0]
    assert_element(summary, 'div',
                 attributes: { 'class' => 'summary' })
  end

  # Test the main elements of the details.
  def zzz_test_details_report
    doc = report_doc
    body = REXML::XPath.first(doc, '/html/body')
    details = body.elements.to_a[1]
    assert_element(details, 'div',
                   attributes: { 'class' => 'details' },
                   sub_element_count: 2)
  end

  # Test the main elements of the pages.
  def zzz_test_pages_report
    doc = report_doc
    body = REXML::XPath.first(doc, '/html/body')
    details = body.elements.to_a[1]
    pages = details.elements.to_
    expected_page_names = %w[div div]
    actual_page_names = pages.map {|page| page.name }
    assert_equal(expected_page_names, actual_page_names, 'Page names')
    expected_page_ids = %w[headings.html ids.html]
    actual_page_ids = pages.map {|page| page.attributes['id'] }
    assert_equal(expected_page_ids, actual_page_ids, 'Page ids')
  end

  def zzz_test_headings_report
    doc = report_doc
    headings_divs = doc.elements.to_a("//div[@class='headings']")
    headings_div = headings_divs.first
    elements =  headings_div.elements.to_a
    heading_element = elements.shift
    assert_element(heading_element, 'h3',
                   text: 'Headings')
    heading_divs = doc.elements.to_a("//div[@class='heading']")
    expected = [
      {
        lineno: {
          class: 'string info',
          text: '3',
        },
        level: {
          class: 'string info',
          text: '2',
        },
        text: {
          class: 'data bad',
          text: "'Should be h1'",
        },
        errors: [
          {
            class: 'string bad',
            text: 'First heading should be level 1, not 2.',
          },
          {
            class: 'string bad',
            text: 'Bad jump: 0 to 2.',
          }
        ]
      },
      {
        lineno: {
          class: 'string info',
          text: '4',
        },
        level: {
          class: 'string info',
          text: '2',
        },
        text: {
          class: 'data bad',
          text: "''",
        },
        errors: [
          {
            class: 'string bad',
            text: 'Text should not be empty.',
          },
        ]
      },
      {
        lineno: {
          class: 'string info',
          text: '5',
        },
        level: {
          class: 'string info',
          text: '4',
        },
        text: {
          class: 'data bad',
          text: "'Bad jump'",
        },
        errors: [
          {
            class: 'string bad',
            text: 'Bad jump: 2 to 4.',
          },
        ]
      },
    ]
    heading_divs.each_with_index do |heading_div, i|
      expected_values = expected[i]
      divs = heading_div.elements.to_a
      assert_equal(1, divs.size)
      table = divs.first
      assert_element(table, 'table',
                     sub_element_count: 5)
      trs = table.elements.to_a
      label_row, lineno_row, level_row, text_row, errors_row = *trs
      # Label row.
      assert_element(label_row, 'tr',
                     sub_element_count: 1)
      cells = label_row.elements.to_a
      th = cells[0]
      assert_element(th, 'th',
                     attributes: {'colspan' => '2', 'class' => 'label'})
      # Lineno row.
      assert_element(lineno_row, 'tr',
                     sub_element_count: 2)
      cells = lineno_row.elements.to_a
      th = cells[0]
      assert_element(th, 'th',
                     attributes: {'class' => 'label'},
                     text: 'Lineno')
      td = cells[1]
      expected_lineno = expected_values[:lineno]
      assert_element(td, 'td',
                     attributes: {'class' => expected_lineno[:class]},
                     text: expected_lineno[:text],
                     )
      # Level row.
      assert_element(level_row, 'tr',
                     sub_element_count: 2)
      cells = level_row.elements.to_a
      th = cells[0]
      assert_element(th, 'th',
                     attributes: {'class' => 'label'},
                     text: 'Level')
      td = cells[1]
      expected_level = expected_values[:level]
      assert_element(td, 'td',
                     attributes: {'class' => expected_level[:class]},
                     text: expected_level[:text],
                     )
      # Text row.
      assert_element(errors_row, 'tr',
                     sub_element_count: 2)
      cells = text_row.elements.to_a
      th = cells[0]
      assert_element(th, 'th',
                     attributes: {'class' => 'label'},
                     text: 'Text')
      td = cells[1]
      expected_text = expected_values[:text]
      assert_element(td, 'td',
                     attributes: {'class' => expected_text[:class]},
                     text: expected_text[:text])
      # Errors row.
      assert_element(errors_row, 'tr',
                     sub_element_count: 2)
      cells = errors_row.elements.to_a
      th = cells[0]
      assert_element(th, 'th',
                     attributes: {'class' => 'label'})
      td = cells[1]
      expected_errors = expected_values[:errors]
      assert_element(td, 'td',
                     sub_element_count: 1)
      ul = td.elements.to_a[0]
      assert_element(ul, 'ul',
                     sub_element_count: (0..))
      lis = ul.elements.to_a
      lis.each_with_index do |li, j|
        assert_element(li, 'li',
                       attributes: {'class' => expected_errors[j][:class]},
                       text: expected_errors[j][:text])
      end
    end
  end

  # Return the report an an XML document.
  def report_doc
    report_dirpath = File.join('test', 'report')
    report_dirpath = File.join(report_dirpath, 'Report.html')
    REXML::Document.new(File.read(report_dirpath))
  end

  # Assertions about an element.
  def assert_element(element, name, text: nil, attributes: {}, sub_element_count: 0)
    info = element.inspect
    assert_equal(name, element.name, "Element name: #{info}")
    if text.nil?
      assert_nil(text, "Element text: #{info}")
    else
      assert_equal(text, element.text, "Element text: #{info}")
    end
    assert_equal(attributes.size, element.attributes.size, "Attribute count: #{info}")
    attributes.each_pair do |attr_name, expected_value|
      assert_equal(expected_value, element.attributes[attr_name], "Attribute value: #{info}")
    end
    if sub_element_count.is_a?(Range)
      assert_includes(sub_element_count, element.elements.size, "Sub element count: #{info}")
    else
      assert_equal(sub_element_count, element.elements.size, "Sub element count: #{info}")
    end
  end

end
