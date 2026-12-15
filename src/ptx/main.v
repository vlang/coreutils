import common.ptx as ptxmod
import io
import os

fn main() {
	run() or {
		eprintln('ptx: ${err}')
		exit(1)
	}
}

fn run() ! {
	mut set := ptxmod.parse_args(os.args[1..])
	ptxmod.load_filters(mut set)!
	if set.operands.len == 0 { set.operands << '-' }
	mut entries := []ptxmod.Entry{}
	for path in set.operands {
		mut file := if path == '-' { os.stdin() } else { os.open(path)! }
		defer {
			if path != '-' { file.close() }
		}
		data := io.read_all(reader: file)!
		entries << ptxmod.build_entries(data.bytestr(), set)
	}
	ptxmod.sort_entries(mut entries)
	for row in ptxmod.render(entries, set) { println(row) }
}
