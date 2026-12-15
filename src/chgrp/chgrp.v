module main

import common.ownership
import os

fn main() {
	ownership.run(true, os.args[1..])
}
