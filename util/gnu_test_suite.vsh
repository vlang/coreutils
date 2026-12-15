#!/bin/env v

// gnu_test_suite.vsh - run the GNU coreutils test suite against our binaries.
//
// Build the GNU release and run its Automake tests with our tools first on
// PATH. GNU's own src/ still supplies helpers such as getlimits.
//
// Building GNU at all needs one workaround on Ubuntu 24.04: the tree ships
// lib/stdckdint.in.h, gnulib's replacement for the C23 header that gcc 13 does
// not provide, but the make rule that copies it into place never fires, so
// lib/malloca.c fails on `#include <stdckdint.h>`. Copying it by hand is the
// whole fix - the file has no substitution markers in it.
//
// Usage:
//   v run util/gnu_test_suite.vsh [--tag v9.4] [--bin-dir bin] [--work-dir .gnu]
//                                 [--only <tool>] [--jobs N]

import os

const usage = 'Usage: v run util/gnu_test_suite.vsh [OPTIONS]

Run the GNU coreutils test suite against the binaries this repo builds.

  --tag TAG         GNU coreutils release tag to fetch, default v9.4
  --bin-dir DIR     directory holding our built tools, default bin
  --work-dir DIR    where the GNU sources are kept, default .gnu
  --setup           fetch, configure and build GNU, then stop
  --only TOOL       restrict the run to one tool, such as cut
  --jobs N          parallelism for the GNU build, default 4
  --help            show this help
'

struct Config {
mut:
	tag      string = 'v9.4'
	bin_dir  string = 'bin'
	work_dir string = '.gnu'
	setup    bool
	only     string
	jobs     int = 4
}

// gnu_version is the tag without a leading v, because the tarball and the
// directory it unpacks into are both named coreutils-9.4 for the tag v9.4.
fn gnu_version(tag string) string {
	return if tag.starts_with('v') { tag[1..] } else { tag }
}

// run_shell runs a shell script with positional arguments, and reports its
// status and output. The arguments are passed rather than interpolated so that
// the script can use "$1" and friends without V rewriting them.
fn run_shell(args []string) (int, string) {
	res := os.exec(args)
	return res.exit_code, res.output
}

// setup_gnu fetches, configures and builds GNU coreutils.
fn setup_gnu(gnu_root string, tag string, jobs int) ! {
	ver := gnu_version(tag)
	tarball := 'coreutils-${ver}.tar.xz'
	url := 'https://ftp.gnu.org/gnu/coreutils/coreutils-${ver}.tar.xz'

	if !os.exists(gnu_root) {
		println('> fetching ${url}')
		// The tarball is fetched and unpacked in the parent of gnu_root,
		// because unpacking inside gnu_root would nest a second copy of
		// coreutils-<ver> underneath it.
		parent := os.dir(gnu_root)
		os.mkdir_all(parent) or { return error('could not create ${parent}') }
		// Arguments are passed positionally rather than interpolated, so V
		// does not rewrite the shell's own "$1".
		script := 'set -e
root="$1"; tarball="$2"; url="$3"
cd "$root"
if [ ! -f "$tarball" ]; then
  curl -sSfL -o "$tarball" "$url"
fi
tar xf "$tarball"
'
		code, out := run_shell(['bash', '-c', script, 'fetch', os.abs_path(parent), tarball, url])
		if code != 0 {
			return error('fetch failed:\n${out}')
		}
	}

	marker := os.join_path(gnu_root, '.gnu-built')
	if os.exists(marker) {
		println('> GNU coreutils already built at ${gnu_root}')
		return
	}

	// Without this copy, lib/malloca.c fails on a C23 header that gcc 13 on
	// Ubuntu 24.04 does not ship, and the whole suite is unavailable.
	stdckdint := os.join_path(gnu_root, 'lib/stdckdint.h')
	if !os.exists(stdckdint) {
		script := 'set -e
root="$1"
cp "$root/lib/stdckdint.in.h" "$root/lib/stdckdint.h"
test -f "$root/lib/stdckdint.h"
'
		code, out := run_shell(['bash', '-c', script, 'stdckdint', os.abs_path(gnu_root)])
		if code != 0 {
			return error('could not install the stdckdint replacement header:\n${out}')
		}
	}

	println('> configuring GNU coreutils ${tag}')
	configure_script := 'set -e
cd "$1"
./configure -C --quiet --disable-nls --disable-dependency-tracking --disable-gcc-warnings --without-selinux
'
	code, out := run_shell(['bash', '-c', configure_script, 'configure', os.abs_path(gnu_root)])
	if code != 0 {
		return error('configure failed:\n${out}')
	}

	println('> building GNU coreutils, this takes a few minutes')
	build_script := 'set -e
root="$1"; jobs="$2"; log="$3"
cd "$root"
make -j"$jobs" > "$log" 2>&1
test -x src/cut
test -x src/getlimits
'
	code2, out2 := run_shell(['bash', '-c', build_script, 'build', os.abs_path(gnu_root), jobs.str(),
		os.join_path(os.abs_path(gnu_root), 'build.log')])
	if code2 != 0 {
		return error('build failed, see ${gnu_root}/build.log:\n${out2}')
	}
	os.write_file(marker, 'built\n') or {}
	println('> GNU coreutils built')
}

