import common.testing
import os

fn permissions(path string) u32 {
	st := os.stat(path) or { panic(err) }
	return u32(st.mode) & 0o7777
}

fn test_chmod_cli() {
	bin := testing.prepare_executable('chmod')
	dir := os.join_path(testing.temp_folder, 'sub')
	os.mkdir(dir)!
	file := os.join_path(testing.temp_folder, 'file')
	link := os.join_path(dir, 'link')
	ref := os.join_path(dir, 'ref')
	os.write_file(file, '')!
	os.write_file(ref, '')!
	os.symlink(file, link)!
	os.chmod(ref, 0o640)!
	os.chmod(file, 0o600)!
	assert os.exec([bin, '--reference=${ref}', link]).exit_code == 0
	assert permissions(file) == 0o640
	assert os.exec([bin, '--', '644', file]).exit_code == 0
	assert os.exec([bin, 'u+s,o+t', file]).exit_code == 0
	assert permissions(file) == 0o5644
	assert os.exec([bin, '-R', 'a=rX', dir]).exit_code == 0
	assert permissions(dir) == 0o555
	os.chmod(dir, 0o700)!
	assert permissions(ref) == 0o444
	assert permissions(file) == 0o5644
	assert os.exec([bin, '-c', '644', file]).output.contains('changed')
	assert os.exec([bin, '-c', '644', file]).output == ''
	assert os.exec([bin, '-f', '644', file + '-missing']).output == ''
	assert os.exec(['sh', '-c', 'umask 077; exec "$@"', 'sh', bin, '+x', file]).exit_code == 0
	assert permissions(file) == 0o744
	assert os.exec([bin, '-w', file]).exit_code == 0
	assert permissions(file) == 0o544
}

fn test_recursive_restores_search_access() {
	bin := testing.prepare_executable('chmod')
	dir := os.join_path(testing.temp_folder, 'locked')
	os.mkdir(dir)!
	defer { os.chmod(dir, 0o700) or {} }
	file := os.join_path(dir, 'file')
	os.write_file(file, '')!
	os.chmod(file, 0o600)!
	os.chmod(dir, 0)!
	assert os.exec([bin, '-R', '755', dir]).exit_code == 0
	assert permissions(dir) == 0o755
	assert permissions(file) == 0o755
}
