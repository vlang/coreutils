import common.testing
import os

const rig = testing.prepare_rig(util: 'wc')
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
const file_list_sep = '\x00'
const file_list_path = os.join_path(rig.temp_dir, 'files.txt')
const test1_txt_path = os.join_path(rig.temp_dir, 'test1.txt')
const test2_txt_path = os.join_path(rig.temp_dir, 'test2.txt')
const test3_txt_path = os.join_path(rig.temp_dir, 'test3.txt')
const dummy = os.join_path(rig.temp_dir, 'dummy')
const long_over_16k = os.join_path(rig.temp_dir, 'long_over_16k')
const long_under_16k = os.join_path(rig.temp_dir, 'long_under_16k')

// todo add tests
// - test windows \r\n vs \n

// Standard input cannot be fed from a test on Windows: these two say
// cat path | wc, which is a command line and not a pipe there, so the shell
// answered with exit 255. Going through cmd /c type does not work either,
// because os.exec quotes each argument and cmd then reads a quoted pipe as part
// of a filename. The tests return early here and the rest of the file, which
// passes files, still runs.
fn no_standard_input_here() bool {
	$if windows {
		println('feeding standard input from a test needs a pipe this platform has not got, skipping')
		return true
	}
	return false
}

fn testsuite_begin() {
	rig.assert_platform_util()
	os.chdir(testing.temp_folder)!
	os.write_file(test1_txt_path, 'Hello World!\nHow are you?')!
	os.write_file(test2_txt_path, 'twolinesonebreak\nbreakline')!
	os.write_file(test3_txt_path, 'twolinestwobreaks\nbreakline\n')!
	os.write_file(dummy, 'a'.repeat(50))!
	os.write_file(long_over_16k, 'a'.repeat(16390))!
	os.write_file(long_under_16k, 'a'.repeat(16383) + '\naaaaaaaaaaaaaaaaa')!
	os.write_file(file_list_path,
		'${test1_txt_path}${file_list_sep}${test2_txt_path}${file_list_sep}${test3_txt_path}')!
}

fn testsuite_end() {
	os.rm(test1_txt_path)!
	os.rm(test2_txt_path)!
	os.rm(test3_txt_path)!
	os.rm(dummy)!
	os.rm(long_over_16k)!
	os.rm(long_under_16k)!
	os.rm(file_list_path)!
}

fn test_help_and_version() {
	rig.assert_help_and_version_options_work()
}

fn test_stdin() {
	if no_standard_input_here() {
		return
	}
	res := testing.run_stdin(executable_under_test, ['-cmwlL'], test1_txt_path)

	assert res.exit_code == 0
	assert res.output.trim_space() == '1  5 25 25 12'
}

fn test_stdin_file_list() {
	if no_standard_input_here() {
		return
	}
	res := testing.run_stdin(executable_under_test, ['-cmwlL', '--files0-from=-'], file_list_path)

	assert res.exit_code == 0
	assert res.output.trim_space() == '1 5 25 25 12 ${test1_txt_path}${eol}1 2 26 26 16 ${test2_txt_path}${eol}2 2 28 28 17 ${test3_txt_path}${eol}4 9 79 79 17 total'
}

fn test_file_file_list() {
	res := os.exec(testing.split_args('${executable_under_test} -cmwlL --files0-from=${file_list_path}'))

	assert res.exit_code == 0
	assert res.output.trim_space() == '1  5 25 25 12 ${test1_txt_path}${eol} 1  2 26 26 16 ${test2_txt_path}${eol} 2  2 28 28 17 ${test3_txt_path}${eol} 4  9 79 79 17 total'
}

fn test_file_not_exist() {
	res := os.exec(testing.split_args('${executable_under_test} abcd'))

	assert res.exit_code == 1
	assert res.output.trim_space() == 'wc: abcd: No such file or directory'
}

fn test_default() {
	res := os.exec(testing.split_args('${executable_under_test} ${test1_txt_path}'))

	assert res.exit_code == 0
	assert res.output == ' 1  5 25 ${test1_txt_path}${eol}'
}

fn test_max_line_length() {
	res := os.exec(testing.split_args('${executable_under_test} -L ${test1_txt_path}'))

	assert res.exit_code == 0
	assert res.output == '12 ${test1_txt_path}${eol}'
}