// Modify the generated test environment. Use an environment variable so
// cached builds can be reused with a different --bin-dir.
fn patch_path(root string) ! {
	makefile := os.join_path(root, 'Makefile')
	original := r"PATH='$(abs_top_builddir)/src$(PATH_SEPARATOR)'"
	replacement := r'PATH="$$V_COREUTILS_BIN"' + r"'$(PATH_SEPARATOR)$(abs_top_builddir)/src$(PATH_SEPARATOR)'"
	update_once(makefile, original, replacement)!

	// Shell tests explicitly prepend ./src after PATH has already been set.
	init := os.join_path(root, 'tests/init.sh')
	assignment := r'path_dir_=$1'
	guard := assignment + '\n    ' + r'if test "$path_dir_" = ./src; then shift; continue; fi'
	update_once(init, assignment, guard)!
}

fn update_once(file string, before string, after string) ! {
	content := os.read_file(file)!
	if content.contains(after) {
		return
	}
	if !content.contains(before) {
		return error('unrecognized GNU test environment in ${file}')
	}
	os.write_file(file, content.replace(before, after))!
}

fn built_programs(bin_dir string) string {
	mut names := []string{}
	entries := os.ls(bin_dir) or { return '' }
	for e in entries {
		full := os.join_path(bin_dir, e)
		if os.is_file(full) && os.is_executable(full) {
			names << e
		}
	}
	names.sort()
	return names.join(' ')
}

