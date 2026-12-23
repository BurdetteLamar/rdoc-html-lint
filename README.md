# Rdoc::Html::Lint

`rdoc-html-lint` is a command-line utility for "linting" files
produced by Ruby's RDoc program.

`rdoc-html-lint` can:

- Download HTML files from the online Ruby documentation.
- Copy locally-generated HTML files.
- Evaluate those HMTL files.
- Report various errors and inconsistencies.

`rdoc-html-lint` checks:

- Links: for the existence of each target page or URL, and of link fragments.
- Ids: for empty value, duplicate values, etc.
- Headings: for level jumps, invalid placement, etc.

## Installation

Install the gem and add to the application's Gemfile by executing:

```bash
bundle add rdoc-html-lint
```

If bundler is not being used to manage dependencies, install the gem by executing:

```bash
gem install rdoc-html-lint
```

## Usage

TODO: Write usage instructions here

## Bugs

Report bugs at https://github.com/BurdetteLamar/rdoc-html-lint/issues.
## License

The gem is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).

## Code of Conduct

Everyone interacting in the Rdoc::Html::Lint project
is expected to follow the [code of conduct](https://github.com/[USERNAME]/rdoc-html-lint/blob/master/CODE_OF_CONDUCT.md).
