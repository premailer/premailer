# frozen_string_literal: true
require __dir__ + '/helper'

class TestPremailer < Premailer::TestCase
  INTEGRITY_CSS = 'p { color: red; }'

  def test_special_characters_nokogiri
    # Force encoding to ISO-8859 because strings are encoded to UTF-8 by default.
    # After some recent changes in libxml2 bundled by Nokogiri, some html
    # entities will be rendered as their ISO-8859-1 representation
    html = (+"<p>c\xe9dille c&eacute; & gar\xe7on gar&#231;on \xe0 &agrave; &nbsp; &amp; &copy;</p>").force_encoding('iso-8859-1')
    premailer = Premailer.new(html, :with_html_string => true, :adapter => :nokogiri)
    premailer.to_inline_css
    assert_equal (+"c\xE9dille c\xE9 &amp; gar\xE7on gar\xE7on \xE0 \xE0 \xA0 &amp; \xA9").force_encoding('iso-8859-1'), premailer.processed_doc.at('p').inner_html
  end

  def test_special_characters_nokogiri_remote
    remote_setup('chars.html', :adapter => :nokogiri)
    @premailer.to_inline_css
    # Force encoding to ISO-8859 because strings are encoded to UTF-8 by default.
    assert_equal (+"c\xE9dille c\xE9 &amp; gar\xE7on gar\xE7on \xE0 \xE0 \xA0 &amp; \xA9").force_encoding('iso-8859-1'), @premailer.processed_doc.at('p').inner_html
  end

  def test_utf8_encoding
    html = "<p>é &nbsp; &copy;</p>"
    premailer = Premailer.new(html, with_html_string: true, adapter: :nokogiri, input_encoding: 'UTF-8')
    premailer.to_inline_css
    assert_equal 'é   ©', premailer.processed_doc.at('p').inner_html
  end

  # def test_cyrillic_nokogiri_remote
  #  if RUBY_VERSION =~ /1.9/
  #    remote_setup('iso-8859-5.html', :adapter => :nokogiri) #, :encoding => 'iso-8859-5')
  #  	@premailer.to_inline_css
  #    assert_equal Encoding.find('ISO-8859-5'), @premailer.processed_doc.at('p').inner_html.encoding
  #  end
  # end

  def test_detecting_html
    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      remote_setup('base.html', :adapter => adapter)
      refute @premailer.xhtml?, "Using: #{adapter}"
    end
  end

  def test_detecting_xhtml
    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      remote_setup('xhtml.html', :adapter => adapter)
      assert @premailer.xhtml?, "Using: #{adapter}"
    end
  end

  def test_detecting_plain_text
    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      remote_setup('plain.txt', :adapter => adapter)
      refute @premailer.xhtml?, "Using: #{adapter}"
    end
  end

  def test_self_closing_xhtml_tags
    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      remote_setup('xhtml.html', :adapter => adapter)
      assert_match /<br\s*\/>/, @premailer.to_s, "Using: #{adapter}"
      assert_match /<br\s*\/>/, @premailer.to_inline_css, "Using: #{adapter}"
    end
  end

  def test_xhtml_namespace_written_once
    html_tag = '<html xmlns="http://www.w3.org/1999/xhtml" xmlns:v="urn:schemas-microsoft-com:vml">'
    comment = '<!-- <html xmlns="urn:a" xmlns="urn:b"> -->'
    doctypes = [
      '<!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.0 Strict//EN" "http://www.w3.org/TR/xhtml1/DTD/xhtml1-strict.dtd">',
      '<!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.1//EN" "http://www.w3.org/TR/xhtml11/DTD/xhtml11.dtd">'
    ]
    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      doctypes.each do |doctype|
        pm = Premailer.new("#{doctype}\n#{comment}#{html_tag}<body><p>test</p></body></html>", :with_html_string => true, :adapter => adapter)
        [pm.to_inline_css, pm.to_s].each do |output|
          assert_includes output, comment, "Using: #{adapter}"
          assert_includes output, html_tag, "Using: #{adapter}"
        end
      end
    end
  end

  def test_xhtml_namespace_matches_attribute_selector
    html = <<~HTML
      <!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.0 Strict//EN" "http://www.w3.org/TR/xhtml1/DTD/xhtml1-strict.dtd">
      <html xmlns="http://www.w3.org/1999/xhtml"><body><p>test</p></body></html>
    HTML
    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      pm = Premailer.new(html, :with_html_string => true, :adapter => adapter, :css_string => 'html[xmlns] p { color: red }')
      assert_includes pm.to_inline_css, '<p style="color: red;">', "Using: #{adapter}"
    end
  end

  def test_non_self_closing_html_tags
    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      remote_setup('html4.html', :adapter => adapter)
      assert_match /<br>/, @premailer.to_s, "Using: #{adapter}"
      assert_match /<br>/, @premailer.to_inline_css, "Using: #{adapter}"
    end
  end

  def test_mailtos_with_query_strings
    html = <<END_HTML
    <html>
		<a href="mailto:info@example.com?subject=Programmübersicht&amp;body=Lorem ipsum dolor sit amet.">Test</a>
		</html>
