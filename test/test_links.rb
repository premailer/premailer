# frozen_string_literal: true
require __dir__ + '/helper'

class TestLinks < Premailer::TestCase
  def test_empty_query_string
    premailer = Premailer.new('<p>Test</p>', :adapter => :nokogiri, :with_html_string => true, :link_query_string => ' ')
    premailer.to_inline_css
  end

  def test_keep_urls_requires_a_regular_expression
    assert_raises(ArgumentError) { Premailer.new('<a href="news">News</a>', with_html_string: true, keep_urls: 'news') }
  end

  def test_keep_urls_preserves_an_unsubscribe_tag_in_both_formats
    html = '<a href="*|UNSUB|*">Unsubscribe</a>'
    premailer = Premailer.new(html, with_html_string: true, base_url: 'https://example.com/',
                                    keep_urls: /\A\*\|UNSUB\|\*\z/)

    assert_equal 'Unsubscribe ( *|UNSUB|* )', premailer.to_plain_text
    assert_equal '*|UNSUB|*', Nokogiri::HTML(premailer.to_inline_css).at('a')['href']
  end

  def test_keep_urls_skips_tracking_on_matching_links_and_areas
    html = <<~HTML
      <a href="/manage?token=abc#settings">Manage</a>
      <map name="links">
        <area href="/unsubscribe">
        <area href="/offers">
      </map>
    HTML
    premailer = Premailer.new(html, with_html_string: true, link_query_string: 'source=email',
                                    keep_urls: %r{\A/(?:manage\?|unsubscribe\z)})
    hrefs = Nokogiri::HTML(premailer.to_inline_css).css('a, area').map { |link| link['href'] }

    assert_equal ['/manage?token=abc#settings', '/unsubscribe', '/offers?source=email'], hrefs
  end

  def test_keep_urls_preserves_template_values_while_inlining_styles
    html = <<~HTML
      <style>a { color: red; }</style>
      <a href="users/{{user_id}}">Profile</a>
      <a data-premailer="ignore" href="news">News</a>
      <table background="themes/{{theme}}.png">
        <tr><td><img src="avatars/{{user_id}}.png"><img src="logo.png"></td></tr>
      </table>
    HTML
    options = {
      with_html_string: true,
      base_url: 'https://example.com/',
      link_query_string: 'source=email',
      keep_urls: /\{\{\w+\}\}/
    }
    [:nokogiri, :nokogiri_fast, :nokogumbo].each do |adapter|
      premailer = Premailer.new(html, options.merge(adapter: adapter))
      doc = Nokogiri::HTML(premailer.to_inline_css)
      profile, news = doc.css('a')

      assert_equal 'users/{{user_id}}', profile['href'], adapter
      assert_match(/color: red/, profile['style'], adapter)
      assert_equal 'https://example.com/news?source=email', news['href'], adapter
      assert_equal 'themes/{{theme}}.png', doc.at('table')['background'], adapter
      assert_equal 'avatars/{{user_id}}.png', doc.css('img').first['src'], adapter
      assert_equal 'https://example.com/logo.png', doc.css('img').last['src'], adapter
    end
  end

  def test_html_alone_cannot_opt_out_of_url_rewriting
    html = '<a data-premailer="ignore" href="news">News</a><a data-premailer="keep" href="sale">Sale</a>'
    premailer = Premailer.new(html, with_html_string: true, base_url: 'https://example.com/', link_query_string: 'source=email')
    hrefs = Nokogiri::HTML(premailer.to_inline_css).css('a').map { |link| link['href'] }

    assert_equal ['https://example.com/news?source=email', 'https://example.com/sale?source=email'], hrefs
  end

  def test_appending_link_query_string
    qs = 'utm_source=1234&tracking=good&amp;doublescape'
    opts = { :base_url => 'http://example.com/', :link_query_string => qs, :with_html_string => true, :adapter => :nokogiri }

    appendable = [
      '/',
      opts[:base_url],
      'https://example.com/tester',
      'images/',
      "#{opts[:base_url]}test.html?cn=tf&amp;c=20&amp;ord=random",
      '?query=string'
    ]

    not_appendable = [
      '%DONOTCONVERT%',
      '{DONOTCONVERT}',
      '[DONOTCONVERT]',
      '<DONOTCONVERT>',
      '{@msg-txturl}',
      '[[!unsubscribe]]',
      '#relative',
      'tel:5555551212',
      'http://example.net/',
      'mailto:premailer@example.com',
      'ftp://example.com',
      'gopher://gopher.floodgap.com/1/fun/twitpher'
    ]

    html = appendable.collect { |url| "<a href='#{url}'>Link</a>" }

    premailer = Premailer.new(html.to_s, opts)
    premailer.to_inline_css

    premailer.processed_doc.search('a').each do |el|
      href = el.attributes['href'].to_s
      next if href.nil? || href.empty?
      uri = Addressable::URI.parse(href)
      assert_match qs, uri.query, "missing query string for #{el}"
    end

    html = not_appendable.collect { |url| "<a href='#{url}'>Link</a>" }

    premailer = Premailer.new(html.to_s, opts)
    premailer.to_inline_css

    premailer.processed_doc.search('a').each do |el|
      href = el['href']
      next if href.nil? || href.empty?
      assert not_appendable.include?(href), "link #{href} should not be converted: see #{not_appendable}"
    end
  end

  def test_skipped_link_diagnostics_use_stderr
    links = ['mailto:premailer@example.com', 'tel:5555551212', 'ftp://example.com', 'https://example.com/test']
    html = links.collect { |href| "<a href='#{href}'>Link</a>" }.join
    opts = { :adapter => :nokogiri, :with_html_string => true, :link_query_string => 'source=email' }

    [false, true].each do |verbose|
      premailer = nil
      stdout, stderr = capture_io do
        premailer = Premailer.new(html, opts.merge(:verbose => verbose))
        premailer.to_inline_css
      end

      assert_equal '', stdout
      expected = verbose ? "Attempting to append_query_string: source=email\n" + links[0...3].collect { |href| "Skipping append_query_string for: #{href} because scheme is no good\n" }.join : ''
      assert_equal expected, stderr
      actual_links = premailer.processed_doc.search('a').collect { |a| a['href'] }
      assert_equal links[0...3] + ['https://example.com/test?source=email'], actual_links
    end
  end

  def test_stripping_extra_question_marks_from_query_string
    qs = '??utm_source=1234'

    premailer = Premailer.new("<a href='/test/?'>Link</a> <a href='/test/'>Link</a>", :adapter => :nokogiri, :link_query_string => qs, :with_html_string => true)
    premailer.to_inline_css

    premailer.processed_doc.search('a').each do |a|
      assert_equal '/test/?utm_source=1234', a['href'].to_s
    end

    premailer = Premailer.new("<a href='/test/?123&456'>Link</a>", :adapter => :nokogiri, :link_query_string => qs, :with_html_string => true)
    premailer.to_inline_css

    assert_equal '/test/?123&456&amp;utm_source=1234', premailer.processed_doc.at('a')['href']
  end

  def test_unescape_ampersand
    qs = 'utm_source=1234'

    premailer = Premailer.new("<a href='/test/?q=query'>Link</a>", :adapter => :nokogiri, :link_query_string => qs, :with_html_string => true, :unescaped_ampersand => true)
    premailer.to_inline_css

    premailer.processed_doc.search('a').each do |a|
      assert_equal '/test/?q=query&utm_source=1234', a['href'].to_s
    end
  end

  def test_preserving_links
    html = "<a href='http://example.com/index.php?pram1=one&pram2=two'>Link</a>"
    premailer = Premailer.new(html.to_s, :adapter => :nokogiri, :link_query_string => '', :with_html_string => true)
    premailer.to_inline_css

    assert_equal 'http://example.com/index.php?pram1=one&pram2=two', premailer.processed_doc.at('a')['href']

    html = "<a href='http://example.com/index.php?pram1=one&pram2=two'>Link</a>"
    premailer = Premailer.new(html.to_s, :adapter => :nokogiri, :link_query_string => 'qs', :with_html_string => true)
    premailer.to_inline_css

    assert_equal 'http://example.com/index.php?pram1=one&pram2=two&amp;qs', premailer.processed_doc.at('a')['href']
  end

  def test_resolving_urls_from_string
    ['test.html', '/test.html', './test.html',
     'test/../test.html', 'test/../test/../test.html'].each do |q|
      assert_equal 'http://example.com/test.html', Premailer.resolve_link(q, 'http://example.com/'), q
    end

    assert_equal 'https://example.net:80/~basedir/test.html?var=1#anchor', Premailer.resolve_link('test/../test/../test.html?var=1#anchor', 'https://example.net:80/~basedir/')
  end

  def test_resolving_urls_from_uri
    base_uri = Addressable::URI.parse('http://example.com/')
    ['test.html', '/test.html', './test.html',
     'test/../test.html', 'test/../test/../test.html'].each do |q|
      assert_equal 'http://example.com/test.html', Premailer.resolve_link(q, base_uri), q
    end

    base_uri = Addressable::URI.parse('https://example.net:80/~basedir/')
    assert_equal 'https://example.net:80/~basedir/test.html?var=1#anchor', Premailer.resolve_link('test/../test/../test.html?var=1#anchor', base_uri)

    # base URI with a query string
    base_uri = Addressable::URI.parse('http://example.com/dir/index.cfm?newsletterID=16')
    assert_equal 'http://example.com/dir/index.cfm?link=15', Premailer.resolve_link('?link=15', base_uri)

    # URI preceded by a space
    base_uri = Addressable::URI.parse('http://example.com/')
    assert_equal 'http://example.com/path', Premailer.resolve_link(' path', base_uri)
  end

  def test_resolving_urls_from_html_string
    # The inner URI is on its own line to ensure that the impl doesn't match
    # URIs based on start of line.
    base_uri = "<html><head></head><body>\nhttp://example.com/\n</body>"
    ['test.html', '/test.html', './test.html',
     'test/../test.html', 'test/../test/../test.html'].each do |q|
      Premailer.resolve_link(q, base_uri)
    end
  end

  def test_resolving_urls_in_doc
    # force Nokogiri
    base_file = File.dirname(__FILE__) + '/files/base.html'
    base_url = 'https://my.example.com:8080/test-path.html'
    premailer = Premailer.new(base_file, :base_url => base_url, :adapter => :nokogiri)
    premailer.to_inline_css
    pdoc = premailer.processed_doc
    doc = premailer.doc

    # unchanged links
    ['#l02', '#l03', '#l05', '#l06', '#l07', '#l08',
     '#l09', '#l10', '#l11', '#l12', '#l13'].each do |link_id|
      assert_equal doc.at(link_id).attributes['href'], pdoc.at(link_id).attributes['href'], link_id
    end

    assert_equal 'https://my.example.com:8080/', pdoc.at('#l01').attributes['href'].to_s
    assert_equal 'https://my.example.com:8080/images/', pdoc.at('#l04').attributes['href'].to_s
  end

  def test_convertable_inline_links
    convertible = [
      'my/path/to',
      'other/path',
      '/'
    ]

    html = convertible.collect { |url| "<a href='#{url}'>Link</a>" }
    premailer = Premailer.new(html.to_s, :adapter => :nokogiri, :base_url => "http://example.com", :with_html_string => true)

    premailer.processed_doc.search('a').each do |el|
      href = el.attributes['href'].to_s
      assert(href =~ /http:\/\/example.com/, "link #{href} is not absolute")
    end
  end

  def test_non_convertable_inline_links
    not_convertable = [
      '%DONOTCONVERT%',
      '{DONOTCONVERT}',
      '[DONOTCONVERT]',
      '<DONOTCONVERT>',
      '{@msg-txturl}',
      '[[!unsubscribe]]',
      '#relative',
      'tel:5555551212',
      'mailto:premailer@example.com',
      'ftp://example.com',
      'gopher://gopher.floodgap.com/1/fun/twitpher',
      'cid:13443452066.10392logo.jpeg@inline_attachment'
    ]

    html = not_convertable.collect { |url| "<a href='#{url}'>Link</a>" }

    premailer = Premailer.new(html.to_s, :adapter => :nokogiri, :base_url => "example.com", :with_html_string => true)
    premailer.to_inline_css

    premailer.processed_doc.search('a').each do |el|
      href = el.attributes['href'].to_s
      assert not_convertable.include?(href), "link #{href} should not be converted: see #{not_convertable.inspect}"
    end
  end
end
