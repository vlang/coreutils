module main

import os
import strconv

#include <termios.h>
#include <sys/ioctl.h>
#include <unistd.h>

// Refer directly to the platform's struct so libc supplies the field offsets
// and widths, including the number and order of control characters.
struct C.termios {
mut:
	c_iflag u64
	c_oflag u64
	c_cflag u64
	c_lflag u64
	c_cc    [C.NCCS]u8
	c_line  u8
}

struct C.winsize {
	ws_row u16
	ws_col u16
}

fn C.tcgetattr(int, &C.termios) int
fn C.tcsetattr(int, int, &C.termios) int
fn C.cfgetospeed(&C.termios) u64
fn C.ioctl(int, u64, ...voidptr) int

fn window_size(fd int) ?(int, int) {
	mut ws := C.winsize{}
	if C.ioctl(fd, C.TIOCGWINSZ, &ws) != 0 { return none }
	return int(ws.ws_row), int(ws.ws_col)
}

// Words of the termios struct that a mode's bit lives in.
enum Word {
	iflag
	oflag
	cflag
	lflag
}

struct Mode {
	name string
	word Word
	bit  u64
}

// The order of each block is the order GNU prints in -a, so this table is a
// render order and not merely a lookup table.
const modes = host_modes()

fn host_modes() []Mode {
	mut result := [
		// Input
		Mode{'ignbrk', .iflag, u64(C.IGNBRK)},
		Mode{'brkint', .iflag, u64(C.BRKINT)},
		Mode{'ignpar', .iflag, u64(C.IGNPAR)},
		Mode{'parmrk', .iflag, u64(C.PARMRK)},
		Mode{'inpck', .iflag, u64(C.INPCK)},
		Mode{'istrip', .iflag, u64(C.ISTRIP)},
		Mode{'inlcr', .iflag, u64(C.INLCR)},
		Mode{'igncr', .iflag, u64(C.IGNCR)},
		Mode{'icrnl', .iflag, u64(C.ICRNL)},
		Mode{'ixon', .iflag, u64(C.IXON)},
		Mode{'ixoff', .iflag, u64(C.IXOFF)},
		Mode{'ixany', .iflag, u64(C.IXANY)},
		Mode{'imaxbel', .iflag, u64(C.IMAXBEL)},
		Mode{'iutf8', .iflag, u64(C.IUTF8)},
		// Output
		Mode{'opost', .oflag, u64(C.OPOST)},
		Mode{'ocrnl', .oflag, u64(C.OCRNL)},
		Mode{'onlcr', .oflag, u64(C.ONLCR)},
		Mode{'onocr', .oflag, u64(C.ONOCR)},
		Mode{'onlret', .oflag, u64(C.ONLRET)},
		Mode{'ofill', .oflag, u64(C.OFILL)},
		Mode{'ofdel', .oflag, u64(C.OFDEL)},
		Mode{'parenb', .cflag, u64(C.PARENB)},
		Mode{'parodd', .cflag, u64(C.PARODD)},
		Mode{'cs8', .cflag, u64(C.CS8)},
		Mode{'hupcl', .cflag, u64(C.HUPCL)},
		Mode{'cstopb', .cflag, u64(C.CSTOPB)},
		Mode{'cread', .cflag, u64(C.CREAD)},
		Mode{'clocal', .cflag, u64(C.CLOCAL)},
		Mode{'crtscts', .cflag, u64(C.CRTSCTS)},
		// Local. IEXTEN and EXTPROC are distinct bits, so both can be listed.
		Mode{'isig', .lflag, u64(C.ISIG)},
		Mode{'icanon', .lflag, u64(C.ICANON)},
		Mode{'iexten', .lflag, u64(C.IEXTEN)},
		Mode{'echo', .lflag, u64(C.ECHO)},
		Mode{'echoe', .lflag, u64(C.ECHOE)},
		Mode{'echok', .lflag, u64(C.ECHOK)},
		Mode{'echonl', .lflag, u64(C.ECHONL)},
		Mode{'noflsh', .lflag, u64(C.NOFLSH)},
		Mode{'tostop', .lflag, u64(C.TOSTOP)},
		Mode{'echoprt', .lflag, u64(C.ECHOPRT)},
		Mode{'echoctl', .lflag, u64(C.ECHOCTL)},
		Mode{'echoke', .lflag, u64(C.ECHOKE)},
		Mode{'flusho', .lflag, u64(C.FLUSHO)},
		Mode{'extproc', .lflag, u64(C.EXTPROC)},
	]

	$if linux {
		result << [Mode{'iuclc', .iflag, u64(C.IUCLC)}, Mode{'olcuc', .oflag, u64(C.OLCUC)},
			Mode{'cmspar', .cflag, u64(C.CMSPAR)}, Mode{'xcase', .lflag, u64(C.XCASE)}]
	}
	return result
}

