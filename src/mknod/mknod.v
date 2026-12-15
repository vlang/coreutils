import common
import common.mknod as mknodmod
import os

const app_name = 'mknod'

// Settings for Utility: mknod
struct Settings {
mut:
	mode      u32
	mode_text string
}

fn main() {
	settings, rest := parse_args()
	if rest.len == 0 {
		common.exit_with_error_message(app_name, 'missing operand')
	}
	path := rest[0]
	if rest.len < 2 {
		common.exit_with_error_message(app_name, 'missing operand after ‘${path}’')
	}
	if rest[1] == '' {
		common.exit_with_error_message(app_name, "invalid device type ''")
	}
	kind := rest[1][0]

	mut dev := u64(0)
	mut mode := settings.mode

	// A FIFO takes no device numbers; the character and block devices do.
	if kind in [`b`, `c`, `u`] {
		if rest.len < 4 {
			common.exit_with_error_message(app_name, 'Special files require major and minor device numbers.')
		}
		if rest.len > 4 {
			common.exit_with_error_message(app_name, "extra operand '${rest[4]}'")
		}
		major := mknodmod.parse_number(rest[2]) or {
			common.exit_with_error_message(app_name, "invalid major device number '${rest[2]}'")
		}
		minor := mknodmod.parse_number(rest[3]) or {
			common.exit_with_error_message(app_name, "invalid minor device number '${rest[3]}'")
		}
		dev = mknodmod.device_number(major, minor) or {
			common.exit_with_error_message(app_name, "invalid device '${major}:${minor}'")
		}
		mode |= mknodmod.type_bits(kind)
	} else if kind == `p` {
		if rest.len > 2 {
			common.exit_with_error_message(app_name, 'extra operand ‘${rest[2]}’')
		}
		mode |= mknodmod.s_ififo
	} else {
		common.exit_with_error_message(app_name, 'invalid device type ‘${kind.ascii_str()}’')
	}

	make_node(path, mode, dev, settings.mode_text != '') or {
		eprintln('mknod: cannot create ${quoted(path)}: ${os.posix_get_error_msg(err.code())}')
		exit(1)
	}
}

fn quoted(s string) string {
	// GNU wraps the operand in single quotes and escapes any embedded
	// single quote as '\'' (close, escaped quote, reopen).
	return "'" + s.replace("'", "'\\''") + "'"
}

fn parse_args() (Settings, []string) {
	mut st := Settings{
		mode: 0o666
	}
	mut rest := []string{}

	args := os.args[1..]
	for i := 0; i < args.len; i++ {
		a := args[i]
		if a == '--help' {
			print_help()
			exit(0)
		}
		if a == '--version' {
			println('mknod (V coreutils) ${common.version}')
			exit(0)
		}
		if a == '--' {
			rest << args[i + 1..]
			break
		}
		if a.starts_with('--mode=') {
			st.mode_text = a['--mode='.len..]
			st.mode = mknodmod.parse_mode(st.mode_text)
			continue
		}
		if a.starts_with('--') && a != '--mode' {
			common.exit_with_error_message(app_name, "unrecognized option '${a}'")
		}
		if a.starts_with('-') && a.len > 1 {
			if a[1] == `m` || a == '--mode' {
				if a in ['-m', '--mode'] && i + 1 == args.len {
					common.exit_with_error_message(app_name, "option '${a}' requires an argument")
				}
				value := if a.len > 2 && a != '--mode' { a[2..] } else { args[i + 1] }
				st.mode_text = value
				st.mode = mknodmod.parse_mode(value)
				if a in ['-m', '--mode'] {
					i++
				}
				continue
			}
			common.exit_with_error_message(app_name, "invalid option -- '${a[1].ascii_str()}'")
		}
		rest << a
	}
	return st, rest
}

fn print_help() {
	println('Usage: mknod [OPTION]... NAME TYPE [MAJOR MINOR]')
	println('Create the special file NAME of the given TYPE.')
	println('')
	println('  -m, --mode=MODE   set file permissions to octal MODE (000-777)')
	println('  TYPE: p for FIFO, b for block, c or u for character device')
	println('      --help        display this help and exit')
	println('      --version     output version information and exit')
}