END_HTML

    qs = 'testing=123'

    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      premailer = Premailer.new(html, :with_html_string => true, :link_query_string => qs, :adapter => adapter)
      premailer.to_inline_css
      refute_match /testing=123/, premailer.processed_doc.search('a').first.attributes['href'].to_s, "Using: #{adapter}"
    end
  end

  def test_area_tags_with_query_strings
    html = <<END_HTML
    <html>
    <map name="test">
      <area shape="rect" coords="0,0,50,50" href="https://example.com/one" alt="One">
    </map>
    </html>
END_HTML

    qs = 'testing=123'

    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      premailer = Premailer.new(html, :with_html_string => true, :link_query_string => qs, :adapter => adapter)
      premailer.to_inline_css
      assert_match /testing=123/, premailer.processed_doc.search('area').first.attributes['href'].to_s, "Using: #{adapter}"
    end
  end

  def test_preserving_ignored_style_elements
    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      local_setup('ignore.html', :adapter => adapter)

      assert_nil @doc.at('h1')['style'], "Using: #{adapter}"
      assert_match(/color: red/, @doc.at('style').text, "Using: #{adapter}")
    end
  end

  def test_preserving_ignored_link_elements
    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      local_setup('ignore.html', :adapter => adapter)

      assert_nil @doc.at('body')['style'], "Using: #{adapter}"
    end
  end

  def test_importing_local_css
    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      local_setup('base.html', :adapter => adapter)

      # noimport.css (print stylesheet) sets body { background } to red
      refute_match /red/, @doc.at('body').attributes['style'].to_s, "Using: #{adapter}"

      # import.css sets .hide to { display: none }
      assert_match /display: none/, @doc.at('#hide01').attributes['style'].to_s, "Using: #{adapter}"
    end
  end

  def test_css_to_attributes
    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      html = '<table><td style="background-color: #FFF;"></td></table>'
      premailer = Premailer.new(html, { :with_html_string => true, :adapter => adapter, :css_to_attributes => true })
      premailer.to_inline_css
      assert_equal '', premailer.processed_doc.search('td').first.attributes['style'].to_s, "Using: #{adapter}"
      assert_equal '#FFF', premailer.processed_doc.search('td').first.attributes['bgcolor'].to_s, "Using: #{adapter}"
    end
  end

  def test_gradient_backgrounds_remain_in_css
    gradients = [
      'linear-gradient(red, blue)',
      'radial-gradient(#000000, #3300ff)',
      'conic-gradient(from 45deg, red, blue)',
      'repeating-linear-gradient(red, blue 10px)',
      '-webkit-linear-gradient(red, blue)',
      'url("image.png"), linear-gradient(red, blue)',
      'image-set(linear-gradient(red, blue) 1x)',
      'cross-fade(linear-gradient(red, blue), url("image.png"), 50%)'
    ]
    preserve_style_options = [false, true]
    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      gradients.each do |gradient|
        preserve_style_options.each do |preserve_style|
          html = "<table style='background-image: #{gradient}'><tr><td>hi</td></tr></table>"
          premailer = Premailer.new(html, with_html_string: true, adapter: adapter, preserve_style_attribute: preserve_style)
          premailer.to_inline_css
          table = premailer.processed_doc.at('table')
          assert_includes table['style'], gradient, "Using: #{adapter}"
          assert_nil table['background'], "Using: #{adapter}"
        end
      end
      html = '<table background="fallback.png" style="background: radial-gradient(#000000, #3300ff)"><tr><td>hi</td></tr></table>'
      premailer = Premailer.new(html, with_html_string: true, adapter: adapter)
      premailer.to_inline_css
      table = premailer.processed_doc.at('table')
      assert_includes table['style'], 'radial-gradient(#000000, #3300ff)', "Using: #{adapter}"
      assert_equal 'fallback.png', table['background'], "Using: #{adapter}"
    end
  end

  def test_background_urls_still_become_html_attributes
    images = ['image.png', 'linear-gradient(red,blue).png']
    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      images.each do |image|
        html = "<table style='background-image: url(\"#{image}\")'><tr><td>hi</td></tr></table>"
        premailer = Premailer.new(html, with_html_string: true, adapter: adapter)
        premailer.to_inline_css
        table = premailer.processed_doc.at('table')
        assert_equal image, table['background'], "Using: #{adapter}"
        refute_match /background-image/, table['style'], "Using: #{adapter}"
      end
    end
  end

  def test_colors_without_html_equivalent_remain_in_css
    colors = [
      'rgba(0, 0, 0, 0.05)',
      'hsl(210, 40%, 98%)',
      'hsla(210, 40%, 98%, 0.5)',
      'oklch(98.5% 0.002 247.839)',
      '#ffffff80',
      'currentColor',
      'inherit'
    ]
    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      colors.product(['', ' !important'], [false, true]).each do |color, important, preserve_style|
        html = "<table><tr><td style='background-color: #{color}#{important}'>hi</td></tr></table>"
        premailer = Premailer.new(html, with_html_string: true, adapter: adapter, preserve_style_attribute: preserve_style)
        premailer.to_inline_css
        td = premailer.processed_doc.at('td')
        assert_includes td['style'], "#{color}#{important}", "Using: #{adapter}"
        assert_nil td['bgcolor'], "Using: #{adapter}"
      end
    end
  end

  def test_background_image_stays_with_a_color_without_html_equivalent
    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      html = "<table style='background: rgba(0, 0, 0, 0.05) url(\"image.png\") no-repeat'><tr><td>hi</td></tr></table>"
      premailer = Premailer.new(html, with_html_string: true, adapter: adapter)
      premailer.to_inline_css
      table = premailer.processed_doc.at('table')
      assert_equal 'background: rgba(0, 0, 0, 0.05) url("image.png") no-repeat;', table['style'], "Using: #{adapter}"
      assert_nil table['bgcolor'], "Using: #{adapter}"
      assert_nil table['background'], "Using: #{adapter}"
    end
  end

  def test_html_colors_still_become_html_attributes
    colors = {
      '#fff' => '#fff',
      '#FAFAFA' => '#FAFAFA',
      'WhiteSmoke' => 'WhiteSmoke',
      'transparent' => 'transparent',
      'rgb(250, 250, 250)' => 'FAFAFA'
    }
    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      colors.to_a.product(['', ' !important']).each do |(color, attribute), important|
        html = "<table><tr><td style='background-color: #{color}#{important}'>hi</td></tr></table>"
        premailer = Premailer.new(html, with_html_string: true, adapter: adapter)
        premailer.to_inline_css
        td = premailer.processed_doc.at('td')
        assert_equal attribute, td['bgcolor'], "Using: #{adapter}"
        assert_equal '', td['style'], "Using: #{adapter}"
      end
    end
  end

  def test_background_urls_without_quotes_become_html_attributes
    adapters = [:nokogiri, :nokogiri_fast, :nokogumbo]
    [
      'background-image: url(https://example.com/image.png)',
      'background-image: url( https://example.com/image.png )',
      "background-image: url( 'https://example.com/image.png' )",
      'background: #fff url(https://example.com/image.png) no-repeat'
    ].each do |css|
      adapters.each do |adapter|
        html = "<style>table { #{css} }</style><table><tr><td>hi</td></tr></table>"
        premailer = Premailer.new(html, with_html_string: true, adapter: adapter)
        premailer.to_inline_css
        table = premailer.processed_doc.at('table')
        assert_equal 'https://example.com/image.png', table['background'], "Using: #{adapter}, #{css}"
      end
    end
  end

  def test_avoid_changing_css_to_attributes
    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      html = '<table><td style="background-color: #FFF;"></td></table>'
      premailer = Premailer.new(html, { :with_html_string => true, :adapter => adapter, :css_to_attributes => false })
      premailer.to_inline_css
      assert_match /background-color: #FFF/, premailer.processed_doc.at_css('td').attributes['style'].to_s, "Using: #{adapter}"
    end
  end

  def test_importing_remote_css
    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      remote_setup('base.html', :adapter => adapter)

      # noimport.css (print stylesheet) sets body { background } to red
      refute_match /red/, @doc.at('body')['style'], "Using: #{adapter}"

      # import.css sets .hide to { display: none }
      assert_match /display: none/, @doc.at('#hide01')['style'], "Using: #{adapter}"
    end
  end

  def test_link_tag_integrity_match_inlines_css
    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      doc = inline_with_integrity_link("sha384-#{Digest::SHA384.base64digest(INTEGRITY_CSS)}", :adapter => adapter)
      assert_match /color: red/, doc.at('p')['style'], "Using: #{adapter}"
    end
  end

  def test_link_tag_integrity_mismatch_drops_css
    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      doc = inline_with_integrity_link("sha384-#{Digest::SHA384.base64digest('p { color: blue; }')}", :adapter => adapter)
      assert_nil doc.at('p')['style'], "Using: #{adapter}"
    end
  end

  def test_link_tag_integrity_mismatch_raises_with_io_exceptions
    assert_raises CssParser::IntegrityError do
      inline_with_integrity_link("sha384-#{Digest::SHA384.base64digest('p { color: blue; }')}", :io_exceptions => true)
    end
  end

  def test_link_tag_without_integrity_inlines_css
    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      doc = inline_with_integrity_link(nil, :adapter => adapter)
      assert_match /color: red/, doc.at('p')['style'], "Using: #{adapter}"
    end
  end

  def test_importing_css_as_string
    files_base = __dir__ + '/files/'

    css_string = File.read(File.join(files_base, 'import.css'))

    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      premailer = Premailer.new(File.join(files_base, 'no_css.html'), { :css_string => css_string, :adapter => adapter })
      premailer.to_inline_css
      @doc = premailer.processed_doc

      # import.css sets .hide to { display: none }
      assert_match /display: none/, @doc.at('#hide01')['style'], "Using: #{adapter}"
    end
  end

  def test_local_remote_check
    assert Premailer.local_data?(StringIO.new('a'))
    assert Premailer.local_data?('/path/')
    assert !Premailer.local_data?('http://example.com/path/')

    # the old way is deprecated but should still work
    premailer = Premailer.new(StringIO.new('a'), :adapter => :nokogiri)
    silence_stderr do
      assert premailer.local_uri?('/path/')
    end
  end

  def test_initialize_can_accept_io_object
    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      io = StringIO.new('hi mom')
      premailer = Premailer.new(io, :adapter => adapter)
      assert_match /hi mom/, premailer.to_inline_css, "Using: #{adapter}"
    end
  end

  def test_initialize_can_accept_html_string
    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      premailer = Premailer.new('<p>test</p>', :with_html_string => true, :adapter => adapter)
      assert_match /test/, premailer.to_inline_css, "Using: #{adapter}"
    end
  end

  def test_initialize_no_escape_attributes_option
    html = <<END_HTML
    <html> <body>
    <a id="google" href="http://google.com">Google</a>
    <a id="noescape" href="{{link_url}}">Link</a>
		</body> </html>
