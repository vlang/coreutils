module mknod

#include <sys/types.h>
#include <sys/stat.h>

$if linux {
	#include <sys/sysmacros.h>
}

fn C.makedev(maj u32, min u32) u64
fn C.major(dev u64) u32
fn C.minor(dev u64) u32

pub fn device_number(maj u32, min u32) ?u64 {
	dev := C.makedev(maj, min)
	if C.major(dev) != maj || C.minor(dev) != min {
		return none
	}
	return dev
}