// The output delay bits, which GNU prints by their zero state (nl0, cr0, ...)
// because that is the default. They come last and only when clear.
const oflag_delay_bits = [
	Mode{'nl0', .oflag, u64(C.NLDLY)},
	Mode{'cr0', .oflag, u64(C.CRDLY)},
	Mode{'tab0', .oflag, u64(C.TABDLY)},
	Mode{'bs0', .oflag, u64(C.BSDLY)},
	Mode{'vt0', .oflag, u64(C.VTDLY)},
	Mode{'ff0', .oflag, u64(C.FFDLY)},
]

fn word_value(t &C.termios, w Word) u64 {
	return match w {
		.iflag { u64(t.c_iflag) }
		.oflag { u64(t.c_oflag) }
		.cflag { u64(t.c_cflag) }
		.lflag { u64(t.c_lflag) }
	}
}

fn set_word(mut t C.termios, w Word, v u64) {
	match w {
		.iflag { t.c_iflag = v }
		.oflag { t.c_oflag = v }
		.cflag { t.c_cflag = v }
		.lflag { t.c_lflag = v }
	}
}

fn lookup_mode(name string) ?Mode {
	for m in modes {
		if m.name == name {
			return m
		}
	}
	return none
}

fn apply_mode(mut t C.termios, m Mode, on bool) {
	v := word_value(&t, m.word)
	if on {
		set_word(mut t, m.word, v | m.bit)
	} else {
		set_word(mut t, m.word, v & ~m.bit)
	}
}

// char_repr renders a control character: ^X for a control code, <undef> for
// the platform value that means "not set".
fn char_repr(c u8) string {
	if c == u8(C._POSIX_VDISABLE) {
		return '<undef>'
	}
	if c < 32 {
		return '^${u8(c + 64).ascii_str()}'
	}
	if c == 127 {
		return '^?'
	}
	return c.ascii_str()
}

// flags_lines renders one word's modes wrapped the way GNU does: rows of at
// most 79 characters, breaking before the entry that would not fit. Measured
// against `stty -a` in a pty, not taken from the manual.
fn flags_lines(t &C.termios, w Word) []string {
	mut parts := []string{}
	for m in modes {
		if m.word != w {
			continue
		}
		if m.name == 'cs8' {
			for i, bits in [u64(C.CS5), u64(C.CS6), u64(C.CS7), u64(C.CS8)] {
				if word_value(t, w) & u64(C.CSIZE) == bits { parts << 'cs${i + 5}' }
			}
			continue
		}
		if word_value(t, w) & m.bit == m.bit {
			parts << '${m.name}'
		} else {
			parts << '-${m.name}'
		}
	}
	if w == .oflag {
		for b in oflag_delay_bits {
			if word_value(t, w) & b.bit == 0 {
				parts << b.name
			}
		}
	}
	mut lines := []string{}
	mut line := []string{}
	mut width := 0
	for p in parts {
		need := if line.len == 0 { p.len } else { p.len + 1 }
		if line.len > 0 && width + need > 79 {
			lines << line.join(' ')
			line = []string{}
			width = 0
		}
		line << p
		width += need
	}
	if line.len > 0 {
		lines << line.join(' ')
	}
	return lines
}

