import common.testing
import os

const binary = testing.prepare_executable('chroot')

fn test_command() {
	for option in ['--groups=0', '--userspec=0'] {
		assert os.exec([binary, option, '/', '/bin/sh', '-c', 'exit 0']).exit_code == 125
	}
	assert os.exec([binary, '--skip-chdir', testing.temp_folder, '/bin/sh']).exit_code == 125
	assert os.exec([binary, '/', '/bin/sh', '-c', 'exit 37']).exit_code == 37
	assert os.exec([binary, '--', '/', '/bin/sh', '-c', 'pwd']).output.trim_space() == '/'
	assert os.exec([binary, '/', os.join_path(testing.temp_folder, 'missing')]).exit_code == 127
}
