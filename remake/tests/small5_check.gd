extends Node
## WHAT THIS IS: the check of order SMALL5. A person's Repeat (from a build row's button or from a buy) stays on through
## a plain buy, which adds an item built once; cancelling a hull's last item takes its Repeat off (switch "buy_repeat";
## off in a recording made before it). Once the playback of a recording has stopped, the person who plays on is a player
## again: their orders are taken and carried out, nothing is compared with the recording any more, the pause reads as
## the command pause and one press of P ends it.
##
## A lit R promises that one order of the hull comes back, and its tip says how many do.
##
## HOW IT WORKS: it has three runs, told apart by --replay.
##   A (no --replay): first a match is recorded on main's world (item.log, copied to base_r1.log) for the other two
##     runs. Then matches in the seat of a human Admiral, stepped by hand: r1-r13 are the buys, the row's button and
##     the x, s1-s6 the playback that stops at 0:40 and is played on. With no window a stop asks the program to end, so
##     no frame is waited for after one.
##   B (--replay=<dir>/item.log, main's world, which has the screens): h0 and h6 while it plays, h1-h5 and h7 after the
##     stop.
##   C (--replay=<dir>/base_r1.log, a recording of a build without the switch): the switch is off and it plays the same.
## The team's money is held at 0 in every match, recording and playback alike.
##
## HOW TO RUN IT ("godot" is the Godot console program, started from the folder that holds remake/):
##   godot --headless --path remake --fixed-fps 60 -- --role=admiral --seed=1 --no-jungle --force-hud --recordings-dir=<dir> --test=small5_check
## and the same with --replay=<dir>/item.log (run B) or --replay=<dir of a run on the older build>/base_r1.log (run C).
## Without --auto: --auto buys and flies a Fighter before run A's recording opens, so the playback would miss that ship.
## It prints "small5_check: <n> checks, <k> failures" and, only when k is 0, "small5_check: 0 failures".
##
## WHO USES IT: main.gd loads it for --test=small5_check (it calls setup()).

## The scene a match is built from.
const WORLD_SCENE := "res://scenes/world/world.tscn"
## The window the screen cases use.
const WINDOW := Vector2i(1280, 720)
## A point of that window with nothing under the pointer.
const FREE := Vector2(640.0, 330.0)
## The person tries their orders while run B's playback is on this tick.
const PLAYING_TICK := 1000
## Run B's playback is stopped on this tick.
const STOP_TICK := 1100

## The match main.gd built.
var world: World
## Its command view (run B).
var view: CommandView
## How many checks were made.
var _checks := 0
## How many of them failed.
var _fails := 0


## main.gd calls this once, right after the World is built.
func setup(w: World) -> void:
	world = w
	process_mode = Node.PROCESS_MODE_ALWAYS
	w.set_physics_process(false)
	_run.call_deferred()


## The run the command line asks for, then the closing line.
func _run() -> void:
	var file: Variant = Game.opt("replay")
	if not (file is String):
		_run_a()
	elif (file as String).get_file() == "base_r1.log":
		_run_c()
	else:
		await _run_b()
	print("small5_check: %d checks, %d failures" % [_checks, _fails])
	if _fails == 0:
		print("small5_check: 0 failures")
	get_tree().quit()


