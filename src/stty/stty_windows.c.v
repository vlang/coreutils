module main

fn run_stty(args []string) {
	die_stty('terminal attributes are unavailable on this platform', 1)
}
