module main

import os

#include <unistd.h>

fn C.chroot(path &char) int

fn change_root(path string) ! {
	if C.chroot(path.str) != 0 {
		return os.error_posix()
	}
}
