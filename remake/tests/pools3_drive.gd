extends Node
## WHAT THIS IS: two proofs about the computers' energy pools that need whole runs. With no human in the match: THE DEAD
## BATTERY. With energy pools nothing may read the old battery, so a run that sets every ship's battery to 45 percent
## after every tick (--poison) must play the same match as a run that leaves it full. With a human Admiral: THE TAKEOVER.
## The deputy takes the human's ship twice and gives it back once by the ship's controls and once by an order, with a
## click on a pool in that tick each time; the run is recorded, and its replay must show the same priorities and pools at
## every tick.
##
## HOW IT WORKS: _physics_process() runs before the World each tick (priority -100). The first run of each pair writes a
## file, the second reads it and compares. The dead battery: every 60 ticks one line, a number made from every ship's
## place, speed, hull, priority word and pools, in the order of the ships' ids; it ends after 10,800 ticks (three minutes:
## in the first minute the ships are still on their way out and nobody has fired). The takeover:
## one line a tick; the test det_hash is added as a child, which prints the hash lines and ends the run at --secs.
## Each run ends with "pools3_drive: N failures".
##
## HOW TO RUN IT ("godot" is the Godot console program; <dir> holds the files):
##   godot --headless --path remake --fixed-fps 60 -- --auto --all-ai --seed=7 --variant=energy_pools:on --pools-dir=<dir> --test=pools3_drive
##   the same again with --poison
##   godot --headless --path remake --fixed-fps 60 -- --auto --role=admiral --seed=7 --secs=220 --variant=energy_pools:on --record --recordings-dir=<dir> --record-name=pools3 --pools-dir=<dir> --test=pools3_drive
##   godot --headless --path remake --fixed-fps 60 -- --seed=7 --secs=220 --replay=<dir>/pools3.log --pools-dir=<dir> --test=pools3_drive
## (--secs=220: the takeover run needs two takeovers, and the deputy takes over after 90 seconds with no input.)
##
## WHO USES IT: main.gd loads it for --test=pools3_drive (it calls setup()).

## The length of a dead battery run, and how often it writes a line, in ticks.
const DEAD_TICKS := 10800
const DEAD_EVERY := 60
## What the poisoned run leaves in every battery, as a share of its size.
const POISON := 0.45

## The running match (set by setup()).
var world: World
## How many checks failed.
var fails := 0
## True for the takeover (the match has a human), false for the dead battery.
var _takeover := false
## True for the first run of a pair, which writes the file.
var _first_run := true
## This run's lines, and the file's lines when reading.
var _lines := PackedStringArray()
var _want := PackedStringArray()
var _done := false
## The dead battery: the most ships alive at once, the shots and the boost ticks seen, the ships seen off Balanced, and
## each gun's cooldown at the last tick.
var _most := 0
var _shots := 0
var _boosts := 0
var _off_balanced := 0
var _cd := {}
## The takeover: the tick it began, the tick of the order, the word before it, and how far the script has come.
var _stage := 0
var _mark := 0
var _word := -1
## The words seen after the two ways back.
var _by_controls := -1
var _by_order := -1
var _computer_words: Array = []


## main.gd calls this once, right after the World is built.
func setup(w: World) -> void:
	world = w
	process_physics_priority = -100
	_takeover = w.human != null or str(Game.opt("replay", "")) != ""
	_first_run = not (Game.opt("poison", false) or w.orders.replaying)
	if _takeover:
		var det: Node = load("res://tests/det_hash.gd").new()
		add_child(det)
		det.call("setup", w)
	if not _first_run:
		var f := FileAccess.open(_path(), FileAccess.READ)
		while f != null and not f.eof_reached():
			var line := f.get_line()
			if line != "":
				_want.append(line)


## The file of this pair of runs.
func _path() -> String:
	return str(Game.opt("pools-dir", "")).path_join("pools3_takeover.txt" if _takeover else "pools3_dead.txt")


