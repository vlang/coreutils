module stdbuf

import common

const app = common.CoreutilInfo{ name: 'stdbuf' }

@[noreturn]
pub fn usage_error(message string) {
	app.quit(message: message, return_code: 125, show_help_advice: true)
}

// Which stream an -i, -o or -e option applies to.
pub enum Stream {
	input
	output
	error
}

// How a stream is buffered.
pub enum Mode {
	unbuffered // 0
	line       // L
	bytes      // an explicit size
}

pub struct Settings {
pub mut:
	// One mode per stream, in the order the options were given.
	modes   []StreamMode
	command []string
}

pub struct StreamMode {
pub:
	stream Stream
	mode   Mode
	size   u64
}

pub fn parse_args(args []string) Settings {
	mut s := Settings{}
	mut command := []string{}

	for i := 0; i < args.len; i++ {
		a := args[i]
		if a == '--help' {
			print_help()
			exit(0)
		}
		if a == '--version' {
			println('stdbuf (V coreutils) ${common.version}')
			exit(0)
		}
		if a == '--' {
			command = args[i + 1..].clone()
			break
		}
		if !a.starts_with('-') || a == '-' {
			// The first non-option operand starts the command.
			command = args[i..].clone()
			break
		}

		mut opt := a
		if a.starts_with('--') {
			name := a.all_before('=')
			short := match name {
				'--input' { '-i' }
				'--output' { '-o' }
				'--error' { '-e' }
				else { usage_error("unrecognized option '${a}'") }
			}
			if a == name + '=' { usage_error('missing mode for ${name}') }
			opt = short + if a.contains('=') { a.all_after('=') } else { '' }
		}
		stream := match opt[1] {
			`i` { Stream.input }
			`o` { Stream.output }
			`e` { Stream.error }
			else { usage_error("invalid option -- '${opt[1].ascii_str()}'") }
		}
		value := if opt.len > 2 {
			opt[2..]
		} else {
			i++
			if i >= args.len {
				usage_error("option requires an argument -- '${opt[1].ascii_str()}'")
			}
			args[i]
		}
		mode, size := parse_mode(value)
		if stream == .input && mode == .line { usage_error('line buffering stdin is meaningless') }
		s.modes << StreamMode{ stream: stream, mode: mode, size: size }
	}
	s.command = command
	return s
}

fn parse_mode(v string) (Mode, u64) {
	if v == 'L' { return Mode.line, 0 }
	mut digits := v
	mut mult := u64(1)
	if v.len > 0 {
		mult = match v[v.len - 1] {
			`k`, `K` { u64(1024) }
			`m`, `M` { u64(1024 * 1024) }
			`g`, `G` { u64(1024 * 1024 * 1024) }
			else { u64(1) }
		}
		if mult != 1 { digits = v[..v.len - 1] }
	}
	if digits.len == 0 { usage_error("invalid mode '${v}'") }
	mut n := u64(0)
	for c in digits {
		if c < `0` || c > `9` { usage_error("invalid mode '${v}'") }
		d := u64(c - `0`)
		if n > (max_u64 / mult - d) / 10 { usage_error("mode '${v}' is too large") }
		n = n * 10 + d
	}
	if n == 0 { return Mode.unbuffered, 0 }
	return Mode.bytes, n * mult
}

fn print_help() {
	println('Usage: stdbuf OPTION... COMMAND')
	println('Run COMMAND, with modified buffering operations for its standard streams.')
	println('')
	println('  -i, --input=MODE   adjust standard input stream buffering')
	println('  -o, --output=MODE  adjust standard output stream buffering')
	println('  -e, --error=MODE   adjust standard error stream buffering')
	println('      --help     display this help and exit')
	println('      --version  output version information and exit')
	println('')
	println("MODE 'L' line buffers output or error streams.")
	println("If MODE is '0' the corresponding stream will be unbuffered.")
	println('Otherwise MODE is a number which may be followed by K, M or G (powers of 1024).')
	println('Requires a dynamically linked command using standard C streams.')
	println('Static or system-protected commands may ignore buffering settings.')
}
