# frozen_string_literal: true

require 'fileutils'
require 'rexml/document'
require 'rexml/formatters/pretty'

require "test_helper"

class Rdoc::Html::TestLint < Minitest::Test

  @@snapshot_dirpath = nil

  def setup
    return if @@snapshot_dirpath
    # Copy our HTML files to a new snapshot; save its dirpath.
    options = {
      copy: 'test/html',
      evaluate: true,
      report: true,
      quiet: false,
    }
    lint = Rdoc::Html::Lint::Checker.new(options)
    @@snapshot_dirpath = lint.snapshot_dirpath
  end

  def test_headings_evaluation
    # Get the evaluation as JSON.
    evaluation_dirpath = File.join(@@snapshot_dirpath, 'evaluation')
    headings_filepath = File.join(evaluation_dirpath, 'Headings.json')
    evaluation = JSON.parse(File.read(headings_filepath))
    # Check the main keys and path.
    keys = %w[path links headings ids]
    assert_equal(keys, evaluation.keys, 'Evaluation keys')
    assert_equal('Headings.html', evaluation['path'], 'Evaluation path')
    # Check the headings.
    # The first and last are RDoc auto-generated.
    # The others are from explicit headings in the underlying Ruby file.
    expected_headings = [
      {"level" => "3", "text" => "test: should be h2", "errors" => ["Bad jump: 1 to 3."]},
      {"level" => "1", "text" => "test: second h1 is okay", "errors" => []},
      {"level" => "2", "text" => "test: h2 after h1 is okay", "errors" => []},
      {"level" => "3", "text" => "test: h3 after h2 is okay", "errors" => []},
      {"level" => "4", "text" => "test: h4 after h3 is okay", "errors" => []},
      {"level" => "5", "text" => "test: h5 after h4 is okay", "errors" => []},
      {"level" => "6", "text" => "test: h6 after h5 is okay", "errors" => []},
      {"level" => "5", "text" => "test: h5 after h6 is okay", "errors" => []},
      {"level" => "4", "text" => "test: h4 after h5 is okay", "errors" => []},
      {"level" => "3", "text" => "test: h3 after h4 is okay", "errors" => []},
      {"level" => "2", "text" => "test: h2 after h3 is okay", "errors" => []},
      {"level" => "1", "text" => "test: h1 after h2 is okay", "errors" => []},
      {"level" => "4", "text" => "test: h4 after h1 is not okay", "errors" => ["Bad jump: 1 to 4."]},
      {"level" => "2", "text" => "", "errors" => ["Text should not be empty."]},
    ]
    actual_headings = evaluation['headings'].select do |heading|
      heading['text'].match('test: ') || heading['text'].empty?
    end
    assert_equal(expected_headings.size, actual_headings.size, 'Heading count')
    expected_headings.each_with_index do |expected_heading, i|
      expected_heading = expected_headings[i]
      actual_heading = actual_headings[i]
      if i == 0
        assert_equal(%w[lineno level text errors], actual_heading.keys)
      end
      # Check everything before asserting, building a nice message as we go.
      all_correct = true
      lines = ["Heading #{i}:"]
      # Lineno is sensitive to subtle changes in RDoc itself.
      lineno = actual_heading['lineno'].to_i
      word = (lineno > 0) ? 'Good' : 'Bad'
      lines << "#{word} lineno: expected positive integer; got #{lineno}."
      # Check the others.
      expected_heading.each_pair do |key, expected_value|
        actual_value = actual_heading[key]
        actual_value.strip! if actual_value.respond_to?(:strip!)
        correct = (expected_value == actual_value)
        all_correct &&= correct
        word = correct ? 'Good' : 'Bad'
        lines << "#{word} #{key}: expected #{expected_value.inspect}; got #{actual_value.inspect}."
      end
      message = lines.join("\n  ")
      assert(all_correct, message)
    end
  end

  def test_links_evaluation
    # Get the evaluation as JSON.
    evaluation_dirpath = File.join(@@snapshot_dirpath, 'evaluation')
    links_filepath = File.join(evaluation_dirpath, 'Links.json')
    evaluation = JSON.parse(File.read(links_filepath))
    # Check the main keys and path.
    keys = %w[path links headings ids]
    assert_equal(keys, evaluation.keys, 'Evaluation keys')
    assert_equal('Links.html', evaluation['path'], 'Evaluation path')
    # Check the links.
    expected_links = [
      {"href" => "https://docs.ruby-lang.org/en/master/Array.html",
       "text" => "test: good offsite",
       "type" => "offsite",
       "errors" => [],
       "warnings" => []},
      {"href" => "https://docs.ruby-lang.org/en/master/Array.html#method-c-new",
       "text" => "test: good offsite with fragment",
       "type" => "offsite",
       "errors" => [],
       "warnings" => []},
      {"href" => "Headings.html",
       "text" => "test: good class",
       "type" => "class",
       "errors" => [],
       "warnings" => []},
      {"href" => "Headings.html#method-c-new",
       "text" => "test: good class with fragment",
       "type" => "class",
       "errors" => [],
       "warnings" => []},
      {"href" => "test/ruby/file_md.html",
       "text" => "test: good file",
       "type" => "file",
       "errors" => [],
       "warnings" => []},
      {"href" => "test/ruby/file_md.html#heading",
       "text" => "test: good file with fragment",
       "type" => "file",
       "errors" => [],
       "warnings" => []},
      {"href" => "https://docs.ruby-lang.org/en/master/Nosuch.html",
       "text" => "test: bad offsite",
       "type" => "offsite",
       "errors" => ["Page not found for offsite link: 'https://docs.ruby-lang.org/en/master/Nosuch.html' (404)."],
       "warnings" => []},
      {"href" => "https://docs.ruby-lang.org/en/master/Array.html#method-c-nosuch",
       "text" => "test: offsite with bad fragment",
       "type" => "offsite",
       "errors" => ["Fragment not found for offsite link: https://docs.ruby-lang.org/en/master/Array.html#method-c-nosuch"],
       "warnings" => []},
      {"href" => "Nosuch.html",
       "text" => "test: bad class",
       "type" => "class",
       "errors" => ["Page not found for class link: 'Nosuch.html'."],
       "warnings" => []},
      {"href" => "Headings.html#nosuch",
       "text" => "test: class with bad fragment",
       "type" => "class",
       "errors" => ["Fragment not found for class link: Headings.html#nosuch"],
       "warnings" => []},
      {"href" => "test/ruby/nosuch_md.html",
       "text" => "test: bad file",
       "type" => "file",
       "errors" => ["Page not found for file link: 'test/ruby/nosuch_md.html'."],
       "warnings" => []},
      {"href" => "test/ruby/file_md.html#nosuch",
       "text" => "test: file with bad fragment",
       "type" => "file",
       "errors" => ["Fragment not found for file link: test/ruby/file_md.html#nosuch"],
       "warnings" => []},
      {"href" => "https://httpbin.org/status/403",
       "text" => "test: restricted",
       "type" => "offsite",
       "errors" => [],
       "warnings" => ["Page not found for offsite link: 'https://httpbin.org/status/403' (403)."]},
    ]
    actual_links = evaluation['links'].select do
      |link| link['text'].match('test: ')
    end
    assert_equal(expected_links.size, actual_links.size, 'Link count')
    expected_links.each_with_index do |expected_link, i|
      expected_link = expected_links[i]
      actual_link = actual_links[i]
      if i == 0
        assert_equal(%w[lineno href text type errors warnings], actual_link.keys)
      end
      # Check everything before asserting, building a nice message as we go.
      all_correct = true
      lines = ["Link #{i}:"]
      # Lineno is sensitive to subtle changes in RDoc itself.
      lineno = actual_link['lineno'].to_i
      word = (lineno > 0) ? 'Good' : 'Bad'
      lines << "#{word} lineno: expected positive integer; got #{lineno}."
      # Check the others.
      expected_link.each_pair do |key, expected_value|
        actual_value = actual_link[key]
        actual_value.strip! if actual_value.respond_to?(:strip!)
        correct = (expected_value == actual_value)
        all_correct &&= correct
        word = correct ? 'Good' : 'Bad'
        lines << "#{word} #{key}: expected #{expected_value.inspect}; got #{actual_value.inspect}."
      end
      message = lines.join("\n  ")
      assert(all_correct, message)
    end
  end

  def test_relative_links_evaluation
    # Get the evaluation as JSON.
    evaluation_dirpath = File.join(@@snapshot_dirpath, 'evaluation')
    links_filepath = File.join(evaluation_dirpath, 'Links', 'RelativeLinks.json')
    evaluation = JSON.parse(File.read(links_filepath))
    # Check the main keys and path.
    keys = %w[path links headings ids]
    assert_equal(keys, evaluation.keys, 'Evaluation keys')
    assert_equal('Links/RelativeLinks.html', evaluation['path'], 'Evaluation path')
    # Check the links.
    expected_links = [
      {"href" => "../Headings.html",
       "text" => "test: good relative",
       "type" => "relative",
       "errors" => [],
       "warnings" => []},
      {"href" => "../Headings.html#class-headings-test-should-be-h2",
       "text" => "test: good relative with fragment",
       "type" => "relative",
       "errors" => [],
       "warnings" => []},
      {"href" => "../Nosuch.html",
       "text" => "test: bad relative",
       "type" => "relative",
       "errors" => ["Page not found for relative link: '../Nosuch.html'."],
       "warnings" => []},
      {"href" => "../Headings.html#nosuch",
       "text" => "test: relative with bad fragment",
       "type" => "relative",
       "errors" => ["Fragment not found for relative link: ../Headings.html#nosuch"],
       "warnings" => []},
    ]
    actual_links = evaluation['links'].select {|link| link['text'].match('test: ') }
    assert_equal(expected_links.size, actual_links.size, 'Link count')
    expected_links.each_with_index do |expected_link, i|
      expected_link = expected_links[i]
      actual_link = actual_links[i]
      if i == 0
        assert_equal(%w[lineno href text type errors warnings], actual_link.keys)
      end
      # Check everything before asserting, building a nice message as we go.
      all_correct = true
      lines = ["Link #{i}:"]
      # Lineno is sensitive to subtle changes in RDoc itself.
      lineno = actual_link['lineno'].to_i
      word = (lineno > 0) ? 'Good' : 'Bad'
      lines << "#{word} lineno: expected positive integer; got #{lineno}."
      # Check the others.
      expected_link.each_pair do |key, expected_value|
        actual_value = actual_link[key]
        actual_value.strip! if actual_value.respond_to?(:strip!)
        correct = (expected_value == actual_value)
        all_correct &&= correct
        word = correct ? 'Good' : 'Bad'
        lines << "#{word} #{key}: expected #{expected_value.inspect}; got #{actual_value.inspect}."
      end
      message = lines.join("\n  ")
      assert(all_correct, message)
    end
  end

  def test_ids_evaluation
    # Get the evaluation as JSON.
    evaluation_dirpath = File.join(@@snapshot_dirpath, 'evaluation')
    ids_filepath = File.join(evaluation_dirpath, 'Ids.json')
    evaluation = JSON.parse(File.read(ids_filepath))
    # Check the main keys and path.
    keys = %w[path links headings ids]
    assert_equal(keys, evaluation.keys, 'Evaluation keys')
    assert_equal('Ids.html', evaluation['path'], 'Evaluation path')
    expected_ids = [
      {"name" => "id", "value" => "test", "errors" => []},
      {"name" => "id", "value" => "test-dup", "errors" => ["Value 'test-dup' appears 2 times at linenos [454, 454]."]},
      {"name" => "id", "value" => "test-dup", "errors" => ["Value 'test-dup' appears 2 times at linenos [454, 454]."]},
      {"name" => "id", "value" => "test test", "errors" => ["Value contains whitespace."]},
      {"name" => "id", "value" => " test", "errors" => ["Value contains whitespace."]},
      {"name" => "id", "value" => "test ", "errors" => ["Value contains whitespace."]},
      {"name" => "id", "value" => " ", "errors" => ["Value contains whitespace."]},
      {"name" => "id", "value" => "", "errors" => ["Value is empty."]},
    ]
    actual_ids = evaluation['ids'].select do |id|
      value = id['value']
      next unless value
      value.match('test') || [' ', ''].include?(value)
    end
    assert_equal(expected_ids.size, actual_ids.size, 'Id count')
    expected_ids.each_with_index do |expected_id, i|
      expected_id = expected_ids[i]
      actual_id = actual_ids[i]
      if i == 0
        assert_equal(%w[lineno name value errors], actual_id.keys)
      end
      # Check everything before asserting, building a nice message as we go.
      all_correct = true
      lines = ["Id #{i}:"]
      # Lineno is sensitive to subtle changes in RDoc itself.
      lineno = actual_id['lineno'].to_i
      word = (lineno > 0) ? 'Good' : 'Bad'
      lines << "#{word} lineno: expected positive integer; got #{lineno}."
      # Check the others.
      expected_id.each_pair do |key, expected_value|
        actual_value = actual_id[key]
        if key == 'errors'
          # Remove the line numbers.
          (0...expected_value.size).each do |j|
            expected_value[j] = expected_value[j].gsub(/\d+, \d+/, 'n, n')
            actual_value[j] = actual_value[j].gsub(/\d+, \d+/, 'n, n')
          end
        end
        # actual_value.strip! if actual_value.respond_to?(:strip!)
        correct = (expected_value == actual_value)
        all_correct &&= correct
        word = correct ? 'Good' : 'Bad'
        lines << "#{word} #{key}: expected #{expected_value.inspect}; got #{actual_value.inspect}."
      end
      message = lines.join("\n  ")
      assert(all_correct, message)
    end
  end

  def zzz_test_links_evaluation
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
        "href" => "https://docs.ruby-lang.org/en/master/Array.html",
        "text" => "Offsite",
        "type" => "offsite",
        "errors" => [],
        "warnings" => []},
      { "lineno" => 7,
        "href" => "https://docs.ruby-lang.org/en/master/Array.html#method-c-new",
        "text" => "Offsite with fragment",
        "type" => "offsite",
        "errors" => [],
        "warnings" => []},
      { "lineno" => 8,
        "href" => "link_targets.html",
        "text" => "File",
        "type" => "file",
        "errors" => [],
        "warnings" => []},
      { "lineno" => 9,
        "href" => "link_targets.html#target-for-link",
        "text" => "File",
        "type" => "file",
        "errors" => [],
        "warnings" => []},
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
