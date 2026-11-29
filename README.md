# phone-format-check

Ruby command line tool and library. Give it a CSV of contact ids and phone numbers. It checks the shape of each number, counts the rows per class with their share, counts the rows that carry an extension, shows the normalised form of the valid ones and lists the numbers that appear on two or more rows. It checks shape only: a valid shape does not mean the number exists, who owns it, which country it is in, or whether it is a mobile line. It does not look anything up and does not call any service.

Part of the [OneGTMLab](https://www.onegtmlab.dev) free GTM tools. Background on the idea: [Lusha](https://www.onegtmlab.dev/tool-directory/sourcing/lusha).

## Install

```
gem install phone-format-check
```

## Use

CSV columns: contact_id, phone. Each phone goes through these steps, in this order: (1) trim; (2) cut a trailing extension, meaning text that starts with x or ext (upper or lower case, an optional dot after ext) followed by digits, which is remembered and reported but is not part of the normalised value; (3) remove spaces, dots, hyphens and round brackets; (4) the rest must be a plus sign followed by digits only. Classes: valid shape (a plus sign and from --min-digits to 15 digits; 15 is the maximum length of the international E.164 numbering plan; --min-digits is a whole number from 1 to 15, default 8, set by you), no plus sign (digits only, so the country code is unknown), too short (a plus sign and fewer digits than --min-digits, a lone plus counts here), too long (more than 15 digits after the plus), invalid characters (anything else, for example letters, a plus sign in the middle, or an en dash), empty (nothing is left before the extension). Normalised means the plus sign and the digits, for the valid shapes only; the output shows the first 5 of them. Duplicates are valid shapes with the same normalised value on two or more rows; the first 10 groups are shown, largest group first, then by value. Shares are percentages of all rows, rounded half up to 1 decimal. Contact ids are trimmed and compared exactly. Option --out FILE writes contact_id, phone, normalised and class for every row to FILE and says where. A missing file, a missing column, an empty or duplicate contact_id (the row is named), a bad --min-digits, an unknown option or a CSV with no rows stops the run with an error and a non-zero exit code.

```
$ ruby bin/phone-format-check sample.csv
rows: 12
minimum digits: 8 (set by you), maximum 15 (E.164)

class                  rows   share
valid shape               7   58.3%
no plus sign              1    8.3%
too short                 1    8.3%
too long                  1    8.3%
invalid characters        1    8.3%
empty                     1    8.3%

rows with an extension: 2

normalised (first 5 valid shapes)
  c01    +1 (555) 010-0123          > +15550100123
  c02    +15550100123               > +15550100123
  c03    +44 20 7946 0000 x45       > +442079460000
  c09    +33.1.23.45.67.89 ext. 12  > +33123456789
  c10    +442079460000              > +442079460000

duplicates (same normalised value on 2 or more rows): 2 group(s)
  +15550100123     c01, c02, c11
  +442079460000    c03, c10
```

## Test

```
ruby test/run.rb
```

Offline, no network calls, no dependencies beyond the language runtime. MIT licensed.
