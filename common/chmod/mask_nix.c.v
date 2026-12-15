module chmod

#include <sys/stat.h>

fn C.umask(mode u32) u32

fn read_umask() u32 {
	mask := C.umask(0)
	C.umask(mask)
	return mask
}
