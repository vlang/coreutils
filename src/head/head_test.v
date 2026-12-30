import common.testing
import os

const rig = testing.prepare_rig(util: 'head')
const cmd = rig.cmd
const executable_under_test = rig.executable_under_test
// GNU writes a bare LF to stdout and stderr on every platform, Windows included,
// so this is not common's eol. Measured here, each of these utilities ends its
// output with byte 10 and not with 13,10:
//
//	cksum, wc, sum, mkdir -v, head
//
// With common's eol the expectations were disagreeing by one byte per line on
// Windows, which is what  test . has been reporting as a content difference.
const eol = '\n'
const test_txt_path = os.join_path(rig.temp_dir, 'test.txt')

fn testsuite_begin() {
	rig.assert_platform_util()
	mut f := os.open_file(test_txt_path, 'wb')!
	for l in testtxtcontent {
		f.writeln('${l}')!
	}
	f.close()
}

fn testsuite_end() {
	os.rm(test_txt_path)!
}

fn test_help_and_version() {
	rig.assert_help_and_version_options_work()
}

fn test_non_existent_file() {
	res := os.exec(testing.split_args('${executable_under_test} non-existent-file'))
	assert res.exit_code == 1
	assert res.output.trim_space() == 'head: failed to open file "non-existent-file"'
}

fn test_non_existent_files() {
	res := os.exec(testing.split_args('${executable_under_test} non-existent-file second-non-existent-file'))
	assert res.exit_code == 1
	assert res.output.trim_space() == 'head: failed to open file "non-existent-file"${eol}head: failed to open file "second-non-existent-file"'
}

const testtxtcontent = [
	'[0] Line in test text file',
	'[1] Line in test text file',
	'[2] Line in test text file',
	'[3] Line in test text file',
	'[4] Line in test text file',
	'[5] Line in test text file',
	'[6] Line in test text file',
	'[7] Line in test text file',
	'[8] Line in test text file',
	'[9] Line in test text file',
	'[10] Line in test text file',
	'[11] Line in test text file',
	'[12] Line in test text file',
]

fn test_default() {
	res := os.exec(testing.split_args('${executable_under_test} ${test_txt_path}'))
	assert res.exit_code == 0
	assert res.output.split_into_lines().filter(it != '') == [
		'[0] Line in test text file',
		'[1] Line in test text file',
		'[2] Line in test text file',
		'[3] Line in test text file',
		'[4] Line in test text file',
		'[5] Line in test text file',
		'[6] Line in test text file',
		'[7] Line in test text file',
		'[8] Line in test text file',
		'[9] Line in test text file',
	]
}

fn test_max_lines_option() {
	res := os.exec(testing.split_args('${executable_under_test} ${test_txt_path} -n 4'))
	assert res.exit_code == 0
	assert res.output.split_into_lines().filter(it != '') == [
		'[0] Line in test text file',
		'[1] Line in test text file',
		'[2] Line in test text file',
		'[3] Line in test text file',
	]
}

fn test_max_lines_from_end_option() {
	res := os.exec(testing.split_args('${executable_under_test} ${test_txt_path} -n -4'))
	assert res.exit_code == 0
	assert res.output.split_into_lines().filter(it != '') == [
		'[0] Line in test text file',
		'[1] Line in test text file',
		'[2] Line in test text file',
		'[3] Line in test text file',
		'[4] Line in test text file',
		'[5] Line in test text file',
		'[6] Line in test text file',
		'[7] Line in test text file',
		'[8] Line in test text file',
	]
}

fn test_upto_max_bytes() {
	res := os.exec(testing.split_args('${executable_under_test} ${test_txt_path} -c 223'))
	assert res.exit_code == 0
	assert res.output.split_into_lines().filter(it != '') == [
		'[0] Line in test text file',
		'[1] Line in test text file',
		'[2] Line in test text file',
		'[3] Line in test text file',
		'[4] Line in test text file',
		'[5] Line in test text file',
		'[6] Line in test text file',
		'[7] Line in test text file',
		'[8] Lin',
	]
}

fn test_upto_max_bytes_from_end_option() {
	res := os.exec(testing.split_args('${executable_under_test} ${test_txt_path} -c -312'))
	assert res.exit_code == 0
	assert res.output.split_into_lines().filter(it != '') == [
		'[0] Line in test text file',
		'[1] Line in tes',
	]
}

fn test_multi_chunk_64k_bytes_and_lines() {
	big_path := os.join_path(rig.temp_dir, 'big_head_70k.txt')
	line := '0123456789abcdef'.repeat(4) + '\n' // 65 bytes per line
	// 1200 lines = 78,000 bytes (> 64 KiB buffer)
	mut content := ''
	for _ in 0 .. 1200 {
		content += line
	}
	os.write_file(big_path, content)!
	defer {
		os.rm(big_path) or {}
	}

	res_bytes := os.exec(testing.split_args('${executable_under_test} -c 70000 ${big_path}'))
	assert res_bytes.exit_code == 0
	assert res_bytes.output == content[..70000]

	res_lines := os.exec(testing.split_args('${executable_under_test} -n 1100 ${big_path}'))
	assert res_lines.exit_code == 0
	assert res_lines.output == content[..1100 * line.len]
}
