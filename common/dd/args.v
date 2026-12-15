module dd

import common

pub fn parse_args(args []string) Settings {
	mut s := Settings{}
	for i := 0; i < args.len; i++ {
		a := args[i]
		if a == '--help' {
			print_help()
			exit(0)
		}
		if a == '--version' {
			println('dd (V coreutils) ${common.version}')
			exit(0)
		}
		// Every operand is of the form name=value; there are no options.
		eq := a.index('=') or {
			common.exit_with_error_message('dd', "unrecognized operand '${a}'")
		}
		name := a[..eq]
		value := a[eq + 1..]
		if name in ['if', 'of'] && value == '' {
			common.exit_with_error_message('dd', 'empty file name for ${name}')
		}
		match name {
			'if' { s.ifile = value }
			'of' { s.ofile = value }
			'bs' {
				s.bs = parse_size(value, false)
				s.bs_set = true
			}
			'ibs' { s.ibs = parse_size(value, false) }
			'obs' { s.obs = parse_size(value, false) }
			'count' {
				s.count = parse_size(value, true)
				s.count_set = true
			}
			'skip' { s.skip = parse_size(value, true) }
			'iseek' { s.skip = parse_size(value, true) }
			'seek' { s.seek = parse_size(value, true) }
			'status' {
				match value {
					'none' { s.status = .none }
					'noxfer' { s.status = .noxfer }
					else {
						common.exit_with_error_message('dd', "invalid status flag: '${value}'")
					}
				}
			}
			'conv' {
				for c in value.split(',') {
					if !is_known_conv(c) {
						common.exit_with_error_message('dd', "invalid conversion: '${c}'")
					}
					s.conv << c
				}
			}
			'iflag' {
				for c in value.split(',') {
					if !is_known_iflag(c) {
						common.exit_with_error_message('dd', "invalid input flag: '${c}'")
					}
					s.iflag << c
				}
			}
			'oflag' {
				for c in value.split(',') {
					if !is_known_oflag(c) {
						common.exit_with_error_message('dd', "invalid output flag: '${c}'")
					}
					s.oflag << c
				}
			}
			else {
				common.exit_with_error_message('dd', "unrecognized operand '${name}'")
			}
		}
	}
	if s.bs_set {
		s.ibs = s.bs
		s.obs = s.bs
	}
	if s.conv_has('lcase') && s.conv_has('ucase') {
		common.exit_with_error_message('dd', 'cannot combine lcase and ucase')
	}
	if s.conv_has('excl') && s.conv_has('nocreat') {
		common.exit_with_error_message('dd', 'cannot combine excl and nocreat')
	}
	return s
}

fn is_known_conv(c string) bool {
	return c in ['notrunc', 'sync', 'swab', 'excl', 'nocreat', 'lcase', 'ucase']
}

fn is_known_iflag(c string) bool {
	return c in ['count_bytes', 'skip_bytes']
}

fn is_known_oflag(c string) bool {
	return c == 'seek_bytes'
}

fn parse_size(v string, allow_zero bool) u64 {
	mut i := 0
	mut n := u64(0)
	for i < v.len && v[i].is_digit() {
		digit := u64(v[i] - `0`)
		if n > (max_u64 - digit) / 10 {
			common.exit_with_error_message('dd', "invalid number: '${v}'")
		}
		n = n * 10 + digit
		i++
	}
	if i == 0 {
		n = 1
	}
	suffix := v[i..]
	mut mult := u64(1)
	match suffix {
		'', 'c' {}
		'w' { mult = 2 }
		'b' { mult = 512 }
		else {
			power := 'KMGTPE'.index(suffix[..1].to_upper()) or {
				common.exit_with_error_message('dd', "invalid number: '${v}'")
			}
			if suffix[1..] !in ['', 'B', 'iB'] {
				common.exit_with_error_message('dd', "invalid number: '${v}'")
			}
			for _ in 0 .. power + 1 {
				mult *= if suffix[1..] == 'B' { 1000 } else { 1024 }
			}
		}
	}
	if v == '' || n > max_u64 / mult || (!allow_zero && (n == 0 || n * mult > 64 * 1024 * 1024)) {
		common.exit_with_error_message('dd', "invalid number: '${v}'")
	}
	return n * mult
}

fn print_help() {
	println('Usage: dd [OPERAND]...')
	println('Copy a file, converting and formatting according to the operands.')
	println('')
	println('  bs=BYTES        read and write up to BYTES bytes at a time (default: 512)')
	println('                  maximum block size for bs, ibs and obs is 64 MiB')
	println('  conv=CONVS      notrunc,sync,swab,excl,nocreat,lcase,ucase')
	println('  count=N         copy only N input blocks')
	println('  ibs=BYTES       read up to BYTES bytes at a time (default: 512)')
	println('  if=FILE         read from FILE instead of the standard input')
	println('  iflag=FLAGS     count_bytes,skip_bytes')
	println('  obs=BYTES       write BYTES bytes at a time (default: 512)')
	println('  of=FILE         write to FILE instead of the standard output')
	println('  oflag=FLAGS     seek_bytes')
	println('  seek=N          skip N obs-sized blocks at the start of the output')
	println('  skip=N          skip N ibs-sized blocks at the start of the input')
	println('  status=LEVEL    the LEVEL of information to print to the standard error')
	println('      --help        display this help and exit')
	println('      --version     output version information and exit')
}