fn speed(t &C.termios) string {
	rate := u64(C.cfgetospeed(t))
	$if linux {
		codes := [u64(C.B0), u64(C.B50), u64(C.B75), u64(C.B110), u64(C.B134), u64(C.B150),
			u64(C.B200), u64(C.B300), u64(C.B600), u64(C.B1200), u64(C.B1800), u64(C.B2400),
			u64(C.B4800), u64(C.B9600), u64(C.B19200), u64(C.B38400), u64(C.B57600), u64(C.B115200),
			u64(C.B230400), u64(C.B460800), u64(C.B500000), u64(C.B576000), u64(C.B921600),
			u64(C.B1000000), u64(C.B1152000), u64(C.B1500000), u64(C.B2000000), u64(C.B2500000),
			u64(C.B3000000), u64(C.B3500000), u64(C.B4000000)]
		rates := [0, 50, 75, 110, 134, 150, 200, 300, 600, 1200, 1800, 2400, 4800, 9600, 19200,
			38400, 57600, 115200, 230400, 460800, 500000, 576000, 921600, 1000000, 1152000, 1500000,
			2000000, 2500000, 3000000, 3500000, 4000000]
		idx := codes.index(rate)
		if idx < 0 { return 'unknown' }
		return rates[idx].str()
	}
	return rate.str()
}

fn print_all(fd int, t &C.termios) {
	mut summary := 'speed ${speed(t)} baud;'
	if rows, cols := window_size(fd) { summary += ' rows ${rows}; columns ${cols};' }
	$if linux {
		summary += ' line = ${t.c_line};'
	}
	println(summary)
	println('intr = ${char_repr(t.c_cc[C.VINTR])}; quit = ${char_repr(t.c_cc[C.VQUIT])}; erase = ${char_repr(t.c_cc[C.VERASE])}; kill = ${char_repr(t.c_cc[C.VKILL])}; eof = ${char_repr(t.c_cc[C.VEOF])}; eol = ${char_repr(t.c_cc[C.VEOL])};')
	mut second := 'eol2 = ${char_repr(t.c_cc[C.VEOL2])};'
	$if linux {
		second += ' swtch = ${char_repr(t.c_cc[C.VSWTC])};'
	}
	println('${second} start = ${char_repr(t.c_cc[C.VSTART])}; stop = ${char_repr(t.c_cc[C.VSTOP])}; susp = ${char_repr(t.c_cc[C.VSUSP])}; rprnt = ${char_repr(t.c_cc[C.VREPRINT])};')
	println('werase = ${char_repr(t.c_cc[C.VWERASE])}; lnext = ${char_repr(t.c_cc[C.VLNEXT])}; discard = ${char_repr(t.c_cc[C.VDISCARD])}; min = ${t.c_cc[C.VMIN]}; time = ${t.c_cc[C.VTIME]};')
	for w in [Word.cflag, .iflag, .oflag, .lflag] {
		for l in flags_lines(t, w) { println(l) }
	}
}

fn save(t &C.termios) string {
	mut fields := []string{}
	for w in [Word.iflag, .oflag, .cflag, .lflag] { fields << word_value(t, w).hex() }
	for i in 0 .. int(C.NCCS) { fields << u64(t.c_cc[i]).hex() }
	return fields.join(':')
}

fn restore(mut t C.termios, state string) ! {
	fields := state.split(':')
	if fields.len != 4 + int(C.NCCS) { return error('invalid saved terminal state') }
	for i, field in fields {
		bits := if i < 4 { int(sizeof(t.c_iflag)) * 8 } else { 8 }
		value := strconv.parse_uint(field, 16, bits)!
		if i < 4 {
			set_word(mut t, [Word.iflag, .oflag, .cflag, .lflag][i], value)
		} else {
			t.c_cc[i - 4] = u8(value)
		}
	}
}

