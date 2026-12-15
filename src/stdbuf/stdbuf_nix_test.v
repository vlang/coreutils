import os

fn test_child_buffering_and_statuses() ! {
	$if linux || macos {
		root := os.join_path(@VMODROOT, 'src', 'stdbuf')
		dir := os.join_path(os.temp_dir(), 'v-stdbuf-${os.getpid()}')
		os.mkdir(dir)!
		defer { os.rmdir_all(dir) or {} }
		wrapper := os.join_path(dir, 'stdbuf')
		child := os.join_path(dir, 'child')
		lib := os.join_path(dir, 'libvstdbuf.so')
		cc := os.getenv_opt('CC') or { 'cc' }
		kind := if os.user_os() == 'macos' { '-dynamiclib' } else { '-shared' }
		os.exec_or_panic([cc, kind, '-fPIC', '-o', lib, os.join_path(root, 'buffering.c')])
		os.exec_or_panic([@VEXE, '-o', wrapper, root])
		// _Exit leaves unflushed bytes behind. This checks actual buffering
		// without a sleep or a race between the child and a reader.
		source := os.join_path(dir, 'child.c')
		os.write_file(source, '#include <stdio.h>\n#include <stdlib.h>\nint main(void) { fputs("a\\nb", stdout); _Exit(42); }\n')!
		os.exec_or_panic([cc, '-o', child, source])
		for mode, expected in {
			'-o0':        'a\nb'
			'--output=L': 'a\n'
			'-o4096':     ''
		} {
			result := os.exec([wrapper, mode, child])
			assert result.exit_code == 42, result.output
			assert result.output == expected
		}
		for args in [[child], ['-iL', child], ['-o18446744073709551616', child], ['--error=', child]] {
			result := os.exec([wrapper, ...args])
			assert result.exit_code == 125, result.output
		}
		missing := os.exec([wrapper, '-o0', child + '.absent'])
		assert missing.exit_code == 127, missing.output
		denied := os.exec([wrapper, '-o0', source])
		assert denied.exit_code == 126, denied.output
	}
}
