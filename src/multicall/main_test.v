import common
import common.testing
import os

const binary = testing.prepare_executable('multicall')

fn test_dispatch() {
	usage := os.exec([binary])
	assert usage.exit_code == 1
	assert usage.output.contains(common.multicall_tools.sorted().join(', '))
	assert os.exec([binary, 'true']).exit_code == 0
	assert os.exec([binary, 'unknown']).exit_code == 1
	invalid := os.exec([binary, 'tty', 'extra'])
	assert invalid.exit_code == 2
	assert invalid.output.contains('extra operand')
	assert !invalid.output.contains('not a tty')
}

fn test_link_dispatch() {
	$if !windows {
		link := os.join_path(testing.temp_folder, 'pwd')
		os.symlink(binary, link)!
		result := os.exec([link, '-P'])
		assert result.exit_code == 0
		assert result.output.trim_space() == os.getwd()
	}
}
