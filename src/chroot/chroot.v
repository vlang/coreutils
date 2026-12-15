module main

import common
import os

fn main() {
	args := os.args[1..]
	mut skip := false
	mut i := 0
	for i < args.len {
		a := args[i]
		if a == '--' {
			i++
			break
		}
		if !a.starts_with('-') || a == '-' { break }
		match a {
			'--version' {
				println('chroot ${common.coreutils_version()}')
				return
			}
			'--help' {
				println('Usage: chroot [--skip-chdir] NEWROOT [COMMAND [ARG]...]')
				println('Run COMMAND with root directory set to NEWROOT.')
				println('Without COMMAND, start an interactive shell.')
				println('  --skip-chdir  preserve working directory when NEWROOT is /')
				return
			}
			'--skip-chdir' { skip = true }
			else { common.die('chroot', "unsupported option '${a}'", 125) }
		}
		i++
	}
	if i >= args.len { common.die('chroot', 'missing operand', 125) }
	root := args[i]
	if skip && root != '/' { common.die('chroot', '--skip-chdir requires NEWROOT /', 125) }
	if root != '/' {
		change_root(root) or { common.die('chroot', "cannot change root directory to '${root}': ${err}", 125) }
	}
	if !skip {
		os.chdir('/') or { common.die('chroot', "cannot chdir to '/': ${err}", 125) }
	}
	command := if i + 1 < args.len {
		args[i + 1..]
	} else {
		[os.getenv_opt('SHELL') or { '/bin/sh' }, '-i']
	}
	os.execvp(command[0], command[1..]) or {
		common.die('chroot', "failed to run command '${command[0]}': ${err}", if err.code() == 2 {
			127
		} else {
			126
		})
	}
}
