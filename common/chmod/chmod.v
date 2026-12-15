module chmod

import os

pub struct Settings {
pub mut:
	recursive bool
	verbose   bool
	changes   bool
	quiet     bool
	reference string
	mode      string
	operands  []string
}

fn (set Settings) report(msg string) int {
	if !set.quiet {
		eprintln('chmod: ${msg}')
	}
	return 1
}

pub fn run(set Settings) int {
	mut reference := u32(0)
	if set.reference != '' {
		st := os.stat(set.reference) or {
			return set.report("cannot access '${set.reference}': ${err}")
		}
		reference = u32(st.mode) & 0o7777
	} else {
		_, ok := parse_mode(set.mode, 0)
		if !ok {
			eprintln("chmod: invalid mode: '${set.mode}'")
			return 1
		}
	}
	mut mask := u32(0)
	$if !windows {
		mask = read_umask()
	}
	mut failed := 0
	for path in set.operands {
		failed += set.walk(path, true, reference, mask)
	}
	return if failed > 0 { 1 } else { 0 }
}

fn (set Settings) walk(path string, operand bool, reference u32, mask u32) int {
	st := if operand { os.stat(path) } else { os.lstat(path) } or {
		return set.report("cannot access '${path}': ${err}")
	}
	if st.get_filetype() == .symbolic_link {
		return 0
	}
	is_dir := st.get_filetype() == .directory
	old := u32(st.mode) & 0o7777
	mut target := reference
	if set.reference == '' {
		value, ok := resolve_mode(set.mode, old, is_dir, mask)
		if !ok {
			return set.report("invalid mode: '${set.mode}'")
		}
		target = value
	}
	mut failed := 0
	// Grant read and search before visiting children, but defer removal
	// until every child has been processed.
	before := target & 0o500 == 0o500
	if before {
		failed += set.change(path, old, target)
	}
	if set.recursive && is_dir {
		entries := os.ls(path) or {
			failed += set.report("cannot read directory '${path}': ${err}")
			[]string{}
		}
		for name in entries {
			failed += set.walk(os.join_path(path, name), false, reference, mask)
		}
	}
	if !before {
		failed += set.change(path, old, target)
	}
	return failed
}

fn (set Settings) change(path string, old u32, target u32) int {
	if old != target {
		os.chmod(path, int(target)) or {
			return set.report("changing permissions of '${path}': ${err}")
		}
		if set.verbose || set.changes {
			println("mode of '${path}' changed from ${old:04o} to ${target:04o}")
		}
	} else if set.verbose && !set.changes {
		println("mode of '${path}' retained as ${old:04o}")
	}
	return 0
}

pub fn parse_mode(spec string, base u32) (u32, bool) {
	return resolve_mode(spec, base, false, 0)
}

fn resolve_mode(spec string, base u32, is_dir bool, mask u32) (u32, bool) {
	if spec == '' {
		return 0, false
	}
	if spec[0].is_digit() {
		mut n := u32(0)
		for c in spec {
			if c < `0` || c > `7` || n > 0o777 {
				return 0, false
			}
			n = n * 8 + u32(c - `0`)
		}
		if is_dir && spec.len <= 4 { n |= base & 0o6000 }
		return n, true
	}
	mut bits := base
	for clause in spec.split(',') {
		mut who := u32(0)
		mut i := 0
		for i < clause.len {
			match clause[i] {
				`u` { who |= 0o4700 }
				`g` { who |= 0o2070 }
				`o` { who |= 0o1007 }
				`a` { who |= 0o7777 }
				else { break }
			}
			i++
		}
		if i == clause.len { return 0, false }
		implicit := who == 0
		if implicit { who = 0o7777 }
		for i < clause.len {
			op := clause[i]
			if op !in [`+`, `-`, `=`] { return 0, false }
			i++
			mut perms := u32(0)
			if i < clause.len && clause[i] in [`u`, `g`, `o`] {
				shift := match clause[i] {
					`u` { 6 }
					`g` { 3 }
					else { 0 }
				}
				perms = ((bits >> shift) & 7) * 0o111
				i++
			} else {
				for i < clause.len && clause[i] !in [`+`, `-`, `=`] {
					match clause[i] {
						`r` { perms |= 0o444 }
						`w` { perms |= 0o222 }
						`x` { perms |= 0o111 }
						`X` {
							if is_dir || bits & 0o111 != 0 { perms |= 0o111 }
						}
						`s` { perms |= 0o6000 }
						`t` { perms |= 0o1000 }
						else { return 0, false }
					}
					i++
				}
			}
			perms &= who
			if implicit { perms &= ~mask }
			match op {
				`+` { bits |= perms }
				`-` { bits &= ~perms }
				else {
					clear := if is_dir { who & ~u32(0o6000) } else { who }
					bits = (bits & ~clear) | perms
				}
			}
		}
	}
	return bits, true
}
