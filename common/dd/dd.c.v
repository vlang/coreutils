module dd

import os

#include <fcntl.h>

$if windows {
	#include <io.h>
} $else {
	#include <unistd.h>
}

fn C.open(&char, i32, ...int) i32
fn C.close(i32) i32
fn C.read(int, voidptr, uint) int
fn C.write(int, voidptr, uint) int
fn C.lseek(int, i64, int) i64
fn C.ftruncate(i32, u64) i32
fn C._lseeki64(int, i64, int) i64
fn C._chsize_s(i32, u64) i32
fn C._setmode(int, int) int

fn open_file(name string, flags int, default_fd int) !int {
	mut mode := flags
	$if windows {
		mode |= C.O_BINARY
	}
	if name == '' || name == '-' {
		$if windows {
			if C._setmode(default_fd, C.O_BINARY) < 0 {
				return os.error_posix()
			}
		}
		return default_fd
	}
	fd := C.open(name.str, mode, 0o666)
	if fd < 0 {
		return error("failed to open '${name}': ${os.error_posix().msg()}")
	}
	return fd
}

fn output_file(s Settings, offset u64) !int {
	mut flags := C.O_WRONLY
	if !s.conv_has('nocreat') {
		flags |= C.O_CREAT
	}
	if s.conv_has('excl') {
		flags |= C.O_EXCL
	}
	if offset == 0 && !s.conv_has('notrunc') {
		flags |= C.O_TRUNC
	}
	fd := open_file(s.ofile, flags, 1)!
	if offset != 0 {
		position_output(fd, offset, s.ofile !in ['', '-'] && !s.conv_has('notrunc')) or {
			C.close(fd)
			return err
		}
	}
	return fd
}

fn position_output(fd int, offset u64, truncate bool) ! {
	$if windows {
		if C._lseeki64(fd, i64(offset), C.SEEK_SET) < 0 {
			return os.error_posix()
		}
		if truncate && C._chsize_s(fd, offset) != 0 {
			return error('cannot truncate output')
		}
	} $else {
		if C.lseek(fd, i64(offset), C.SEEK_SET) < 0 {
			return os.error_posix()
		}
		if truncate && C.ftruncate(fd, offset) < 0 {
			return os.error_posix()
		}
	}
}

fn read_block(fd int, mut data []u8, size int) !int {
	n := C.read(fd, data.data, uint(size))
	if n < 0 {
		return error('read failed: ${os.error_posix().msg()}')
	}
	return int(n)
}

fn write_block(fd int, data []u8) ! {
	mut pos := 0
	for pos < data.len {
		remaining := data[pos..]
		n := C.write(fd, remaining.data, uint(remaining.len))
		if n <= 0 {
			return error('write failed: ${os.error_posix().msg()}')
		}
		pos += int(n)
	}
}

fn transfer(s Settings, skip u64, seek u64) !Report {
	input := open_file(s.ifile, C.O_RDONLY, 0)!
	defer { C.close(input) }
	output := output_file(s, seek)!
	report := copy_blocks(s, input, output, skip) or {
		C.close(output)
		return err
	}
	if C.close(output) != 0 {
		return error('closing output: ${os.error_posix().msg()}')
	}
	return report
}
