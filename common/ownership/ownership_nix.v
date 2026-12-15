module ownership

import common
import common.pwd
import os
import strconv

// The chown syscall preserves either field when given (uid_t)-1 or (gid_t)-1.
const unchanged = max_u32

struct Ids {
	user  u32 = unchanged
	group u32 = unchanged
}

fn resolve(name string, group bool) ?u32 {
	if name == '' { return none }
	if name.bytes().all(it >= `0` && it <= `9`) {
		id := strconv.parse_uint(name, 10, 32) or { return none }
		if id >= unchanged { return none }
		return u32(id)
	}
	if group { return pwd.get_gid_for_name(name) }
	return u32(pwd.get_uid_for_name(name) or { return none })
}

fn parse_spec(spec string, group_only bool) ?Ids {
	if group_only { return Ids{ group: resolve(spec, true)? } }
	parts := spec.split(':')
	if parts.len > 2 || spec == '' || spec == ':' { return none }
	user := if parts[0] == '' { unchanged } else { resolve(parts[0], false)? }
	mut group := unchanged
	if parts.len == 2 {
		if parts[1] != '' {
			group = resolve(parts[1], true)?
		} else {
			name := pwd.get_name_for_uid(int(user)) or { return none }
			info := pwd.get_userinfo_for_name(name) or { return none }
			group = u32(info.gid)
		}
	}
	return Ids{ user: user, group: group }
}

pub fn run(group_only bool, args []string) {
	app := if group_only { 'chgrp' } else { 'chown' }
	spec := if group_only { 'GROUP' } else { '[OWNER][:[GROUP]]' }
	mut operands := []string{}
	mut reference := ''
	mut from := Ids{}
	mut verbose := false
	mut changes := false
	for i, a in args {
		match a {
			'--help' {
				println('Usage: ${app} [OPTION]... ${spec} FILE...')
				println('  or:  ${app} [OPTION]... --reference=RFILE FILE...')
				println('  -v, --verbose   report each file processed')
				println('  -c, --changes   report changes only')
				if !group_only { println('      --from=OWNER:GROUP  require matching ownership') }
				return
			}
			'--version' {
				println('${app} ${common.coreutils_version()}')
				return
			}
			'--' {
				operands << args[i + 1..]
				break
			}
			'-c', '--changes' { changes = true }
			'-v', '--verbose' { verbose = true }
			else {
				if a.starts_with('--reference=') {
					reference = a.all_after_first('=')
					if reference == '' { common.fail_with_help(app, 'empty reference file name') }
				} else if !group_only && a.starts_with('--from=') {
					from = parse_spec(a.all_after_first('='), false) or { common.die(app, 'invalid ownership filter', 1) }
				} else if a.starts_with('-') && a != '-' {
					common.fail_with_help(app, "unsupported option '${a}'")
				} else {
					operands << a
				}
			}
		}
	}
	if operands.len == 0 || (reference == '' && operands.len < 2) {
		common.fail_with_help(app, 'missing operand')
	}
	target := if reference != '' {
		st := os.stat(reference) or { common.die(app, "cannot access '${reference}': ${err}", 1) }
		Ids{ user: if group_only { unchanged } else { st.uid }, group: st.gid }
	} else {
		parse_spec(operands[0], group_only) or { common.die(app, "invalid ${spec}: '${operands[0]}'", 1) }
	}
	start := if reference == '' { 1 } else { 0 }
	mut failures := 0
	for file in operands[start..] {
		st := os.stat(file) or {
			eprintln("${app}: cannot access '${file}': ${err}")
			failures++
			continue
		}
		if (from.user != unchanged && from.user != st.uid) || (from.group != unchanged && from.group != st.gid) {
			continue
		}
		os.chown(file, int(target.user), int(target.group)) or {
			eprintln("${app}: changing ownership of '${file}': ${err}")
			failures++
			continue
		}
		changed := (target.user != unchanged && target.user != st.uid) || (target.group != unchanged && target.group != st.gid)
		if verbose || (changes && changed) {
			action := if changed { 'changed' } else { 'retained' }
			println("ownership of '${file}' ${action}")
		}
	}
	common.exit_on_errors(failures)
}
