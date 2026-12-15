import common
import common.stdbuf
import os

const app = common.CoreutilInfo{ name: 'stdbuf' }

fn main() {
	set := stdbuf.parse_args(os.args[1..])
	if set.command.len == 0 { stdbuf.usage_error('missing operand') }
	if set.modes.len == 0 { stdbuf.usage_error('you must specify a buffering mode option') }
	$if linux || macos {
		configure(set.modes)
	} $else {
		app.quit(message: 'buffering control is unsupported on this platform', return_code: 125)
	}
	os.execvp(set.command[0], set.command[1..]) or {
		// POSIX ENOENT denotes a missing executable or interpreter.
		code := if err.code() == 2 { 127 } else { 126 }
		app.quit(
			message:     "failed to run command '${set.command[0]}': ${err.msg()}"
			return_code: code
		)
	}
}

fn configure(modes []stdbuf.StreamMode) {
	lib := os.join_path(os.dir(os.executable()), 'libvstdbuf.so')
	if !os.is_readable(lib) {
		app.quit(message: 'cannot read ${lib}, build stdbuf with make', return_code: 125)
	}
	loader := if os.user_os() == 'macos' { 'DYLD_INSERT_LIBRARIES' } else { 'LD_PRELOAD' }
	if lib.contains(':') || (loader == 'LD_PRELOAD' && lib.contains(' ')) {
		app.quit(message: 'unsupported library path: ${lib}', return_code: 125)
	}
	mut settings := ['', '', '']
	for m in modes {
		settings[int(m.stream)] = match m.mode {
			.line { 'L' }
			.unbuffered { '0' }
			.bytes { m.size.str() }
		}
	}
	for idx, key in ['_VSTDBUF_I', '_VSTDBUF_O', '_VSTDBUF_E'] {
		if os.setenv(key, settings[idx], true) != 0 {
			app.quit(message: 'cannot set ${key}', return_code: 125)
		}
	}
	previous := os.getenv(loader)
	value := if previous == '' { lib } else { '${lib}:${previous}' }
	if os.setenv(loader, value, true) != 0 {
		app.quit(message: 'cannot configure stream buffering', return_code: 125)
	}
}
