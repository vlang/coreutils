module main

import common
import os
import time

struct Entry {
	name  string
	gecos string
	line  string
	idle  i64
	time  i64
	where string
}

fn main() {
	mut names := []string{}
	mut heading := true
	mut full := true
	mut where := true
	mut idle := true
	for i, arg in os.args[1..] {
		if arg == '--' {
			names << os.args[i + 2..]
			break
		}
		if arg == '--help' {
			println('Usage: pinky [-sfwiq] [USER]...')
			println('  -s  use short format (default)')
			println('  -f  omit column headings')
			println('  -w  omit full names')
			println('  -i  omit full names and remote hosts')
			println('  -q  omit full names, remote hosts and idle times')
			return
		}
		if arg == '--version' {
			println('pinky ${common.coreutils_version()}')
			return
		}
		if !arg.starts_with('-') || arg == '-' {
			names << arg
			continue
		}
		for c in arg[1..] {
			match c {
				`s` {}
				`f` { heading = false }
				`w` { full = false }
				`i`, `q` {
					full = false
					where = false
					if c == `q` { idle = false }
				}
				else { common.fail_with_help('pinky', "unsupported option '${arg}'") }
			}
		}
	}
	if heading {
		mut h := 'Login    '
		if full { h += 'Name                ' }
		h += ' TTY      '
		if idle { h += 'Idle   ' }
		h += 'When            '
		if where { h += ' Where' }
		println(h)
	}
	for e in utmp_entries(names) {
		mut row := '${e.name:-8s} '
		if full { row += '${e.gecos:-19s} ' }
		row += ' ${e.line:-8s} '
		if idle { row += '${format_idle(e.idle):-6s} ' }
		row += time.unix(e.time).local().custom_format('YYYY-MM-DD HH:mm')
		if where && e.where != '' { row += ' ${e.where}' }
		println(row)
	}
}

fn idle_for(line string) i64 {
	if line == '' { return -1 }
	st := os.stat('/dev/${line}') or { return -1 }
	return time.now().unix() - st.atime
}

fn format_idle(seconds i64) string {
	if seconds < 0 { return '?????' }
	if seconds < 60 { return '' }
	if seconds < 86400 { return '${seconds / 3600:02d}:${(seconds / 60) % 60:02d}' }
	return '${seconds / 86400}d'
}
