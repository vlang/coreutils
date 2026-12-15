module mknod

import common
import strconv

pub const s_ififo = u32(0o010000)
pub const s_ifblk = u32(0o060000)
pub const s_ifchr = u32(0o020000)

pub fn type_bits(kind u8) u32 {
	return match kind {
		`b` { s_ifblk }
		`c`, `u` { s_ifchr }
		else { u32(0) }
	}
}

pub fn parse_number(s string) !u32 {
	if s.starts_with('0x') || s.starts_with('0X') {
		return u32(strconv.parse_uint(s[2..], 16, 32)!)
	}
	return u32(strconv.parse_uint(s, if s.starts_with('0') { 8 } else { 10 }, 32)!)
}

pub fn parse_mode(s string) u32 {
	return u32(strconv.parse_uint(s, 8, 9) or {
		common.exit_with_error_message('mknod', "invalid mode '${s}'")
	})
}
