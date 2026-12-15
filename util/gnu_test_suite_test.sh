#!/usr/bin/env bash
# Exercise the harness without downloading a release or running the full suite.
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
root="$work/coreutils-9.4"
mkdir -p "$root/src" "$root/tests/cut" "$work/bin"
touch "$root/.gnu-built" "$root/tests/cut/a.sh" "$root/tests/cut/b.pl"
printf '#!/bin/sh\nexit 1\n' > "$root/src/cut"
printf '#!/bin/sh\necho local\n' > "$work/bin/cut"
chmod +x "$work/bin/cut" "$root/src/cut"
cat > "$root/tests/init.sh" <<'SH'
path_prepend_ () {
  while test $# != 0; do
    path_dir_=$1
    PATH="$path_dir_:$PATH"
    shift
  done
}
SH
cat > "$root/Makefile" <<'MAKE'
abs_top_builddir = $(CURDIR)
PATH_SEPARATOR = :
check:
	@test -z "$(VERBOSE)"
	@test "$(TESTS)" = "tests/cut/a.sh tests/cut/b.pl"
	@PATH='$(abs_top_builddir)/src$(PATH_SEPARATOR)'"$$PATH"; . ./tests/init.sh; path_prepend_ ./src; test "$$(cut)" = local
	@echo 'PASS: tests/cut/a.sh'
	@echo 'FAIL: tests/cut/b.pl'
	@echo 'FAIL: tests/cut/b.pl' > tests/test-suite.log
	@exit 1
MAKE
suite=(v run util/gnu_test_suite.vsh --work-dir "$work" --bin-dir "$work/bin")
"${suite[@]}" --setup
test ! -e "$root/check.log"
"${suite[@]}" --only cut > "$work/result"
grep -F 'pass rate 50.0%   1 of 2 runnable tests' "$work/result"
# A failed make must never reuse a cached summary.
echo 'check: ; @exit 1' >> "$root/Makefile"
if "${suite[@]}" --only cut; then exit 1; fi
test ! -e "$root/tests/test-suite.log"
