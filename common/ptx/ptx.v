module ptx

import common
import os
import strconv

const app_name = 'ptx'

pub struct Settings {
pub mut:
	width           int = 72
	gap             int = 3
	ignore_case     bool
	truncate_marker string = '/'
	only_file       string
	ignore_file     string
	operands        []string
	only            map[string]bool
	ignore          map[string]bool
}

pub struct Entry {
pub:
	keyword  string
	before   string
	after    string
	sort_key string
	// Preserve whether the first byte after the keyword was punctuation.
	adjacent bool
}

fn key(word string, set Settings) string {
	return if set.ignore_case { word.to_upper() } else { word }
}

fn word_list(path string, set Settings) !map[string]bool {
	mut result := map[string]bool{}
	if path != '' {
		for line in os.read_lines(path)! {
			result[key(line.trim_space(), set)] = true
		}
	}
	return result
}

pub fn load_filters(mut set Settings) ! {
	set.ignore = word_list(set.ignore_file, set)!
	set.only = word_list(set.only_file, set)!
}

// Do not let the context for one input file extend into the next.
pub fn build_entries(text string, set Settings) []Entry {
	mut entries := []Entry{}
	mut start := 0
	for i, c in text {
		if c in [`.`, `!`, `?`] && i + 1 < text.len && (text[i + 1] == `\n`
			|| (i + 2 < text.len && text[i + 1] == ` ` && text[i + 2] == ` `)) {
			add_sentence(mut entries, text[start..i + 1], set)
			start = i + 1
		}
	}
	add_sentence(mut entries, text[start..], set)
	return entries
}

fn add_sentence(mut entries []Entry, text string, set Settings) {
	line := text.trim_space().replace_each(['\r\n', ' ', '\n', ' ', '\r', ' ', '\t', ' '])
	mut i := 0
	for i < line.len {
		if !line[i].is_letter() {
			i++
			continue
		}
		start := i
		for i < line.len && line[i].is_letter() { i++ }
		word := line[start..i]
		sort_key := key(word, set)
		if sort_key in set.ignore || (set.only_file != '' && sort_key !in set.only) {
			continue
		}
		// Retain only enough context to fill the requested width.
		left := if start > set.width { start - set.width } else { 0 }
		right := if line.len - i > set.width { i + set.width } else { line.len }
		entries << Entry{
			keyword:  word
			sort_key: sort_key
			before:   line[left..start].trim_right(' ')
			after:    line[i..right].trim_left(' ')
			adjacent: i < line.len && line[i] != ` `
		}
	}
}

pub fn sort_entries(mut entries []Entry) {
	entries.sort(a.sort_key < b.sort_key)
}

// Keep the words nearest the keyword, without slicing a word in half.
fn right_context(s string, width int, keyword_len int) (string, string) {
	if s.len <= width || (keyword_len > 0 && s.len == width + 1) { return s, '' }
	mut end := if width > keyword_len { width } else { keyword_len }
	for end > keyword_len && s[end - 1].is_letter() && s[end].is_letter() {
		end--
	}
	return s[..end].trim_right(' '), s[end..].trim_left(' ')
}

fn left_context(s string, width int) (string, string) {
	if width <= 0 { return '', s }
	if s.len <= width { return s, '' }
	mut start := s.len - width
	for start < s.len && s[start - 1].is_letter() && s[start].is_letter() {
		start++
	}
	return s[start..].trim_left(' '), s[..start].trim_right(' ')
}

