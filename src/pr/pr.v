module main

import common.pr as prmod
import io
import os

fn main() {
	mut set := prmod.parse_args(os.args[1..])
	if set.operands.len == 0 {
		set.operands << '-'
	}
	mut files := [][]u8{}
	for operand in set.operands {
		if operand == '-' {
			files << io.read_all(io.ReadAllConfig{ reader: os.stdin() }) or {
				eprintln('pr: standard input: ${err}')
				exit(1)
			}
		} else {
			files << os.read_bytes(operand) or {
				eprintln('pr: ${operand}: ${err}')
				exit(1)
			}
		}
	}
	print(prmod.run(set, files))
}
