# frozen_string_literal: true

require 'open3'
require 'tmpdir'
require_relative '../lib/phone_format_check'

$failures = 0
$count = 0

def check(name, expected, actual)
  $count += 1
  return if expected == actual

  $failures += 1
  warn "FAIL #{name}: expected #{expected.inspect}, got #{actual.inspect}"
end

def raises(name, pattern)
  $count += 1
  yield
  $failures += 1
  warn "FAIL #{name}: no error raised"
rescue ArgumentError => e
  return if e.message.match?(pattern)

  $failures += 1
  warn "FAIL #{name}: message #{e.message.inspect} does not match #{pattern.inspect}"
end

P = PhoneFormatCheck
ROOT = File.expand_path('..', __dir__)
BIN = File.join(ROOT, 'bin/phone-format-check')
SAMPLE = File.join(ROOT, 'sample.csv')

# Rounding: half up, 1 decimal.
check('pct 7/12', 58.3, P.pct(7, 12))
check('pct 1/12', 8.3, P.pct(1, 12))
check('pct 1/16 rounds half up', 6.3, P.pct(1, 16))
check('pct zero total', 0.0, P.pct(0, 0))

# Single numbers.
def k(text, min: 8)
  P.classify(text, min_digits: min)
end

check('valid with brackets and dashes', ['valid shape', '+15550100123', nil], k('+1 (555) 010-0123'))
check('valid with dots', ['valid shape', '+442079460000', nil], k('+44.20.7946.0000'))
check('extension x', ['valid shape', '+442079460000', '45'], k('+44 20 7946 0000 x45'))
check('extension ext dot space', ['valid shape', '+33123456789', '12'], k('+33.1.23.45.67.89 ext. 12'))
check('extension EXT upper case', ['valid shape', '+442079460000', '7'], k('+442079460000 EXT7'))
check('x without digits is not an extension', ['invalid characters', nil, nil], k('+442079460000 x'))
check('no plus sign', ['no plus sign', nil, nil], k('555-010-0199'))
check('no plus sign with extension', ['no plus sign', nil, '3'], k('5550100199 x3'))
check('too short', ['too short', nil, nil], k('+12345'))
check('plus alone is too short', ['too short', nil, nil], k('+'))
check('7 digits is short at default 8', ['too short', nil, nil], k('+1234567'))
check('8 digits is valid at default 8', ['valid shape', '+12345678', nil], k('+12345678'))
check('15 digits is valid', ['valid shape', '+123456789012345', nil], k('+123456789012345'))
check('16 digits is too long', ['too long', nil, nil], k('+1234567890123456'))
check('min digits 5 accepts 5', ['valid shape', '+12345', nil], k('+12345', min: 5))
check('min digits 15 rejects 14', ['too short', nil, nil], k('+12345678901234', min: 15))
check('letters', ['invalid characters', nil, nil], k('+49 30 1234 56abc'))
check('plus in the middle', ['invalid characters', nil, nil], k('12+345678'))
check('double plus', ['invalid characters', nil, nil], k('++12345678'))
check('en dash is not removed', ['invalid characters', nil, nil], k("+1555–0100123"))
check('empty', ['empty', nil, nil], k(''))
check('spaces only', ['empty', nil, nil], k('   '))
check('nil', ['empty', nil, nil], k(nil))
check('extension only is empty', ['empty', nil, '45'], k('x45'))

# The README example, counted by hand. 12 rows: valid shape 7 (c01 c02 c03 c09 c10 c11 c12), then one each of
# no plus sign (c04), too short (c05), too long (c06), invalid characters (c07), empty (c08). 7/12 = 58.3%, 1/12 = 8.3%.
# Extensions on c03 and c09: 2. Duplicates: +15550100123 on c01 c02 c11 (3 rows), +442079460000 on c03 c10 (2 rows).
results = P.from_csv(File.read(SAMPLE))
a = P.analyze(results)
check('rows', 12, a[:rows])
check('class order', P::CLASSES, a[:classes].map { |c| c[:name] })
check('class counts', [7, 1, 1, 1, 1, 1], a[:classes].map { |c| c[:count] })
check('class shares', [58.3, 8.3, 8.3, 8.3, 8.3, 8.3], a[:classes].map { |c| c[:share] })
check('with extension', 2, a[:with_extension])
check('duplicate groups', [['+15550100123', %w[c01 c02 c11]], ['+442079460000', %w[c03 c10]]],
      a[:duplicate_groups].map { |g| [g[:value], g[:ids]] })
check('normalised c12', '+61255500100', results.find { |r| r.id == 'c12' }.normalised)
check('normalised c11 trims', '+15550100123', results.find { |r| r.id == 'c11' }.normalised)
check('c05 class', 'too short', results.find { |r| r.id == 'c05' }.klass)
check('c06 class', 'too long', results.find { |r| r.id == 'c06' }.klass)
out = P.render(a)
check('render head', true, out.start_with?("rows: 12\nminimum digits: 8 (set by you), maximum 15 (E.164)\n"))
check('render share line', true, out.include?("valid shape               7   58.3%\n"))

