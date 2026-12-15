import os

#include <sys/types.h>
#include <sys/stat.h>

$if linux {
	#include <sys/sysmacros.h>
}

fn C.mknod(path &char, mode u32, dev u64) int
fn C.umask(mode u32) u32

fn make_node(path string, mode u32, dev u64, explicit_mode bool) ! {
	if explicit_mode {
		C.umask(0)
	}
	if C.mknod(&char(path.str), mode, dev) != 0 {
		return os.error_posix()
	}
}
