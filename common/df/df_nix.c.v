module df

import os

// inodes_supported is true on POSIX: statvfs reports a per-file-system inode
// count.
pub const inodes_supported = true

#include <sys/statvfs.h>
#include <unistd.h>

#define df_statvfs statvfs
struct C.df_statvfs {
	f_blocks u64
	f_bavail u64
	f_bfree  u64
	f_frsize u64
	f_bsize  u64
	f_files  u64
	f_ffree  u64
}

fn C.df_statvfs(&char, &C.df_statvfs) int
fn C.sync()

fn sync_filesystems() {
	C.sync()
}

fn read_usage(mut m MountInfo, inodes bool) ! {
	mut st := C.df_statvfs{}
	if C.df_statvfs(&char(m.mounted.str), &st) != 0 {
		return error("cannot read file system information for '${m.mounted}'")
	}
	if inodes {
		m.total_bytes = st.f_files
		m.used_bytes = st.f_files - st.f_ffree
		m.free_bytes = st.f_ffree
	} else {
		unit := if st.f_frsize != 0 { st.f_frsize } else { st.f_bsize }
		m.total_bytes = st.f_blocks * unit
		m.used_bytes = (st.f_blocks - st.f_bfree) * unit
		m.free_bytes = st.f_bavail * unit
	}
}

fn platform_mounts() []MountInfo {
	$if macos {
		return mac_mounts()
	}

	content := os.read_file('/proc/mounts') or { return []MountInfo{} }
	mut out := []MountInfo{}

	for line in content.split_into_lines() {
		if line == '' || line.starts_with('#') {
			continue
		}
		// The kernel escapes any space, tab, newline or backslash in the
		// device, mount point and type fields as an octal escape, so the
		// line can be split on whitespace unconditionally.
		fields := line.split(' ')
		if fields.len < 3 {
			continue
		}
		device := unescape_mount_field(fields[0])
		mounted := unescape_mount_field(fields[1])
		fstype := unescape_mount_field(fields[2])

		out << MountInfo{
			device:  device
			mounted: mounted
			fstype:  fstype
		}
	}
	return out
}

// unescape_mount_field decodes the octal escapes the kernel writes for the
// four characters that cannot appear literally in /proc/mounts.
fn unescape_mount_field(s string) string {
	if !s.contains('\\') {
		return s
	}
	mut out := []u8{}
	mut i := 0
	for i < s.len {
		c := s[i]
		if c == `\\` && i + 3 < s.len && s[i + 1] >= `0` && s[i + 1] <= `7`
			&& s[i + 2] >= `0` && s[i + 2] <= `7` && s[i + 3] >= `0` && s[i + 3] <= `7` {
			val := (int(s[i + 1]) - int(`0`)) * 64 + (int(s[i + 2]) - int(`0`)) * 8 +
				(int(s[i + 3]) - int(`0`))
			out << u8(val)
			i += 4
		} else {
			out << c
			i++
		}
	}
	return out.bytestr()
}
