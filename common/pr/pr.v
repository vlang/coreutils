module pr

import common
import os
import time

pub struct Settings {
pub mut:
	// Page layout
	page_length  int = 66
	page_width   int = 72
	header_text  string
	no_header    bool // -t
	number_lines bool // -n

	double_space bool // -d
	offset       int  // -o
	columns      int = 1
	across       bool   // -a
	merge        bool   // -m
	col_sep      string // -s
	form_feeds   bool   // -F / -f
	first_number int = 1
	// Files
	operands    []string
	width_given bool
}

// run paginates each input separately unless -m requests side-by-side files.
pub fn run(set Settings, files [][]u8) string {
	mut out := []string{}
	mut inputs := [][]string{}
	for i, data in files {
		lines := split_lines(data)
		if set.merge {
			inputs << lines
		} else {
			path := set.operands[i] or { '-' }
			out << paginate(set, [lines], path)
		}
	}
	if set.merge && inputs.len > 0 {
		out << paginate(set, inputs, '-')
	}
	return out.join('')
}

fn paginate(set Settings, inputs [][]string, path string) string {
	cols := if set.merge { inputs.len } else { set.columns }
	headers := !set.no_header && set.page_length > 10
	body := if headers { set.page_length - 10 } else { set.page_length }
	step := if set.double_space { 2 } else { 1 }
	rows := if body < step { 1 } else { body / step }
	mut count := 0
	for lines in inputs {
		if lines.len > count {
			count = lines.len
		}
	}
	if count == 0 {
		return ''
	}
	indent := ' '.repeat(set.offset)
	title := if set.header_text != '' || path == '-' { set.header_text } else { path }
	date := if path == '-' { time.now() } else { time.unix(os.file_last_mod_unix(path)).local() }
	mut text := []string{}
	mut page := 1
	mut start := 0
	for start < count {
		if headers {
			stamp := date.format()
			label := 'Page ${page}'
			space := set.page_width - stamp.len - title.len - label.len
			gap := if space < 2 { 2 } else { space }
			text << '\n\n' + indent + stamp + ' '.repeat(gap / 2) + title +
				' '.repeat(gap - gap / 2) + label + '\n\n\n'
		}
		capacity := if set.merge { i64(rows) } else { i64(rows) * cols }
		n := if count - start < capacity { count - start } else { int(capacity) }
		height := if set.merge { n } else { (n - 1) / cols + 1 }
		for row in 0 .. height {
			mut cells := []string{}
			for col in 0 .. cols {
				mut idx := row
				if !set.merge {
					if set.across {
						idx = row * cols + col
					} else {
						// Distribute the last page evenly down the columns.
						extra := n % cols
						idx = col * (n / cols) + (if col < extra { col } else { extra }) + row
						if row >= n / cols && col >= extra {
							break
						}
					}
					if idx >= n { break }
				}
				source := if set.merge { col } else { 0 }
				line := inputs[source][start + idx] or { '' }
				if set.number_lines && !set.merge {
					num := i64(set.first_number) + start + idx
					cells << '${num:5}\t${line}'
				} else {
					cells << line
				}
			}
			if set.merge && set.number_lines {
				num := i64(set.first_number) + start + row
				text << indent + '${num:5}\t'
			} else {
				text << indent
			}
			text << format_row(cells, cols, set) + '\n'
			if set.double_space { text << '\n' }
		}
		if headers {
			text << if set.form_feeds { '\f' } else { '\n'.repeat(body - height * step + 5) }
		}
		start += n
		page++
	}
	return text.join('')
}

fn format_row(cells []string, cols int, set Settings) string {
	if cols == 1 || (set.col_sep != '' && !set.width_given) {
		return cells.join(set.col_sep)
	}
	width := (set.page_width - (cols - 1)) / cols
	if width < 1 { common_exit('page width too narrow') }
	mut out := []string{}
	for i, cell in cells {
		chars := cell.runes()
		if chars.len > width {
			out << chars[..width].string()
		} else {
			out << cell
		}
		if i + 1 < cells.len {
			if set.col_sep != '' {
				out << set.col_sep
			} else {
				out << ' '.repeat(if chars.len >= width { 1 } else { width - chars.len + 1 })
			}
		}
	}
	return out.join('')
}

fn split_lines(data []u8) []string {
	if data.len == 0 {
		return []string{}
	}
	mut s := data.bytestr()
	// A trailing newline is a line terminator, not a final empty line.
	if s.ends_with('\n') {
		s = s[..s.len - 1]
	}
	return s.split('\n')
}

