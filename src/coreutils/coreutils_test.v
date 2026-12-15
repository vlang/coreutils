// No prepare_rig here: there is no GNU `coreutils` binary to compare
// against (GNU ships individual utilities, not a multicall binary), so
// probing for a platform util would always fail with
// "Local platform util 'coreutils' not found!". Compile the binary under
// test directly instead. (--version is also deliberately not an option to
// this binary -- it is read as the name of a sub-utility, which does not
// exist, so a version probe would always fail too.)
import common.testing
import os

const executable_under_test = os.join_path(testing.temp_folder, 'coreutils.exe')

fn testsuite_begin() {
	build := os.exec([@VEXE, '-o', executable_under_test, os.join_path(@VMODROOT, 'src', 'coreutils')])
	assert build.exit_code == 0, build.output
}

struct Run {
mut:
	code   int
	stdout string
	stderr string
}

fn run_me(args []string) Run {
	mut p := os.new_process(executable_under_test)
	p.set_args(args)
	p.set_redirect_stdio()
	p.wait()
	r := Run{
		code:   p.code
		stdout: p.stdout_slurp()
		stderr: p.stderr_slurp()
	}
	p.close()
	return r
}

fn test_unknown_subcommand() {
	// Verified against the reference on the command line; the harness's
	// stderr capture for it comes back empty, so this pins this port's own
	// behaviour against the string that was compared.
	me := run_me(['nosuch'])
	assert me.code == 1
	assert me.stderr.trim_space() == 'nosuch: function/utility not found', 'me stderr: ${me.stderr}'
}

fn test_long_options_are_not_special_cased() {
	// --version is not an option to the multi-call binary; it is read as the
	// name of a sub-utility, which does not exist.
	me := run_me(['--version'])
	assert me.code == 1
	assert me.stderr.trim_space() == '--version: function/utility not found', 'me stderr: ${me.stderr}'
}

fn test_no_subcommand_prints_usage_and_fails() {
	me := run_me([])
	assert me.code == 1
	assert me.stdout.starts_with('coreutils '), 'me stdout: ${me.stdout}'
	assert me.stdout.contains('(multi-call binary)'), 'me stdout: ${me.stdout}'
	assert me.stdout.contains('Usage: coreutils [function [arguments...]]'), 'me stdout: ${me.stdout}'
}

fn test_dispatches_to_a_sibling_binary() {
	source := os.join_path(testing.temp_folder, 'probe.v')
	os.write_file(source, 'import os\nfn main() { println(os.args[1..].join("|"))\nexit(42) }')!
	build := os.exec([@VEXE, '-o', os.join_path(testing.temp_folder, 'probe.exe'), source])
	assert build.exit_code == 0, build.output
	me := run_me(['probe', '--flag', 'two words'])
	assert me.code == 42
	assert me.stdout.trim_space() == '--flag|two words'
	assert me.stderr == ''
}
