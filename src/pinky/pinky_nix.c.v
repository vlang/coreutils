module main

import common
import common.pwd

fn utmp_entries(names []string) []Entry {
	mut records := []C.utmpx{}
	common.read_utmp(common.utmp_file_charptr, mut records, .user_process)
	mut entries := []Entry{}
	for u in records {
		name := u.ut_user[..].bytestr().all_before('\x00')
		if name == '' || (names.len > 0 && name !in names) { continue }
		line := u.ut_line[..].bytestr().all_before('\x00')
		entries << Entry{
			name:  name
			gecos: pwd.get_full_name(name)
			line:  line
			idle:  idle_for(line)
			time:  i64(u.ut_tv.tv_sec)
			where: u.ut_host[..].bytestr().all_before('\x00')
		}
	}
	return entries
}
