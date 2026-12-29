extends Node
## WHAT THIS IS: the proof that the energy pools' priorities and their Vent are recorded. It plays the human pilot for 20
## seconds with the rule variant energy_pools "on", changes the priorities six times, vents twice, and writes down the
## priorities, the four pools' contents, the Vent, the locked energy and the lockout at every tick beside the recording.
## Started with --replay=<recording> it does not play: it compares every tick of the replay with what was written, besides
## the match's own fingerprints.
##
## HOW IT WORKS: setup() adds the det_hash test as its child (it prints the hash lines and ends the run at --secs).
## _physics_process() runs before the World each tick (priority -100): playing, it holds thrust, fires in bursts, presses
## key 2 once, makes six clicks on the readout's cells and presses Vent twice (world.speed.tap, as a click does). On both
## paths, playing and replaying, it takes the main pool down to half before each Vent and hits the shield once, on the same
## ticks. The file it writes is the recording's name with ".balances" instead of ".log". When the run ends it prints
## "pools2_drive: N failures".
##
## HOW TO RUN IT ("godot" is the Godot console program; the recording lands in <dir>):
##   record: godot --headless --path remake --fixed-fps 60 -- --auto --role=pilot --seed=7 --secs=20 --variant=energy_pools:on --record --recordings-dir=<dir> --record-name=pools2 --test=pools2_drive
##   replay: godot --headless --path remake --fixed-fps 60 -- --seed=7 --secs=20 --replay=<dir>/pools2.log --test=pools2_drive
##
## WHO USES IT: main.gd loads it for --test=pools2_drive (it calls setup()).

## On which tick each click is made: tick -> the action a click on the readout stands for.
const CLICKS := {200: "pool_raise_1", 300: "pool_raise_1", 400: "pool_raise_0", 500: "pool_raise_2", 600: "pool_lower_1", 700: "pool_raise_0"}
## The priorities at the end of CLICKS, as guns, shields, engines.
const END_PRIO := [2, 1, 1]
## On which ticks the main pool is taken down to half, on which Vent is pressed, and on which the shield is hit with its
## pool at 5 points (a lockout).
const HALF_AT := [799, 949]
const VENT_AT := [800, 950]
const HIT_AT := 1000

## The length in ticks of each Vent seen, that of the one now running, and the ticks spent in a lockout.
var _vents: Array = []
var _vent_len := 0
var _dark_ticks := 0

## The running match (set by setup()).
var world: World
## How many checks failed.
var fails := 0
## The hash test that prints the lines the runs are compared by.
var _det: Node
## True when this run plays the human (no replay is running).
var _driving := false
## Playing: the lines of this run. Replaying: the lines of the recorded run, by tick.
var _lines := PackedStringArray()
var _want := {}
## Replaying: the ticks compared, the ticks that differ and the first of them.
var _compared := 0
var _differ := 0
var _first := ""
## The last priorities seen.
var _prio: Array = []


## main.gd calls this once, right after the World is built.
func setup(w: World) -> void:
	world = w
	process_physics_priority = -100
	_det = load("res://tests/det_hash.gd").new()
	add_child(_det)
	_det.call("setup", w)
	_driving = not w.orders.replaying
	if not _driving:
		var f := FileAccess.open(_path(), FileAccess.READ)
		while f != null and not f.eof_reached():
			var line := f.get_line()
			if line != "":
				_want[int(line.get_slice(" ", 0))] = line


## The file of the balances: beside the recording.
func _path() -> String:
	if _driving:
		return str(Game.opt("recordings-dir", "")).path_join("%s.balances" % str(Game.opt("record-name", "pools2")))
	return str(Game.opt("replay", "")).get_basename() + ".balances"


## The priorities and the four pools of the human's ship on this tick, as one line.
func _line() -> String:
	var h := world.human
	if h == null or h.ship == null or not is_instance_valid(h.ship) or not h.ship.alive or h.ship.get("pools") == null:
		return "%d none" % world.tick_count
	var p: Object = h.ship.get("pools")
	var prio: PackedInt32Array = p.get("prio")
	_prio = [prio[0], prio[1], prio[2]]
	var out := "%d %d %d %d" % [world.tick_count, prio[0], prio[1], prio[2]]
	for which: String in ["main", "guns", "shields", "engines"]:
		out += " %d" % int((p.get(which) as Object).get("mp"))
	return out + " %s %s %s" % [p.get("venting"), (p.get("shields") as Object).get("lock_mp"), p.get("dark_left")]


