# frozen_string_literal: true

Gem::Specification.new do |s|
  s.name = 'phone-format-check'
  s.version = '1.0.0'
  s.summary = 'Check the shape of phone numbers in a CSV: counts per class, extensions, normalised values and duplicates'
  s.description = 'Ruby CLI and library: from a CSV of contact ids and phone numbers, classify each number by shape (valid shape, no plus sign, too short, too long, invalid characters, empty), report extensions, normalise valid shapes to a plus and digits, and list duplicates. It checks shape only and never looks a number up. Offline.'
  s.authors = ['OneGTMLab']
  s.homepage = 'https://www.onegtmlab.dev/tool-directory/sourcing/lusha'
  s.license = 'MIT'
  s.required_ruby_version = '>= 2.7'
  s.files = Dir['lib/**/*.rb', 'bin/*', 'README.md', 'LICENSE']
  s.bindir = 'bin'
  s.executables = ['phone-format-check']
  s.add_dependency 'csv'
  s.metadata = {
    'source_code_uri' => 'https://github.com/jaizendra-netizen/phone-format-check'
  }
end
