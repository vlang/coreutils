module main

import arch
import hostid
import logname
import pwd
import os
import true as true_tool
import tty
import yes
import whoami

// multicall is the busybox-style binary: one executable that contains several
// tools and dispatches to the one named on the command line.
//
// Dispatch by argv[0] for symlinks and hardlinks, or by the first argument
// when called directly as multicall.
const tools = {
	'arch':    arch.run
	'hostid':  hostid.run
	'logname': logname.run
	'pwd':     pwd.run
	'true':    true_tool.run
	'tty':     tty.run
	'whoami':  whoami.run
	'yes':     yes.run
}

fn main() {
	args := os.args
	// argv[0] is the path this binary was invoked as; its last component is
	// the name to dispatch on when the binary is linked or symlinked per tool.
	// On Windows that component carries the extension, so a copy named pwd.exe
	// has to be matched as `pwd` or the per-tool names never hit.
	invoked := os.base(args[0])
	invoked_name := if invoked.to_lower().ends_with('.exe') {
		invoked[..invoked.len - 4]
	} else {
		invoked
	}

	mut name := ''
	mut rest := []string{}
	if invoked_name in tools {
		name = invoked_name
		rest = args[1..]
	} else if args.len > 1 {
		name = args[1]
		rest = args[2..]
	}

	run := tools[name] or {
		if name == '' {
			eprintln('${invoked}: no tool given, and ${invoked} is not itself a tool')
		} else {
			eprintln('${invoked}: unknown tool ${name}')
		}
		eprintln('available: ' + sorted_names())
		exit(1)
	}
	exit(run(prepend(name, rest)))
}

// The tool's own argument parsing expects argv[0] to be the first element,
// because common.flag_parser treats it as the program name. Rebuild that shape
// so the flag parser sees what it would see when run as its own binary.
fn prepend(argv0 string, rest []string) []string {
	mut a := [argv0]
	a << rest
	return a
}

fn sorted_names() string {
	mut names := []string{}
	for k, _ in tools {
		names << k
	}
	names.sort()
	return names.join(', ')
}