pub fn parse_args(args []string) Settings {
	mut s := Settings{}
	mut operands := []string{}

	for i := 0; i < args.len; i++ {
		a := args[i]
		if a == '--' {
			operands << args[i + 1..]
			break
		}
		if a == '-' {
			operands << a
			continue
		}
		if !a.starts_with('-') {
			operands << a
			continue
		}
		if a.starts_with('--') {
			name := a.all_before('=')
			val := a.all_after('=')
			has_val := a.contains('=')
			match name {
				'--omit-header' {
					s.no_header = true
				}
				'--help' {
					println('Usage: pr [OPTION]... [FILE]...')
					println('Paginate standard input or FILEs for printing.')
					println('  -l LENGTH  page length     -h HEADER  page title')
					println('  -t  omit headers and footers   -F  use form feeds')
					println('  -n  number lines    -N FIRST  first number    -d  double space')
					println('  -COLUMN  columns    -a  fill across     -m  merge files')
					println('  -s[CHAR]  separator   -w WIDTH  page width   -o INDENT  left margin')
					exit(0)
				}
				'--version' {
					println('pr (V coreutils) ${common.version}')
					exit(0)
				}
				'--length' {
					v, next := take_value(args, i, val, has_val, name)
					i = next
					s.page_length = int_value('l PAGE_LENGTH', v)
				}
				'--width' {
					v, next := take_value(args, i, val, has_val, name)
					i = next
					s.page_width = int_value('w PAGE_WIDTH', v)
					s.width_given = true
				}
				'--first-line-number' {
					v, next := take_value(args, i, val, has_val, name)
					i = next
					s.first_number = int_value('N FIRST_LINE_NUMBER', v)
				}
				'--indent' {
					v, next := take_value(args, i, val, has_val, name)
					i = next
					s.offset = int_value('o INDENT', v)
				}
				'--column' {
					v, next := take_value(args, i, val, has_val, name)
					i = next
					s.columns = int_value('COLUMN', v)
				}
				'--across' {
					s.across = true
				}
				'--double-space' {
					s.double_space = true
				}
				'--number-lines' {
					s.number_lines = true
				}
				'--form-feed' {
					s.form_feeds = true
				}
				'--merge' {
					s.merge = true
				}
				'--separator' {
					v, next := take_value(args, i, val, has_val, name)
					i = next
					s.col_sep = v
				}
				'--header' {
					v, next := take_value(args, i, val, has_val, name)
					i = next
					s.header_text = v
				}
				else {
					common_exit("unrecognized option '${a}'")
				}
			}
			continue
		}

		mut j := 1
		for j < a.len {
			c := a[j]
			match c {
				`t` {
					s.no_header = true
				}
				`n` {
					s.number_lines = true
				}
				`d` {
					s.double_space = true
				}
				`a` {
					s.across = true
				}
				`m` {
					s.merge = true
				}
				`F`, `f` {
					s.form_feeds = true
				}
				`N` {
					v, next := take_short(args, i, a, j)
					i = next
					s.first_number = int_value('N FIRST_LINE_NUMBER', v)
					j = a.len
					continue
				}
				`o` {
					v, next := take_short(args, i, a, j)
					i = next
					s.offset = int_value('o INDENT', v)
					j = a.len
					continue
				}
				`l` {
					v, next := take_short(args, i, a, j)
					i = next
					s.page_length = int_value('l PAGE_LENGTH', v)
					j = a.len
					continue
				}
				`w` {
					v, next := take_short(args, i, a, j)
					i = next
					s.page_width = int_value('w PAGE_WIDTH', v)
					s.width_given = true
					j = a.len
					continue
				}
				`h` {
					v, next := take_short(args, i, a, j)
					i = next
					s.header_text = v
					j = a.len
					continue
				}
				`s` {
					// -s takes at most one separator character.
					rest := a[j + 1..]
					s.col_sep = if rest == '' { '\t' } else { rest }
					j = a.len
					continue
				}
				`0`, `1`, `2`, `3`, `4`, `5`, `6`, `7`, `8`, `9` {
					start := j
					for j < a.len && a[j] >= `0` && a[j] <= `9` { j++ }
					s.columns = int_value('COLUMN', a[start..j])
					continue
				}
				`-` {
					j++
					continue
				}
				else {
					common_exit("invalid option -- '${c.ascii_str()}'")
				}
			}
			j++
		}
	}

	if s.merge && (s.across || s.columns != 1) {
		common_exit('cannot merge files with column layout options')
	}
	s.operands = operands
	return s
}

fn int_value(what string, v string) int {
	mut n := i64(0)
	for c in v.bytes() {
		if c < `0` || c > `9` {
			common_exit("'-${what}' invalid number of ${label_for(what)}: ‘${v}’")
		}
		n = n * 10 + int(c - `0`)
		if n > max_int { common_exit('number out of range') }
	}
	if v == '' || (n == 0 && what !in ['o INDENT', 'N FIRST_LINE_NUMBER']) {
		common_exit("'-${what}' invalid number of ${label_for(what)}: ‘${v}’: Numerical result out of range")
	}
	return int(n)
}

fn label_for(what string) string {
	return if what == 'w PAGE_WIDTH' { 'characters' } else { 'lines' }
}

fn take_short(args []string, i int, a string, j int) (string, int) {
	rest := a[j + 1..]
	if rest != '' {
		return rest, i
	}
	if i + 1 >= args.len {
		common_exit("option requires an argument -- '${a[j].ascii_str()}'")
	}
	return args[i + 1], i + 1
}

fn take_value(args []string, i int, inline_val string, has_val bool, name string) (string, int) {
	if has_val {
		return inline_val, i
	}
	if i + 1 >= args.len {
		common_exit("option '${name}' requires an argument")
	}
	return args[i + 1], i + 1
}

fn common_exit(msg string) {
	eprintln('pr: ${msg}')
	exit(1)
}
