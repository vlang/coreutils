module main

import os
import common

const app_name = 'stty'

// quote_device applies GNU's quotef rule to the device name. Verified byte for
// byte against GNU 9.4: a name is quoted only when something in it needs
// quoting, and the quotes are straight apostrophes, not the curly ones GNU's
// own "invalid argument" message uses. So "standard input" is quoted because
// of its space, while /dev/null is left alone.
fn quote_device(name string) string {
	if name.contains(' ') || name.contains('\t') || name.len == 0 {
		return "'${name}'"
	}
	return name
}

@[noreturn]
fn die_stty(message string, code int) {
	eprintln('${app_name}: ${message}')
	exit(code)
}

fn main() {
	args := os.args[1..]
	if '--help' in args {
		println('Usage: stty [-F DEVICE | --file=DEVICE] [-a | --all | -g | --save | SETTING...]')
		println('Print terminal settings, or change them using MODE, -MODE, sane or a saved state.')
		println('Use size to print rows and columns. Use -a for mode names and -g to save settings.')
		return
	}
	if '--version' in args {
		println('stty (V coreutils) ${common.version}')
		return
	}
	run_stty(args)
}
