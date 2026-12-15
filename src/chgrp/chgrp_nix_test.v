import common.testing
import os

const binary = testing.prepare_executable('chgrp')

fn test_group() {
	file := os.join_path(testing.temp_folder, 'group')
	os.write_file(file, 'test')!
	st := os.stat(file)!
	assert os.exec([binary, '4294967296', file]).exit_code == 1
	assert os.exec([binary, '--', st.gid.str(), file]).exit_code == 0
	assert os.exec([binary, '--reference=${file}', file]).exit_code == 0
	assert os.exec([binary, '--recursive', st.gid.str(), file]).exit_code == 1
}
