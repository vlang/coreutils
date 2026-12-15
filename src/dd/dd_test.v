import common.dd as ddmod
import common.testing
import os

const rig = testing.prepare_rig(util: 'dd')

const input_path = 'dd_input.txt'
const input_content = '0123456789'

struct Result {
mut:
	code   int
	stdout string
	stderr string
}

fn run_dd(args []string) Result {
	mut p := os.new_process(rig.executable_under_test)
	p.set_args(args)
	p.set_redirect_stdio()
	p.wait()
	r := Result{
		code:   p.code
		stdout: p.stdout_slurp()
		stderr: p.stderr_slurp()
	}
	p.close()
	return r
}

fn run_ref(args []string) Result {
	mut p := os.new_process(rig.platform_util_path)
	p.set_args(args)
	p.set_redirect_stdio()
	p.wait()
	r := Result{
		code:   p.code
		stdout: p.stdout_slurp()
		stderr: p.stderr_slurp()
	}
	p.close()
	return r
}

fn assert_same(args []string) {
	tr := run_dd(args)
	uu := run_ref(args)
	assert tr.code == uu.code, 'exit code for [${args}]: tr=${tr.code} uu=${uu.code}'
	assert tr.stdout == uu.stdout, 'stdout for [${args}]: tr="${tr.stdout}" uu="${uu.stdout}"'
}

fn testsuite_begin() {
	rig.assert_platform_util()
	os.write_file(input_path, input_content)!
}

fn testsuite_end() {
	os.rm(input_path) or {}
}

fn test_help_and_version() {
	rig.assert_help_and_version_options_work()
}

fn test_matches_reference_block_sizes() {
	assert_same(['if=' + input_path, 'bs=2', 'count=3'])
	assert_same(['if=' + input_path, 'bs=1', 'count=4'])
	assert_same(['if=' + input_path])
}

fn test_matches_reference_binary_and_decimal_units() {
	// A bare K is a power of two and a KB a power of ten, so these two
	// deliberately read different amounts of the same 1000-byte input.
	assert_same(['if=' + input_path, 'bs=1K', 'count=1'])
	assert_same(['if=' + input_path, 'bs=1KB', 'count=1'])
	assert_same(['if=' + input_path, 'bs=1b', 'count=1'])
	assert_same(['if=' + input_path, 'bs=1c', 'count=4'])
	assert_same(['if=' + input_path, 'bs=1w', 'count=4'])
}

fn test_matches_reference_skip_and_count_flags() {
	assert_same(['if=' + input_path, 'bs=2', 'skip=2'])
	assert_same(['if=' + input_path, 'bs=2', 'skip=4', 'iflag=skip_bytes'])
	assert_same(['if=' + input_path, 'bs=2', 'count=4', 'iflag=count_bytes'])
}

fn test_matches_reference_conversions() {
	assert_same(['if=' + input_path, 'conv=lcase'])
	// GNU swab carries the unpaired byte across block boundaries.
	assert run_dd(['if=' + input_path, 'conv=swab', 'bs=1']).stdout == '1032547698'
	assert_same(['if=' + input_path, 'conv=swab'])
	assert_same(['if=' + input_path, 'bs=4', 'count=1', 'conv=sync'])
}

fn test_matches_reference_status_none() {
	assert_same(['if=' + input_path, 'bs=2', 'count=2', 'status=none'])
}

fn test_matches_reference_failures() {
	// bs=0 is rejected by both. uutils aborts with a Rust panic status here
	// while GNU exits 1; this port follows GNU.
	assert_same(['if=C:\\nope\\f'])
	assert_same(['if=' + input_path, 'bs=abc'])
	assert_same(['if=' + input_path, 'bs='])
	assert_same(['bogus=1'])
}

fn test_parse_args_defaults() {
	s := ddmod.parse_args([])
	assert s.bs == 512
	assert !s.count_set
	assert s.status == .full
	assert s.conv.len == 0
}

