# frozen_string_literal: true

require 'csv'

# Check the SHAPE of phone numbers in a CSV. It never looks anything up: a valid shape does not mean the number exists.
module PhoneFormatCheck
  CLASSES = ['valid shape', 'no plus sign', 'too short', 'too long', 'invalid characters', 'empty'].freeze
  MAX_DIGITS = 15 # the maximum length of the international E.164 numbering plan
  DEFAULT_MIN_DIGITS = 8
  EXTENSION = /(?:x|ext)\.?\s*(\d+)\z/i.freeze

  Result = Struct.new(:id, :phone, :normalised, :klass, :extension, keyword_init: true)

  # Percentage of n in d, rounded half up to 1 decimal. 0.0 when d is 0.
  def self.pct(n, d)
    return 0.0 if d.zero?

    Rational(n * 100, d).round(1).to_f
  end

  # Steps, in this order: trim; cut a trailing extension; remove spaces, dots, hyphens and round brackets; shape test.
  def self.classify(phone, min_digits: DEFAULT_MIN_DIGITS)
    text = phone.to_s.strip
    extension = nil
    if (m = text.match(EXTENSION))
      extension = m[1]
      text = text[0, m.begin(0)]
    end
    rest = text.gsub(/[\s.\-()]/, '')
    return ['empty', nil, extension] if rest.empty?
    return classify_digits(rest, rest.size, min_digits, extension) if rest.match?(/\A\+\d*\z/)
    return ['no plus sign', nil, extension] if rest.match?(/\A\d+\z/)

    ['invalid characters', nil, extension]
  end

  def self.classify_digits(rest, digits, min_digits, extension)
    digits -= 1 # the plus sign
    return ['too short', nil, extension] if digits < min_digits
    return ['too long', nil, extension] if digits > MAX_DIGITS

    ['valid shape', rest, extension]
  end

  def self.parse_min_digits(raw)
    s = raw.to_s.strip
    unless s.match?(/\A\d+\z/) && s.to_i.between?(1, MAX_DIGITS)
      raise ArgumentError, "bad --min-digits #{raw.inspect}, expected a whole number from 1 to #{MAX_DIGITS}"
    end

    s.to_i
  end

  # Returns an array of Result in file order. Raises ArgumentError on bad input.
  def self.from_csv(text, min_digits: DEFAULT_MIN_DIGITS)
    table = CSV.parse(text.sub(/\A﻿/, ''), headers: true, header_converters: ->(h) { h.to_s.strip.downcase })
    missing = %w[contact_id phone] - table.headers.compact
    raise ArgumentError, "missing column(s): #{missing.join(', ')}" unless missing.empty?
    raise ArgumentError, 'no rows in the CSV' if table.empty?

    seen = {}
    table.each_with_index.map do |r, i|
      line = i + 2
      id = r['contact_id'].to_s.strip
      raise ArgumentError, "row #{line}: empty contact_id" if id.empty?
      raise ArgumentError, "duplicate contact_id #{id.inspect} (row #{line})" if seen[id]

      seen[id] = true
      klass, normalised, extension = classify(r['phone'], min_digits: min_digits)
      Result.new(id: id, phone: r['phone'].to_s, normalised: normalised, klass: klass, extension: extension)
    end
  end

  def self.analyze(results, min_digits: DEFAULT_MIN_DIGITS)
    total = results.size
    classes = CLASSES.map do |c|
      n = results.count { |r| r.klass == c }
      { name: c, count: n, share: pct(n, total) }
    end
    groups = results.reject { |r| r.normalised.nil? }.group_by(&:normalised)
                    .select { |_v, rs| rs.size > 1 }
                    .map { |v, rs| { value: v, ids: rs.map(&:id) } }
                    .sort_by { |g| [-g[:ids].size, g[:value]] }
    { rows: total, min_digits: min_digits, classes: classes, with_extension: results.count(&:extension),
      duplicate_groups: groups, examples: results.reject { |r| r.normalised.nil? }.first(5) }
  end

  def self.render(a)
    out = +"rows: #{a[:rows]}\n"
    out << "minimum digits: #{a[:min_digits]} (set by you), maximum #{MAX_DIGITS} (E.164)\n\n"
    out << format("%-20s %6s %7s\n", 'class', 'rows', 'share')
    a[:classes].each { |c| out << format("%-20s %6d %6.1f%%\n", c[:name], c[:count], c[:share]) }
    out << "\nrows with an extension: #{a[:with_extension]}\n"
    out << "\nnormalised (first #{a[:examples].size} valid shapes)\n"
    a[:examples].each { |r| out << format("  %-6s %-26s > %s\n", r.id, r.phone.strip, r.normalised) }
    groups = a[:duplicate_groups]
    out << "\nduplicates (same normalised value on 2 or more rows): #{groups.size} group(s)\n"
    groups.first(10).each { |g| out << format("  %-16s %s\n", g[:value], g[:ids].join(', ')) }
    out << "  and #{groups.size - 10} more group(s) not shown\n" if groups.size > 10
    out
  end

  def self.to_csv(results)
    CSV.generate do |csv|
      csv << %w[contact_id phone normalised class]
      results.each { |r| csv << [r.id, r.phone, r.normalised.to_s, r.klass] }
    end
  end

  # Returns [path, min_digits, out_path]; raises ArgumentError on bad input.
  def self.parse_args(argv)
    args = argv.dup
    path = nil
    min_digits = DEFAULT_MIN_DIGITS
    out = nil
    until args.empty?
      arg = args.shift
      case arg
      when '--min-digits'
        raise ArgumentError, '--min-digits needs a number' if args.empty?

        min_digits = parse_min_digits(args.shift)
      when '--out'
        raise ArgumentError, '--out needs a file name' if args.empty?

        out = args.shift.to_s
        raise ArgumentError, '--out needs a non-empty file name' if out.strip.empty?
      when /\A-/ then raise ArgumentError, "unknown option #{arg}"
      else
        raise ArgumentError, "unexpected extra argument #{arg.inspect}" if path

        path = arg
      end
    end
    raise ArgumentError, 'no CSV file given' unless path

    [path, min_digits, out]
  end
end
