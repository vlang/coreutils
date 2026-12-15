module dir

import common
import os

pub struct Settings {
pub mut:
	all          bool // -a: include . and ..
	recursive    bool // -R
	columns      bool // -C
	one_per_line bool // -1
	by_time      bool // -t: newest first
	by_size      bool // -S: largest first
	reverse      bool // -r
	width        int = 80
	width_given  bool
	operands     []string
}

pub fn run(set Settings) (string, int) {
	mut out := []string{}
	targets := if set.operands.len == 0 { ['.'] } else { set.operands }
	mut status := 0
	mut files := []string{}
	mut dirs := []string{}
	for target in targets {
		st := os.lstat(target) or {
			eprintln('dir: cannot access "${target}": ${common.strip_error_code_from_msg(err.msg())}')
			status = 2
			continue
		}
		if st.get_filetype() == .directory {
			dirs << target
		} else {
			files << target
		}
	}
	if files.len > 0 {
		out << render(sorted_names(files, '', set), set)
	}
	for path in sorted_names(dirs, '', set) {
		if !list_directory(mut out, path, set, targets.len > 1 || set.recursive) {
			status = 2
		}
	}
	return out.join('\n'), status
}

fn list_directory(mut out []string, path string, set Settings, label bool) bool {
	entries := os.ls(path) or {
		eprintln('dir: cannot open directory "${path}": ${common.strip_error_code_from_msg(err.msg())}')
		return false
	}
	mut names := entries.filter(set.all || !it.starts_with('.'))
	if set.all {
		names << ['.', '..']
	}
	names = sorted_names(names, path, set)
	if label {
		if out.len > 0 {
			out << ''
		}
		out << '${path}:'
	}
	if names.len > 0 {
		out << render(names, set)
	}
	if !set.recursive {
		return true
	}
	mut ok := true
	for name in names {
		if name == '.' || name == '..' {
			continue
		}
		child := os.join_path(path, name)
		st := os.lstat(child) or {
			eprintln('dir: cannot access "${child}": ${common.strip_error_code_from_msg(err.msg())}')
			ok = false
			continue
		}
		if st.get_filetype() == .directory && !list_directory(mut out, child, set, true) {
			ok = false
		}
	}
	return ok
}

// Try vertical columns, reducing the column count until the padded widths fit.
fn render(names []string, set Settings) string {
	if set.one_per_line {
		return names.join('\n')
	}
	if set.width == 0 {
		return names.join('  ')
	}
	mut cols := if names.len < set.width / 3 + 1 { names.len } else { set.width / 3 + 1 }
	for cols > 1 {
		rows := (names.len + cols - 1) / cols
		cols = (names.len + rows - 1) / rows
		mut widths := []int{len: cols}
		mut total := 2 * (cols - 1)
		for i, name in names {
			col := i / rows
			width := name.runes().len
			if width > widths[col] {
				total += width - widths[col]
				widths[col] = width
			}
		}
		if total <= set.width {
			mut lines := []string{}
			for row in 0 .. rows {
				mut line := ''
				for i := row; i < names.len; i += rows {
					line += names[i]
					if i + rows < names.len {
						line += ' '.repeat(widths[i / rows] + 2 - names[i].runes().len)
					}
				}
				lines << line
			}
			return lines.join('\n')
		}
		cols--
	}
	return names.join('\n')
}

struct Entry {
	name string
	path string
}

// sorted_names applies the requested order. Each entry name is joined onto the
// directory before -t or -S compares them, because those keys live in the file
// system and a bare name says nothing about size or time.
fn sorted_names(names []string, path string, set Settings) []string {
	mut entries := []Entry{}
	for n in names {
		entries << Entry{
			name: n
			path: if path == '' { n } else { os.join_path(path, n) }
		}
	}

	if set.by_time {
		entries.sort_with_compare(fn (a &Entry, b &Entry) int {
			ma := mtime_of(a.path)
			mb := mtime_of(b.path)
			if ma > mb {
				return -1
			}
			if ma < mb {
				return 1
			}
			return compare_names(a, b)
		})
	} else if set.by_size {
		entries.sort_with_compare(fn (a &Entry, b &Entry) int {
			sa := size_of(a.path)
			sb := size_of(b.path)
			if sa > sb {
				return -1
			}
			if sa < sb {
				return 1
			}
			return compare_names(a, b)
		})
	} else {
		entries.sort_with_compare(fn (a &Entry, b &Entry) int {
			return compare_names(a, b)
		})
	}

	mut out := []string{cap: entries.len}
	for e in entries {
		out << e.name
	}
	return reverse_if(set, out)
}

