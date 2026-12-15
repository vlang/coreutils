import common.mknod as mknodmod
import common.testing
import os

fn test_device_numbers() {
	assert mknodmod.parse_number('0x100')! == 256
	assert mknodmod.parse_number('010')! == 8
	for bad in ['', '-1', '4x', '08', '4294967296'] {
		if _ := mknodmod.parse_number(bad) {
			assert false, bad
		}
	}
	assert mknodmod.device_number(1, 256)? != mknodmod.device_number(1, 0)?
}

fn test_cli() {
	bin := testing.prepare_executable('mknod')
	path := os.join_path(testing.temp_folder, 'pipe')
	for args in [['-m'], ['--mode'], [path, ''], [path, 'p', '0'], [path, 'c', 'a', '0'],
		[path, 'b', '1', '1', '2'], ['-m10000', path, 'p'], ['-Z', path, 'p']] {
		mut cmd := [bin]
		cmd << args
		assert os.exec(cmd).exit_code == 1, args.str()
		assert !os.exists(path)
	}
	res := os.exec([bin, path + '/missing', 'p'])
	assert res.exit_code == 1
	assert !res.output.contains('Operation not permitted')
	assert os.exec(['sh', '-c', 'umask 077; exec "$@"', 'sh', bin, '-m', '666', path, 'p']).exit_code == 0
	st := os.stat(path)!
	assert st.mode & 0o177777 == 0o010666
	assert os.exec([bin, path, 'p']).exit_code == 1
}