## Count one check and print its line.
func _check(what: String, ok: bool, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_fails += 1
	print("small5_check: %s %s (%s)" % ["PASS" if ok else "FAIL", what, detail])


# --- matches and orders -------------------------------------------------------------------

## A new match in the seat of a human Admiral with no computer pilots, stepped by the check.
func _new_world() -> World:
	Game.options["no-pilots"] = true
	seed(7)
	var w := (load(WORLD_SCENE) as PackedScene).instantiate() as World
	add_child(w)
	w.set_physics_process(false)
	Game.world = w
	w.setup("admiral")
	Game.options.erase("no-pilots")
	return w


## A new match that plays the log at `path` back, to `until` when that is given.
func _replay_world(path: String, until: String = "") -> World:
	Game.options["replay"] = path
	if until != "":
		Game.options["replay-until"] = until
	var w := _new_world()
	Game.options.erase("replay")
	Game.options.erase("replay-until")
	return w


## Free a match the check built.
func _drop(w: World) -> void:
	remove_child(w)
	w.free()
	Game.world = world


## `n` ticks of `w`, the person's team holding no money.
func _steps(w: World, n: int) -> void:
	for i in n:
		w.teams[w.human_team].treasury = 0.0
		Game.world = w
		w._physics_process(1.0 / 60.0)


## Ticks of `w` until it has taken tick `tick`.
func _steps_to(w: World, tick: int) -> void:
	while w.tick_count < tick:
		_steps(w, 1)


## Ticks of `w` until its playback has stopped (a few thousand at most).
func _steps_to_stop(w: World) -> bool:
	for i in 6000:
		if w.orders.replay_stopped():
			return true
		_steps(w, 1)
	return w.orders.replay_stopped()


## An order of the person in the Admiral's seat, from the screen's door; returns the queue's answer.
func _person(w: World, kind: String, settings: Dictionary, target_kind: String = "none", target = null) -> String:
	return w.orders.submit(Order.make(kind, w.human_team, Rules.ADMIRAL_SEAT, true, settings, [], target_kind, target))


## The person buys three Fighters for a lane, with the buy's Repeat as given, and 5 ticks pass.
func _buy(w: World, repeat: int) -> String:
	var said := _person(w, OrderKinds.PRODUCE, {"hull": Ships.DEFAULT_HULL, "count": 3, "rally": "lane", "repeat": repeat})
	_steps(w, 5)
	return said


## The person presses the Fighter row's Repeat button, on (1) or off (0), and 5 ticks pass.
func _row(w: World, on: int) -> String:
	var said := _person(w, OrderKinds.SET_REPEAT, {"repeat": on}, "id", Ships.DEFAULT_HULL)
	_steps(w, 5)
	return said


## r1's steps: a plain buy (a row has a button only once there is an item), the row's Repeat on, a plain buy.
func _r1_steps(w: World) -> String:
	return _buy(w, 0) + _row(w, 1) + _buy(w, 0)


## The person presses the x of the list's item `i`, and 5 ticks pass.
func _cancel(w: World, i: int) -> String:
	var items := _list(w).items
	if i >= items.size():
		return "no item %d" % i
	var said := _person(w, OrderKinds.CANCEL, {}, "item", str(items[i]["id"]))
	_steps(w, 5)
	return said


## A computer's order for the person's team (not the person's own), and 5 ticks pass.
func _computer(w: World, kind: String, settings: Dictionary, target_kind: String = "none", target = null) -> String:
	var said := w.orders.submit(Order.make(kind, w.human_team, Rules.ADMIRAL_SEAT, false, settings, [], target_kind, target))
	_steps(w, 5)
	return said


## The build list of the person's team.
func _list(w: World) -> Production:
	return (w.teams[w.human_team] as TeamState).production


## "repeat <a> person <b> items <n>" for the Fighter.
func _state(w: World) -> String:
	var p := _list(w)
	return "repeat %d person %d items %d" % [int(p.repeat.get(Ships.DEFAULT_HULL, 0)), int(p.repeat_person.get(Ships.DEFAULT_HULL, -1)), p.items.size()]


## The Fighter repeat of `w`: 1 on, 0 off.
func _repeat(w: World) -> int:
	return int(_list(w).repeat.get(Ships.DEFAULT_HULL, 0))


# --- run A ----------------------------------------------------------------------------------

## The recording of runs B and C, on main's world, then the cases of the buys and of the stop.
func _run_a() -> void:
	var dir := MatchRecorder.folder()
	DirAccess.make_dir_recursive_absolute(dir)
	_record_main(dir)
	_buy_cases()
	_stop_cases(dir.path_join("small5_l.log"))
	_playback_case(dir.path_join("small5_r6.log"))


## item.log: r1's steps and then nothing to tick 1300, on main's world, so that a playback builds the same match.
## base_r1.log is a copy: the one a run on the older build leaves is what run C plays.
func _record_main(dir: String) -> void:
	var path := dir.path_join("item.log")
	var opened := world.orders.open_log(path)
	_steps(world, 10)
	var said := _r1_steps(world)
	_steps_to(world, 1300)
	world.orders.close(world)
	var copied := DirAccess.copy_absolute(path, dir.path_join("base_r1.log"))
	_check("setup: item.log recorded on main's world and copied to base_r1.log", opened and said == "" and copied == OK, "answers '%s', %s" % [said, _state(world)])


## Is item `i` of `w`'s list marked to be built once?
func _once(w: World, i: int) -> bool:
	var items := _list(w).items
	return i < items.size() and bool(items[i].get("once", false))


## How many items of `w`'s list are not marked to be built once.
func _repeating(w: World) -> int:
	var n := 0
	for it: Dictionary in _list(w).items:
		if not bool(it.get("once", false)):
			n += 1
	return n


## Build every item that is in the list now (the person's team has money for this; a rebuild of a docked squadron is left
## alone), until none of them is left; returns how many items the list then holds, or -1 when they were not all built.
func _build_out(w: World) -> int:
	var ids: Array = _list(w).items.filter(func(it: Dictionary) -> bool: return not bool(it.get("refit", false))).map(func(it: Dictionary) -> String: return str(it["id"]))
	for i in 20000:
		var left := ids.filter(func(id: String) -> bool: return not _list(w).find(id).is_empty())
		if left.is_empty():
			return _list(w).items.size()
		w.teams[w.human_team].treasury = 100000.0
		Game.world = w
		w._physics_process(1.0 / 60.0)
	return -1


## r1 to r5 and r7 to r10, then r11 to r13 (_promise_cases()).
func _buy_cases() -> void:
	var w := _new_world()
	var said := _r1_steps(w)
	_check("r1 the row's Repeat stays on through a plain buy, and what that buy adds is built once", said == "" and _repeat(w) == 1 and int(_list(w).repeat_person.get(Ships.DEFAULT_HULL, 0)) == 1 and _list(w).items.size() == 2 and not _once(w, 0) and _once(w, 1), "answers '%s', %s, once %s %s" % [said, _state(w), _once(w, 0), _once(w, 1)])
	var after := _build_out(w)
	_check("r1 with both items built, one comes back", after == 1 and _repeat(w) == 1, "items after %d, %s" % [after, _state(w)])
	_drop(w)

	w = _new_world()
	said = _r1_steps(w)
	said += _person(w, OrderKinds.DEPUTY, {"preset": "balanced"})
	var thinks := 0
	for i in 3600:
		_steps(w, 1)
		var ai = w.admiral_ai[w.human_team]
		thinks = 0 if ai == null else int(ai.think_count)
		if i >= 599 and thinks > 0:
			break
	said += _person(w, OrderKinds.DEPUTY, {"preset": "off"})
	_steps(w, 5)
	_check("r2 it is still the person's after a Deputy came and went", said == "" and thinks > 0 and _repeat(w) == 1, "answers '%s', the Deputy thought %d times, %s" % [said, thinks, _state(w)])
	_drop(w)

	w = _new_world()
	said = _buy(w, 1) + _buy(w, 0)
	_check("r3 a Repeat that came from a buy stays through a plain buy too", said == "" and _repeat(w) == 1 and int(_list(w).repeat_person.get(Ships.DEFAULT_HULL, -1)) == 1 and _list(w).items.size() == 2 and _once(w, 1), "answers '%s', %s, once %s" % [said, _state(w), _once(w, 1)])
	after = _build_out(w)
	_check("r3 with both items built, one comes back", after == 1, "items after %d, %s" % [after, _state(w)])
	_drop(w)

	w = _new_world()
	said = _buy(w, 0) + _row(w, 1) + _row(w, 0) + _buy(w, 0)
	_check("r4 the row's button still switches it off, and a plain buy leaves it off", said == "" and _repeat(w) == 0 and _repeating(w) == 2, "answers '%s', %s, repeating %d" % [said, _state(w), _repeating(w)])
	after = _build_out(w)
	_check("r4 with both items built, none comes back", after == 0, "items after %d" % after)
	_drop(w)

	var had := Game.variants.has("buy_repeat")
	var was: Variant = Game.variants.get("buy_repeat")
	Game.variants["buy_repeat"] = "off"
	w = _new_world()
	said = _r1_steps(w)
	_check("r5 with the switch off a plain buy switches it off, as before", said == "" and _repeat(w) == 0 and _repeating(w) == 2, "answers '%s', %s, repeating %d" % [said, _state(w), _repeating(w)])
	said = _person(w, OrderKinds.SET_REPEAT, {"repeat": 1}, "id", Ships.DEFAULT_HULL)
	_steps(w, 5)
	said += _cancel(w, 0) + _cancel(w, 0)
	_check("r5 with the switch off cancelling the last item leaves the Repeat on, as before", said == "" and _repeat(w) == 1 and _list(w).items.is_empty(), "answers '%s', %s" % [said, _state(w)])
	_drop(w)
	if had:
		Game.variants["buy_repeat"] = was
	else:
		Game.variants.erase("buy_repeat")

	w = _new_world()
	said = _buy(w, 0) + _row(w, 1)
	var bought := 0
	while bought < 5 and _buy(w, 0) == "":
		bought += 1
	var listed := _list(w).items.size()
	_check("r7 plain buys until the list is full (a Shift buy) leave one repeating item", said == "" and bought >= 3 and listed == bought + 1 and _repeating(w) == 1, "answers '%s', %d plain buys taken, %d items, repeating %d" % [said, bought, listed, _repeating(w)])
	after = _build_out(w)
	_check("r7 with all of them built, one comes back", after == 1, "items after %d" % after)
	_drop(w)

	w = _new_world()
	said = _r1_steps(w) + _cancel(w, 0)
	var still := _repeat(w)
	said += _cancel(w, 0)
	_check("r8 cancelling the hull's last item takes its Repeat off with it, not before", said == "" and still == 1 and _repeat(w) == 0 and not _list(w).repeat_person.has(Ships.DEFAULT_HULL), "answers '%s', after one cancel %d, %s" % [said, still, _state(w)])
	said = _buy(w, 0)
	_check("r8 and a later plain buy repeats nothing", said == "" and _repeat(w) == 0 and _repeating(w) == 1, "answers '%s', %s" % [said, _state(w)])
	_drop(w)

	w = _new_world()
	said = _buy(w, 0) + _row(w, 1) + _computer(w, OrderKinds.PRODUCE, {"hull": Ships.DEFAULT_HULL, "count": 3, "rally": "lane", "repeat": 0})
	_check("r9 a computer's buy that names Repeat off switches it off, as before", said == "" and _repeat(w) == 0 and _repeating(w) == 2, "answers '%s', %s, repeating %d" % [said, _state(w), _repeating(w)])
	_drop(w)

	var unlocked := Game.unlock_everything
	Game.unlock_everything = true
	w = _new_world()
	said = _buy(w, 0) + _row(w, 1) + _computer(w, OrderKinds.SET_REPEAT, {"repeat": 1}, "id", "lance")
	var lance_on := int(_list(w).repeat.get("lance", 0))
	said += _person(w, OrderKinds.PRODUCE, {"hull": "lance", "count": 1, "rally": "lane", "repeat": 0})
	_steps(w, 5)
	_check("r10 each hull has its own: a plain buy of a hull the person never put on Repeat switches that one off", said == "" and lance_on == 1 and int(_list(w).repeat.get("lance", 0)) == 0 and _repeat(w) == 1 and _repeating(w) == 2, "answers '%s', lance %d -> %d, %s, repeating %d" % [said, lance_on, int(_list(w).repeat.get("lance", 0)), _state(w), _repeating(w)])
	_drop(w)
	Game.unlock_everything = unlocked

	_promise_cases()
	_deputy_cancel_case()


## r14: beside a working Deputy, a person who cancels the Fighter's last order takes its Repeat off, and the Deputy,
## wanting it on, leaves it off (as when the person presses the row's button off).
func _deputy_cancel_case() -> void:
	var w := _new_world()
	var said := _buy(w, 0) + _row(w, 1) + _person(w, OrderKinds.DEPUTY, {"preset": "balanced"})
	_steps(w, 5)
	var had := _repeat(w)
	for i in 20:
		var at := -1
		var items := _list(w).items
		for j in items.size():
			if items[j]["kind"] == Production.SHIP and str(items[j]["what"]) == Ships.DEFAULT_HULL and not bool(items[j].get("refit", false)):
				at = j
		if at < 0:
			break
		said += _cancel(w, at)
	var ai: AdmiralAI = w.admiral_ai[w.human_team]
	var off := _repeat(w)
	if ai != null:
		ai.production._repeat(_list(w), true)
		_steps(w, 5)
	_check("r14 beside a Deputy, the Repeat a person's last cancel took off stays off", said == "" and ai != null and had == 1 and off == 0 and _repeat(w) == 0 and _list(w).repeat_barred.has(Ships.DEFAULT_HULL), "answers '%s', a Deputy %s, on before %d, after the cancels %d, after the Deputy wants it %d, barred %s" % [said, ai != null, had, off, _repeat(w), _list(w).repeat_barred.has(Ships.DEFAULT_HULL)])
	_drop(w)


## r11 to r13: a lit R promises that one order comes back, also when the row that would have brought it is gone and only
## a plain buy's is left.
func _promise_cases() -> void:
	var w := _new_world()
	var said := _r1_steps(w) + _cancel(w, 0)
	var left := _list(w).items.size() == 1 and _once(w, 0) and _repeat(w) == 1
	var after := _build_out(w)
	var again := _build_out(w)
	_check("r11 the repeating row is cancelled and the other one built: one comes back, and again", said == "" and left and after == 1 and again == 1 and _repeating(w) == 1, "answers '%s', the plain buy's row left %s, items after %d then %d, repeating %d" % [said, left, after, again, _repeating(w)])
	_drop(w)

	w = _new_world()
	said = _buy(w, 0) + _row(w, 1)
	var p := _list(w)
	var started := _start(w)
	p.capacity.reserve(p.capacity.limit())
	after = _build_out(w)
	p.capacity.release(p.capacity.limit())
	_check("r12 at the fleet limit nothing is queued again and the Repeat stays on", said == "" and started and after == 0 and _repeat(w) == 1, "answers '%s', started %s, items after %d, %s" % [said, started, after, _state(w)])
	said = _buy(w, 0)
	after = _build_out(w)
	_check("r12 then a plain buy, built: one comes back", said == "" and after == 1 and _repeating(w) == 1, "answers '%s', items after %d, repeating %d, %s" % [said, after, _repeating(w), _state(w)])
	_drop(w)

	w = _new_world()
	said = _r1_steps(w)
	_build_out(w)
	said += _buy(w, 0)
	p = _list(w)
	var docked: Squad = null
	for id: int in w.squads:
		var s: Squad = w.squads[id] as Squad
		if s != null and s.team == w.human_team and s.hull_id == Ships.DEFAULT_HULL and s.kind != "wing" and not s.member_uids.is_empty():
			docked = s
	if docked != null:
		p.add_refit(docked, 1)["held"] = true
	said += _cancel(w, 0)
	after = _build_out(w)
	_check("r13 a rebuild of a docked squadron does not count as the order that repeats", said == "" and docked != null and after == 2 and p.refit_items() == 1 and p.ship_items() == 1 and not _once(w, 1), "answers '%s', a squadron to rebuild %s, items after %d, rebuilds %d, ship orders %d" % [said, docked != null, after, p.refit_items(), p.ship_items()])
	_drop(w)


## Ticks with money until the first item of the list is being built (600 at most).
func _start(w: World) -> bool:
	for i in 600:
		var items := _list(w).items
		if not items.is_empty() and bool(items[0]["running"]):
			return true
		w.teams[w.human_team].treasury = 100000.0
		Game.world = w
		w._physics_process(1.0 / 60.0)
	return false


## r6: r1 recorded to past tick 600 and played back to the recording's end.
func _playback_case(path: String) -> void:
	var w := _new_world()
	w.orders.open_log(path)
	var said := _r1_steps(w)
	_steps_to(w, 700)
	w.orders.close(w)
	_drop(w)
	var p := _replay_world(path)
	var stopped := _steps_to_stop(p)
	var r: ReplayPlayer = p.orders.replay
	_check("r6 the recording plays back the same", said == "" and stopped and r != null and r.verdict_ok and r.compared > 0, "stopped %s, verdict %s, compared %d" % [stopped, r != null and r.verdict_ok, 0 if r == null else r.compared])
	_check("r6 the playback has the row's Repeat still on", _repeat(p) == 1, _state(p))
	_drop(p)


## s1 to s6: a match with nothing before 0:40 and the destroyer row's Repeat on at tick 2700, played back to 0:40 and
## played on. Just before the stop a computer's order is queued to be carried out after it.
func _stop_cases(path: String) -> void:
	var w := _new_world()
	w.orders.open_log(path)
	_steps_to(w, 2700)
	var said := _person(w, OrderKinds.SET_REPEAT, {"repeat": 1}, "id", "destroyer")
	_steps_to(w, 3600)
	_check("setup: the recording L has the destroyer row on", said == "" and int(_list(w).repeat.get("destroyer", 0)) == 1, "answer '%s'" % said)
	w.orders.close(w)
	_drop(w)

	var p := _replay_world(path, "0:40")
	var q := p.orders
	var t := p.human_team
	_steps_to(p, 2390)
	var queued := q.apply_later(Order.make(OrderKinds.SET_REPEAT, t, Rules.ADMIRAL_SEAT, false, {"repeat": 1}, [], "id", "lance"), 60)
	var stopped := false
	for i in 100:
		_steps(p, 1)
		if q.replay_stopped():
			stopped = true
			break
	var r: ReplayPlayer = q.replay
	var compared := -1 if r == null else r.compared
	var mismatches := -1 if r == null else r.mismatches
	_check("setup: the playback stopped at 0:40 with the computer's order waiting", stopped and queued == "" and p.tick_count < 2450, "tick %d, order '%s', compared %d" % [p.tick_count, queued, compared])

	said = _person(p, OrderKinds.PRODUCE, {"hull": Ships.DEFAULT_HULL, "count": 3, "rally": "lane", "repeat": 1})
	_check("s1 after the stop a person's buy is taken", said == "", "answer '%s'" % said)
	_steps(p, 5)
	_check("s2 and it is carried out", int(_list(p).repeat_person.get(Ships.DEFAULT_HULL, 0)) == 1, _state(p))
	var before := p.human.hull_id
	var bought := HumanCmd.run(p, "buy_hull", [Ships.FREE_HULL])
	_check("s6 after the stop a hangar command is taken", before == "" and bought == "" and p.human.hull_id == Ships.FREE_HULL, "hull before '%s', answer '%s', hull after '%s'" % [before, bought, p.human.hull_id])

	_steps_to(p, 3300)
	var sets: Dictionary = (q.counters().get("t%d" % t, {}) as Dictionary).get(OrderKinds.SET_REPEAT, {})
	_check("s3 the computer's waiting order is carried out, once", int(_list(p).repeat.get("lance", 0)) == 1 and int(sets.get("ok", 0)) == 1, "lance %d, set_repeat carried out %d" % [int(_list(p).repeat.get("lance", 0)), int(sets.get("ok", 0))])
	_check("s4 the recorded order after the stop is not played", not _list(p).repeat.has("destroyer") and not _list(p).repeat_person.has("destroyer"), "destroyer %s" % str(_list(p).repeat.get("destroyer", "absent")))
	_check("s5 nothing is compared with the recording after the stop", r != null and r.compared == compared and r.mismatches == mismatches, "compared %d -> %d, mismatches %d -> %d" % [compared, -1 if r == null else r.compared, mismatches, -1 if r == null else r.mismatches])
	_drop(p)


# --- run B ----------------------------------------------------------------------------------

## The screens' cases on main's world, which plays item.log: while it plays (h0, h6), then after the stop (h1 to h5, h7).
func _run_b() -> void:
	var q := world.orders
	_steps_to(world, PLAYING_TICK)
	var found := await _find_view()
	var items := _list(world).items
	_check("setup: the playback is on, with the recording's item and the command view", q.playing_back() and items.size() > 0 and found, "tick %d, items %d, view %s" % [world.tick_count, items.size(), found])
	if items.is_empty() or not found:
		return
	view.prod.refresh()
	var tips := _repeat_tips()
	_check("h6 each lit R says that one order of this hull comes back", tips.size() == 2 and tips[0] == tips[1] and tips[0].contains("ONE order of this hull comes back"), str(tips))
	var item := str(items[0]["id"])
	var field := _our_field()
	if field == null:
		_check("setup: the team has an ore field", false)
		return
	_check("h0 the playback plays the rule it was recorded with: the Repeat stays on and the second item is built once", str(Game.variant("buy_repeat")) != "off" and _repeat(world) == 1 and items.size() == 2 and _once(world, 1), "buy_repeat '%s', %s, once %s" % [Game.variant("buy_repeat"), _state(world), _once(world, 1)])
	get_tree().paused = true
	await _frames(2)
	await _key(KEY_P)
	var held := get_tree().paused
	await _key(KEY_P)
	_check("h0 while it plays, a pause is not taken for the stop's: P pauses, the next P resumes", held and not get_tree().paused, "paused after one press %s, after two %s" % [held, get_tree().paused])
	get_tree().paused = false

	var was := [items.size(), world.human.hull_id, _sent("submitted")]
	var buy := _person(world, OrderKinds.PRODUCE, {"hull": Ships.DEFAULT_HULL, "count": 3, "rally": "lane", "repeat": 0})
	var hull := HumanCmd.run(world, "buy_hull", [Ships.FREE_HULL])
	view.overlay.build_pick = item
	var first := RtsSquadOrders.send_first(view.overlay, OrderKinds.MOVE, "point", field.global_position)
	var box := await _open(field)
	var pressed := _press("Send1")
	_steps_to(world, STOP_TICK)
	var now := [_list(world).items.size(), world.human.hull_id, _sent("submitted")]
	_check("h0 while it plays, a person's orders are refused and the box does not open", buy != "" and hull != "" and first != "" and not box and not pressed and now == was and not _list(world).find(item).has("first"), "buy '%s', hull '%s', first '%s', box %s, pressed %s, %s -> %s" % [buy, hull, first, box, pressed, was, now])
	_check("h0 and the playback stays equal to the recording", q.replay.mismatches == 0 and q.replay.compared > 0, "compared %d, mismatches %d" % [q.replay.compared, q.replay.mismatches])

	# The real stop, taken the window's way (a run with no window): it pauses, closes the log and lets the recording go.
	q.replay.until = 0.0
	var stopped: bool = q.call("stop_replay_if_due", true)
	_check("h8 the real stop pauses the game and takes the recording out of the run", stopped and get_tree().paused and not Game.options.has("replay"), "stopped %s, paused %s, replay option %s" % [stopped, get_tree().paused, Game.options.has("replay")])
	get_tree().paused = false

	view.overlay.build_pick = item
	first = RtsSquadOrders.send_first(view.overlay, OrderKinds.MOVE, "point", field.global_position)
	_steps(world, 5)
	_check("h1 after the stop the item takes a first order", first == "" and _list(world).find(item).has("first"), "answer '%s', first %s" % [first, _list(world).find(item).get("first", "none")])

	var sent := _sent("ok")
	view.overlay.build_pick = ""
	view.overlay.drone_node = ""
	box = await _open(field)
	pressed = _press("Send1")
	_steps(world, 5)
	_check("h2 after the stop the drone box opens and sends a drone", box and pressed and _sent("ok") == sent + 1, "box %s, pressed %s, carried out %d -> %d" % [box, pressed, sent, _sent("ok")])
	view.overlay.drone_node = ""

	get_tree().paused = true
	await _frames(2)
	var button := str((view.strip.get("_b")["pause"] as Button).text)
	_check("h4 the pause the stop left is shown as a pause", view.strip.paused and button == "Resume", "strip paused %s, button '%s'" % [view.strip.paused, button])
	var hud := get_tree().root.find_child("Hud", true, false) as Hud
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = FREE
	var role := world.human_role
	world.human_role = "pilot"
	var keeps: bool = hud.call("_pause_holds", press)
	world.human_role = role
	_check("h5 a pilot's press is held in it, as in P's pause", keeps and hud.panels.command_paused, "held %s, command pause %s" % [keeps, hud.panels.command_paused])

	await _key(KEY_P)
	var once := get_tree().paused
	await _key(KEY_P)
	var twice := get_tree().paused
	_check("h3 one press of P ends the pause the stop left, the next pauses", not once and twice, "paused after one press %s, after two %s" % [once, twice])
	get_tree().paused = false

	var bought := _person(world, OrderKinds.PRODUCE, {"hull": Ships.DEFAULT_HULL, "count": 3, "rally": "lane", "repeat": 1})
	_steps(world, 5)
	view.prod.refresh()
	tips = _repeat_tips()
	_check("h7 with two orders that repeat, every R says two come back", bought == "" and tips.size() == 3 and tips.all(func(t: String) -> bool: return t.contains("2 orders of this hull come back")), "answer '%s', %s" % [bought, str(tips)])


## The tips on the R buttons that the build list's rows show.
func _repeat_tips() -> Array:
	var out: Array = []
	for r: ProductionRow in view.prod.get("_rows"):
		var button := r.get("_repeat") as Button
		if r.visible and button.visible:
			out.append(button.tooltip_text)
	return out


## The team's counter `what` ("submitted" or "ok") of the drone orders on main's world.
func _sent(what: String) -> int:
	var t: Dictionary = world.orders.counters().get("t%d" % world.human_team, {})
	return int((t.get(OrderKinds.DRONE_SEND, {}) as Dictionary).get(what, 0))


## An ore field of the person's side of the jungle (any field with ore when there is none), or null.
func _our_field() -> ResourceNode:
	for n: ResourceNode in world.nodes:
		if n.ore.size() > 0 and n.node_kind == "jungle_team" and n.side == world.human_team:
			return n
	for n: ResourceNode in world.nodes:
		if n.ore.size() > 0:
			return n
	return null


# --- the screens ----------------------------------------------------------------------------

## Wait for the HUD and its command view, at the window size the cases use. False when there is none.
func _find_view() -> bool:
	for i in 600:
		var hud := get_tree().root.find_child("Hud", true, false) as Hud
		if hud != null and hud.command_view != null and hud.command_view.is_showing():
			view = hud.command_view
			get_tree().root.size = WINDOW
			await _frames(2)
			return true
		await get_tree().process_frame
	return false


## Wait `n` drawn frames.
func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## Put the camera on field `f`, click its middle and say whether its drone box is open and showing.
func _open(f: ResourceNode) -> bool:
	_motion(FREE)
	Groups.centre_on(world, f.global_position)
	var last := Vector2.INF
	for i in 240:
		await get_tree().process_frame
		if world.camera.global_position.distance_to(last) < 0.5:
			break
		last = world.camera.global_position
	await _frames(2)
	_click(get_viewport().get_canvas_transform() * f.global_position)
	await _frames(3)
	var box := view.get_node_or_null("DroneBox") as Control
	return box != null and box.is_visible_in_tree() and str(view.overlay.drone_node) == f.node_id


## Click the drone box's button `button_name`. False when the box is closed or the button is missing, hidden or greyed.
func _press(button_name: String) -> bool:
	var box := view.get_node_or_null("DroneBox") as Control
	if box == null or str(view.overlay.drone_node) == "":
		return false
	var btn := box.find_child(button_name, true, false) as Button
	if btn == null or not btn.is_visible_in_tree() or btn.disabled:
		return false
	_click(btn.get_global_transform_with_canvas() * (btn.size * 0.5))
	return true


## One motion of the pointer to the viewport point `p`.
func _motion(p: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = get_viewport().get_final_transform() * p
	ev.global_position = ev.position
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


## A click (press and release) of the left button at viewport point `p`; no frame passes.
func _click(p: Vector2) -> void:
	_motion(p)
	for down: bool in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = get_viewport().get_final_transform() * p
		ev.global_position = ev.position
		Input.parse_input_event(ev)
		Input.flush_buffered_events()


## Press the key `code`, let it go and let two frames pass.
func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = down
		get_viewport().push_input(ev)
	await _frames(2)


# --- run C ----------------------------------------------------------------------------------

## A recording of the build before the switch: it is played with the switch off, to its end, and stays the same.
func _run_c() -> void:
	var rule := str(Game.variant("buy_repeat"))
	var stopped := _steps_to_stop(world)
	var r: ReplayPlayer = world.orders.replay
	_check("c1 a recording made before the switch plays with it off", rule == "off", "buy_repeat '%s'" % rule)
	_check("c2 and plays the same, the Repeat off at its end", stopped and r != null and r.verdict_ok and _repeat(world) == 0, "stopped %s, verdict %s, %s" % [stopped, r != null and r.verdict_ok, _state(world)])
