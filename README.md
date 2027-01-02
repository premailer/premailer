# Premailer README [![CI](https://github.com/premailer/premailer/actions/workflows/actions.yml/badge.svg)](https://github.com/premailer/premailer/actions/workflows/actions.yml) [![Gem Version](https://badge.fury.io/rb/premailer.svg)](https://badge.fury.io/rb/premailer)

## What is this?

For the best HTML e-mail delivery results, CSS should be inline. This is a
huge pain and a simple newsletter becomes un-managable very quickly. This
gem is a solution.

* CSS styles are converted to inline style attributes
  - Checks `style` and `link[rel=stylesheet]` tags and preserves existing inline attributes
* Relative paths are converted to absolute paths
  - Checks links in `href`, `src` and CSS `url('')`
* CSS properties are checked against e-mail client capabilities
  - Based on the Email Standards Project's guides
* A [plain text version](#plain-text-version) is created (optional)

## Installation

```bash
gem install premailer
```

## Example

```ruby
require 'premailer'

premailer = Premailer.new('http://example.com/myfile.html', warn_level: Premailer::Warnings::SAFE)

# Write the plain-text output (must come before to_inline_css)
File.write "output.txt", premailer.to_plain_text

# Write the HTML output
File.write "output.html", premailer.to_inline_css

# Output any CSS warnings
premailer.warnings.each do |w|
  puts "#{w[:message]} (#{w[:level]}) may not render properly in #{w[:clients]}"
end
```

The plain-text version excludes the contents of `<style>` and `<script>`
elements, including styles retained in HTML with `preserve_styles: true`.

### Keeping template URLs intact

Pass a regular expression as `keep_urls` to preserve matching `href`, `src` and
`background` values. Premailer checks each URL before applying `base_url`
or adding `link_query_string`. CSS inlining still applies.

```ruby
html = '<a href="*|UNSUB|*">Unsubscribe</a><a href="news">News</a>'
premailer = Premailer.new(html, with_html_string: true,
                         base_url: 'https://example.com/',
                         link_query_string: 'source=email',
                         keep_urls: /\A\*\|UNSUB\|\*\z/)
```

The unsubscribe URL stays `*|UNSUB|*`. The news URL becomes
`https://example.com/news?source=email`. Choose a narrow pattern in your
application. Validate untrusted URLs separately from URL rewriting.

## Adapters

1. nokogiri (default)
2. nokogiri_fast (20x speed, more memory)
3. nokogumbo

(hpricot adapter removed, use `~>1.9.0` version if you need it)

Picking an adapter:

```ruby
Premailer::Adapter.use = :nokogiri_fast
```

When converting image CSS to HTML attributes, only `float: left` and
`float: right` become `align` attributes. Other values, such as `float: none`,
remain in the inline style because they have no equivalent HTML alignment.

## Ruby Compatibility

See .github/workflows/actions.yml for which ruby versions are tested. JRuby support is close, contributors are welcome.

## Premailer-specific CSS

Premailer looks for a few CSS attributes that make working with tables a bit easier.

| CSS Attribute | Availability |
| ------------- | ------------ |
| -premailer-width | Available on `table`, `th` and `td` elements |
| -premailer-height | Available on `table`, `tr`, `th` and `td` elements |
| -premailer-cellpadding | Available on `table` elements |
| -premailer-cellspacing | Available on `table` elements |
| -premailer-align | Available on `table` elements |
| data-premailer="ignore" | Available on `link` and `style` elements. Premailer will ignore these elements entirely. |

Each of these CSS declarations will be copied to appropriate element's attribute.

Background image URLs on tables are copied to the HTML `background` attribute.
Gradients remain in inline CSS because that attribute only supports image URLs.

Background colors become `bgcolor` attributes when HTML has the same color: hex colors, names and
`rgb()` with whole numbers. Others, such as `rgba()` or `hsl()`, remain in inline CSS together with
the background image.

For example

```css
table { -premailer-cellspacing: 5; -premailer-width: 500; }
```

will result in

```html
<table cellspacing='5' width='500'>
```

## Plain text version

Premailer can generate a plain text version of your HTML. Links and images will be inlined.

For example

```html
<a href="https://example.com" >
  <img src="https://github.com/premailer.png" alt="Premailer Logo" />
</a>
```

will become

```text
Premailer Logo ( https://example.com )
```

To ignore/omit a section of HTML content from the plain text version, wrap it with the following comments.

```html
<!-- start text/html -->
<p>This will be omitted from the plain text version.</p>
<p>
  This is extremely helpful for <strong>removing email headers and footers</strong>
  that aren't needed in the text version.
</p>
<!-- end text/html -->
```

## Configuration options

For example:
```ruby
Premailer.new(
  html, # html as string
  with_html_string: true,
  drop_unmergeable_css_rules: true
)
```

[available options](https://premailer.github.io/premailer/Premailer.html#initialize-instance_method)

For the current options, see the [constructor source](https://github.com/premailer/premailer/blob/master/lib/premailer/premailer.rb).

Verbose diagnostics are written to stderr. The command-line tool keeps its generated HTML on stdout, including when `--verbose` is enabled.

### Loading CSS from local/private hosts

css_parser 3+ blocks fetching remote CSS (`<link>`, `@import`) from hosts that resolve to loopback/private IPs
or do not resolve at all, to prevent SSRF.
Those styles are silently dropped (unless `io_exceptions: true`).
To allow them, when the html is trusted:
```ruby
Premailer.new(html, with_html_string: true, allow_local_network: true)
```

### Subresource Integrity

Remote `<link rel="stylesheet">` tags with an `integrity` attribute are verified before inlining.
A stylesheet whose hash does not match is dropped (or raises `CssParser::IntegrityError` with `io_exceptions: true`).

## Support for CSS variables

The gem does not automatically replace CSS variables with their static values.

For example, if a variable is used to set the `font-weight` of an `h1` element, the result will be
```html
<h1 style="
  font-size:3rem;
  font-weight:var(--bulma-content-heading-weight);">
  Title</h1>
```

This causes the `font-weight` value to be the CSS variable call `var(--bulma-content-heading-weight);` instead of its static value.

### Replace CSS variable calls with their static values

The following section instructs how to replace CSS variables with their static value in the context of a Ruby on Rails application.

Install the `postcss-css-variables` plugin for PostCSS to process the CSS variables.

```shell
yarn add postcss postcss-cli postcss-css-variables
```

To configure the plugin, create the file `postcss.config.js` in the root directory with the content:

```javascript
module.exports = {
    plugins: [
        // https://github.com/MadLittleMods/postcss-css-variables to transform the css
      require("postcss-css-variables")({
        preserve: false, // Set to false to replace variables with static values
      }),
    ],
  };
```

In the `package.json` file, add the new "build:emails" to the scripts.<br>Replace `./app/assets/stylesheets/emails.css` with your file path:
```json
"scripts": {
  "build:emails": "postcss ./app/assets/stylesheets/emails.css -o ./app/assets/builds/emails.css"
}
```

The previous script processes and overwrites the file at `./app/assets/stylesheets/emails.css` with PostCSS using its `postcss-css-variables` plugin, replacing the CSS variables with their static value.

If the file to be processed is not `.css`, but `.scss`, it needs to be converted first to `.css`, then have its variables replaced. The script would then be

```json
"scripts": {
  "build:emails": "sass ./app/assets/stylesheets/emails.scss:./app/assets/builds/emails.css --no-source-map --load-path=node_modules && postcss ./app/assets/builds/emails.css -o ./app/assets/builds/emails.css"
}
```

Next, to execute the script when running `bin/dev`, add the following line in the file `Procfile.dev`

```
emails_css: yarn build:emails --watch
```

The srcipt can also be executed separately with the command

```shell
yarn build:emails
```

### Caveat

The variables must be declared before use. Otherwise, their values when called will be set to `undefined`.

## Keeping CSS fallback declarations

The CSS parser keeps one value per property, so in `font-size: medium; font-size: max(16px, 1rem)` the first is dropped.
To keep both, put the rule in a `<style data-premailer="ignore">` block. Premailer leaves it untouched.

```html
<style data-premailer="ignore">
  .email { font-size: medium; font-size: max(16px, 1rem); }
</style>
```

## Contributions

Contributions are most welcome.
Premailer was rotting away in a private SVN repository for too long and could use some TLC.
Fork and patch to your heart's content.
Please don't increment the version numbers.

A few areas that are particularly in need of love:

* Improved test coverage
* Move un-repeated background images defined in CSS for Outlook

## Generating API documentation

Generate the API reference with [YARD](https://yardoc.org/) from the repository root:

```sh
bundle install
bundle exec yard doc
```

Open the generated files in a browser. On macOS:

```sh
open doc/index.html # all docs
open doc/Premailer.html # constructor and its options
```

The generated `doc/` and `.yardoc/` directories are ignored by Git.

To update the [hosted documentation](https://premailer.github.io/premailer/), a maintainer
regenerates the reference for the desired version and copies the contents of `doc/` to
the root of the [`gh-pages` branch](https://github.com/premailer/premailer/tree/gh-pages).
After reviewing, committing, and pushing those changes, GitHub Pages publishes that branch's root.

## Credits and code

Thanks to [all the wonderful contributors](https://github.com/premailer/premailer/contributors) for their updates.

Thanks to [Greenhood + Company](http://www.greenhood.com/) for sponsoring some of the 1.5.6 updates,
and to [Campaign Monitor](https://www.campaignmonitor.com/) for supporting the web interface.

The source code can be found on [GitHub](https://github.com/premailer/premailer).

Copyright by Alex Dunae (dunae.ca, e-mail 'code' at the same domain), 2007-2017.  See [LICENSE.md](https://github.com/premailer/premailer/blob/master/LICENSE.md) for license details.
