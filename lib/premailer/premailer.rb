# frozen_string_literal: true
# Premailer processes HTML and CSS to improve e-mail deliverability.
#
# Premailer's main function is to render all CSS as inline <tt>style</tt>
# attributes. It also converts relative links to absolute links and checks
# the 'safety' of CSS properties against a CSS support chart.
#
# ## Example of use
#
# ```ruby
# premailer = Premailer.new('http://example.com/myfile.html', :warn_level => Premailer::Warnings::SAFE)
#
# # Write the HTML output
# fout = File.open("output.html", "w")
# fout.puts premailer.to_inline_css
# fout.close
#
# # Write the plain-text output
# fout = File.open("output.txt", "w")
# fout.puts premailer.to_plain_text
# fout.close
#
# # List any CSS warnings
# puts premailer.warnings.length.to_s + ' warnings found'
# premailer.warnings.each do |w|
#   puts "#{w[:message]} (#{w[:level]}) may not render properly in #{w[:clients]}"
# end
#
# premailer = Premailer.new(html_file, :warn_level => Premailer::Warnings::SAFE)
# puts premailer.to_inline_css
# ```
#
require 'premailer/version'

class Premailer
  include HtmlToPlainText
  include CssParser

  CLIENT_SUPPORT_FILE = File.dirname(__FILE__) + '/../../misc/client_support.yaml'

  # Unmergable selectors regexp.
  RE_UNMERGABLE_SELECTORS = /(:(visited|active|hover|focus|after|before|selection|target|first-(line|letter))|^@)/i
  # Reset selectors regexp.
  RE_RESET_SELECTORS = /^(:\#outlook|body.*|\.ReadMsgBody|\.ExternalClass|img|\#backgroundTable)$/

  # Colors that mean the same in an HTML attribute (e.g. bgcolor) as in CSS.
  RE_HTML_COLOR = /\A(?:#?\h{6}|#\h{3}|#{(CssParser::NAMED_COLOURS - ['inherit', 'currentColor']).join('|')})\z/i

  # list of HTMLEntities to fix
  # source: http://stackoverflow.com/questions/2812781/how-to-convert-webpage-apostrophe-8217-to-ascii-39-in-ruby-1-
  HTML_ENTITIES = {
    "&#8217;" => "'",
    "&#8230;" => "...",
    "&#8216;" => "'",
    "&#8218;" => ',',
    "&#8219;" => "'",
    "&#8220;" => '"',
    "&#8221;" => '"',
    "&#8208;" => '-',
    "&#8211;" => '-',
    "&#8212;" => '--',
    "&#8213;" => '--'
  }.freeze

  # list of CSS attributes that can be rendered as HTML attributes
  #
  # @todo too much repetition
  # @todo background=""
  RELATED_ATTRIBUTES = {
    'h1' => { 'text-align' => 'align' },
    'h2' => { 'text-align' => 'align' },
    'h3' => { 'text-align' => 'align' },
    'h4' => { 'text-align' => 'align' },
    'h5' => { 'text-align' => 'align' },
    'h6' => { 'text-align' => 'align' },
    'p' => { 'text-align' => 'align' },
    'div' => { 'text-align' => 'align' },
    'blockquote' => { 'text-align' => 'align' },
    'body' => { 'background-color' => 'bgcolor' },
    'table' => {
      '-premailer-align' => 'align',
      'background-color' => 'bgcolor',
      'background-image' => 'background',
      '-premailer-width' => 'width',
      '-premailer-height' => 'height',
      '-premailer-cellpadding' => 'cellpadding',
      '-premailer-cellspacing' => 'cellspacing'
    },
    'tr' => {
      'text-align' => 'align',
      'background-color' => 'bgcolor',
      '-premailer-height' => 'height'
    },
    'th' => {
      'text-align' => 'align',
      'background-color' => 'bgcolor',
      'vertical-align' => 'valign',
      '-premailer-width' => 'width',
      '-premailer-height' => 'height'
    },
    'td' => {
      'text-align' => 'align',
      'background-color' => 'bgcolor',
      'vertical-align' => 'valign',
      '-premailer-width' => 'width',
      '-premailer-height' => 'height'
    },
    'img' => {
      'float' => 'align',
      '-premailer-width' => 'width',
      '-premailer-height' => 'height'
    }
  }.freeze

  # URI of the HTML file used
  attr_reader :html_file

  # base URL used to resolve links
  attr_reader :base_url

  # base directory used to resolve links for local files
  # @return [String] base directory
  attr_reader :base_dir

  # unmergeable CSS rules to be preserved in the head (CssParser)
  attr_reader :unmergable_rules

  # processed HTML document (Nokogiri/Nokogumbo)
  attr_reader :processed_doc

  # source HTML document (Nokogiri/Nokogumbo)
  attr_reader :doc

  # Warning levels
  module Warnings
    # No warnings
    NONE = 0
    # Safe
    SAFE = 1
    # Poor
    POOR = 2
    # Risky
    RISKY = 3
  end
  include Warnings

  # Waning level names
  WARN_LABEL = ['NONE', 'SAFE', 'POOR', 'RISKY'].freeze

  # Create a new Premailer object.
  #
  # @param html is the HTML data to process. It can be either an IO object, the URL of a
  #   remote file, a local path or a raw HTML string.  If passing an HTML string you
  #   must set the with_html_string option to true.
  #
  # @param [Hash] options the options to handle html with.
  # @option options [Fixnum] :line_length Line length used by to_plain_text. Default is 65.
  # @option options [Fixnum] :warn_level What level of CSS compatibility warnings to show (see {Premailer::Warnings}, default is Warnings::SAFE).
  # @option options [String] :link_query_string A string to append to every <tt>a href=""</tt> link. Do not include the initial <tt>?</tt>.
  # @option options [String] :base_url Used to calculate absolute URLs for local files.
  # @option options [Array(String)] :css Manually specify CSS stylesheets.
  # @option options [Boolean] :css_to_attributes Copy related CSS attributes into HTML attributes (e.g. background-color to bgcolor). Default is true.
  # @option options [Boolean] :preserve_style_attribute Preserve original style attribute
  # @option options [String] :css_string Pass CSS as a string
  # @option options [Boolean] :rgb_to_hex_attributes Convert RBG to Hex colors. Default is false.
  # @option options [Boolean] :remove_ids Remove ID attributes whenever possible and convert IDs used as anchors to hashed to avoid collisions in webmail programs.  Default is false.
  # @option options [Boolean] :remove_classes Remove class attributes. Default is false.
  # @option options [Boolean] :remove_comments Remove html comments. Default is false.
  # @option options [Boolean] :remove_scripts Remove <tt>script</tt> elements. Default is true.
  # @option options [Boolean] :reset_contenteditable Remove <tt>contenteditable</tt> attributes. Default is true.
  # @option options [Boolean] :preserve_styles Whether to preserve any <tt>link rel=stylesheet</tt> and <tt>style</tt> elements.  Default is false.
  # @option options [Boolean] :preserve_reset Whether to preserve styles associated with the MailChimp reset code. Default is true.
  # @option options [Boolean] :with_html_string Whether the html param should be treated as a raw string. Default is false.
  # @option options [Boolean] :verbose Whether to print errors and warnings to <tt>$stderr</tt>.  Default is false.
  # @option options [Boolean] :io_exceptions Throws exceptions on I/O errors. Default is false.
  # @option options [Boolean] :rule_set_exceptions Throws exceptions on invalid values in CSS Parser rule sets. Default is true.
  # @option options [Boolean] :allow_local_network Allow css_parser to fetch remote CSS from local/private network hosts (disables its SSRF protection). Default is false.
  # @option options [Boolean] :allow_local_files Allow <tt>link rel=stylesheet</tt> to read local files (inside the html file's directory, or the current directory when the html is not a file). Default is true when html is a local file path, false otherwise.
  # @option options [Boolean] :include_link_tags Whether to include css from <tt>link rel=stylesheet</tt> tags.  Default is true.
  # @option options [Boolean] :include_style_tags Whether to include css from <tt>style</tt> tags.  Default is true.
  # @option options [String] :input_encoding Manually specify the source documents encoding. This is a good idea. Default is ASCII-8BIT.
  # @option options [Boolean] :replace_html_entities Convert HTML entities to actual characters. Default is false.
  # @option options [Boolean] :escape_url_attributes URL Escapes href, src, and background attributes on elements. Default is true.
  # @option options [Symbol] :adapter Which HTML parser to use, <tt>:nokogiri</tt>, <tt>:nokogiri_fast</tt> or <tt>:nokogumbo</tt>.  Default is <tt>:nokogiri</tt>.
  # @option options [String] :output_encoding Output encoding option for Nokogiri adapter. Should be set to "US-ASCII" to output HTML entities instead of Unicode characters.
  # @option options [Boolean] :create_shorthands Combine several properties into a shorthand one, e.g. font: style weight size. Default is true.
  # @option options [Boolean] :html_fragment Handle HTML fragment without any HTML content wrappers. Default is false.
  # @option options [Boolean] :drop_unmergeable_css_rules Do not include unmergeable css rules in a <tt><style><tt> tag. Default is false.
  def initialize(html, options = {})
    @options = {
      :warn_level => Warnings::SAFE,
      :line_length => 65,
      :link_query_string => nil,
      :base_url => nil,
      :rgb_to_hex_attributes => true,
      :remove_classes => false,
      :remove_ids => false,
      :remove_comments => false,
      :remove_scripts => true,
      :reset_contenteditable => true,
      :css => [],
      :css_to_attributes => true,
      :preserve_style_attribute => false,
      :with_html_string => false,
      :css_string => nil,
      :preserve_styles => false,
      :preserve_reset => true,
      :verbose => false,
      :debug => false,
      :io_exceptions => false,
      :rule_set_exceptions => true,
      :allow_local_network => false,
      :allow_local_files => nil,
      :include_link_tags => true,
      :include_style_tags => true,
      :input_encoding => 'ASCII-8BIT',
      :output_encoding => nil,
      :replace_html_entities => false,
      :escape_url_attributes => true,
      :unescaped_ampersand => false,
      :create_shorthands => true,
      :html_fragment => false,
      :adapter => Adapter.use,
      :drop_unmergeable_css_rules => false
    }.merge(options)

    @html_file = html
    @is_local_file = @options[:with_html_string] || Premailer.local_data?(html)

    if @options[:allow_local_files].nil?
      @options[:allow_local_files] = !@options[:with_html_string] && html.is_a?(String) && Premailer.local_data?(html)
    end

    @css_files = [@options[:css]].flatten

    @css_warnings = []

    @base_url = nil
    @base_dir = nil
    @unmergable_rules = nil

    if @options[:base_url]
      @base_url = Addressable::URI.parse(@options.delete(:base_url))
    elsif !@is_local_file
      @base_url = Addressable::URI.parse(@html_file)
    end

    @css_parser = CssParser::Parser.new(
      {
        :absolute_paths => true,
        :import => true,
        :io_exceptions => @options[:io_exceptions],
        :rule_set_exceptions => @options[:rule_set_exceptions],
        :allow_local_network => @options[:allow_local_network]
      }
    )

    @adapter_class = Adapter.find @options[:adapter]

    extend(@adapter_class)

    @doc = load_html(@html_file)

    @processed_doc = @doc
    @processed_doc = convert_inline_links(@processed_doc, @base_url) if @base_url
    if options[:link_query_string]
      @processed_doc = append_query_string(@processed_doc, options[:link_query_string])
    end
    load_css_from_options!
    load_css_from_html!
  end

  # CSS warnings.
  # @return [Array(Hash)] Array of warnings.
  def warnings
    return [] if @options[:warn_level] == Warnings::NONE
    @css_warnings = check_client_support if @css_warnings.empty?
    @css_warnings
  end

  protected

  # Keep e.g. background-image: image-set(linear-gradient(red, blue), url(a.png))
  # in CSS: a URL-only HTML background attribute cannot represent its gradient.
  def css_gradient?(css_attr, merged) # :nodoc:
    return false unless css_attr == 'background-image'

    # Ignore gradient-like text inside URLs and quoted strings.
    value = merged[css_attr].gsub(CssParser::URI_RX, '').gsub(CssParser::RE_STRING, '')
    value.match?(
      /(?:\A|[,(])\s*                 # Start of a value, list item, or nested function
        (?:-[a-z]+-)?                 # Optional vendor prefix, e.g. -webkit-
        (?:repeating-)?               # Optional repeating gradient
        (?:linear|radial|conic)-gradient\( # Supported gradient function names
      /ix
    )
  end

  # Only left/right floats have an equivalent legacy image alignment.
  def css_float_without_alignment?(css_attr, merged) # :nodoc:
    return false unless css_attr == 'float'

    !merged[css_attr].match?(/\A\s*(?:left|right)\s*(?:!important\s*)?;?\s*\z/i)
  end

  # Keep e.g. background-color: rgba(0, 0, 0, 0.05) in CSS: browsers do not ignore a color
  # they cannot read in an HTML attribute, they turn its characters into an unrelated color.
  # The image stays with its color, a background shorthand in CSS would hide it in an attribute.
  def css_background_without_html_color?(css_attr, merged) # :nodoc:
    return false unless ['background-color', 'background-image'].include?(css_attr)

    color = merged['background-color'].gsub(/;$|\s*!important/i, '').strip
    color = ensure_hex(color) if @options[:rgb_to_hex_attributes]
    !color.empty? && !color.match?(RE_HTML_COLOR)
  end

  # For XHTML 1.0 doctypes libxml2 writes its own xmlns first on <html>, even if the HTML parser kept the document's
  # one as a plain attribute. Drop the second one: XML does not allow it and HTML parsers ignore it.
  # The atomic group skips the doctype and comments, which can contain an <html> tag of their own.
  def serialize_xhtml(doc, encoding) # :nodoc:
    prolog = /(?>(?:<!--.*?-->|<[!?][^>]*>|\s)*)/m
    doc.to_xhtml(:encoding => encoding).sub(/\A(#{prolog}<html xmlns="[^"]*"(?:[^">]*"[^"]*")*) xmlns="[^"]*"/, '\1')
  end

  def load_css_from_local_file!(path)
    css_block = +''
    path.delete_prefix!('file:')
    begin
      File.open(path, "r") do |file|
        while (line = file.gets)
          css_block << line
        end
      end

      load_css_from_string(css_block)
    rescue StandardError => e
      raise e if @options[:io_exceptions]
    end
  end

  MAX_LINKED_CSS_BYTES = 5 * 1024 * 1024

  # Loads css named by an untrusted <link href>: confined to a root directory, regular files only, bounded size.
  def load_css_from_linked_file!(path)
    raise IOError, "Not loading #{path}: local files are disabled, use allow_local_files: true" unless @options[:allow_local_files]
    raise IOError, "Not loading #{path}: file: hrefs are not allowed" if path.start_with?('file:')

    root = File.realpath(@html_file.is_a?(String) && !@options[:with_html_string] ? File.dirname(@html_file) : Dir.pwd)
    # realpath resolves symlinks, so links inside the root can not point outside of it
    expanded =
      begin
        File.realpath(path)
      rescue SystemCallError
        raise IOError, "Not loading #{path}: not a regular file"
      end
    raise IOError, "Not loading #{path}: outside of #{root}" unless expanded.start_with?(root + File::SEPARATOR)
    raise IOError, "Not loading #{path}: not a regular file" unless File.file?(expanded)

    load_css_from_string(File.read(expanded, MAX_LINKED_CSS_BYTES))
  rescue StandardError => e
    raise e if @options[:io_exceptions]
  end

  def load_css_from_string(css_string)
    @css_parser.add_block!(css_string, { :base_uri => @base_url, :base_dir => @base_dir, :only_media_types => [:screen, :handheld] })
  end

  # @private
  def load_css_from_options! # :nodoc:
    load_css_from_string(@options[:css_string]) if @options[:css_string]

    @css_files.each do |css_file|
      if Premailer.local_data?(css_file)
        load_css_from_local_file!(css_file)
      else
        @css_parser.load_uri!(css_file)
      end
    end
  end

  # Load CSS included in <tt>style</tt> and <tt>link</tt> tags from an HTML document.
  def load_css_from_html! # :nodoc:
    tags = @doc.search("link[@rel='stylesheet']:not([@data-premailer='ignore']), style:not([@data-premailer='ignore'])")
    if tags
      tags.each do |tag|
        if tag.to_s.strip =~ /^<link/i && tag.attributes['href'] && media_type_ok?(tag.attributes['media']) && @options[:include_link_tags]
          # A user might want to <link /> to a local css file that is also mirrored on the site
          # but the local one is different (e.g. newer) than the live file, premailer will now choose the local file

          if tag.attributes['href'].to_s.include?(@base_url.to_s) && @html_file.is_a?(String)
            link_uri = if @options[:with_html_string]
              tag.attributes['href'].to_s.sub(@base_url.to_s, '')
            else
              File.join(File.dirname(@html_file), tag.attributes['href'].to_s.sub!(@base_url.to_s, ''))
            end
            # if the file does not exist locally, try to grab the remote reference
            unless File.exist?(link_uri)
              link_uri = Premailer.resolve_link(tag.attributes['href'].to_s, @html_file)
            end
          else
            link_uri = tag.attributes['href'].to_s
          end

          if Premailer.local_data?(link_uri)
            warn "Loading css from local file: " + link_uri if @options[:verbose]
            load_css_from_linked_file!(link_uri)
          else
            warn "Loading css from uri: " + link_uri if @options[:verbose]
            @css_parser.load_uri!(link_uri, { :only_media_types => [:screen, :handheld], :integrity => tag.attributes['integrity']&.to_s })
          end

        elsif tag.to_s.strip =~ /^<style/i && @options[:include_style_tags] && media_type_ok?(tag.attributes['media'])
          @css_parser.add_block!(tag.inner_html, :base_uri => @base_url, :base_dir => @base_dir, :only_media_types => [:screen, :handheld])
        end
      end
      unless @options[:preserve_styles]
        # <style> elements for other media, such as print, were not inlined: keep them in the document
        tags.each { |tag| tag.remove unless tag.name == 'style' && !media_type_ok?(tag.attributes['media']) }
      end
    end
  end

  # here be deprecated methods
  public

  # Free native Nokogiri/libxml2 memory held by this instance.
  #
  # After calling +to_inline_css+ or +to_plain_text+, the Premailer instance
  # retains live Nokogiri documents that pin native libxml2 memory. Ruby's GC
  # cannot see this native memory pressure, so in high-throughput scenarios
  # (e.g. email rendering in Sidekiq workers) native memory can accumulate
  # unboundedly. Call +cleanup!+ when you are done with the instance to
  # release that memory immediately.
  #
  # After calling this method the instance is no longer usable.
  def cleanup!
    @processed_doc&.unlink
    @doc&.unlink
    @doc = nil
    @processed_doc = nil
    @css_parser = nil
    @unmergable_rules = nil
    @html_file = nil
    @css_warnings = nil
    @css_files = nil
  end

  # @private
  # @deprecated
  def local_uri?(uri) # :nodoc:
    warn "[DEPRECATION] `local_uri?` is deprecated.  Please use `Premailer.local_data?` instead."
    Premailer.local_data?(uri)
  end

  # here be instance methods

  # @private
  def media_type_ok?(media_types)
    media_types = media_types.to_s
    return true if media_types.nil? || media_types.empty?
    media_types.split(/\s+|,/).any? { |media_type| media_type.strip =~ /screen|handheld|all/i }
  end

  def append_query_string(doc, queries)
    return doc if queries.nil?

    queries = +queries
    queries.to_s.gsub!(/^\?*/, '').strip!
    return doc if queries.empty?

    begin
      current_host = @base_url.host
    rescue StandardError
      current_host = nil
    end

    warn "Attempting to append_query_string: #{queries}" if @options[:verbose]

    doc.search('a, area').each do |el|
      href = el.attributes['href'].to_s.strip
      next if href.nil? || href.empty?

      next if /[\#{\[<%]/.match?(href[0, 1]) # don't bother with anchors or special-looking links

      begin
        href = Addressable::URI.parse(href)

        if current_host && !href.host.nil? && (href.host != current_host)
          warn "Skipping append_query_string for: #{href} because host is no good" if @options[:verbose]
          next
        end

        if href.scheme && (href.scheme != 'http') && (href.scheme != 'https')
          warn "Skipping append_query_string for: #{href} because scheme is no good" if @options[:verbose]
          next
        end

        if href.query && !href.query.empty?
          amp = @options[:unescaped_ampersand] ? '&' : '&amp;'
          href.query = href.query + amp + queries
        else
          href.query = queries
        end

        el['href'] = href.to_s
      rescue Addressable::URI::InvalidURIError => e
        warn "Skipping append_query_string for: #{href} (#{e.message})" if @options[:verbose]
        next
      end
    end
    doc
  end

  # Check for an XHTML doctype
  def xhtml?
    intro = @doc.to_xhtml.strip.split("\n")[0..2].join(' ')
    is_xhtml = !!(intro =~ /w3c\/\/\s*dtd\s+xhtml/i)
    warn "Is XHTML? #{is_xhtml.inspect}\nChecked:\n#{intro}" if @options[:debug]
    is_xhtml
  end

  # Convert relative links to absolute links.
  #
  # Processes <tt>href</tt> <tt>src</tt> and <tt>background</tt> attributes
  # as well as CSS <tt>url()</tt> declarations found in inline <tt>style</tt> attributes.
  #
  # <tt>doc</tt> is a document and <tt>base_uri</tt> is either a string or a URI.
  #
  # Returns a document.
  def convert_inline_links(doc, base_uri) # :nodoc:
    base_uri = Addressable::URI.parse(base_uri) unless base_uri.is_a?(Addressable::URI)

    escape_attrs = @options[:escape_url_attributes]

    ['href', 'src', 'background'].each do |attribute|
      tags = doc.search("*[@#{attribute}]")

      next if tags.empty?

      tags.each do |tag|
        # skip links that look like they have merge tags
        # and mailto, ftp, etc...
        if /^([%<{\#\[]|data:|tel:|file:|sms:|callto:|facetime:|mailto:|ftp:|gopher:|cid:)/i.match?(tag.attributes[attribute].to_s)
          next
        end

        if /^http/i.match?(tag.attributes[attribute].to_s)
          begin
            merged = Addressable::URI.parse(tag.attributes[attribute])
          rescue StandardError; next
          end
        else
          begin
            merged = Premailer.resolve_link(tag.attributes[attribute].to_s, base_uri)
          rescue StandardError
            begin
              next unless escape_attrs
              merged = Premailer.resolve_link(Addressable::URI.escape(tag.attributes[attribute].to_s), base_uri)
            rescue StandardError
            end
          end
        end

        # make sure 'merged' is a URI
        merged = Addressable::URI.parse(merged.to_s) unless merged.is_a?(Addressable::URI)
        tag[attribute] = merged.to_s
      end
    end

    doc.search("*[@style]").each do |el|
      el['style'] = CssParser.convert_uris(el.attributes['style'].to_s, base_uri)
    end
    doc
  end

  # @private
  def self.media_query?(media_types)
    media_types&.any? { |mt| mt.to_s.count('()') >= 2 }
  end

  # @private
  def self.resolve_link(path, base_path) # :nodoc:
    path = +path
    path.strip!
    if /\A(?:(https?|ftp|file):)\/\//i.match?(path)
      resolved = path
      Premailer.canonicalize(resolved)
    elsif base_path.is_a?(Addressable::URI)
      resolved = base_path.join(path)
      Premailer.canonicalize(resolved)
    elsif base_path.is_a?(String) && base_path =~ /\A(?:(?:https?|ftp|file):)\/\//i
      resolved = Addressable::URI.parse(base_path)
      resolved = resolved.join(path)
      Premailer.canonicalize(resolved)
    else
      File.expand_path(path, File.dirname(base_path))
    end
  end

  # Test the passed variable to see if we are in local or remote mode.
  #
  # IO objects return true, as do strings that look like URLs.
  def self.local_data?(data)
    return false if data.is_a?(String) && data =~ /\A(?:(https?|ftp):)\/\//i
    true
  end

  # from http://www.ruby-forum.com/topic/140101
  def self.canonicalize(uri) # :nodoc:
    u = uri.is_a?(Addressable::URI) ? uri : Addressable::URI.parse(uri.to_s)
    u.normalize!
    u.to_s
  end

  # Check <tt>CLIENT_SUPPORT_FILE</tt> for any CSS warnings
  def check_client_support # :nodoc:
    kwargs = Psych::VERSION >= '4' ? { aliases: true } : {}
    @client_support ||= Psych.load(File.open(CLIENT_SUPPORT_FILE), **kwargs)

    warnings = []
    properties = []

    # Get a list off CSS properties
    @processed_doc.search("*[@style]").each do |el|
      el.attributes['style'].to_s.gsub(/([\w-]+)\s*:/i) do |_s|
        properties.push($1)
      end
    end

    properties.uniq!

    property_support = @client_support['css_properties']
    properties.each do |prop|
      if property_support.include?(prop) &&
          property_support[prop].include?('support') &&
          (property_support[prop]['support'] >= @options[:warn_level])
        warnings.push(
          {
            :message => "#{prop} CSS property",
            :level => WARN_LABEL[property_support[prop]['support']],
            :clients => property_support[prop]['unsupported_in'].join(', ')
          }
        )
      end
    end

    @client_support['attributes'].each do |attribute, data|
      next unless data['support'] >= @options[:warn_level]
      if @doc.search("*[@#{attribute}]").length > 0
        warnings.push(
          {
            :message => "#{attribute} HTML attribute",
            :level => WARN_LABEL[data['support']],
            :clients => data['unsupported_in'].join(', ')
          }
        )
      end
    end

    @client_support['elements'].each do |element, data|
      next unless data['support'] >= @options[:warn_level]
      if @doc.search(element).length > 0
        warnings.push(
          {
            :message => "#{element} HTML element",
            :level => WARN_LABEL[data['support']],
            :clients => data['unsupported_in'].join(', ')
          }
        )
      end
    end

    warnings
  end
end
