extends "res://tests/pools2_drive.gd"
## WHAT THIS IS: the proof that overcharge is recorded. It plays the human pilot for 20 seconds with the rule variant
## energy_pools "on", switches overcharge six times (the readout's button and key 4, on all three systems), and writes
## down the four pools' contents and the overcharged system at every tick beside the recording. Started with
## --replay=<recording> it compares every tick of the replay with what was written, besides the match's fingerprints.
##
## HOW IT WORKS: set up as pools2_drive, whose file and comparison it uses. Playing, it holds thrust and fires in bursts.
##
## HOW TO RUN IT ("godot" is the Godot console program; the recording lands in <dir>):
##   record: godot --headless --path remake --fixed-fps 60 -- --auto --role=pilot --seed=7 --secs=20 --variant=energy_pools:on --record --recordings-dir=<dir> --record-name=pools5 --test=pools5_drive
##   replay: godot --headless --path remake --fixed-fps 60 -- --seed=7 --secs=20 --replay=<dir>/pools5.log --test=pools5_drive
##
## WHO USES IT: main.gd loads it for --test=pools5_drive (it calls setup()).

## On which tick each switch is made: tick -> the click or key it stands for.
const SWITCHES := {200: "overcharge", 310: "overcharge", 400: "energy_balanced", 510: "energy_balanced", 600: "overcharge", 700: "energy_balanced"}
## On which ticks a system is picked: tick -> its pick key's action.
const PICKS := {300: "energy_shields", 500: "energy_thrusters"}
## The overcharged system after each switch: tick of the switch -> the system.
const AFTER := [0, 1, -1, 2, -1, 2]

## The systems seen overcharged, one entry for each change.
var _seen: Array = []
## The last one seen.
var _last := -1


## The overcharged system and the four pools of the human's ship on this tick, as one line.
func _line() -> String:
	var h := world.human
	if h == null or h.ship == null or not is_instance_valid(h.ship) or not h.ship.alive or h.ship.get("pools") == null:
		return "%d none" % world.tick_count
	var p: Object = h.ship.get("pools")
	var over: Variant = p.get("over")
	var now := int(over) if over != null else -1
	if now != _last:
		_seen.append(now)
		_last = now
	var out := "%d %d" % [world.tick_count, now]
	for which: String in ["main", "guns", "shields", "engines"]:
		out += " %d" % int((p.get(which) as Object).get("mp"))
	return out


## Before each tick of the world: note the pools, and when playing, fly.
func _physics_process(_dt: float) -> void:
	if world == null or world.human == null or world.phase != "play" or world.tick_count < 1:
		return
	var line := _line()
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
	for at: int in PICKS:
		if n == at:
			Input.action_press(String(PICKS[at]))
		elif n == at + 3:
			Input.action_release(String(PICKS[at]))
	if SWITCHES.has(n):
		world.speed.tap(String(SWITCHES[n]))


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
		_check("overcharge went %s (%s)" % [AFTER, _seen], _seen == AFTER)
		var words := 0
		if q.log != null:
			for row: Array in OrderLog.read(q.log.path)["controls"]:
				if str(row[2]).contains(" o"):
					words += 1
		_check("the recording holds the switches (%d lines with an o word)" % words, words >= 6)
	else:
		_check("every recorded tick was compared (%d of %d)" % [_compared, _want.size()], _compared > 1000 and _compared >= _want.size() - 1)
		_check("the overcharged system and the pool balances are equal at every tick (%d differ) %s" % [_differ, _first], _differ == 0)
		_check("overcharge went %s in the replay too (%s)" % [AFTER, _seen], _seen == AFTER)
		var r := q.replay
		_check("the fingerprints agree", r != null and r.header_ok and r.compared > 0 and r.mismatches == 0)
	print("pools5_drive: %d failures" % fails)
