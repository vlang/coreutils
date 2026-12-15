module install

import os

pub struct Settings {
pub mut:
	mode       string = '755'
	mode_given bool
	directory  bool
	leading    bool
	target_dir bool
	no_target  bool
	preserve   bool
	verbose    bool
	backup     bool
	compare    bool
	target     string
	operands   []string
}

pub fn run(set Settings) int {
	set.install() or {
		eprintln('install: ${err}')
		return 1
	}
	return 0
}

fn (set Settings) install() ! {
	mode, ok := parse_mode(set.mode)
	if !ok {
		return error("invalid mode '${set.mode}'")
	}
	if set.operands.len == 0 {
		return error('missing file operand')
	}
	if set.directory {
		if set.target_dir || set.no_target || set.compare || set.preserve || set.backup {
			return error('incompatible options with --directory')
		}
		for path in set.operands {
			set.create_directories(path)!
			os.chmod(path, int(mode))!
		}
		return
	}
	if set.no_target && (set.target_dir || set.operands.len != 2) {
		return error('--no-target-directory requires a single source and destination')
	}
	if set.compare && set.preserve {
		return error('cannot combine --compare and --preserve-timestamps')
	}
	count := if set.target_dir { set.operands.len } else { set.operands.len - 1 }
	if count == 0 {
		return error('missing destination file operand')
	}
	dest := if set.target_dir { set.target } else { set.operands.last() }
	if dest == '' {
		return error('empty destination')
	}
	if set.target_dir && set.leading {
		set.create_directories(dest)!
	}
	into_dir := !set.no_target && os.is_dir(dest)
	if (set.target_dir || count > 1) && !into_dir {
		return error("target '${dest}' is not a directory")
	}
	mut failed := false
	for src in set.operands[..count] {
		target := if into_dir { os.join_path(dest, os.base(src)) } else { dest }
		set.install_file(src, target, mode) or {
			eprintln("install: '${src}' -> '${target}': ${err}")
			failed = true
		}
	}
	if failed { return error('failed to install one or more files') }
}

fn (set Settings) create_directories(path string) ! {
	if os.is_dir(path) { return }
	os.mkdir_all(path, mode: 0o755)!
	if set.verbose { println("created directory '${path}'") }
}

fn (set Settings) install_file(src string, target string, mode u32) ! {
	st := os.stat(src)!
	if st.get_filetype() != .regular {
		return error('expected a regular source file')
	}
	if os.exists(target) && os.same_file(src, target)! {
		return error('source and destination are the same file')
	}
	exists := os.exists(target) || os.is_link(target)
	if exists {
		dst := os.lstat(target)!
		if dst.get_filetype() !in [.regular, .symbolic_link] {
			return error('cannot replace a directory or special file')
		}
		if set.compare && dst.get_filetype() == .regular && dst.size == st.size
			&& (u32(dst.mode) & 0o7777) == mode && same_contents(src, target)! {
			return
		}
	}
	parent := os.dir(target)
	if set.leading { set.create_directories(parent)! }
	// Stage in the destination directory. Finish copying and applying metadata
	// before touching either the old destination or its backup.
	temp, mut output := os.create_temp_file(parent)!
	defer { os.rm(temp) or {} }
	copy_data(src, mut output)!
	if set.preserve { os.utime(temp, st.atime, st.mtime)! }
	os.chmod(temp, int(mode))!
	if set.backup && exists {
		backup := target + '~'
		if os.exists(backup) && os.same_file(src, backup)! {
			return error('backup would overwrite the source')
		}
		os.rename(target, backup)!
		os.rename(temp, target) or {
			os.rename(backup, target)!
			return err
		}
	} else {
		os.rename(temp, target)!
	}
	if set.verbose { println("'${src}' -> '${target}'") }
}

fn copy_data(src string, mut output os.File) ! {
	defer { output.close() }
	mut input := os.open(src)!
	defer { input.close() }
	output.set_unbuffered()
	mut buffer := []u8{len: 32768}
	for {
		n := input.read(mut buffer) or {
			if err is os.Eof { break }
			return err
		}
		if output.write(buffer[..n])! != n {
			return error('short write')
		}
	}
}

fn same_contents(a string, b string) !bool {
	mut left := os.open(a)!
	defer { left.close() }
	mut right := os.open(b)!
	defer { right.close() }
	mut x := []u8{len: 32768}
	mut y := []u8{len: 32768}
	for {
		n := left.read(mut x) or { if err is os.Eof { 0 } else { return err } }
		m := right.read(mut y) or { if err is os.Eof { 0 } else { return err } }
		if n != m || x[..n] != y[..m] { return false }
		if n == 0 { return true }
	}
	return false
}

// parse_mode accepts an octal mode such as 640 or 755, and reports failure for
// anything GNU would reject.
pub fn parse_mode(spec string) (u32, bool) {
	if spec.len < 1 || spec.len > 4 {
		return 0, false
	}
	mut n := u32(0)
	for c in spec.bytes() {
		if c < `0` || c > `7` {
			return 0, false
		}
		n = n * 8 + u32(c - `0`)
	}
	return n & 0o7777, true
}
