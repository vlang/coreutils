module df

#include <sys/param.h>
#include <sys/mount.h>

struct C.statfs {
	f_mntfromname [1024]char
	f_mntonname   [1024]char
	f_fstypename  [16]char
}

fn C.getmntinfo(&&C.statfs, int) int
fn C.statfs(&char, &C.statfs) int

fn mount_info(m &C.statfs) MountInfo {
	unsafe {
		return MountInfo{
			device:  cstring_to_vstring(&m.f_mntfromname[0])
			mounted: cstring_to_vstring(&m.f_mntonname[0])
			fstype:  cstring_to_vstring(&m.f_fstypename[0])
		}
	}
}

fn mac_mounts() []MountInfo {
	mut table := &C.statfs(unsafe { nil })
	count := C.getmntinfo(&table, C.MNT_NOWAIT)
	mut result := []MountInfo{}
	for i in 0 .. count {
		result << mount_info(unsafe { &table[i] })
	}
	return result
}

// APFS firmlinks can put a path on a different volume than its prefix suggests.
fn mac_mount(path string) !MountInfo {
	mut m := C.statfs{}
	if C.statfs(&char(path.str), &m) != 0 {
		return error("cannot stat '${path}'")
	}
	return mount_info(&m)
}