fn compare_names(a &Entry, b &Entry) int {
	if a.name < b.name {
		return -1
	}
	if a.name > b.name {
		return 1
	}
	return 0
}

fn reverse_if(set Settings, names []string) []string {
	if !set.reverse {
		return names
	}
	mut out := []string{cap: names.len}
	mut i := names.len - 1
	for i >= 0 {
		out << names[i]
		i--
	}
	return out
}

fn mtime_of(path string) i64 {
	st := os.lstat(path) or { return 0 }
	return st.mtime
}

fn size_of(path string) u64 {
	st := os.lstat(path) or { return 0 }
	return st.size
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
		if a == '--help' {
			print_help()
			exit(0)
		}
		if a == '--version' {
			println('dir (V coreutils) ${common.version}')
			exit(0)
		}
		if !a.starts_with('-') || a == '-' {
			operands << a
			continue
		}

		if a.starts_with('--') {
			name := a.all_before('=')
			val := a.all_after('=')
			has_val := a.contains('=')
			match name {
				'--all' { s.all = true }
				'--recursive' { s.recursive = true }
				'--width' {
					v, next := take_value(args, i, val, has_val, name)
					i = next
					s.width = width_value(v)
					s.width_given = true
				}
				else {
					common.exit_with_error_message('dir', "unrecognized option '${a}'")
				}
			}
			continue
		}

		mut j := 1
		for j < a.len {
			c := a[j]
			match c {
				`a` { s.all = true }
				`R` { s.recursive = true }
				`C` {
					s.columns = true
					s.one_per_line = false
				}
				`1` { s.one_per_line = true }
				`t` {
					s.by_time = true
					s.by_size = false
				}
				`S` {
					s.by_size = true
					s.by_time = false
				}
				`r` { s.reverse = true }
				`w` {
					v, next := take_short(args, i, a, j)
					i = next
					s.width = width_value(v)
					s.width_given = true
					j = a.len
					continue
				}
				`-` {
					j++
					continue
				}
				else {
					common.exit_with_error_message('dir', "invalid option -- '${c.ascii_str()}'")
				}
			}
			j++
		}
	}

	s.operands = operands
	return s
}

fn width_value(v string) int {
	mut n := i64(0)
	for c in v.bytes() {
		if c < `0` || c > `9` {
			common.exit_with_error_message('dir', "invalid line width: '${v}'")
		}
		n = n * 10 + int(c - `0`)
		if n > max_int { common.exit_with_error_message('dir', 'invalid line width') }
	}
	if v == '' {
		common.exit_with_error_message('dir', "invalid line width: '${v}': Numerical result out of range")
	}
	return int(n)
}

fn take_short(args []string, i int, a string, j int) (string, int) {
	rest := a[j + 1..]
	if rest != '' {
		return rest, i
	}
	if i + 1 >= args.len {
		common.exit_with_error_message('dir', "option requires an argument -- '${a[j].ascii_str()}'")
	}
	return args[i + 1], i + 1
}

fn take_value(args []string, i int, inline_val string, has_val bool, name string) (string, int) {
	if has_val {
		return inline_val, i
	}
	if i + 1 >= args.len {
		common.exit_with_error_message('dir', "option '${name}' requires an argument")
	}
	return args[i + 1], i + 1
}

fn print_help() {
	println('Usage: dir [OPTION]... [FILE]...')
	println('List information about the FILEs (the current directory by default).')
	println('Sort entries alphabetically unless -t or -S is specified.')
	println('')
	println('  -a, --all            do not ignore entries starting with .')
	println('  -C                   list entries by columns')
	println('  -1                   list one file per line')
	println('  -R, --recursive      list subdirectories recursively')
	println('  -r, --reverse        reverse order while sorting')
	println('  -S                   sort by file size, largest first')
	println('  -t                   sort by time, newest first')
	println('  -w, --width=COLS     assume output width is COLS')
	println('      --help        display this help and exit')
	println('      --version     output version information and exit')
}
