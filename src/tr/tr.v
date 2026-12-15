import common
import io
import os

const app_name = 'tr'

struct Settings {
mut:
	delete    bool
	squeeze   bool
	translate bool
	truncate  bool
	set1      string
	set2      string
}

fn main() {
	set := args()!
	tr(set)
}

fn tr(set Settings) {
	input := io.read_all(io.ReadAllConfig{ reader: os.stdin() }) or {
		common.exit_with_error_message(app_name, err.msg())
	}
	mut output := []u8{cap: input.len}
	mut translation := []u8{len: 256, init: u8(index)}
	mut deleted := []bool{len: 256}
	mut squeezable := []bool{len: 256}
	for i, b in set.set1 {
		if set.delete {
			deleted[b] = true
		} else if set.translate {
			if i < set.set2.len {
				translation[b] = set.set2[i]
			} else if !set.truncate {
				translation[b] = set.set2[set.set2.len - 1]
			}
		}
	}
	if set.squeeze {
		last_set := if set.delete || set.translate { set.set2 } else { set.set1 }
		for b in last_set {
			squeezable[b] = true
		}
	}
	for b in input {
		if deleted[b] {
			continue
		}
		c := translation[b]
		if squeezable[c] && output.len > 0 && output.last() == c {
			continue
		}
		output << c
	}

	mut stdout := os.stdout()
	stdout.write(output) or { exit(1) }
}

fn complement_of(s string) string {
	mut present := []bool{len: 256}
	for b in s.bytes() {
		present[int(b)] = true
	}
	mut out := ''
	for i in 0 .. 256 {
		if !present[i] {
			out += u8(i).ascii_str()
		}
	}
	return out
}

fn parse_set(s string, star_pad_to int) string {
	mut result := ''
	mut pad_at := -1
	mut pad_char := u8(0)
	mut i := 0
	for i < s.len {
		if s[i] == `\\` && i + 1 < s.len {
			i++
			if s[i] >= `0` && s[i] <= `7` {
				// Octal escape: up to three digits.
				mut val := int(s[i]) - int(`0`)
				mut count := 1
				for count < 3 && i + 1 < s.len && s[i + 1] >= `0` && s[i + 1] <= `7` {
					i++
					val = val * 8 + int(s[i]) - int(`0`)
					count++
				}
				result += u8(val).ascii_str()
				i++
			} else {
				match s[i] {
					`a` { result += u8(0x07).ascii_str() }
					`b` { result += u8(0x08).ascii_str() }
					`f` { result += u8(0x0c).ascii_str() }
					`n` { result += '\n' }
					`t` { result += '\t' }
					`r` { result += '\r' }
					`v` { result += u8(0x0b).ascii_str() }
					`\\` { result += '\\' }
					else { result += s[i].ascii_str() }
				}
				i++
			}
		} else if s[i] == `[` && i + 2 < s.len && s[i + 1] == `:` {
			mut end := s.len
			for j in i + 2 .. s.len {
				if s[j] == `]` {
					end = j
					break
				}
			}
			class := s[i + 2..end]
			// A class has the form [:name:], so drop the trailing ':' from
			// the extracted name. Only strip when a closing ']' was found.
			name := if end < s.len && class.ends_with(':') {
				class[..class.len - 1]
			} else {
				class
			}
			match name {
				'alpha' {
					for c in u8(`A`) .. u8(`Z`) + 1 {
						result += c.ascii_str()
					}
					for c in u8(`a`) .. u8(`z`) + 1 {
						result += c.ascii_str()
					}
				}
				'alnum' {
					for c in u8(`0`) .. u8(`9`) + 1 {
						result += c.ascii_str()
					}
					for c in u8(`A`) .. u8(`Z`) + 1 {
						result += c.ascii_str()
					}
					for c in u8(`a`) .. u8(`z`) + 1 {
						result += c.ascii_str()
					}
				}
				'blank' {
					result += '\t '
				}
				'cntrl' {
					for c in u8(0x00) .. u8(0x1f) + 1 {
						result += c.ascii_str()
					}
					result += u8(0x7f).ascii_str()
				}
				'digit' {
					for c in u8(`0`) .. u8(`9`) + 1 {
						result += c.ascii_str()
					}
				}
				'space' {
					result += '\t\n'
					result += u8(0x0b).ascii_str()
					result += u8(0x0c).ascii_str()
					result += '\r '
				}
				'lower' {
					for c in u8(`a`) .. u8(`z`) + 1 {
						result += c.ascii_str()
					}
				}
				'upper' {
					for c in u8(`A`) .. u8(`Z`) + 1 {
						result += c.ascii_str()
					}
				}
				'graph' {
					for c in u8(0x21) .. u8(0x7e) + 1 {
						result += c.ascii_str()
					}
				}
				'print' {
					for c in u8(0x20) .. u8(0x7e) + 1 {
						result += c.ascii_str()
					}
				}
				'punct' {
					for c in u8(0x21) .. u8(0x7e) + 1 {
						is_alnum := (c >= u8(`A`) && c <= u8(`Z`)) || (c >= u8(`a`)
							&& c <= u8(`z`)) || (c >= u8(`0`) && c <= u8(`9`))
						if !is_alnum {
							result += c.ascii_str()
						}
					}
				}
				'xdigit' {
					for c in u8(`0`) .. u8(`9`) + 1 {
						result += c.ascii_str()
					}
					for c in u8(`A`) .. u8(`F`) + 1 {
						result += c.ascii_str()
					}
					for c in u8(`a`) .. u8(`f`) + 1 {
						result += c.ascii_str()
					}
				}
				else {}
			}
			i = end + 1
		} else if s[i] == `[` && i + 3 < s.len && s[i + 2] == `*` {
			// Repeat construct [c*] or [c*n]. A bare [c*] pads SET2 out to
			// the length of SET1; it is rejected in SET1 while parsing
			// arguments. star_pad_to carries the SET1 length, or -1 when
			// parsing SET1.
			c := s[i + 1]
			mut j := i + 3
			mut n_str := ''
			for j < s.len && s[j] >= `0` && s[j] <= `9` {
				n_str += s[j].ascii_str()
				j++
			}
			if j < s.len && s[j] == `]` {
				base := if n_str.starts_with('0') { 8 } else { 10 }
				mut n := 0
				for ch in n_str {
					digit := int(ch) - int(`0`)
					if digit >= base || n > (max_int - digit) / base {
						common.exit_with_error_message(app_name, 'invalid repeat count: ${n_str}')
					}
					n = n * base + digit
				}
				if n == 0 {
					if star_pad_to < 0 {
						eprintln('${app_name}: the [c*] repeat construct may not appear in string1')
						exit(1)
					}
					if pad_at >= 0 {
						common.exit_with_error_message(app_name, 'only one [c*] repeat construct may appear in string2')
					}
					pad_at = result.len
					pad_char = c
				} else {
					result += c.ascii_str().repeat(n)
				}
				i = j + 1
			} else {
				result += s[i].ascii_str()
				i++
			}
		} else if i + 2 < s.len && s[i + 1] == `-` {
			start := s[i]
			end_ch := s[i + 2]
			for c in u8(start) .. u8(end_ch) + 1 {
				result += c.ascii_str()
			}
			i += 3
		} else {
			result += s[i].ascii_str()
			i++
		}
	}
	// A bare repeat fills only the space left by all other elements,
	// including ranges and classes following the repeat.
	if pad_at >= 0 && result.len < star_pad_to {
		return result[..pad_at] + pad_char.ascii_str().repeat(star_pad_to - result.len) + result[pad_at..]
	}
	return result
}

