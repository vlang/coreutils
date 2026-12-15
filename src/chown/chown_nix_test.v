import common.testing
import os

const binary = testing.prepare_executable('chown')

fn test_ownership() {
	file := os.join_path(testing.temp_folder, 'owner')
	os.write_file(file, 'test')!
	st := os.stat(file)!
	for invalid in ['4294967295', '4294967296', '18446744073709551616', '0:0:0', ':'] {
		assert os.exec([binary, invalid, file]).exit_code == 1
	}
	assert os.exec([binary, '-R', st.uid.str(), file]).exit_code == 1
	assert os.exec([binary, '--', '${st.uid}:${st.gid}', file]).exit_code == 0
	assert os.exec([binary, '--reference=${file}', file]).exit_code == 0
	mismatch := if st.uid == 0 { '1' } else { '0' }
	skipped := os.exec([binary, '-v', '--from=${mismatch}', st.uid.str(), file])
	assert skipped.exit_code == 0
	assert skipped.output == ''
}
