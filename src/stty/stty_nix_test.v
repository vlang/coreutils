module main

import common.testing
import os

fn test_stty_on_pseudoterminal() {
	os.find_abs_path_of_executable('python3') or { return }
	exe := testing.prepare_executable('stty')
	result := os.exec_opt(['python3', os.join_path(@VMODROOT, 'src', 'stty', 'check_pty.py'), exe]) or { panic(err) }
	assert result.exit_code == 0, result.output
}

fn test_char_repr_control_codes() {
	assert char_repr(3) == '^C'
	assert char_repr(28) == '^\\'
	assert char_repr(127) == '^?'
	assert char_repr(u8(`x`)) == 'x'
}

fn test_lookup_mode_finds_every_tabled_mode() {
	for m in modes {
		found := lookup_mode(m.name) or { panic('missing mode ${m.name}') }
		assert found.bit == m.bit
		assert found.bit != 0
	}
	assert lookup_mode('definitely-not-a-mode') == none
}
