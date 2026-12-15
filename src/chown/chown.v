module main

import common.ownership
import os

fn main() {
	ownership.run(false, os.args[1..])
}
