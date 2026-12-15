import common.testing
import os

fn test_cli() {
	bin := testing.prepare_executable('install')
	dir := os.join_path(testing.temp_folder, 'dir')
	src := os.join_path(testing.temp_folder, 'source')
	dest := os.join_path(dir, 'target')
	os.write_file(src, 'new')!
	os.utime(src, 1000000000, 1000000001)!
	assert os.exec([bin, '-d', '-m700', dir]).exit_code == 0
	assert os.exec([bin, '-Dp', src, dest]).exit_code == 0
	assert os.stat(dir)!.mode & 0o777 == 0o700
	assert os.stat(dest)!.mtime == 1000000001
	assert os.exec([bin, '-C', src, dest]).exit_code == 0
	assert os.stat(dest)!.mtime == 1000000001
	os.write_file(dest, 'old')!
	assert os.exec([bin, '-b', src + '.missing', dest]).exit_code == 1
	assert os.read_file(dest)! == 'old'
	assert !os.exists(dest + '~')
	assert os.exec([bin, '-b', '--compare', src, dest]).exit_code == 0
	assert os.read_file(dest)! == 'new'
	assert os.read_file(dest + '~')! == 'old'
	assert os.exec([bin, '-t', dir]).exit_code == 1
	assert os.exec([bin, '-T', src, dir]).exit_code == 1
	assert os.exec([bin, '-t', dir, src]).exit_code == 0
	for flag in ['-g', '-o', '-s'] {
		assert os.exec([bin, flag, src, dest]).exit_code == 1
	}
	os.rm(dest)!
	os.symlink(dest + '~', dest)!
	assert os.exec([bin, src, dest]).exit_code == 0
	assert !os.is_link(dest)
	assert os.read_file(dest + '~')! == 'old'
}