fn main() {
	mut cfg := Config{}
	for i := 1; i < os.args.len; i++ {
		a := os.args[i]
		if a in ['--tag', '--bin-dir', '--work-dir', '--only', '--jobs'] && i + 1 >= os.args.len {
			eprintln('missing argument for ${a}')
			exit(1)
		}
		match a {
			'--tag' {
				i++
				cfg.tag = os.args[i]
			}
			'--bin-dir' {
				i++
				cfg.bin_dir = os.args[i]
			}
			'--work-dir' {
				i++
				cfg.work_dir = os.args[i]
			}
			'--setup' {
				cfg.setup = true
			}
			'--only' {
				i++
				cfg.only = os.args[i]
			}
			'--jobs' {
				i++
				cfg.jobs = os.args[i].int()
			}
			'--help', '-h' {
				print(usage)
				exit(0)
			}
			else {
				eprintln('unknown option: ${a}')
				print(usage)
				exit(1)
			}
		}
	}

	ver := gnu_version(cfg.tag)
	gnu_root := os.join_path(cfg.work_dir, 'coreutils-${ver}')

	if cfg.jobs < 1 || ver == '' || !ver.bytes().all(it.is_digit() || it == `.`) {
		eprintln('expected a numeric GNU release and positive job count')
		exit(1)
	}
	setup_gnu(gnu_root, cfg.tag, cfg.jobs) or {
		eprintln('setup failed: ${err}')
		exit(1)
	}
	if cfg.setup {
		return
	}

	if !os.exists(os.join_path(gnu_root, 'src/cut')) {
		eprintln('GNU coreutils is not built at ${gnu_root}; run with --setup first')
		exit(1)
	}
	if !os.is_dir(cfg.bin_dir) {
		eprintln('no binaries at ${cfg.bin_dir}; run "make all" first')
		exit(1)
	}

	patch_path(gnu_root) or {
		eprintln('could not point the tests at ${cfg.bin_dir}: ${err}')
		exit(1)
	}

	println('> running GNU ${cfg.tag} test suite from ${gnu_root}')
	println('> against binaries in ${os.abs_path(cfg.bin_dir)}')

	if cfg.only != '' && (cfg.only.contains('/') || cfg.only in ['.', '..']
		|| cfg.only !in built_programs(cfg.bin_dir).split(' ')) {
		eprintln('no such built tool: ${cfg.only}')
		exit(1)
	}
	// Automake writes only failures and skips to the suite log. Capture
	// its complete per-test output, and require a fresh summary to ensure
	// make reached the end of the suite even when individual tests failed.
	check_script := 'set -e
cd "$1"
only="$2"
export V_COREUTILS_BIN="$3"
rm -f tests/test-suite.log
# Automake echoes all non-passing tests again for any nonempty VERBOSE.
set -- check SUBDIRS=. VERBOSE= COLOR_TESTS=no gl_public_submodule_commit=
if [ -n "$only" ]; then
  shopt -s nullglob
  tests=(tests/"$only"/*.{sh,pl,xpl})
  if [ "\${#tests[@]}" = 0 ]; then echo "no tests for $only"; exit 1; fi
  set -- "$@" "TESTS=\${tests[*]}"
fi
make "$@" > check.log 2>&1 || test -s tests/test-suite.log
test -s tests/test-suite.log
'
	code, out := run_shell(['bash', '-c', check_script, 'check', os.abs_path(gnu_root), cfg.only,
		os.abs_path(cfg.bin_dir)])
	if code != 0 {
		eprintln('incomplete GNU suite, see ${gnu_root}/check.log:\n${out}')
		exit(1)
	}

	summarize(os.join_path(gnu_root, 'check.log'), cfg.bin_dir)
}

fn summarize(log string, bin_dir string) {
	content := os.read_file(log) or {
		eprintln('could not read ${log}: ${err}')
		exit(1)
	}
	names := built_programs(bin_dir).split(' ')
	mut pass, fail, skip, errors, unbuilt := 0, 0, 0, 0, 0
	mut failures := []string{}

	for line in content.split_into_lines() {
		verdict, rest := verdict_of(line) or { continue }
		// A verdict line looks like FAIL: tests/cut/cut.pl, so the second
		// path component is the tool the test exercises.
		parts := rest.trim_space().split('/')
		tool := if parts.len >= 2 { parts[1] } else { '' }
		if parts[0] != 'tests' { continue }
		measured := tool in names
		match verdict {
			'PASS', 'XPASS' {
				if measured {
					pass++
				} else {
					unbuilt++
				}
			}
			'FAIL', 'XFAIL', 'ERROR' {
				if measured {
					if verdict != 'ERROR' {
						fail++
					} else {
						errors++
					}
					failures << rest.trim_space()
				} else {
					unbuilt++
				}
			}
			'SKIP' {
				if measured {
					skip++
				}
			}
			else {}
		}
	}

	runnable := pass + fail + errors
	rate := if runnable > 0 { f64(100 * pass) / f64(runnable) } else { f64(0) }
	println('')
	println('GNU test suite against ${os.abs_path(bin_dir)}')
	println('  pass     ${pass}')
	println('  fail     ${fail}')
	println('  error    ${errors}')
	println('  skip     ${skip}')
	println('  not-run  ${unbuilt}   (tests for tools absent from bin_dir, excluded from the rate)')
	if runnable > 0 {
		println('  -------')
		println('  pass rate ${rate:.1f}%   ${pass} of ${runnable} runnable tests')
	}
	if runnable == 0 {
		eprintln('no runnable GNU tests were measured')
		exit(1)
	}
	// Publish only completed, non-empty runs.
	println('GNU_SUITE_RESULT pass=${pass} fail=${fail} error=${errors} skip=${skip} notrun=${unbuilt} runnable=${runnable} rate=${rate:.1f}')
	if failures.len > 0 {
		println('')
		println('failing tests:')
		for f in failures {
			println('  ${f}')
		}
	}
}

// verdict_of splits a check.log verdict line into its verdict and the test
// path that follows. Lines that are not verdicts return none.
fn verdict_of(line string) ?(string, string) {
	for v in ['PASS', 'FAIL', 'SKIP', 'XFAIL', 'XPASS', 'ERROR'] {
		prefix := v + ':'
		if line.starts_with(prefix) {
			return v, line[prefix.len..]
		}
	}
	return none
}