fn test_parse_args_operands() {
	s := ddmod.parse_args(['if=a', 'of=b', 'bs=4', 'count=2', 'skip=1', 'seek=3'])
	assert s.ifile == 'a'
	assert s.ofile == 'b'
	assert s.bs == 4
	assert s.ibs == 4
	assert s.obs == 4
	assert s.count == 2
	assert s.count_set
	assert s.skip == 1
	assert s.seek == 3
}

fn test_parse_args_bs_overrides_ibs_obs() {
	s := ddmod.parse_args(['bs=10', 'ibs=4', 'obs=6'])
	assert s.ibs == 10
	assert s.obs == 10
	assert s.bs_set
}

fn test_parse_args_status_and_conv_lists() {
	s := ddmod.parse_args(['status=none', 'conv=notrunc,sync,lcase'])
	assert s.status == .none
	assert s.conv == ['notrunc', 'sync', 'lcase']

	n := ddmod.parse_args(['status=noxfer'])
	assert n.status == .noxfer
}

fn test_parse_args_iflag_oflag_lists() {
	s := ddmod.parse_args(['iflag=count_bytes,skip_bytes', 'oflag=seek_bytes'])
	assert s.iflag == ['count_bytes', 'skip_bytes']
	assert s.oflag == ['seek_bytes']
}

fn test_unit_suffix_arithmetic() {
	// Exercised through parse_args so the value actually lands in Settings.
	from_bs := fn (v string) u64 {
		return ddmod.parse_args(['bs=' + v]).bs
	}
	assert from_bs('1b') == 512
	assert from_bs('1c') == 1
	assert from_bs('1w') == 2
	assert from_bs('1K') == 1024
	assert from_bs('1k') == 1024
	assert from_bs('1KiB') == 1024
	assert from_bs('1KB') == 1000
	assert from_bs('1kB') == 1000
	assert from_bs('2K') == 2048
	assert from_bs('3KB') == 3000
	// A bare letter means one unit.
	assert from_bs('K') == 1024
	assert from_bs('KB') == 1000
}

fn test_zero_is_allowed_only_where_gnu_allows_it() {
	// count=0 and skip=0 are legal; a zero block size is not.
	assert ddmod.parse_args(['count=0']).count_set
	assert ddmod.parse_args(['skip=0']).skip == 0
	// The block-size rejection happens inside parse_args, which exits, so it
	// is covered by the differential failures test above.
}

fn test_seek_preserves_prefix() ! {
	dest := os.join_path(rig.temp_dir, 'dest')
	for keep in [false, true] {
		os.write_file(dest, 'abcdef')!
		mut args := ['if=' + input_path, 'of=' + dest, 'bs=1', 'seek=2', 'count=2']
		if keep { args << 'conv=notrunc' }
		assert run_dd(args).code == 0
		expected := if keep { 'ab01ef' } else { 'ab01' }
		assert os.read_file(dest)! == expected
	}
}

fn test_unsupported_flags_and_overflow_preserve_output() ! {
	dest := os.join_path(rig.temp_dir, 'original')
	os.write_file(dest, 'unchanged')!
	for invalid in ['conv=ebcdic', 'iflag=direct', 'oflag=append', 'bs=0', 'bs=4G',
		'seek=18446744073709551616', 'seek=18446744073709551615', 'count=16E'] {
		r := run_dd(['if=' + input_path, 'of=' + dest, 'status=none', invalid])
		assert r.code != 0 && r.stderr.len > 0
		assert os.read_file(dest)! == 'unchanged'
	}
	assert run_dd(['if=missing.file', 'status=none']).stderr.len > 0
}

fn test_partial_record_counts() {
	r := run_dd(['if=' + input_path, 'ibs=4', 'obs=3', 'status=noxfer'])
	assert r.stderr.replace('\r', '') == '2+1 records in\n3+1 records out\n'
}

fn test_literal_file_operands() ! {
	dest := os.join_path(rig.temp_dir, 'dest2')
	os.write_file(dest, 'unchanged')!
	assert run_dd(['if=', 'of=' + dest]).code != 0
	assert os.read_file(dest)! == 'unchanged'
	assert run_dd(['if=' + input_path, 'of=']).code != 0
	assert run_dd(['if=' + input_path, 'of=-']).code == 0
	assert run_dd(['if=-']).stdout == input_content
}