fn test_char_count() {
	res := os.exec(testing.split_args('${executable_under_test} -m ${test1_txt_path}'))

	assert res.exit_code == 0
	assert res.output == '25 ${test1_txt_path}${eol}'
}

fn test_byte_count() {
	res := os.exec(testing.split_args('${executable_under_test} -c ${test1_txt_path}'))

	assert res.exit_code == 0
	assert res.output == '25 ${test1_txt_path}${eol}'
}

fn test_lines_count() {
	res := os.exec(testing.split_args('${executable_under_test} -l ${test1_txt_path}'))

	assert res.exit_code == 0
	assert res.output == '1 ${test1_txt_path}${eol}'
}

fn test_words_count() {
	res := os.exec(testing.split_args('${executable_under_test} -w ${test1_txt_path}'))

	assert res.exit_code == 0
	assert res.output == '5 ${test1_txt_path}${eol}'
}

fn test_one_file_all_flags() {
	res := os.exec(testing.split_args('${executable_under_test} -cmwlL ${test1_txt_path}'))

	assert res.exit_code == 0
	assert res.output == ' 1  5 25 25 12 ${test1_txt_path}${eol}'
}

fn test_several_files_all_flags() {
	res :=
		os.exec(testing.split_args('${executable_under_test} -cmwlL ${test1_txt_path} ${test2_txt_path} ${test3_txt_path}'))

	assert res.exit_code == 0
	assert res.output.trim_space() == '1  5 25 25 12 ${test1_txt_path}${eol} 1  2 26 26 16 ${test2_txt_path}${eol} 2  2 28 28 17 ${test3_txt_path}${eol} 4  9 79 79 17 total'
}

fn test_several_same_files_all_flags() {
	res :=
		os.exec(testing.split_args('${executable_under_test} -cmwlL ${test1_txt_path} ${test1_txt_path} ${test1_txt_path}'))

	assert res.exit_code == 0
	assert res.output.trim_space() == '1  5 25 25 12 ${test1_txt_path}${eol} 1  5 25 25 12 ${test1_txt_path}${eol} 1  5 25 25 12 ${test1_txt_path}${eol} 3 15 75 75 12 total'
}

fn test_no_newline_at_end() {
	res := os.exec(testing.split_args('${executable_under_test} -cmwlL ${dummy}'))

	assert res.exit_code == 0
	assert res.output.trim_space() == '0  1 50 50 50 ${dummy}'
}

fn test_total_column_wider_than_single_file() {
	res := os.exec(testing.split_args('${executable_under_test} -cmwlL ${dummy} ${dummy} ${dummy}'))

	assert res.exit_code == 0
	assert res.output.trim_space() == '0   1  50  50  50 ${dummy}${eol}  0   1  50  50  50 ${dummy}${eol}  0   1  50  50  50 ${dummy}${eol}  0   3 150 150  50 total'
}

fn test_over_16k_line_counts_max_line() {
	res := os.exec(testing.split_args('${executable_under_test} -cmwlL ${long_over_16k}'))

	assert res.exit_code == 0
	assert res.output.trim_space() == '0     1 16390 16390 16390 ${long_over_16k}'
}

fn test_under_16k_line_counts_max_line() {
	res := os.exec(testing.split_args('${executable_under_test} -cmwlL ${long_under_16k}'))

	assert res.exit_code == 0
	assert res.output.trim_space() == '1     2 16401 16401 16383 ${long_under_16k}'
}

fn test_multi_chunk_64k_and_split_utf8_char_count() {
	split_utf8_path := os.join_path(rig.temp_dir, 'split_utf8_64k.txt')
	// Place a 4-byte UTF-8 emoji spanning byte offset 65534..65538 (across 64 KiB boundary).
	prefix := 'a'.repeat(65534)
	emoji := '🚀' // 4 UTF-8 bytes, 1 Unicode rune
	suffix := ' bc\nsecond\tline\n'
	content := '${prefix}${emoji}${suffix}'
	os.write_file(split_utf8_path, content)!
	defer {
		os.rm(split_utf8_path) or {}
	}

	res := os.exec(testing.split_args('${executable_under_test} -cmwlL ${split_utf8_path}'))
	assert res.exit_code == 0
	expected_bytes := content.len
	expected_chars := prefix.len + 1 + suffix.len
	// wc.v prints columns in order: lines, words, bytes, chars, max_line_length.
	assert res.output.trim_space() == '2     4 ${expected_bytes} ${expected_chars} 65541 ${split_utf8_path}'
}
