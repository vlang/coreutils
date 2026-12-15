module du

import os

fn C.lstat(path &char, buf &C.stat) i32

// os.Stat exposes the apparent length only. POSIX st_blocks counts 512-byte units.
fn allocated_bytes(path string) !u64 {
	mut buf := C.stat{}
	if C.lstat(path.str, &buf) != 0 {
		return os.error_posix()
	}
	return u64(buf.st_blocks) * 512
}
