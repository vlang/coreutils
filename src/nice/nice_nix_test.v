import common.testing
import os

fn test_adjustments_and_exit_status() {
	bin := testing.prepare_executable('nice')
	base := os.exec([bin])
	assert base.exit_code == 0
	for n in [5, 10] {
		args := if n == 10 { [bin, bin] } else { [bin, '-n', n.str(), bin] }
		child := os.exec(args)
		assert child.exit_code == 0
		expected := base.output.int() + n
		assert child.output.trim_space() == if expected > 19 { '19' } else { expected.str() }
	}
	assert os.exec([bin, 'sh', '-c', 'exit 42']).exit_code == 42
	assert os.exec([bin, '-n']).exit_code == 125
	assert os.exec([bin, testing.temp_folder]).exit_code == 126
	assert os.exec([bin, testing.temp_folder + '/missing']).exit_code == 127
}
