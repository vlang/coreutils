module du

import os
import common

// Block-size output mode. -b is a mode rather than a flag because it means
// "one byte per block", which overrides -k/-B the way -i does in df.
pub enum Mode {
	human
	si_human
	kibibytes
	mebibytes
	gibibytes
	blocks
	bytes
}

pub struct Settings {
pub mut:
	mode       Mode = .kibibytes
	block_size int  = 1024
	apparent   bool
	summary    bool // -s: one line per operand only
	all        bool // -a: include every file, not just directories
	total      bool // -c, --total: add a grand total line
	max_depth  int = max_depth_unset
	operands   []string
}

const max_depth_unset = -1

struct Walk {
	set Settings
mut:
	lines  []string
	failed bool
	seen   map[string]bool
}

pub fn report(set Settings) (string, bool) {
	mut walk := Walk{ set: set }
	mut grand := u64(0)
	roots := if set.operands.len == 0 { ['.'] } else { set.operands }
	for root in roots {
		grand += walk.visit(root, 0)
	}
	if set.total {
		walk.lines << row(grand, 'total', set)
	}
	return walk.lines.join('\n'), walk.failed
}

fn (mut walk Walk) visit(path string, depth int) u64 {
	st := os.lstat(path) or {
		eprintln('du: cannot access ${path}: ${reason(err)}')
		walk.failed = true
		return 0
	}
	dir := st.get_filetype() == .directory
	if !dir && st.nlink > 1 && st.inode != 0 {
		key := '${st.dev}:${st.inode}'
		if key in walk.seen {
			return 0
		}
		walk.seen[key] = true
	}
	// GNU 9.12 excludes directory metadata from apparent size.
	mut size := if dir { u64(0) } else { st.size }
	$if !windows && !vinix {
		if !walk.set.apparent {
			size = allocated_bytes(path) or {
				eprintln('du: cannot access ${path}: ${reason(err)}')
				walk.failed = true
				return 0
			}
		}
	}
	if dir {
		entries := os.ls(path) or {
			eprintln('du: cannot read directory ${path}: ${reason(err)}')
			walk.failed = true
			[]string{}
		}
		for entry in entries.sorted() {
			size += walk.visit(os.join_path(path, entry), depth + 1)
		}
	}
	if depth == 0 || (!walk.set.summary && (dir || walk.set.all) && within_depth(depth, walk.set)) {
		walk.lines << row(size, path, walk.set)
	}
	return size
}

// within_depth reports whether an entry this far below the operand should be
// printed. The operand itself is depth 0 and is always printed.
fn within_depth(depth int, set Settings) bool {
	return set.max_depth < 0 || depth <= set.max_depth
}

// human_readable prints at most four significant characters: one decimal
// below 10 and none at or above it. si selects powers of 1000 over 1024.
//
// This duplicates common/df's copy deliberately. Each util in this repository
// has to merge to main on its own, so depending on another util's unmerged
// module would block the pull request rather than share the code. Once both
// have landed this is worth folding into one place.
pub fn human_readable(bytes u64, si bool) string {
	base := if si { u64(1000) } else { u64(1024) }
	// --si keeps the SI 'k' but the conventional M, G, T for the rest;
	// --human-readable uses K for the first unit.
	units := if si { 'kMGTPEZY' } else { 'KMGTPEZY' }

	mut value := f64(bytes)
	mut idx := 0
	for idx < units.len && value >= f64(base) {
		value /= f64(base)
		idx++
	}

	mut body := if idx > 0 && value < 10.0 {
		'${value:.1f}'
	} else {
		'${value:.0f}'
	}
	if idx > 0 {
		body += units[idx - 1].ascii_str()
	}
	return body
}

fn row(size u64, path string, set Settings) string {
	return '${format_size(size, set)}\t${path}'
}

pub fn format_size(bytes u64, set Settings) string {
	match set.mode {
		.bytes {
			return bytes.str()
		}
		.human {
			return human_readable(bytes, false)
		}
		.si_human {
			return human_readable(bytes, true)
		}
		.blocks {
			if set.block_size <= 0 {
				return bytes.str()
			}
			return ceil_div(bytes, u64(set.block_size)).str()
		}
		else {
			mut div := u64(1024)
			match set.mode {
				.mebibytes { div = u64(1024) * 1024 }
				.gibibytes { div = u64(1024) * 1024 * 1024 }
				else {}
			}
			return ceil_div(bytes, div).str()
		}
	}
}

// ceil_div rounds up, because a path of one byte still occupies a whole block
// and GNU reports that as one block rather than zero.
fn ceil_div(bytes u64, div u64) u64 {
	if div == 0 {
		return bytes
	}
	return bytes / div + u64(bytes % div != 0)
}

// reason maps a V error message onto the wording GNU uses, so the diagnostics
// read like the rest of this port's output.
fn reason(err IError) string {
	m := err.msg()
	if m.contains('cannot find the file') {
		return 'No such file or directory'
	}
	if m.contains('Access is denied') {
		return 'Permission denied'
	}
	return common.strip_error_code_from_msg(m)
}
