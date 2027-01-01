# frozen_string_literal: true
require 'nokogiri'

# Support functions for Premailer
module HtmlToPlainText
  # <br>, <br/>, <br class="x"> but not <broken>
  BR_TAG = /<br(?:[\s\/][^>]*)?>/i

  # Returns the text in UTF-8 format with all HTML tags removed
  #
  # HTML content can be omitted from the output by surrounding it in the following comments:
  #
  # <!-- start text/html -->
  # <!-- end text/html -->
  #
  # TODO: add support for DL, OL
  # TODO: this is not safe and needs a real html parser to work
  def convert_to_text(html, line_length = 65, _from_charset = 'UTF-8')
    txt = +html

    # strip text ignored html. Useful for removing
    # headers and footers that aren't needed in the
    # text version
    txt.gsub!(/<!-- start text\/html -->.*?<!-- end text\/html -->/m, '')

    # Comments and metadata are not readable text, even when styles are preserved in HTML.
    txt.gsub!(/<!--.*?-->|<(script|style)\b[^>]*>.*?<\/\1\s*>/im, '')

    # replace images with their alt attributes
    # for img tags with "" for attribute quotes
    # with or without closing tag
    # eg. the following formats:
    # <img alt="" />
    # <img alt="">
    txt.gsub!(/<img[^>]*?\salt\s*=\s*"([^"]*)"[^>]*>/i, '\1')

    # for img tags with '' for attribute quotes
    # with or without closing tag
    # eg. the following formats:
    # <img alt='' />
    # <img alt=''>
    txt.gsub!(/<img[^>]*?\salt\s*=\s*'([^']*)'[^>]*>/i, '\1')

    # links
    txt.gsub!(/<a\s+([^>]+)>(.*?)<\/a>/im) do |_s|
      attributes = $1
      text = $2.strip

      # Only look for href in the opening tag's attributes, so that
      # data-href and href-like link text are not mistaken for it.
      # Attribute names are case-insensitive and may have whitespace
      # around the =, and the value may be unquoted.
      match = /(?:\A|\s)href\s*=\s*(?:(['"])(.+?)\1|([^\s>"'][^\s>]*))/i.match(attributes)
      if match
        href = (match[2] || match[3]).sub(/\Amailto:/i, '')
      end

      if text.empty?
        ''
      elsif href.nil? || text.strip.casecmp(href.strip) == 0
        text.strip
      else
        text.strip + ' ( ' + href.strip + ' )'
      end
    end

    # handle headings (H1-H6)
    txt.gsub!(/(<\/h[1-6]>)/i, "\n\\1") # move closing tags to new lines
    txt.gsub!(/\s*<h([1-6]+)[^>]*>\s*(.*)\s*<\/h[1-6]+>/i) do |_s|
      hlevel = $1.to_i

      htext = $2
      htext.gsub!(BR_TAG, "\n") # handle <br>s
      htext.gsub!(/<\/?[^>]*>/i, '') # strip tags

      # determine maximum line length
      hlength = 0
      htext.each_line do |l|
        llength = l.strip.length
        hlength = llength if llength > hlength
      end
      hlength = line_length if hlength > line_length

      htext =
        case hlevel
        when 1   # H1, asterisks above and below
          ('*' * hlength) + "\n" + htext + "\n" + ('*' * hlength)
        when 2   # H1, dashes above and below
          ('-' * hlength) + "\n" + htext + "\n" + ('-' * hlength)
        else # H3-H6, dashes below
          htext + "\n" + ('-' * hlength)
        end

      "\n\n" + htext + "\n\n"
    end

    # wrap spans
    txt.gsub!(/(<\/span>)\s+(<span)/mi, '\1 \2')

    # lists -- TODO: should handle ordered lists
    txt.gsub!(/\s*(<li(?:[\s\/][^>]*)?>)\s*/i, '* ') # <li> but not <link>
    # list not followed by a newline
    txt.gsub!(/<\/li>\s*(?!\n)/i, "\n")

    # paragraphs and line breaks
    txt.gsub!(/<\/p>/i, "\n\n")
    txt.gsub!(BR_TAG, "\n")

    # strip remaining tags
    txt.gsub!(/<\/?[^>]*>/, '')

    # decode HTML entities; a textarea context parses as RCDATA, so a stray "<" stays text
    txt = Nokogiri::HTML5::DocumentFragment.new(Nokogiri::HTML5::Document.new, txt, "textarea").text

    # word wrap
    txt = word_wrap(txt, line_length)

    # remove linefeeds (\r\n and \r -> \n)
    txt.gsub!(/\r\n?/, "\n")

    # strip extra spaces
    txt.gsub!(/[ \t]*\302\240+[ \t]*/, " ") # non-breaking spaces -> spaces
    txt.gsub!(/\n[ \t]+/, "\n") # space at start of lines
    txt.gsub!(/[ \t]+\n/, "\n") # space at end of lines

    # no more than two consecutive newlines
    txt.gsub!(/\n{3,}/, "\n\n")

    # the word messes up the parens
    txt.gsub!(/\(([ \n])(http[^)]+)([\n ])\)/) do |_s|
      ($1 == "\n" ? $1 : '') + '( ' + $2 + ' )' + ($3 == "\n" ? $1 : '')
    end

    txt.strip
  end

  # Taken from Rails' word_wrap helper (http://api.rubyonrails.org/classes/ActionView/Helpers/TextHelper.html#method-i-word_wrap)
  def word_wrap(txt, line_length)
    txt.split("\n").collect do |line|
      line.length > line_length ? line.gsub(/(.{1,#{line_length}})(\s+|$)/, "\\1\n").strip : line
    end * "\n"
  end
end
