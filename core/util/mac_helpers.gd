extends RefCounted
## macOS: the system services AppKit starts for the game's window ("AutoFill (Umbral Reaches)", Safari's autofill;
## "ThemeWidgetControlViewService (Umbral Reaches)", the window's controls) outlive the game. With one still up when the
## game exits, macOS marks it "exited with subordinates" and the Dock keeps it as "Running in Background" until it is
## quit by hand (Luke, 24 Nov); closed only after the exit, the mark stuck anyway. So they are closed as the game quits,
## before it exits: every app-registry entry named "<anything> (<this app's name>)" whose program is one of macOS's own
## (under /System/), found with lsappinfo, asked to end (TERM), and ended (KILL) only if it is still there after the wait.
## Nothing else is touched: not another app's helpers, not a program outside /System/. A no-op off macOS or headless.
## Load by path (no class_name): const MacHelpers := preload("res://core/util/mac_helpers.gd")

static var _done := false


## Close this process's own macOS helpers (once).
static func reap() -> void:
	if _done or OS.get_name() != "macOS" or DisplayServer.get_name() == "headless":
		return
	_done = true
	var out: Array = []
	if OS.execute("lsappinfo", ["list"], out) != 0 or out.is_empty():
		return
	var entries := _entries(String(out[0]))
	var me := str(OS.get_process_id())
	var mine := ""
	for e: Array in entries:
		if e[1] == me:
			mine = e[0]
	if mine == "":
		return
	var tail := " (%s)" % mine
	var killed: Array[int] = []
	for e: Array in entries:
		var name: String = e[0]
		var pid := int(e[1])
		if not name.ends_with(tail) or pid <= 1 or str(pid) == me:
			continue
		var cmd: Array = []
		OS.execute("ps", ["-o", "comm=", "-p", str(pid)], cmd)
		if not cmd.is_empty() and String(cmd[0]).strip_edges().begins_with("/System/"):
			OS.execute("/bin/kill", ["-TERM", str(pid)])        # asked first: a service let go cleanly leaves the registry
			killed.append(pid)
	# gone before the game is, from the registry too (it drops a dead helper's entry a moment after the death): macOS
	# marks the exit by what the registry still lists at that moment, and never looks again
	var t0 := Time.get_ticks_msec()
	var left := killed.size()
	while left > 0 and Time.get_ticks_msec() - t0 < 1500:
		OS.delay_msec(40)
		var now: Array = []
		OS.execute("lsappinfo", ["list"], now)
		left = 0
		for e: Array in _entries(String(now[0]) if not now.is_empty() else ""):
			if String(e[0]).ends_with(tail) and killed.has(int(e[1])):
				left += 1
	for k in killed:
		if OS.execute("/bin/kill", ["-0", str(k)]) == 0:
			OS.kill(k)                                       # (SIGKILL: the theme service ignores TERM)
	print("MAC_HELPERS closed %d (%s) in %d ms, %d still listed" % [killed.size(), mine, Time.get_ticks_msec() - t0, left])


## [name, pid] of each app-registry entry ('NN) "Name" ASN:...' then a '    pid = N ...' line).
static func _entries(text: String) -> Array:
	var out: Array = []
	var name := ""
	for line in text.split("\n"):
		var l := line.strip_edges()
		var q0 := l.find(") \"")
		if q0 > 0 and l.substr(0, q0).is_valid_int():
			var q1 := l.find("\"", q0 + 3)
			name = l.substr(q0 + 3, q1 - q0 - 3) if q1 > q0 else ""
		elif l.begins_with("pid = ") and name != "":
			out.append([name, l.substr(6).get_slice(" ", 0)])
			name = ""
	return out