pub fn render(entries []Entry, set Settings) []string {
	mut rows := []string{cap: entries.len}
	middle := set.width / 2
	marker := set.truncate_marker
	gap := ' '.repeat(set.gap)
	for e in entries {
		separator := if e.adjacent || e.after == '' { '' } else { ' ' }
		context := e.keyword + separator + e.after
		left, overflow_left := left_context(e.before, middle - set.gap - marker.len)
		right, overflow_right := right_context(context, set.width - middle - set.gap, e.keyword.len)
		// Wrap additional whole words into the opposite margin when there is space.
		first, more_right := right_context(overflow_right, middle - set.gap * 2 - left.len - marker.len, 0)
		last, more_left := left_context(overflow_left, set.width - middle - set.gap * 2 - right.len - marker.len)
		prefix := if first == '' {
			''
		} else {
			gap + first + if more_right != '' { marker } else { '' }
		}
		suffix := if last == '' {
			''
		} else {
			if more_left != '' { marker + last } else { last }
		}
		tail := if overflow_left != '' && last == '' { marker + left } else { left }
		head := if overflow_right != '' && first == '' { right + marker } else { right }
		mut row := prefix + rjust(tail, middle - prefix.len) + gap + head
		if suffix != '' { row += rjust(suffix, set.width - row.len) }
		rows << row
	}
	return rows
}

fn rjust(s string, w int) string {
	if s.len >= w { return s }
	return ' '.repeat(w - s.len) + s
}

fn dimension(value string, name string) int {
	size := strconv.parse_uint(value, 10, 31) or { common.exit_with_error_message(app_name, "invalid ${name}: '${value}'") }
	if size == 0 || size > 1_000_000 {
		common.exit_with_error_message(app_name, "invalid ${name}: '${value}'")
	}
	return int(size)
}

pub fn parse_args(args []string) Settings {
	mut s := Settings{}
	for i := 0; i < args.len; i++ {
		arg := args[i]
		if arg == '--help' {
			print_help()
			exit(0)
		}
		if arg == '--version' {
			println('ptx (V coreutils) ${common.version}')
			exit(0)
		}
		if arg == '--' {
			s.operands << args[i + 1..]
			break
		}
		if !arg.starts_with('-') || arg == '-' {
			s.operands << arg
			continue
		}
		if arg == '--ignore-case' {
			s.ignore_case = true
			continue
		}
		mut option := arg[1..]
		mut has_value := false
		if arg.starts_with('--') {
			name := arg.all_before('=')
			short := match name {
				'--width' { 'w' }
				'--gap-size' { 'g' }
				'--flag-truncation' { 'F' }
				'--ignore-file' { 'i' }
				'--only-file' { 'o' }
				else { common.exit_with_error_message(app_name, "unrecognized option '${arg}'") }
			}
			has_value = arg.contains('=')
			option = if has_value { short + arg.all_after('=') } else { short }
		}
		for j, flag in option {
			if flag == `f` {
				s.ignore_case = true
				continue
			}
			if flag !in [`w`, `g`, `F`, `i`, `o`] {
				common.exit_with_error_message(app_name, "invalid option -- '${flag.ascii_str()}'")
			}
			mut value := option[j + 1..]
			if value == '' && !has_value {
				i++
				if i >= args.len {
					common.exit_with_error_message(app_name, "option requires an argument -- '${flag.ascii_str()}'")
				}
				value = args[i]
			}
			if value == '' && flag != `F` {
				common.exit_with_error_message(app_name, 'empty option argument')
			}
			match flag {
				`w` { s.width = dimension(value, 'width') }
				`g` { s.gap = dimension(value, 'gap width') }
				`F` { s.truncate_marker = value }
				`o` { s.only_file = value }
				`i` { s.ignore_file = value }
				else {}
			}
			break
		}
	}
	return s
}

fn print_help() {
	println('Usage: ptx [OPTION]... [INPUT]...')
	println('Output a permuted index of the words in the input files or standard input.')
	println('  -F, --flag-truncation=STRING   use STRING for flagging line truncations')
	println('  -f, --ignore-case              fold lower case to upper case for sorting')
	println('  -g, --gap-size=NUMBER          gap size in columns between output fields')
	println('  -i, --ignore-file=FILE         read ignore word list from FILE')
	println('  -o, --only-file=FILE           read only word list from FILE')
	println('  -w, --width=NUMBER             output width in columns')
	println('      --help                     display this help and exit')
	println('      --version                  output version information and exit')
}