# --min-digits changes the classes: at 12, only the two 12 digit numbers (c03, c10) stay valid; the five 11 digit ones and +12345 are too short.
a12 = P.analyze(P.from_csv(File.read(SAMPLE), min_digits: 12), min_digits: 12)
check('min digits 12 valid', 2, a12[:classes][0][:count])
check('min digits 12 too short', 6, a12[:classes][2][:count])

# Group ordering: size desc, then value asc; only the first 10 are shown.
many = "contact_id,phone\n" + (1..24).map { |i| "a#{i},+1555000#{format('%04d', (i + 1) / 2)}" }.join("\n") + "\n"
ra = P.analyze(P.from_csv(many))
check('12 groups', 12, ra[:duplicate_groups].size)
check('shows 10 and counts the rest', true, P.render(ra).include?('and 2 more group(s) not shown'))
tie = P.analyze(P.from_csv("contact_id,phone\na,+12345678\nb,+12345678\nc,+19999999\nd,+19999999\ne,+19999999\n"))
check('bigger group first', ['+19999999', '+12345678'], tie[:duplicate_groups].map { |g| g[:value] })

# CSV out.
csv = P.to_csv(results.first(3))
check('csv out', "contact_id,phone,normalised,class\nc01,+1 (555) 010-0123,+15550100123,valid shape\n" \
                 "c02,+15550100123,+15550100123,valid shape\nc03,+44 20 7946 0000 x45,+442079460000,valid shape\n", csv)

# Header spacing and case, BOM.
h = P.from_csv("﻿ Contact_ID , PHONE \nz, +12345678 \n")
check('headers normalised', [['z', '+12345678']], h.map { |r| [r.id, r.normalised] })

# Arguments.
check('parse path', ['f.csv', 8, nil], P.parse_args(['f.csv']))
check('parse options', ['f.csv', 10, 'o.csv'], P.parse_args(['f.csv', '--min-digits', '10', '--out', 'o.csv']))
raises('no file', /no CSV file/) { P.parse_args(['--out', 'x']) }
raises('unknown option', /unknown option --nope/) { P.parse_args(['f.csv', '--nope']) }
raises('min digits 0', /bad --min-digits "0"/) { P.parse_args(['f.csv', '--min-digits', '0']) }
raises('min digits 16', /bad --min-digits "16"/) { P.parse_args(['f.csv', '--min-digits', '16']) }
raises('min digits text', /bad --min-digits "abc"/) { P.parse_args(['f.csv', '--min-digits', 'abc']) }
raises('min digits missing', /--min-digits needs a number/) { P.parse_args(['f.csv', '--min-digits']) }
raises('out missing', /--out needs a file name/) { P.parse_args(['f.csv', '--out']) }
raises('two files', /unexpected extra argument/) { P.parse_args(%w[a.csv b.csv]) }

# Input errors.
raises('missing column', /missing column\(s\): phone/) { P.from_csv("contact_id\nc1\n") }
raises('no rows', /no rows/) { P.from_csv("contact_id,phone\n") }
raises('duplicate id', /duplicate contact_id "c1" \(row 3\)/) { P.from_csv("contact_id,phone\nc1,+12345678\n c1 ,+12345679\n") }
raises('empty id', /row 2: empty contact_id/) { P.from_csv("contact_id,phone\n,+12345678\n") }

# Command line.
o, _e, st = Open3.capture3(BIN, SAMPLE)
check('cli ok exit', true, st.success?)
check('cli output matches render', P.render(a), o)
_o, e, st = Open3.capture3(BIN, File.join(ROOT, 'nope.csv'))
check('cli missing file exit', false, st.success?)
check('cli missing file message', true, e.start_with?('error: No such file'))
_o, e, st = Open3.capture3(BIN, SAMPLE, '--nope')
check('cli bad option exit', false, st.success?)
check('cli bad option message', true, e.start_with?('error: unknown option --nope'))
_o, e, st = Open3.capture3(BIN, SAMPLE, '--min-digits', '99')
check('cli bad min digits exit', false, st.success?)
check('cli bad min digits message', true, e.start_with?('error: bad --min-digits "99"'))
Dir.mktmpdir do |dir|
  bad = File.join(dir, 'bad.csv')
  File.write(bad, "contact_id\nc1\n")
  _o, e, st = Open3.capture3(BIN, bad)
  check('cli missing column exit', false, st.success?)
  check('cli missing column message', true, e.start_with?('error: missing column(s): phone'))
  File.write(bad, "contact_id,phone\n")
  _o, e, st = Open3.capture3(BIN, bad)
  check('cli no rows exit', false, st.success?)
  check('cli no rows message', true, e.start_with?('error: no rows in the CSV'))
  target = File.join(dir, 'out.csv')
  o, _e, st = Open3.capture3(BIN, SAMPLE, '--out', target)
  check('cli out exit', true, st.success?)
  check('cli out says where', true, o.end_with?("\nwrote 12 rows to #{target}\n"))
  check('cli out file', P.to_csv(results), File.read(target))
  check('cli out normalised c12', true, File.read(target).include?("c12,+61 2 5550 0100,+61255500100,valid shape\n"))
end

puts "#{$count - $failures} of #{$count} checks passed"
exit($failures.zero? ? 0 : 1)