## Count a failure and print a PASS or FAIL line.
func _check(what: String, ok: bool) -> void:
	print("%s %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		fails += 1


## Before each tick of the world.
func _physics_process(_dt: float) -> void:
	if world == null or _done or world.phase != "play":
		return
	if _takeover:
		_takeover_tick()
	else:
		_dead_tick()


## One tick of the dead battery run.
func _dead_tick() -> void:
	var n := world.tick_count
	var alive := 0
	for s: Ship in world.ships:
		if not s.alive:
			continue
		alive += 1
		_boosts += 1 if s.boosting else 0
		_off_balanced += 1 if s.energy.mode != Rules.ENERGY_BALANCED else 0
		for i in s.mounts.size():
			var key := s.uid * 100 + i
			var cd: float = s.mounts[i].cd
			_shots += 1 if cd > float(_cd.get(key, cd)) else 0
			_cd[key] = cd
		if Game.opt("poison", false):
			s.energy.value = s.energy.max_value * POISON
	_most = maxi(_most, alive)
	if n > 0 and n % DEAD_EVERY == 0:
		_lines.append("%d %s" % [n, _ships_line()])
	if n >= DEAD_TICKS:
		_end_dead()


## Every ship by id: place, speed, hull, priority word and the four pools, as one short number.
func _ships_line() -> String:
	var ships: Array = world.ships.filter(func(s: Ship) -> bool: return s.alive)
	ships.sort_custom(func(a: Ship, b: Ship) -> bool: return a.uid < b.uid)
	var parts := PackedStringArray()
	for s: Ship in ships:
		var one := "%d %.3f %.3f %.3f %.3f %.3f" % [s.uid, s.global_position.x, s.global_position.y, s.velocity.x, s.velocity.y, s.hull]
		if s.pools != null:
			one += " %d %d %d %d %d" % [s.pools.priority_word(), s.pools.main.mp, s.pools.guns.mp, s.pools.shields.mp, s.pools.engines.mp]
		parts.append(one)
	return "%d %s" % [ships.size(), "|".join(parts).md5_text().left(12)]


## The dead battery run is over.
func _end_dead() -> void:
	_done = true
	for line: String in _lines:
		print("pools3_dead %s" % line)
	_check("dead: at least 10 ships alive at once (%d)" % _most, _most >= 10)
	_check("dead: shots and boosts happened (%d shots, %d boost ticks)" % [_shots, _boosts], _shots > 0 and _boosts > 0)
	_check("dead: every ship's routing stays Balanced (%d ticks were not)" % _off_balanced, _off_balanced == 0)
	if _first_run:
		var f := FileAccess.open(_path(), FileAccess.WRITE)
		_check("dead: the lines are written (%d)" % _lines.size(), f != null and _lines.size() >= DEAD_TICKS / DEAD_EVERY - 1)
		if f != null:
			f.store_string("\n".join(_lines) + "\n")
			f.close()
	else:
		var differ := ""
		for i in maxi(_lines.size(), _want.size()):
			if i >= _lines.size() or i >= _want.size() or _lines[i] != _want[i]:
				differ = "first at line %d: '%s' against '%s'" % [i, _lines[i] if i < _lines.size() else "", _want[i] if i < _want.size() else ""]
				break
		_check("dead: a battery held at 45 percent changes nothing %s" % differ, differ == "" and _want.size() >= DEAD_TICKS / DEAD_EVERY - 1)
	print("pools3_drive: %d failures" % fails)
	get_tree().quit()


## One tick of the takeover run: note the pools; in the recorded run, also play the human.
func _takeover_tick() -> void:
	var h := world.human
	if h == null or world.tick_count < 1:
		return
	var s: Ship = h.ship
	var flying := s != null and is_instance_valid(s) and s.alive
	var n := world.tick_count
	if flying and s.pools != null:
		var taken := s.controller != null and not (s.controller is PlayerController)
		_lines.append("%d %d %d %d %d %d %d" % [n, s.pools.priority_word(), s.pools.main.mp, s.pools.guns.mp, s.pools.shields.mp, s.pools.engines.mp, 1 if taken else 0])
		if not world.orders.replaying:
			_play(n, s, taken)
	elif not world.orders.replaying and h.state == "docked" and n % 30 == 0 and n < 900:
		if h.hull_id == "":
			HumanCmd.run(world, "buy_hull", [Ships.FREE_HULL])
		HumanCmd.run(world, "launch")


## The human's part, tick by tick.
func _play(n: int, s: Ship, taken: bool) -> void:
	var word := s.pools.priority_word()
	if taken and not _computer_words.has(word):
		_computer_words.append(word)
	if _stage == 0 and s.pools != null:
		world.speed.tap("pool_raise_0")
		_stage = 1
	elif (_stage == 1 or _stage == 4) and taken:
		_mark = n + 400
		_stage += 1
	elif _stage == 1 or _stage == 4:
		_word = word
	elif _stage == 2 and n >= _mark:
		print("pools3_drive: by controls at tick %d, word before %d, the computer's %d, taken %s" % [n, _word, word, taken])
		world.speed.tap("pool_raise_2")
		Input.action_press("thrust_forward")
		_mark = n
		_stage = 3
	elif _stage == 3 and n == _mark + 1:
		Input.action_release("thrust_forward")
		_by_controls = word if not taken else -2
		_stage = 4
	elif _stage == 5 and n >= _mark:
		print("pools3_drive: by order at tick %d, word before %d, the computer's %d" % [n, _word, word])
		world.orders.submit(Order.make(OrderKinds.DRONE, world.human_team, Rules.ADMIRAL_SEAT, true, {"node": ""}))
		_mark = n
		_stage = 6
	elif _stage == 6:
		print("pools3_drive: after the order, tick %d, word %d, taken %s" % [n, word, taken])
		if n == _mark + 2:
			world.speed.tap("pool_raise_2")
		if n >= _mark + 4:
			_by_order = word if not taken else -2
			_stage = 7


## The run is over (the hash test quit): write or compare, and print the verdict.
func _exit_tree() -> void:
	if not _takeover or world == null or not is_instance_valid(world) or world.orders == null:
		return
	var q := world.orders
	if not q.replaying:
		Input.action_release("thrust_forward")
		var f := FileAccess.open(_path(), FileAccess.WRITE)
		_check("takeover: the file is written (%d ticks)" % _lines.size(), f != null and _lines.size() > 4000)
		if f != null:
			f.store_string("\n".join(_lines) + "\n")
			f.close()
		_check("takeover: the deputy's computer wrote words of its own %s" % [_computer_words], _computer_words.size() >= 2)
		_check("takeover: back by the controls, the word it began with and no click (%d, want %d)" % [_by_controls, _word], _by_controls == _word and _word >= 0)
		_check("takeover: back by an order, that word plus the click (%d, want %d)" % [_by_order, EnergyPools.word_step(_word, 2, 1)], _by_order == EnergyPools.word_step(_word, 2, 1))
	else:
		var differ := 0
		var at := ""
		var compared := mini(_lines.size(), _want.size())
		for i in compared:
			if _lines[i] != _want[i]:
				differ += 1
				if at == "":
					at = "recorded '%s', replayed '%s'" % [_want[i], _lines[i]]
		_check("takeover: every recorded tick was compared (%d of %d)" % [compared, _want.size()], compared > 4000 and compared >= _want.size() - 1)
		_check("takeover: priorities and pools are equal at every tick (%d differ) %s" % [differ, at], differ == 0)
		var r := q.replay
		_check("takeover: the fingerprints agree", r != null and r.header_ok and r.compared > 0 and r.mismatches == 0)
	print("pools3_drive: %d failures" % fails)