fn args() !Settings {
	mut fp := common.flag_parser(os.args)
	fp.application(app_name)
	fp.description('Translate, squeeze, and/or delete characters from standard input, writing to standard output.')

	delete := fp.bool('delete', `d`, false, 'delete characters in SET1, do not translate')
	squeeze := fp.bool('squeeze-repeats', `s`, false, 'replace each sequence of a repeated character that is listed in the last specified SET, with a single occurrence of that character')
	complement := fp.bool('complement', `c`, false, 'use the complement of SET1')
	truncate := fp.bool('truncate-set1', `t`, false, 'first truncate SET1 to length of SET2')

	fp.allow_unknown_args()
	fp.finalize()!

	rest := fp.remaining_parameters()
	if rest.len == 0 {
		common.exit_with_error_message(app_name, 'missing operand')
	}
	if delete == squeeze && rest.len < 2 {
		common.exit_with_error_message(app_name, "missing operand after '${rest[0]}'")
	}

	if rest.len > 2 || (delete && !squeeze && rest.len > 1) {
		common.exit_with_error_message(app_name, 'extra operand')
	}
	first := parse_set(rest[0], -1)
	set1 := if complement { complement_of(first) } else { first }
	set2 := if rest.len == 2 { parse_set(rest[1], set1.len) } else { '' }
	if !delete && rest.len > 1 && set2.len == 0 && !truncate {
		// Exit code and empty output match GNU and uutils. The stderr text
		// matches GNU exactly; uutils 0.0.17 appends a blank line that GNU
		// does not have (measured on this machine), so the tests pin the
		// GNU bytes rather than comparing against the reference here.
		eprintln('${app_name}: when not truncating set1, string2 must be non-empty')
		exit(1)
	}

	return Settings{
		delete:    delete
		squeeze:   squeeze
		translate: !delete && rest.len == 2
		truncate:  truncate
		set1:      set1
		set2:      set2
	}
}