END_HTML

    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      pm = Premailer.new(html, :with_html_string => true, :adapter => adapter, :escape_url_attributes => false)
      pm.to_inline_css
      doc = pm.processed_doc
      assert_equal doc.at('#google')['href'], 'http://google.com', "Using: #{adapter}"
      assert_equal doc.at('#noescape')['href'], '{{link_url}}', "Using: #{adapter}"
    end
  end

  def test_remove_ids
    html = <<END_HTML
    <html> <head> <style type="text/css"> #remove { color:blue; } </style> </head>
    <body>
		<p id="remove"><a href="#keep">Test</a></p>
		<p id="keep">Test</p>
		</body> </html>
END_HTML

    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      pm = Premailer.new(html, :with_html_string => true, :remove_ids => true, :adapter => adapter)
      pm.to_inline_css
      doc = pm.processed_doc
      assert_nil doc.at('#remove'), "Using: #{adapter}"
      assert_nil doc.at('#keep'), "Using: #{adapter}"
      hashed_id = doc.at('a')['href'][1..]
      refute_nil doc.at("##{hashed_id}"), "Using: #{adapter}"
    end
  end

  def test_reset_contenteditable
    html = <<-___
    <!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.0 Transitional//EN" "http://www.w3.org/TR/xhtml1/DTD/xhtml1-transitional.dtd">
    <html> <head> <style type="text/css"> #remove { color:blue; } </style> </head>
    <body>
    <div contenteditable="true" id="editable"> Test </div>
    </body> </html>
    ___
    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      pm = Premailer.new(html, :with_html_string => true, :reset_contenteditable => true, :adapter => adapter)
      pm.to_inline_css
      doc = pm.processed_doc
      assert_nil doc.at_css('#editable')['contenteditable'], "Using: #{adapter}"
    end
  end

  def test_carriage_returns_as_entities
    html = <<-HTML
    <!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.0 Transitional//EN" "http://www.w3.org/TR/xhtml1/DTD/xhtml1-transitional.dtd">
    <html>
    <body>\n\r<p>test</p>\n\r<p>test</p>
    </body></html>
    HTML

    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      pm = Premailer.new(html, :with_html_string => true, :adapter => adapter)
      assert_match /\n/, pm.to_inline_css, "Using: #{adapter}"
    end
  end

  def test_advanced_selectors
    remote_setup('base.html', :adapter => :nokogiri)
    assert_match /italic/, @doc.at('h2 + h3')['style']
    assert_match /italic/, @doc.at('p[attr~=quote]')['style']
    assert_match /italic/, @doc.at('ul li:first-of-type')['style']
  end

  def test_premailer_related_attributes
    html = <<END_HTML
    <html> <head> <style>table { -premailer-width: 500; } td { -premailer-height: 20}; </style>
    <body>
		<table> <tr> <td> Test </td> </tr> </table>
		</body> </html>
