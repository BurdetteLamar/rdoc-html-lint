# frozen_string_literal: true

require 'fileutils'
require 'json'
require 'net/http'
require 'rbconfig'
require 'rexml/document'
require 'rexml/formatters/pretty'
require 'set'
require 'uri'
require_relative "lint/version"

module Rdoc
  module Html
    module Lint
      class Checker

        # The home page for Ruby documents.
        BASE_URL = 'https://docs.ruby-lang.org/en/master/'
        # Redirection codes.
        REDIRECT_CODES = %w[301 302 303 307 308]
        # Happy code.
        OK_CODE = ['200']
        # Both.
        FOUND_CODES = OK_CODE + REDIRECT_CODES

        attr_accessor :options, :snapshot_dirpath

        def initialize(options= {})
          host_os = RbConfig::CONFIG['host_os']
          if host_os =~ /mswin|mingw|cygwin/
            message = <<-EOT
              Sorry, but host operating system #{host_os} is not supported.
              That's because the Windows filesystem is not case-sensitive,
              which means that there cannot be separate directories
              'File' and 'file', as is required for #{$0} to work properly.
            EOT
            fail message
          end
          self.snapshot_dirpath = nil
          self.options = options
          if options.include?(:copy)
            source_dirpath = options[:copy]
            self.snapshot_dirpath = copy(source_dirpath, options)
          end
          if options.include?(:download)
            self.snapshot_dirpath = download
          end
          self.options = options
          self.snapshot_dirpath = evaluate if options[:evaluate]
          report if options[:report]
        end

        # Copy files from a given source directory.
        def copy(source_dirpath, options)
          snapshot_dirpath = options[:snapshot_dirpath] || :new
          snapshot = Snapshot.new(snapshot_dirpath, options)
          snapshot.write_html_colophon(File.expand_path(source_dirpath), options)
          quiet = options[:quiet]
          FileUtils.cp_r(source_dirpath, snapshot.snapshot_dirpath, verbose: !quiet)
          unless quiet
            snapshot.html_paths.each do |html_path|
              filepath = File.join(snapshot.html_dirpath, html_path)
              puts "Stored #{filepath}"
            end
            puts "Stored #{snapshot.html_paths.size} files"
          end
          snapshot.snapshot_dirpath
        end

        # Download and store pages from the website.
        # Extract the links to on-site pages and queue them for downloading.
        def download
          snapshot_dirpath = options[:snapshot_dirpath] || :new
          snapshot = Snapshot.new(snapshot_dirpath, options)
          snapshot.write_html_colophon(BASE_URL, options)
          visited = Set.new   # Visit only once.
          found = Set.new     # Those that are found.
          queue = [BASE_URL]  # Prime with home page.
          page_count = 0
          while (url = queue.shift)
            next if visited.include?(url)
            next if BASE_URL == url + '/'
            begin
              response, final_url, _ = Checker.get(url)
              visited << final_url
              visited << url
              next unless FOUND_CODES.include?(response.code)
              found << final_url
              content_type = response['content-type'].to_s
              next unless content_type.include?('text/html')
              html = response.body
              path = url.sub(BASE_URL, '')
              if path.empty?
                # This is the home page; get js and css files.
                page = Page.new(html, path)
                js_paths = page.js_paths
                js_paths.each do |js_path|
                  path = File.join(BASE_URL, js_path)
                  response, _, _ = Checker.get(path)
                  js = response.body
                  snapshot.write_js(path, js)
                end
                css_paths = page.css_paths
                css_paths.each do |css_path|
                  path = File.join(BASE_URL, css_path)
                  response, _, _ = Checker.get(path)
                  css = response.body
                  snapshot.write_css(path, css)
                end
              else
                snapshot.write_html(path, html)
              end

              page_count += 1
              links = Link.links(html)
              links.each do |link|
                begin
                  uri = URI.join(final_url, link.href)
                  # Must be one of ours.
                  next unless uri.scheme == 'https'
                  next unless uri.host == 'docs.ruby-lang.org'
                  next unless uri.path.start_with?('/en/master')
                  uri.fragment = nil # Discard fragment.
                  link_url = uri.to_s
                  queue << link_url unless visited.include?(link_url)
                rescue URI::InvalidURIError
                  # Ignore malformed link.
                end
              end
            rescue StandardError => e
              fail "  #{e.class}: #{e.message}"
            end
          end
          puts "Wrote #{page_count} files to #{snapshot.html_dirpath}" unless options[:quiet]
          snapshot.snapshot_dirpath
        end

        # Evaluate each HTML file.
        def evaluate
          offsite_pages = {}
          snapshot_dirpath = options[:snapshot_dirpath] || :latest
          snapshot = Snapshot.new(snapshot_dirpath, options)
          snapshot.write_evaluation_colophon(options)
          pages = {}
          paths = snapshot.html_paths
          paths.each do |path|
            html = snapshot.read_html(path)
            page = Page.new(html, path)
            pages[path] = page
          end
          pages.each_pair do |path, page|
            Heading.check_page(page)
            Link.check_page(page, paths, pages, offsite_pages)
            Id.check_page(page)
            snapshot.write_evaluation(path, page)
          end
          snapshot.snapshot_dirpath
        end

        # Create a report.
        def report
          snapshot_dirpath = options[:snapshot_dirpath] || :latest
          snapshot = Snapshot.new(snapshot_dirpath, options)
          snapshot.write_report_colophon(options)
          snapshot.copy_css
          pages = {}
          paths = snapshot.evaluation_paths
          paths.each do |path|
            json = snapshot.read_evaluation(path)
            hash = JSON.parse(json)
            page = Page.new(hash)
            pages[path] = page
          end

          html, body = Html.html('Link Report')
          summary_div = Html.element('div', {class: 'summary'})
          body.add_element(summary_div)
          details_div = Html.element('div', {class: 'details'})
          body.add_element(details_div)
          pages.each_pair do |_, page|
            # Provisionally create page div; add below if needed.
            page_div = Html.element('div', {class: 'page', id: page.path})
            h2 = Html.element('h2')
            link = h2.add_element('a', {
              'href' => "../html/#{page.path}"
            })
            link.text = page.path
            page_div.add_element(h2)

            # Provisionally create links div; add below if needed.
            links_div = Html.element('div', {class: 'links'})
            links_heading = Html.heading(3, 'Links')
            links_div.add_element(links_heading)
            page.links.each do |link|
              next if link.errors.empty? && link.warnings.empty?
              link_div = Html.element('div', {class: 'link'})
              links_div.add_element(link_div)
              link_div.add_element(link.to_table)
            end
            # Add links div if needed.
            page_div.add_element(links_div) if links_div.elements.size > 1
            details_div.add_element(page_div) if page_div.elements.size > 1
          end
          snapshot.write_report('Links', html)

          html, body = Html.html('Link Report')
          summary_div = Html.element('div', {class: 'summary'})
          body.add_element(summary_div)
          details_div = Html.element('div', {class: 'details'})
          body.add_element(details_div)
          pages.each_pair do |_, page|
            page_div = Html.element('div', {class: 'page', id: page.path})
            h2 = Html.element('h2')
            link = h2.add_element('a', {
              'href' => "../html/#{page.path}"
            })
            link.text = page.path
            page_div.add_element(h2)
            # Provisionally create ids div; add below if needed.
            ids_div = Html.element('div', {class: 'ids'})
            ids_heading = Html.heading(3, 'Ids')
            ids_div.add_element(ids_heading)
            page.ids.each do |id|
              next if id.errors.empty?
              id_div = Html.element('div', {class: 'id'})
              ids_div.add_element(id_div)
              id_div.add_element(id.to_table)
            end
            # Add ids div if needed.
            page_div.add_element(ids_div) if ids_div.elements.size > 1
            details_div.add_element(page_div) if page_div.elements.size > 1
          end
          snapshot.write_report('Ids', html)

          html, body = Html.html('Heading Report')
          summary_div = Html.element('div', {class: 'summary'})
          body.add_element(summary_div)
          details_div = Html.element('div', {class: 'details'})
          body.add_element(details_div)
          pages.each_pair do |_, page|
            page_div = Html.element('div', {class: 'page', id: page.path})
            h2 = Html.element('h2')
            link = h2.add_element('a', {
              'href' => "../html/#{page.path}"
            })
            link.text = page.path
            page_div.add_element(h2)
            # Provisionally create headings div; add below if needed.
            headings_div = Html.element('div', {class: 'headings'})
            headings_heading = Html.heading(3, 'Headings')
            headings_div.add_element(headings_heading)
            page.headings.each_with_index do |heading, i|
              # Bug in RDoc causes this (on every page).
              if i == 0
                heading.errors.shift if heading.errors.first == "Bad jump: 1 to 3."
              end
              # Bugs in RDoc cause these (on many pages).
              bug_texts = [
                'On This Page',
                'Attributes',
                'Constants',
                'Public Class Methods',
                'Public Instance Methods'
              ]
              next if bug_texts.include?(heading.text)
              next if heading.text == 'On This Page'
              next if heading.errors.empty?
              heading_div = Html.element('div', {class: 'heading'})
              headings_div.add_element(heading_div)
              heading_div.add_element(heading.to_table)
            end
            # Add headings div if needed.
            page_div.add_element(headings_div) if headings_div.elements.size > 1

            # Add page div if needed.
            details_div.add_element(page_div) if page_div.elements.size > 1
          end
          snapshot.write_report('Headings', html)
        end

        # Get a page from the web; up to 10 redirects.
        # Return the response and the URL.
        def self.get(url, redirect_limit = 10)
          raise 'too many redirects' if redirect_limit.zero?

          uri = URI(url)
          http = Net::HTTP.new(uri.host, uri.port)
          http.use_ssl = (uri.scheme == 'https')
          http.open_timeout = 30
          http.read_timeout = 60

          request = Net::HTTP::Get.new(uri.request_uri)
          request['User-Agent'] = 'Ruby documentation crawler'

          response = http.request(request)

          if REDIRECT_CODES.include?(response.code)
            location = response['location']
            raise 'redirect without Location header' unless location

            target = URI.join(url, location).to_s
            return get(target, redirect_limit - 1)
          end

          [response, url, nil]

        rescue StandardError
          [nil, nil, nil]
        end
      end

      class Page

        attr_accessor \
          :html,      # HTML string for the page.
          :path,      # Relative path to the page.
          :links,     # Array of Link objects.
          :headings,  # Array of Heading objects.
          :ids        # Array of Id objects.

        def initialize(object, path = nil)
          case object
          when String
            # Initialize from HTML string.
            html = object
            self.html = html
            self.path = path
            self.ids = Id.ids(html)
            unless path.start_with?('http')
              # Don't gather links and headings from web page..
              self.links = Link.links(html)
              self.headings = Heading.headings(html)
            end
          when Hash
            # Initialize from JSON-derived hash.
            self.path = object['path']
            self.headings = []
            object['headings'].each do |heading|
              self.headings << Heading.new(heading)
            end
            self.links = []
            object['links'].each do |link|
              self.links << Link.new(link)
            end
            self.ids = []
            object['ids'].each do |id|
              self.ids << Id.new(id)
            end
          else
            raise ArgumentError.new('Argument must be a String or a Hash')
          end
        end

        # Return relative paths to .js files.
        def js_paths
          lines = html.lines.select do |line|
            line.match(%r[/js/])
          end
          paths = []
          lines.each do |line|
            path = line.sub(/src=/, '')
            path = path.gsub('"', '')
            path = path.strip
            path = path.split('?').first
            path = path.sub('./', '')
            paths << path
          end
          paths
        end

        # Return paths to .css files.
        def css_paths
          lines = html.lines.select do |line|
            line.match(%r[/css/])
          end
          paths = []
          lines.each do |line|
            path = line.sub(/href=/, '')
            path = path.gsub('"', '')
            path = path.strip
            path = path.split('?').first
            path = path.sub('./', '')
            paths << path
          end
          paths
        end

        def to_h
          {
            path: path,
            links: links.map(&:to_h),
            headings: headings.map(&:to_h),
            ids: ids.map(&:to_h)
          }
        end

        def to_json
          JSON.pretty_generate(to_h)
        end

      end

      class Id

        PATTERN = /(?<name>\bid|name)="(?<value>[^"]*)"/
        CSS_CLASSES = {
          lineno: %w[string info],
          name: %w[data info],
          value: %w[data info],
          errors: %w[string bad],
        }

        attr_accessor :lineno, :name, :value, :errors

        def initialize(object)
          case object
          when MatchData
            self.lineno = object.pre_match.count("\n") + 1
            self.name = object[:name]
            self.value = object[:value]
            self.errors = []
          when Hash
            self.lineno = object['lineno']
            self.name = object['name']
            self.value = object['value']
            self.errors = object['errors']
          else
            raise ArgumentError.new('Argument must be a MatchData or a Hash')
          end
        end

        def self.ids(html)
          ids = []
          matches = []
          html.to_enum(:scan, PATTERN).each { matches << Regexp.last_match }
          matches.each do |match|
            id = Id.new(match)
            ids << id
          end
          ids
        end

        def self.check_page(page)
          ids = page.ids
          ids.each do |id|
            if id.value.match(/\s/)
              id.errors << "Value contains whitespace."
            end
            if id.value.empty?
              id.errors << "Value is empty."
            end
          end
          values = ids.map {|id| id.value }
          values.tally.filter_map do |value, count|
            if count > 1
              duplicate_ids = ids.select {|id| id.value == value }
              duplicate_ids.each do |id|
                linenos = duplicate_ids.map {|id| id.lineno }
                id.errors << "Value '#{value}' appears #{count} times at linenos #{linenos}."
              end
            end
          end
        end

        def to_table
          data = {}
          to_h.each_pair do |name, value|
            data[name.capitalize] = [value, CSS_CLASSES[name]]
          end
          Html.table2('Id', data)
        end

        def to_h
          {lineno: lineno, name: name, value: value, errors: errors}
        end

      end

      class Link

        PATTERN = %r{
  <a\b
  [^>]*?
  href=(?<quote>['"])(?<href>.*?)\k<quote>
  [^>]*>
  (?<text>.*?)
  </a>
}imx

        attr_accessor :lineno, :href, :text, :type, :errors, :warnings

        CSS_CLASSES = {
          lineno: %w[string info],
          href: %w[data info],
          text: %w[data info],
          type: %w[string info],
          errors: %w[string bad],
          warnings: %w[string iffy],
        }

        def initialize(object)
          case object
          when MatchData
            self.lineno = object.pre_match.count("\n") + 1
            self.href = object['href']
            self.text = object['text']
            self.type = get_type
            self.errors = []
            self.warnings = []
          when Hash
            self.lineno = object['lineno']
            self.href = object['href']
            self.text = object['text']
            self.type = object['type']
            self.errors = object['errors']
            self.warnings = object['warnings']
          else
            raise ArgumentError.new('Argument must be a MatchData or a Hash')
          end
        end

        def get_type
          uri = get_uri
          char = href[0]
          case
          when uri.nil?
            'invalid'  # Junk.
          when !uri.scheme.nil?
            'offsite'  # Offsite.
          when char == '.'
            'relative' # Relative to containing age.
          when char == '#'
            'fragment' # Free fragment.
          when ('A'..'Z').include?(char)
            'class'    # Class or module.
          when ('a'..'z').include?(char)
            'file'     # Ruby file.
          else
            message = "Couldn't determine link type for #{href}."
            raise RuntimeError.new(message)
          end
        end

        def get_uri
          begin
            URI.parse(self.href)
          rescue URI::InvalidURIError
            nil
          end
        end

        def self.links(html)
          links = []
          matches = html.to_enum(:scan, PATTERN).map { Regexp.last_match }
          matches.each do |match|
            links << Link.new(match)
          end
          links
        end

        def self.check_page(page, paths, pages, offsite_pages)
          return if page.path.match(/^(LEGAL|NEWS)/)
          page_link_targets = page.ids.map {|id| id.value}
          page.links.each do |link|
            case link.type
            when 'class', 'file'
              link_path, fragment = *link.href.split('#')
              page_path_dirname = File.dirname(page.path)
              target_path = Pathname(page_path_dirname).join(link_path).cleanpath.to_s
              if pages.include?(target_path)
                unless fragment.nil? || fragment.empty?
                  target_page = pages[target_path]
                  target_page_link_targets = target_page.ids.map {|id| id.value}
                  unless target_page_link_targets.include?(fragment)
                    link.errors << "Fragment not found for #{link.type} link: #{link.href}"
                  end
                end
              else
                link.errors << "Page not found for #{link.type} link: '#{link.href}'."
              end
            when 'relative'
              link_path, fragment = *link.href.split('#')
              page_path_dirname = File.dirname(page.path)
              target_path = Pathname(page_path_dirname).join(link_path).cleanpath.to_s
              if paths.include?(target_path)
                unless fragment.nil? || fragment.empty?
                  target_page = pages[target_path]
                  target_page_link_targets = target_page.ids.map {|id| id.value}
                  unless target_page_link_targets.include?(fragment)
                    link.errors << "Fragment not found for #{link.type} link: #{link.href}"
                  end
                end
              else
                link.errors << "Page not found for #{link.type} link: '#{link.href}'."
              end
            when 'offsite'
              url, fragment = *link.href.split('#')
              next unless url.start_with?('http')
              code = nil
              unless offsite_pages.include?(url)
                response, _, _ = Checker.get(url)
                code = response.nil? ? code : response.code
                if Checker::FOUND_CODES.include?(code)
                  offsite_pages[url] = Page.new(response.body, url)
                end
              end
              offsite_page = offsite_pages[url]
              if offsite_page
                next if fragment.nil? || fragment.empty?
                # Not a real fragment, but actual functions as part of the URL.
                next if link.href.start_with?('https://ruby.github.io/prism/playground.html')
                # Not a real fragment, but a GitHub lines specifier.
                next if link.href.start_with?('https://github.com') &&
                        fragment.start_with?(/L\d*/)
                offsite_page_link_targets = offsite_page.ids.map {|id| id.value}
                unless offsite_page_link_targets.include?(fragment)
                  link.errors << "Fragment not found for #{link.type} link: #{link.href}"
                end
              else
                if %w[403].include?(code)
                  link.warnings << "Page not found for #{link.type} link: '#{url}' (#{code})."
                else
                  link.errors << "Page not found for #{link.type} link: '#{link.href}' (#{code})."
                end
              end
            when 'fragment'
              unless page_link_targets.include?(link.href.sub('#', ''))
                link.errors << "Fragment not found for #{link.type} link: '#{link.href}'"
              end
            when 'invalid'
              link.errors << "Invalid href: '#{link.href}'."
            else
              message = "Unknown link type: #{link.type}."
              raise RuntimeError.new(message)
            end
          end
        end

        def to_table
          data = {}
          to_h.each_pair do |name, value|
            next if name == :errors && errors.empty?
            next if name == :warnings && warnings.empty?
            _value = name == :type ? value.capitalize : value
            data[name.capitalize] = [_value, CSS_CLASSES[name]]
          end
          Html.table2('Link', data)
        end

        def to_h
          {lineno: lineno, href: href, text: text, type: type, errors: errors, warnings: warnings
          }
        end

      end

      class Heading

        PATTERN = /<h(?<level>[1-6])\b[^>]*>(?<text>.*?)<\/h\k<level>\s*>/im

        CSS_CLASSES = {
          lineno: %w[string info],
          level: %w[string info],
          text: %w[data bad],
          errors: %w[string bad],
        }

        attr_accessor :lineno, :level, :id, :text, :errors

        def initialize(object)
          case object
          when MatchData
            # Get the id.
            xml = "<root>#{object.to_s}</root>"
            doc = REXML::Document.new(xml)
            ele = doc.root.children.first
            self.id = ele.attributes['id']
            self.lineno = object.pre_match.count("\n") + 1
            self.level = object['level']
            # Get the text.
            text_ = object['text']
            xml = "<root>#{text_}</root>"
            doc = REXML::Document.new(xml)
            root = doc.root
            elements = root.elements
            case elements.size
            when 0
              self.text = root.text.to_s
            when 1
              self.text = element_texts(elements.first).join
            when 2
              elements.each_with_index do |element, i|
                next unless element.attributes['class'] == 'page-title-name'
                self.text = element.text
              end
            else
              raise RuntimeError.new("Cannot handle heading '#{text_}'")
            end
            self.errors = []
          when Hash
            self.lineno = object['lineno']
            self.level = object['level']
            self.id = object['id']
            self.text = object['text']
            self.errors = object['errors']
          else
            raise ArgumentError.new('Argument must be a MatchData or a Hash')
          end
        end

        def element_texts(element)
          element.children.flat_map do |child|
            case child
            when REXML::Text
              [child.value]
            when REXML::Element
              element_texts(child)
            else
              []
            end
          end
        end

        def self.headings(html)
          matches = html.to_enum(:scan, PATTERN).map { Regexp.last_match }
          headings = []
          matches.each do |match|
            pre_lines = match.pre_match.split("\n")
            pre_lines.pop
            line = pre_lines.pop
            if line.match('<header class="documentation-section-title">')
              next
            end
            headings << Heading.new(match)
          end
          headings
        end

        # Return a range of line numbers
        # wherein there should be no user-generated headings.
        def self.get_bad_linenos(html)
          # Get the line number of the section containing constants and methods.
          # This is the start of the forbidden zone.
          pattern = '<section class="documentation-section anchor-link">'
          matches = []
          html.to_enum(:scan, pattern).each { matches << Regexp.last_match }
          return nil if matches.empty?
          begin_bad_lineno = matches.first.pre_match.count("\n") + 1
          # Get the line number of the section beginning the footer.
          # This is the end of the forbidden zone.
          pattern = /class="table-of-contents"/
          matches = []
          html.to_enum(:scan, pattern).each { matches << Regexp.last_match }
          end_bad_lineno = matches.first.pre_match.count("\n") + 1
          # No user-generated heading should be in this range.
          begin_bad_lineno..end_bad_lineno
        end

        def self.check_page(page)
          bad_linenos = self.get_bad_linenos(page.html)
          prev_level = 0
          page.headings.each_with_index do |heading, i|
            text = heading.text
            if text.empty?
              heading.errors << "Text should not be empty."
            end
            level = heading.level.to_i
            if (i == 0) && (level != 1)
              heading.errors << "First heading should be level 1, not #{level}."
            end
            jump_size = level - prev_level
            if jump_size > 1
              heading.errors << "Bad jump: #{prev_level} to #{level}."
            end
            prev_level = level
            next if bad_linenos.nil?
            if bad_linenos.include?(heading.lineno)
              unless heading.standard_section_heading?
                heading.errors << "Misplaced heading in constant or method doc (#{bad_linenos})."
              end
            end
          end
        end

        def standard_section_heading?
          id.match('-untitled-')
        end

        def to_table
          data = {}
          to_h.each_pair do |name, value|
            data[name.capitalize] = [value, CSS_CLASSES[name]]
          end
          Html.table2('Heading', data)
        end

        def to_h
          {lineno: lineno, level: level, id: id, text: text, errors: errors}
        end

      end

      # Class to handle snapshots in an orderly manner.
      class Snapshot

        # Paths and file extensions.
        SNAPSHOT_DIRNAME = 'snapshot'
        HTML_DIRNAME,       HTML_EXTENSION =       %w[html       .html]
        EVALUATION_DIRNAME, EVALUATION_EXTENSION = %w[evaluation .json]
        REPORT_DIRNAME,     REPORT_EXTENSION =     %w[report     .txt]

        # The directory paths.
        attr_accessor :options,
                      :snapshot_dirpath,
                      # These are subdirectories of the above.
                      :html_dirpath,       # Contains downloaded pages.
                      :evaluation_dirpath, # Contains evaluations of those pages.
                      :report_dirpath      # Contains report on evaluations.

        # Return a new Snapshot object with an established directory.
        def initialize(which, options)
          self.options = options
          if which == :new
            # New timestamp directory.
            timestamp = Time.now.strftime('%Y-%m-%d-%a-%H.%M.%S')
            self.snapshot_dirpath = File.join(SNAPSHOT_DIRNAME, timestamp)
          elsif which == :latest
            # Newest snapshot (per .ctime) directory.
            glob = File.join(SNAPSHOT_DIRNAME, '*')
            dirs = Dir.glob(glob).select { |path| File.directory?(path) }
            newest = dirs.max_by { |path| File.ctime(path) }
            self.snapshot_dirpath = newest
          else
            # User-specified.
            html_dirpath = which
            unless File.directory?(html_dirpath)
              message = "#{html_dirpath} is not a directory."
              raise RuntimeError.new(message)
            end
            self.snapshot_dirpath = html_dirpath
          end
          # Set the other dirpaths.
          self.html_dirpath = File.join(self.snapshot_dirpath, HTML_DIRNAME)
          self.evaluation_dirpath = File.join(self.snapshot_dirpath, EVALUATION_DIRNAME)
          self.report_dirpath = File.join(self.snapshot_dirpath, REPORT_DIRNAME)
          # Create the directories.
          FileUtils.mkdir_p(self.snapshot_dirpath)
          FileUtils.mkdir_p(self.html_dirpath)
          FileUtils.mkdir_p(self.evaluation_dirpath)
          FileUtils.mkdir_p(self.report_dirpath)
        end

        # Write colophon as JSON.
        def write_json_colophon(dirpath, hash, options)
          colophon = hash.merge({
            Program: "#{File.basename($0)}",
            Version: "#{Rdoc::Html::Lint::VERSION}",
            Options: options,
          })
          json = JSON.pretty_generate(colophon.to_h)
          filepath = File.join(dirpath, 'Colophon.json')
          puts "Writing #{filepath}" unless options[:quiet]
          File.write(filepath, json)
        end

        # Write colophon for html.
        def write_html_colophon(source, options)
          timestamp = Time.now.strftime('%Y-%m-%d-%a-%H.%M.%S')
          hash = {
            Created: timestamp,
            Source: source,
          }
          write_json_colophon(html_dirpath, hash, options)
        end

        def write_evaluation_colophon(options)
          timestamp = Time.now.strftime('%Y-%m-%d-%a-%H.%M.%S')
          source = html_dirpath
          hash = {
            Created: timestamp,
            Source: source,
          }
          write_json_colophon(evaluation_dirpath, hash, options)
        end

        def write_report_colophon(options)
          timestamp = Time.now.strftime('%Y-%m-%d-%a-%H.%M.%S')
          html, body = Html.html('Colophon')
          h1 = body.add_element('h1')
          h1.text = 'Colophon'
          p = body.add_element('p')
          p.text = "The linting proceeds in three phases:"
          ul = body.add_element('ul')
          li = ul.add_element('li')
          li.text = <<EOT
            HTML source files are created either by copying local RDoc-generated files
            or by downloading pages from the online Ruby documentation.
EOT
          li = ul.add_element('li')
          li.text = "JSON evaluation files are created from the HTML files."
          li = ul.add_element('li')
          li.text = "HTML report files are created from the evaluation files."
          h2 = body.add_element('h2')
          h2.text = 'HTML Sources'
          html_colophon = JSON.parse(File.read(File.join(html_dirpath, 'Colophon.json')))
          body.add_element(Html.table2('HTML', html_colophon))
          h2 = body.add_element('h2')
          h2.text = 'JSON Evaluations'
          evaluation_colophon = JSON.parse(File.read(File.join(evaluation_dirpath, 'Colophon.json')))
          body.add_element(Html.table2('Evaluation', evaluation_colophon))
          h2 = body.add_element('h2')
          h2.text = 'HTML Reports'
          report_colophon = {
            Created: timestamp,
            Source: evaluation_dirpath,
            Program: "#{File.basename($0)}",
            Version: "#{Rdoc::Html::Lint::VERSION}",
            Options: options,
          }
          body.add_element(Html.table2('Report', report_colophon))
          filepath = File.join(report_dirpath, 'Colophon.html')
          File.write(filepath, html)
        end
        
        # Write a Javascript file.
        def write_js(path, js)
          js_path = path.sub(Checker::BASE_URL, '').sub('js/', '')
          js_dirpath = File.join(self.html_dirpath, 'js')
          FileUtils.mkdir_p(js_dirpath)
          filepath = File.join(js_dirpath, js_path)
          puts "Writing #{filepath}" unless options[:quiet]
          File.write(filepath, js)
        end

        # Write a CSS file.
        def write_css(path, css)
          css_path = path.sub(Checker::BASE_URL, '').sub('css/', '')
          css_dirpath = File.join(self.html_dirpath, 'css')
          FileUtils.mkdir_p(css_dirpath)
          filepath = File.join(css_dirpath, css_path)
          puts "Writing #{filepath}" unless options[:quiet]
          File.write(filepath, css)
        end

        # Copy the styles file.
        def copy_css
          src_filepath = File.join(%w[lib rdoc html lint styles.css])
          dst_filepath = File.join(report_dirpath, 'styles.css')
          puts "Copying #{src_filepath} to #{dst_filepath}" unless options[:quiet]
          FileUtils.cp(src_filepath, dst_filepath)
        end

        # Return paths to HTML files.
        def html_paths
          Dir.glob('**/*.html', base: html_dirpath)
        end

        # Return the HMTL filepath for a path.
        def html_filepath(path)
          filepath = path.sub(File.extname(path), HTML_EXTENSION)
          File.join(html_dirpath, filepath)
        end

        # Write an HTML file.
        def write_html(path, html)
          filepath = html_filepath(path)
          file_dirpath = File.dirname(filepath)
          if file_dirpath != html_dirpath
            FileUtils.mkdir_p(file_dirpath)
          end
          puts "Writing #{filepath}" unless options[:quiet]
          File.write(filepath, html)
        end

        # Read an HMTL file.
        def read_html(path)
          filepath = html_filepath(path)
          puts "Reading #{filepath}" unless options[:quiet]
          File.read(filepath)
        end

        # Return evaluation paths.
        def evaluation_paths
          paths = Dir.glob('**/*.json', base: evaluation_dirpath)
          paths.delete('Colophon.json')
          paths
        end

        # Return the evaluation filepath for a path.
        def evaluation_filepath(path)
          filepath = path.sub(File.extname(path), EVALUATION_EXTENSION)
          File.join(evaluation_dirpath, filepath)
        end

        # Write JSON evaluation file.
        def write_evaluation(path, page)
          json = page.to_json
          filepath = evaluation_filepath(path)
          file_dirpath = File.dirname(filepath)
          if file_dirpath != html_dirpath
            FileUtils.mkdir_p(file_dirpath)
          end
          puts "Writing #{filepath}" unless options[:quiet]
          File.write(filepath, json)
        end

        # Read evaluation file.
        def read_evaluation(path)
          filepath = evaluation_filepath(path)
          puts "Reading #{filepath}" unless options[:quiet]
          File.read(filepath)
        end

        # Write HTML report file.
        def write_report(title, html)
          formatter = REXML::Formatters::Pretty.new(2)
          formatter.compact = true
          filepath = File.join(report_dirpath, "#{title}.html")
          filepath = File.join(report_dirpath, "#{title}.html")
          puts "Writing #{filepath}" unless options[:quiet]
          File.open(filepath, 'w') do |file|
            formatter.write(html, file)
          end
        end

      end

      # Module to create HTML elements.
      module Html

        def self.html(title_s)
          html = self.element('html')
          head = html.add_element('head')
          style = head.add_element('link')
          style.attributes['rel'] = 'stylesheet'
          style.attributes['href'] = 'styles.css'
          body = html.add_element('body')
          title = head.add_element('title')
          title.text = title_s
          [html, body]
        end

        def self.element(tag, attributes = {})
          REXML::Element.new(tag).tap do |element|
            element.add_attributes(attributes.transform_keys(&:to_s))
          end
        end

        def self.heading(level, text)
          heading = self.element("h#{level}")
          heading.text = text
          heading
        end

        def self.ul(items, classes_for_value)
          ul = self.element('ul')
          items.each do |item|
            li = ul.add_element('li')
            li.text = item.to_s
            li.attributes['class'] = classes_for_value.join(' ')
          end
          ul
        end

        def self.table2(title, data)
          table = self.element('table', {width: '100%'})
          tr = table.add_element('tr')
          th = tr.add_element('th', {'colspan' => 2})
          th.text = title
          th.attributes['class'] = 'label'
          data.each_pair do |label, classes_for_value|
            tr = table.add_element('tr')
            th = tr.add_element('th')
            th.text = label
            th.attributes['class'] = 'label'
            td = tr.add_element('td')
            name, classes = classes_for_value
            if name.is_a?(Array)
              td.add_element(self.ul(name, classes))
            elsif name.is_a?(Hash)
              td.add_element(self.table2('', name))
            else
              classes ||= ['info']
              if classes.include?('data')
                td.text = "#{name}"
              else
                td.text = name
              end
              td.attributes['class'] = classes.join(' ')
            end
          end
          table
        end

      end
    end
  end
end
