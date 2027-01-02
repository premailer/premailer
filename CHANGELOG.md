## Premailer CHANGELOG

### Unreleased
### Version 1.38.0

- Convert `rgb()` colors with percentage components, such as `rgb(100%, 0%, 0%)`, to hex for HTML attributes
  like numeric components, and clamp out-of-range components the way browsers do
- Do not inline `<style>` elements whose `media` attribute does not apply to screens, such as `media="print"`; they
  stay in the document, matching how `<link>` stylesheets are already filtered by `media`
- `<link>` tags are no longer turned into `* ` list bullets in the plain-text output
- Document how to keep CSS fallback declarations in a style block (#433).
- Nokogiri adapter: styles for selectors with non-ASCII names (`.größe`) or brackets in a quoted attribute value
  (`[name="user[email]"]`) are no longer dropped
- Fix plain-text link and image attribute parsing #502

- Headings whose text spans several lines get their `***` / `---` lines in the plain-text output, like headings
  written on a single line

### Version 1.37.0

- Omit comments from plain-text output, including the content of Outlook conditional comments (#110).
- `<br>` tags with attributes, such as `<br class="wide">`, are line breaks in the plain-text output instead of joining
  the words around them

### Version 1.36.0

- Keep colors that HTML attributes cannot represent, such as `rgba()` or `hsl()`, in CSS instead of moving them to
  `bgcolor`, where browsers read them as an unrelated color (#413).
- Unquoted background images such as `url(image.png)` no longer end up as `background="url(image.png)"`

### Version 1.35.0

- `<link rel="stylesheet">` only reads local files when the html is a file path or
  `allow_local_files: true`, and then only regular files below the html file's directory (or the current directory),
  never `file:` hrefs, at most 5 MiB. Blocked or unreadable files raise `IOError` with `io_exceptions: true`

### Version 1.34.0

- Improve parse speed for id and attribute selectors

### Version 1.33.0

* Remote `<link rel="stylesheet">` tags with an `integrity` attribute are verified before inlining
* Drop the archived `htmlentities` dependency: plain-text output decodes entities with Nokogiri's HTML5 parser, like browsers do
* Nokogiri adapter: skip the document search of selectors requiring a class no element carries, which cannot match
* Send verbose skipped-link diagnostics to stderr so command-line HTML output stays clean.
* Preserve unmappable image float values in CSS instead of creating invalid align attributes (#179).
* Omit style and script metadata content from plain-text output (#255).
* Preserve gradient backgrounds in inline CSS instead of moving them to the URL-only HTML `background` attribute.
* Fix `html_fragment` returning an empty string with the default `input_encoding` in the `nokogiri` and `nokogiri_fast` adapters: fragments without an explicit encoding now use the string's own encoding, or UTF-8 when it is binary (#487).
* Verify Subresource Integrity of `<link rel="stylesheet" integrity="...">` stylesheets before inlining them (requires css_parser 3.1+)

### Version 1.32.0

* Add `allow_local_network` option to allow css_parser 3+ to fetch CSS from local/private hosts

### Version 1.31.0

* Append link_query_string to <area> tags too

### Version 1.30.0
* Nokogiri adapter: track matched rules per node instead of `[SPEC=n[...]]` style-attribute markers and cache style folding per unique rule combination — 5-6x faster `to_inline_css` on large documents with identical output. Elements whose only matched rule has an invalid declaration now keep `style=""` (matching marker behavior) when `rule_set_exceptions` is disabled.

### Version 1.29.0
* memory leak fix: nil @html_file and auxiliary ivars in cleanup

### Version 1.28.0
* drop EOL rubies
* add cleanup! to reclaim memory

### Version 1.27.0
* Support multiline inline styles [issue](https://github.com/premailer/premailer/issues/458)

### Version 1.26.0
* Bump css_parser to 1.19 to avoid deprecations

### Version 1.25.0
* Performance and frozen strings fixes

### Version 1.24.0
* Removes frozen string errors with RUBYOPT="--enable-frozen-string-literal"

### Version 1.23.0
* Drop Ruby 2.7 compatibility
* Require Nokogiri >= 1.16
* Add support for no-comma rgb() functions when `rgb_to_hex_attributes: true`

### Version 1.22.0
* Use rule_set_exceptions in for expand_shorthand!

### Version 1.21.0
* Use rule_set_exceptions in nokogiri_fast and nokogumbo adapters

### Version 1.20.0
* Catch errors during expand_shorthand and handle using rule_set_exceptions

### Version 1.19.0
* Conditionally set YAML loading arguments based on psych gem version

### Version 1.18.0
* Use new rule_set_exceptions in nokogiri adapter to swallow invalid css errors silently

### Version 1.17.0
* Support ignoring rule set exceptions from CSS Parser

### Version 1.16.0
* drop ruby 2.5 and 2.6
* change id generation from MD5 -> SHA-256

### Version 1.15.0
* improve a href parsing

### Version 1.14.3
* add existing license to gemspec

### Version 1.14.2
* fix greedy url() parsing

### Version 1.14.1
* Fix to converting inline html 100px to 100

### Version 1.14.0
* Convert inline html 100px to 100

### Version 1.13.1
* Replace deprecated File.exists? with File.exist? (fixes Ruby 2.8 deprecation warning)

### Version 1.13.0
* Fix URI.open deprecation warnings

### Version 1.12.1
* Fix greedy script regex.

### Version 1.11.1
* Fix input encoding in nokogiri adapters.

### Version 1.11.0

* Support for HTML fragments rendering (without enforcing of doctype, head, body). See :html_fragment option.
* Depends on css_parser 1.6.0.

### Version 1.10.4

 * Exponential regexp in convert_to_text fixed.

### Version 1.10.3

 * Keep consecutive whitespaces.
 * Depends on css_parser 1.5.0.

### Version 1.10.2

 * Fix LoadError addressable with Addressable 2.3.8

### Version 1.10.1

 * Depends on css_parser 1.4.10.
 * Drops wrong destructive sorting of attributes (`css_parser` already does it correctly)
 * Replace obsolete `URI` calls with `Addressable::URI`.
 * Drop last semicolon from attributes.
 * Update tests.
