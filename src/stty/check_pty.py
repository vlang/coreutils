"""Exercise terminal state on a private pseudo-terminal, never the user's tty."""
import fcntl
import os
import pty
import struct
import subprocess
import sys
import termios

master, slave = pty.openpty()


def run(*args):
    return subprocess.check_output([sys.argv[1], *args], stdin=slave, text=True).strip()


fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 30, 90, 0, 0))
attrs = termios.tcgetattr(slave)
attrs[4] = attrs[5] = termios.B9600
attrs[6][termios.VINTR] = b"\x18"
termios.tcsetattr(slave, termios.TCSANOW, attrs)

assert "speed 9600 baud" in run()
assert run("-F", os.ttyname(slave), "size") == "30 90"
report = run("-a")
assert "rows 30; columns 90;" in report and "intr = ^X;" in report
assert max(map(len, report.splitlines()[4:])) <= 79
saved = run("-g")
run("-icanon", "-echo")
assert not termios.tcgetattr(slave)[3] & (termios.ICANON | termios.ECHO)
run(saved)
after = termios.tcgetattr(slave)
assert after[:3] == attrs[:3] and after[4:] == attrs[4:]
# Darwin marks input pending when returning to canonical mode.
assert (after[3] ^ attrs[3]) & ~getattr(termios, "PENDIN", 0) == 0
run("-icanon", "-echo", "sane")
after = termios.tcgetattr(slave)
assert after[3] & termios.ICANON and after[3] & termios.ECHO
assert after[4:6] == attrs[4:6]
assert after[6][termios.VINTR] == b"\x03"