## Note the Vent and the lockout of this tick, then make this tick's changes to the pools, the same on both paths.
func _stage() -> void:
	var h := world.human
	if h.ship == null or not is_instance_valid(h.ship) or not h.ship.alive or h.ship.get("pools") == null:
		return
	var p: Object = h.ship.get("pools")
	if p.get("venting") == true:
		_vent_len += 1
	elif _vent_len > 0:
		_vents.append(_vent_len)
		_vent_len = 0
	var dark: Variant = p.get("dark_left")
	if dark != null and int(dark) > 0:
		_dark_ticks += 1
	if HALF_AT.has(world.tick_count):
		var main: Object = p.get("main")
		@warning_ignore("integer_division")
		main.call("take", maxi(int(main.get("mp")) - int(main.get("cap_mp")) / 2, 0))
	if world.tick_count == HIT_AT:
		var cell: Object = p.get("shields")
		cell.call("take", maxi(int(cell.get("mp")) - 5000, 0))
		var shields: ShieldZones = h.ship.shields
		shields.values[0] = shields.cap(0)
		shields.gate_left[0] = 0.0
		shields.gate_ready = true
		shields.absorb(0, 100.0)


## Were there two Vents of over 30 ticks and a lockout?
func _staged_ok() -> bool:
	return _vents.size() == 2 and int(_vents.min()) > 30 and _dark_ticks > 0


## Before each tick of the world: note the pools, and when playing, fly.
func _physics_process(_dt: float) -> void:
	# (Tick 0 is left out: the recorded run has its ship before it, a replay launches it inside that tick.)
	if world == null or world.human == null or world.phase != "play" or world.tick_count < 1:
		return
	var line := _line()
	_stage()
	if not _driving:
		if _want.has(world.tick_count):
			_compared += 1
			if str(_want[world.tick_count]) != line:
				_differ += 1
				if _first == "":
					_first = "recorded '%s', replayed '%s'" % [_want[world.tick_count], line]
		return
	_lines.append(line)
	var n := world.tick_count
	var s := world.human.ship
	if s == null or not is_instance_valid(s) or not s.alive:
		# Docked at the start: launch through the hangar's own command, which is recorded.
		if world.human.state == "docked" and n % 30 == 0:
			HumanCmd.run(world, "launch")
		return
	world.test_mouse = world.mothership(1 - s.team).global_position
	Input.action_press("thrust_forward")
	world.mouse_fire = floori(n / 90.0) % 2 == 1
	if n == 100:
		Input.action_press("energy_shields")
	elif n == 103:
		Input.action_release("energy_shields")
	if CLICKS.has(n):
		world.speed.tap(String(CLICKS[n]))
	if VENT_AT.has(n):
		world.speed.tap("vent")


## Count a failure and print a PASS or FAIL line.
func _check(what: String, ok: bool) -> void:
	print("%s %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		fails += 1


## The match is over (the hash test quit): print the verdict.
func _exit_tree() -> void:
	if world == null or not is_instance_valid(world) or world.orders == null:
		return
	var q := world.orders
	if _driving:
		Input.action_release("thrust_forward")
		world.mouse_fire = false
		var f := FileAccess.open(_path(), FileAccess.WRITE)
		_check("the balances file is written (%d ticks)" % _lines.size(), f != null and _lines.size() > 1000)
		if f != null:
			f.store_string("\n".join(_lines) + "\n")
			f.close()
		_check("the priorities ended at %s (%s)" % [END_PRIO, _prio], _prio == END_PRIO)
		var words := 0
		var vents := 0
		if q.log != null:
			for row: Array in OrderLog.read(q.log.path)["controls"]:
				if str(row[2]).contains(" p"):
					words += 1
				if str(row[2]).ends_with(" v"):
					vents += 1
		_check("the recording holds the requests (%d lines with a p word)" % words, words >= 7)
		_check("the recording holds the two Vent presses (%d lines end in v)" % vents, vents == 2)
		_check("two Vents of over 30 ticks and a lockout (%s, %d ticks off)" % [_vents, _dark_ticks], _staged_ok())
	else:
		_check("every recorded tick was compared (%d of %d)" % [_compared, _want.size()], _compared > 1000 and _compared >= _want.size() - 1)
		_check("priorities, pool balances, Vent, locked energy and lockout are equal at every tick (%d differ) %s" % [_differ, _first], _differ == 0)
		_check("two Vents of over 30 ticks and a lockout (%s, %d ticks off)" % [_vents, _dark_ticks], _staged_ok())
		var r := q.replay
		_check("the fingerprints agree", r != null and r.header_ok and r.compared > 0 and r.mismatches == 0)
	print("pools2_drive: %d failures" % fails)
