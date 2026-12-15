import common.testing
import os

const binary = testing.prepare_executable('pinky')

fn test_user_filter() {
	name := 'nonexistent-user-for-test-${os.getpid()}'
	assert os.exec([binary, '-fq', name]).output == ''
	short := os.exec([binary, '-q', name])
	assert short.exit_code == 0
	assert short.output.contains('Login')
	assert !short.output.contains('Name')
	assert !short.output.contains('Idle')
	assert !short.output.contains('Where')
	assert os.exec([binary, '-l', name]).exit_code == 1
}