END_HTML

    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      pm = Premailer.new(html, :with_html_string => true, :adapter => adapter)
      pm.to_inline_css
      doc = pm.processed_doc
      assert_equal '500', doc.at('table')['width'], "Using: #{adapter}"
      assert_equal '20', doc.at('td')['height'], "Using: #{adapter}"
    end
  end

  def test_empty_css_att
    html = <<-END_HTML
    <html> <head> <style>table { background-color: rgb(250, 250, 250); width: "550px"; } </style>
    <body>
    <table> <tr> <td> Test </td> </tr> </table>
    </body> </html>
    END_HTML

    pm = Premailer.new(html, :with_html_string => true, :rgb_to_hex_attributes => true, :remove_scripts => true, :adapter => :nokogiri)
    pm.to_inline_css
    doc = pm.processed_doc

    assert_match /<table[^>]+550px.+bgcolor="FAFAFA"/, doc.at('table').to_s
  end

  def test_rgb_color
    html = <<-END_HTML
    <html> <head> <style>table { background-color: rgb(250, 250, 250); } </style>
    <body>
    <table> <tr> <td> Test </td> </tr> </table>
    </body> </html>
    END_HTML

    pm = Premailer.new(html, :with_html_string => true, :rgb_to_hex_attributes => true, :remove_scripts => true, :adapter => :nokogiri)
    pm.to_inline_css
    doc = pm.processed_doc
    assert_equal 'FAFAFA', doc.at('table')['bgcolor']
  end

  def test_rgb_color_without_commas_and_with_alpha_modifier
    html = <<-END_HTML
    <html> <head> <style>table { background-color: rgb(250 250 250 / 1); } </style>
    <body>
    <table> <tr> <td> Test </td> </tr> </table>
    </body> </html>
    END_HTML

    pm = Premailer.new(html, :with_html_string => true, :rgb_to_hex_attributes => true, :remove_scripts => true, :adapter => :nokogiri)
    pm.to_inline_css
    doc = pm.processed_doc
    assert_equal 'FAFAFA', doc.at('table')['bgcolor']
  end

  def test_rgb_color_without_commas_and_with_percentage_modifier
    html = <<-END_HTML
    <html> <head> <style>table { background-color: rgb(250 250 250 / 15%); } </style>
    <body>
    <table> <tr> <td> Test </td> </tr> </table>
    </body> </html>
    END_HTML

    pm = Premailer.new(html, :with_html_string => true, :rgb_to_hex_attributes => true, :remove_scripts => true, :adapter => :nokogiri)
    pm.to_inline_css
    doc = pm.processed_doc
    assert_equal 'FAFAFA', doc.at('table')['bgcolor']
  end

  def test_rgb_color_with_percentage_components
    html = <<-END_HTML
    <html> <head> <style>table { background-color: rgb(100%, 0%, 50%); } </style>
    <body>
    <table> <tr> <td> Test </td> </tr> </table>
    </body> </html>
    END_HTML

    pm = Premailer.new(html, :with_html_string => true, :rgb_to_hex_attributes => true, :remove_scripts => true, :adapter => :nokogiri)
    pm.to_inline_css
    doc = pm.processed_doc
    assert_equal 'FF0080', doc.at('table')['bgcolor']
  end

  def test_rgb_color_components_are_clamped
    html = <<-END_HTML
    <html> <head> <style>table { background-color: rgb(300 0 0 / 1); } </style>
    <body>
    <table> <tr> <td> Test </td> </tr> </table>
    </body> </html>
    END_HTML

    pm = Premailer.new(html, :with_html_string => true, :rgb_to_hex_attributes => true, :remove_scripts => true, :adapter => :nokogiri)
    pm.to_inline_css
    doc = pm.processed_doc
    assert_equal 'FF0000', doc.at('table')['bgcolor']
  end

  def test_rgb_color_is_not_matched_without_three_color_arguments
    html = <<-END_HTML
    <html> <head> <style>table { background-color: rgb(111 222 / 1); } </style>
    <body>
    <table> <tr> <td> Test </td> </tr> </table>
    </body> </html>
    END_HTML

    pm = Premailer.new(html, :with_html_string => true, :rgb_to_hex_attributes => true, :remove_scripts => true, :adapter => :nokogiri)
    pm.to_inline_css
    doc = pm.processed_doc
    assert_nil doc.at('table')['bgcolor']
    assert_includes doc.at('table')['style'], 'rgb(111 222 / 1)'
  end

  def test_non_rgb_color
    html = <<-END_HTML
    <html> <head> <style>table { background-color:red; } </style>
    <body>
    <table> <tr> <td> Test </td> </tr> </table>
    </body> </html>
    END_HTML

    pm = Premailer.new(html, :with_html_string => true, :rgb_to_hex_attributes => true, :adapter => :nokogiri)
    pm.to_inline_css
    doc = pm.processed_doc
    assert_equal 'red', doc.at('table')['bgcolor']
  end

  def test_include_link_tags_option
    local_setup('base.html', :adapter => :nokogiri, :include_link_tags => true)
    assert_match /1\.231/, @doc.at('body').attributes['style'].to_s
    assert_match /display: none/, @doc.at('.hide').attributes['style'].to_s

    local_setup('base.html', :adapter => :nokogiri, :include_link_tags => false)
    refute_match /1\.231/, @doc.at('body').attributes['style'].to_s
    assert_match /display: none/, @doc.at('.hide').attributes['style'].to_s
  end

  def test_include_style_tags_option
    local_setup('base.html', :adapter => :nokogiri, :include_style_tags => true)
    assert_match /1\.231/, @doc.at('body').attributes['style'].to_s
    assert_match /display: block/, @doc.at('#iphone').attributes['style'].to_s

    local_setup('base.html', :adapter => :nokogiri, :include_style_tags => false)
    assert_match /1\.231/, @doc.at('body').attributes['style'].to_s
    refute_match /display: block/, @doc.at('#iphone').attributes['style'].to_s
  end

  def test_style_tag_media_attribute
    html = <<~HTML
      <html><head>
      <style media="print">p { color: red }</style>
      <style media="screen">p { font-size: 12px }</style>
      </head><body><p>Test</p></body></html>
    HTML

    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      premailer = Premailer.new(html, :with_html_string => true, :adapter => adapter)
      premailer.to_inline_css
      doc = premailer.processed_doc

      assert_equal 'font-size: 12px;', doc.at('p')['style'], "Using: #{adapter}"
      assert_equal ['print'], doc.search('style').map { |style| style['media'] }, "Using: #{adapter}"
    end
  end

  def test_input_encoding
    html_special_characters = "Ää, Öö, Üü"
    pm = Premailer.new(html_special_characters, :with_html_string => true, :adapter => :nokogiri, :input_encoding => "UTF-8")
    assert_match /#{html_special_characters}/, pm.to_inline_css
  end

  def test_selectors_absent_from_document_do_not_match
    css = "#missing { color: red } [data-missing] { color: red } missing { color: red } #present { color: blue } [title] { margin: 0 }"
    html = '<p id="present" title="t">x</p><span>y</span>'
    pm = Premailer.new(html, with_html_string: true, css_string: css, html_fragment: true)
    assert_equal '<p id="present" title="t" style="color: blue; margin: 0;">x</p><span>y</span>', pm.to_inline_css
  end

  def test_non_ascii_selectors_match
    css = ".größe { color: red } p#straße { margin: 0 } .a-é.b { color: blue }"
    html = '<p class="größe">x</p><p id="straße">y</p><p class="a-é b">z</p>'
    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      pm = Premailer.new(html, with_html_string: true, css_string: css, adapter: adapter, input_encoding: "UTF-8")
      pm.to_inline_css
      styles = pm.processed_doc.search("p").map { |p| p["style"] }
      assert_equal ["color: red;", "margin: 0;", "color: blue;"], styles, "Using: #{adapter}"
    end
  end

  def test_attribute_selectors_with_brackets_in_the_value_match
    css = %([name="user[email]"] { color: red } [title='] .x'] { color: blue })
    html = '<input name="user[email]"><p title="] .x">x</p>'
    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      pm = Premailer.new(html, with_html_string: true, css_string: css, adapter: adapter)
      pm.to_inline_css
      assert_equal "color: red;", pm.processed_doc.at("input")["style"], "Using: #{adapter}"
      assert_equal "color: blue;", pm.processed_doc.at("p")["style"], "Using: #{adapter}"
    end
  end

  def test_selectors_the_prefilter_cannot_read_are_still_searched
    css = %q(p:not(.gone) { color: red } .a\:b { left: 0 } [title="a#b.c"] { margin: 0 } p:first-child { top: 0 })
    html = '<p class="a:b" title="a#b.c">x</p>'
    pm = Premailer.new(html, with_html_string: true, css_string: css, html_fragment: true)
    assert_equal '<p class="a:b" title="a#b.c" style="color: red; left: 0; top: 0; margin: 0;">x</p>',
                 pm.to_inline_css
  end

  def test_html_fragment_with_default_encoding
    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      pm = Premailer.new('<p class="a">é</p>', with_html_string: true, css_string: '.a { color: red }', html_fragment: true, adapter: adapter)
      assert_equal '<p class="a" style="color: red;">é</p>', pm.to_inline_css, "Using: #{adapter}"
      assert_equal 'é', pm.to_plain_text, "Using: #{adapter}"
    end
  end

  # output_encoding option should return HTML Entities when set to US-ASCII
  def test_output_encoding
    html_special_characters = "©"
    html_entities_characters = /&#169;/
    expected_html = /#{html_entities_characters}/
    pm = Premailer.new(html_special_characters, :output_encoding => "US-ASCII", :with_html_string => true, :adapter => :nokogiri, :input_encoding => "UTF-8")
    assert_match expected_html, pm.to_inline_css
  end

  def test_meta_encoding_downcase
    meta_encoding = '<meta http-equiv="Content-Type" content="text/html; charset=UTF-8">'
    expected_html = Regexp.new(Regexp.escape('<meta http-equiv="Content-Type" content="text/html; charset=utf-8">'), Regexp::IGNORECASE)
    pm = Premailer.new(meta_encoding, :with_html_string => true, :adapter => :nokogiri, :input_encoding => "utf-8")
    assert_match expected_html, pm.to_inline_css
  end

  def test_meta_encoding_upcase
    meta_encoding = '<meta http-equiv="Content-Type" content="text/html; charset=utf-8">'
    expected_html = Regexp.new(Regexp.escape('<meta http-equiv="Content-Type" content="text/html; charset=UTF-8">'), Regexp::IGNORECASE)
    pm = Premailer.new(meta_encoding, :with_html_string => true, :adapter => :nokogiri, :input_encoding => "UTF-8")
    assert_match expected_html, pm.to_inline_css
  end

  def test_htmlentities
    html_entities = "&#8217;"
    pm = Premailer.new(html_entities, :with_html_string => true, :adapter => :nokogiri, :replace_html_entities => true)
    assert_match /'/, pm.to_inline_css
  end

  # If a line other than the first line in the html string begins with a URI
  # Premailer should not identify the html string as a URI. Otherwise the following
  # exception would be raised: ActionView::Template::Error: bad URI(is not URI?)
  def test_line_starting_with_uri_in_html_with_linked_css
    files_base = __dir__ + '/files/'
    html_string = File.read(File.join(files_base, 'html_with_uri.html'))

    premailer = Premailer.new(html_string, :adapter => :nokogiri, :with_html_string => true)
    premailer.to_inline_css
  end

  def test_empty_html_nokogiri
    html = ""
    css = "a:hover {color:red;}"

    pm = Premailer.new(html, :with_html_string => true, :css_string => css, :adapter => :nokogiri, input_encoding: 'UTF-8')
    pm.to_inline_css
  end

  def silence_stderr
    orig_stderr = $stderr
    $stderr = File.open(File::NULL, 'w')
    yield
  ensure
    $stderr = orig_stderr
  end

  def test_invalid_css_nokogiri
    html = <<-END_HTML
      <html><head> <style type="text/css">
        h1 {
          color: !important;
        }
      </style></head><body>
        <div style="color: !important;">Test no color</div>
      </body></html>
    END_HTML

    # assert_raises(ArgumentError) do # TODO: not sure why this no longer breaks with newest css parser
    pm = Premailer.new(html, :with_html_string => true, :adapter => :nokogiri)
    pm.to_inline_css
    # end

    pm = Premailer.new(html, :with_html_string => true, :adapter => :nokogiri, rule_set_exceptions: false)
    pm.to_inline_css
  end

  def test_invalid_wildcard_css_in_head_nokogiri
    html = <<-END_HTML
      <html><head> <style type="text/css">
        * {
          margin:0px 0px 10px ! 0px;
        }
      </style></head><body>
        <div style="margin:0px 0px 10px ! 0px;"></div>
      </body></html>
    END_HTML

    assert_raises(ArgumentError) do
      pm = Premailer.new(html, :with_html_string => true, :adapter => :nokogiri)
      pm.to_inline_css
    end

    pm = Premailer.new(html, :with_html_string => true, :adapter => :nokogiri, rule_set_exceptions: false)
    pm.to_inline_css
  end

  def test_invalid_shorthand_css_nokogiri
    html = <<-END_HTML
      <html><head></head><body>
      <div style="margin: 0px 0px 0px 0 px;">Test invalid margin</div>
      </body></html>
    END_HTML

    assert_raises(ArgumentError) do
      pm = Premailer.new(html, :with_html_string => true, :adapter => :nokogiri)
      pm.to_inline_css
    end

    pm = Premailer.new(html, :with_html_string => true, :adapter => :nokogiri, rule_set_exceptions: false)
    pm.to_inline_css
  end

  def test_invalid_css_nokogiri_fast
    html = <<-END_HTML
      <html><head> <style type="text/css">
        h1 {
          color: !important;
        }
      </style></head><body>
        <div style="color: !important;">Test no color</div>
      </body></html>
    END_HTML

    # assert_raises(ArgumentError) do # TODO: not sure why this no longer breaks with newest css parser
    pm = Premailer.new(html, :with_html_string => true, :adapter => :nokogiri_fast, rule_set_exceptions: true)
    pm.to_inline_css
    # end

    pm = Premailer.new(html, :with_html_string => true, :adapter => :nokogiri_fast, rule_set_exceptions: false)
    pm.to_inline_css
  end

  def test_invalid_shorthand_css_nokogiri_fast
    html = <<-END_HTML
      <html><head></head><body>
      <div style="margin: 0px 0px 0px 0 px;">Test invalid margin</div>
      </body></html>
    END_HTML

    assert_raises(ArgumentError) do
      pm = Premailer.new(html, :with_html_string => true, :adapter => :nokogiri_fast)
      pm.to_inline_css
    end

    pm = Premailer.new(html, :with_html_string => true, :adapter => :nokogiri_fast, rule_set_exceptions: false)
    pm.to_inline_css
  end

  def test_invalid_css_nokogumbo
    html = <<-END_HTML
      <html><head> <style type="text/css">
        h1 {
          color: !important;
        }
      </style></head><body>
        <div style="color: !important;">Test no color</div>
      </body></html>
    END_HTML

    # assert_raises(ArgumentError) do # TODO: not sure why this no longer breaks with newest css parser
    pm = Premailer.new(html, :with_html_string => true, :adapter => :nokogumbo)
    pm.to_inline_css
    # end

    pm = Premailer.new(html, :with_html_string => true, :adapter => :nokogumbo, rule_set_exceptions: false)
    pm.to_inline_css
  end

  def test_invalid_shorthand_css_nokogumbo
    html = <<-END_HTML
      <html><head></head><body>
      <div style="margin: 0px 0px 0px 0 px;">Test invalid margin</div>
      </body></html>
    END_HTML

    assert_raises(ArgumentError) do
      pm = Premailer.new(html, :with_html_string => true, :adapter => :nokogumbo)
      pm.to_inline_css
    end

    pm = Premailer.new(html, :with_html_string => true, :adapter => :nokogumbo, rule_set_exceptions: false)
    pm.to_inline_css
  end

  # nokogiri_fast and nokogumbo inline raw declaration text at match time and
  # leave the invalid declaration in the style attribute instead.
  def test_invalid_declaration_only_match_keeps_empty_style_nokogiri
    html = <<-END_HTML
      <html><head> <style type="text/css">
        p { margin: 0px 0px 0px 0 px; }
      </style></head><body>
        <p>one</p>
        <p>two</p>
      </body></html>
    END_HTML

    pm = Premailer.new(html, :with_html_string => true, :adapter => :nokogiri, rule_set_exceptions: false)
    pm.to_inline_css
    paragraphs = pm.processed_doc.search('p')
    assert_equal 2, paragraphs.size
    paragraphs.each do |p|
      refute_nil p['style']
      assert_equal '', p['style']
    end
  end

  def test_cleanup_frees_memory_and_output_is_usable
    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      pm = Premailer.new('<p>test</p>', :with_html_string => true, :adapter => adapter)
      result = pm.to_inline_css
      pm.cleanup!

      assert_nil pm.doc, "Using: #{adapter}"
      assert_nil pm.processed_doc, "Using: #{adapter}"
      assert_nil pm.unmergable_rules, "Using: #{adapter}"
      assert_nil pm.instance_variable_get(:@html_file), "Using: #{adapter}"
      assert_nil pm.instance_variable_get(:@css_warnings), "Using: #{adapter}"
      assert_nil pm.instance_variable_get(:@css_files), "Using: #{adapter}"
      assert_match /test/, result, "Using: #{adapter}"
    end
  end

  def test_link_tag_does_not_read_local_files_from_html_string
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "a.css"), ".x { color: red }")
      html = %(<link rel="stylesheet" href="#{dir}/a.css"><p class="x">hi</p>)
      out = Premailer.new(html, with_html_string: true, html_fragment: true).to_inline_css
      refute_match(/color/, out)
    end
  end

  def test_link_tag_local_files_confined_to_current_directory
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "a.css"), ".x { color: red }")
      html = %(<link rel="stylesheet" href="a.css"><p class="x">hi</p>)
      Dir.chdir(dir) do
        opts = { with_html_string: true, html_fragment: true, allow_local_files: true }
        assert_match(/color/, Premailer.new(html, opts).to_inline_css)

        escaped = html.sub("a.css", "../#{File.basename(dir)}/../../etc/hosts")
        refute_match(/color/, Premailer.new(escaped, opts).to_inline_css)

        file_uri = html.sub("a.css", "file:a.css")
        refute_match(/color/, Premailer.new(file_uri, opts).to_inline_css)
      end
    end
  end

  def test_link_tag_local_files_do_not_follow_symlinks_out_of_root
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "secret.css"), ".x { color: red }")
      root = File.join(dir, "root")
      Dir.mkdir(root)
      File.symlink(File.join(dir, "secret.css"), File.join(root, "link.css"))
      html = %(<link rel="stylesheet" href="link.css"><p class="x">hi</p>)
      Dir.chdir(root) do
        out = Premailer.new(html, with_html_string: true, html_fragment: true, allow_local_files: true).to_inline_css
        refute_match(/color/, out)
      end
    end
  end

  def test_link_tag_local_file_errors_raise_with_io_exceptions
    opts = { with_html_string: true, html_fragment: true, io_exceptions: true }
    html = ->(href) { %(<link rel="stylesheet" href="#{href}"><p>hi</p>) }

    error = assert_raises(IOError) { Premailer.new(html.call("a.css"), opts).to_inline_css }
    assert_match(/local files are disabled/, error.message)

    opts = opts.merge(allow_local_files: true)
    file_uri_opts = opts.merge(base_url: "https://example.test/")
    assert_match(/file: hrefs/, assert_raises(IOError) { Premailer.new(html.call("file:a.css"), file_uri_opts).to_inline_css }.message)
    assert_match(/outside of/, assert_raises(IOError) { Premailer.new(html.call("/etc/hosts"), opts).to_inline_css }.message)
    assert_match(/not a regular file/, assert_raises(IOError) { Premailer.new(html.call("nope.css"), opts).to_inline_css }.message)
  end

  def test_link_tag_ignores_device_files
    html = %(<link rel="stylesheet" href="/dev/urandom"><p>hi</p>)
    Premailer.new(html, with_html_string: true, html_fragment: true, allow_local_files: true).to_inline_css
  end

  protected

  def inline_with_integrity_link(integrity, opts = {})
    stub_request(:get, 'http://cdn.example.com/integrity.css').to_return(:status => 200, :body => INTEGRITY_CSS.dup)
    integrity_attr = integrity ? %( integrity="#{integrity}") : ''
    html = %(<html><head><link rel="stylesheet" href="http://cdn.example.com/integrity.css"#{integrity_attr}></head><body><p>test</p></body></html>)
    # css_parser's SSRF filter resolves DNS itself, so webmock stubs only apply with allow_local_network
    premailer = Premailer.new(html, { :with_html_string => true, :allow_local_network => true }.merge(opts))
    premailer.to_inline_css
    premailer.processed_doc
  end
end