// Preserve baud rates, character size, parity and hardware flow control.
fn apply_sane(mut t C.termios) {
	for m in modes {
		if m.word == .cflag && m.name != 'cread' { continue }
		if m.name in ['iutf8', 'extproc'] { continue }
		apply_mode(mut t, m, m.name in ['brkint', 'icrnl', 'ixon', 'imaxbel', 'opost', 'onlcr',
			'cread', 'isig', 'icanon', 'iexten', 'echo', 'echoe', 'echok', 'echoctl', 'echoke'])
	}
	for b in oflag_delay_bits { apply_mode(mut t, b, false) }
	t.c_cc[C.VINTR] = 3
	t.c_cc[C.VQUIT] = 28
	t.c_cc[C.VERASE] = 127
	t.c_cc[C.VKILL] = 21
	t.c_cc[C.VEOF] = 4
	t.c_cc[C.VEOL] = u8(C._POSIX_VDISABLE)
	t.c_cc[C.VEOL2] = u8(C._POSIX_VDISABLE)
	t.c_cc[C.VSTART] = 17
	t.c_cc[C.VSTOP] = 19
	t.c_cc[C.VSUSP] = 26
	t.c_cc[C.VREPRINT] = 18
	t.c_cc[C.VWERASE] = 23
	t.c_cc[C.VLNEXT] = 22
	t.c_cc[C.VDISCARD] = 15
	t.c_cc[C.VMIN] = 1
	t.c_cc[C.VTIME] = 0
}

fn run_stty(args []string) {
	mut fd := int(os.stdin().fd)
	mut device := 'standard input'
	mut settings := []string{}
	for i := 0; i < args.len; i++ {
		a := args[i]
		if a in ['-F', '--file'] || a.starts_with('--file=') || a.starts_with('-F') {
			if fd != int(os.stdin().fd) { die_stty('only one device may be specified', 1) }
			if a in ['-F', '--file'] {
				i++
				if i >= args.len { die_stty('missing device name', 1) }
				device = args[i]
			} else if a.starts_with('-F') {
				device = a[2..]
			} else {
				device = a['--file='.len..]
			}
			f := os.open(device) or { die_stty(err.msg(), 1) }
			fd = int(f.fd)
		} else {
			settings << a
		}
	}
	mut attrs := C.termios{}
	if C.tcgetattr(fd, &attrs) != 0 {
		die_stty('${quote_device(device)}: Inappropriate ioctl for device', 1)
	}
	if settings.len == 0 || settings == ['-a'] || settings == ['--all'] {
		print_all(fd, &attrs)
		return
	}
	if settings == ['-g'] || settings == ['--save'] {
		println(save(&attrs))
		return
	}
	mut changed := false
	for a in settings {
		if a == 'size' {
			rows, cols := window_size(fd) or { die_stty('${quote_device(device)}: cannot read window size', 1) }
			println('${rows} ${cols}')
			continue
		}
		if a == 'speed' {
			println(speed(&attrs))
			continue
		}
		changed = true
		if a == 'sane' {
			apply_sane(mut attrs)
			continue
		}
		if a.contains(':') {
			restore(mut attrs, a) or { die_stty(err.msg(), 1) }
			continue
		}
		on := !a.starts_with('-')
		name := if on { a } else { a[1..] }
		if m := lookup_mode(name) {
			if !on && name == 'cs8' { die_stty('invalid character size', 1) }
			apply_mode(mut attrs, m, on)
			continue
		}
		die_stty("invalid argument '${a}'", 1)
	}
	if changed && C.tcsetattr(fd, C.TCSADRAIN, &attrs) != 0 {
		die_stty('${quote_device(device)}: failed to set terminal attributes', 1)
	}
}
