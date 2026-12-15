module nice

import os

#include <sys/resource.h>
#include <errno.h>

fn C.getpriority(which int, who int) int
fn C.setpriority(which int, who int, priority int) int

fn run_unix(set Settings) int {
	C.errno = 0
	current := C.getpriority(C.PRIO_PROCESS, 0)
	if current == -1 && C.errno != 0 {
		message := os.posix_get_error_msg(C.errno)
		eprintln('nice: cannot get niceness: ${message}')
		return exit_invalid
	}
	if set.command.len == 0 {
		println(current)
		return 0
	}
	if C.setpriority(C.PRIO_PROCESS, 0, current + set.adjustment) != 0 {
		code := C.errno
		eprintln('nice: cannot set niceness: ${os.posix_get_error_msg(code)}')
		// GNU still runs the command after a denied priority increase.
		if code != C.EACCES && code != C.EPERM {
			return exit_invalid
		}
	}
	os.execvp(set.command[0], set.command[1..]) or {
		eprintln("nice: '${set.command[0]}': ${os.posix_get_error_msg(err.code())}")
		return if err.code() == C.ENOENT { exit_not_found } else { exit_cannot_run }
	}
	return 0
}
