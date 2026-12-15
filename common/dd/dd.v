module dd

pub enum StatusMode {
	full
	noxfer
	none
}

pub struct Settings {
pub mut:
	ifile     string
	ofile     string
	bs        u64 = 512
	ibs       u64 = 512
	obs       u64 = 512
	bs_set    bool
	count     u64
	count_set bool
	skip      u64
	seek      u64
	status    StatusMode = .full
	conv      []string
	iflag     []string
	oflag     []string
}

// conv reports whether the given conversion was requested.
pub fn (s &Settings) conv_has(name string) bool {
	return name in s.conv
}

pub fn (s &Settings) iflag_has(name string) bool {
	return name in s.iflag
}

pub fn (s &Settings) oflag_has(name string) bool {
	return name in s.oflag
}

pub struct Report {
pub mut:
	records_in  u64
	partial_in  u64
	records_out u64
	partial_out u64
	bytes       u64
}

fn offset(count u64, size u64, bytes bool) !u64 {
	unit := if bytes { u64(1) } else { size }
	if count > u64(max_i64) / unit {
		return error('offset out of range')
	}
	return count * unit
}

pub fn run(s Settings) !Report {
	skip := offset(s.skip, s.ibs, s.iflag_has('skip_bytes'))!
	seek := offset(s.seek, s.obs, s.oflag_has('seek_bytes'))!
	return transfer(s, skip, seek)
}

struct Writer {
	fd   int
	size int
mut:
	buf    []u8
	report Report
}

fn (mut w Writer) flush() ! {
	if w.buf.len == 0 { return }
	write_block(w.fd, w.buf)!
	if w.buf.len == w.size {
		w.report.records_out++
	} else {
		w.report.partial_out++
	}
	w.report.bytes += u64(w.buf.len)
	w.buf.clear()
}

fn (mut w Writer) put(c u8) ! {
	w.buf << c
	if w.buf.len == w.size {
		w.flush()!
	}
}

fn copy_blocks(s Settings, input int, output int, skip u64) !Report {
	mut w := Writer{ fd: output, size: int(s.obs), buf: []u8{cap: int(s.obs)} }
	mut block := []u8{len: int(s.ibs)}
	mut discard := skip
	for discard > 0 {
		size := if discard < s.ibs { int(discard) } else { block.len }
		n := read_block(input, mut block, size)!
		if n == 0 { return w.report }
		discard -= u64(n)
	}
	byte_count := s.iflag_has('count_bytes')
	sync := s.conv_has('sync')
	upper := s.conv_has('ucase')
	lower := s.conv_has('lcase')
	swab := s.conv_has('swab')
	mut pending := -1
	mut left := s.count
	for !s.count_set || left > 0 {
		size := if s.count_set && byte_count && left < s.ibs { int(left) } else { block.len }
		n := read_block(input, mut block, size)!
		if n == 0 { break }
		if s.count_set {
			left -= if byte_count { u64(n) } else { u64(1) }
		}
		if n == block.len {
			w.report.records_in++
		} else {
			w.report.partial_in++
		}
		end := if sync { block.len } else { n }
		for i in 0 .. end {
			mut c := if i < n { block[i] } else { u8(0) }
			if upper && c >= `a` && c <= `z` {
				c -= 32
			} else if lower && c >= `A` && c <= `Z` {
				c += 32
			}
			// Pair adjacent bytes even when split across input blocks.
			if swab {
				if pending < 0 {
					pending = int(c)
					continue
				}
				w.put(c)!
				c = u8(pending)
				pending = -1
			}
			w.put(c)!
		}
		if s.bs_set && !swab && !upper && !lower {
			w.flush()!
		}
	}
	if pending >= 0 { w.put(u8(pending))! }
	w.flush()!
	return w.report
}
