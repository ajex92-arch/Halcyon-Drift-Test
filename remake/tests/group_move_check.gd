extends Node
## WHAT THIS IS: the check of the switch move_group: with it "on", one Move a person gives to two or more squadrons sends
## each squadron to its own place round the point, spaced by the squadrons' shapes, instead of all of them to the point.
##
## HOW IT WORKS: one small match on the drawn map, Halcyon Trace (no waves, no computer pilots, no jungle, no computer Admiral) in which
## a person is team 0's Admiral. Each case empties both fleets, buys squadrons at once (Production.spawn_now), places them,
## gives orders through the order queue as the screens do, and reads what each squadron's order holds. The spacing is worked
## out here again from the rule's words, apart from the game's code. Every case of the rule first asks that places were
## given, so none of them can pass with the rule absent; the three controls (c10) hold with or without it. The file names
## no script of the rule, so it also loads on a build without the rule and fails there by its own checks. Each check
## prints "group_move_check: PASS <name>" or "group_move_check: FAIL <name>: <what>", each case one or more
## "group_move_check: REACHED <case> <counter>" lines; the last lines are "group_move_check: <n> checks, <k> failures"
## and, only when k is 0, "group_move_check: 0 failures".
##
## HOW TO RUN IT ("godot" is the Godot console program, started from the folder that holds remake/):
##   godot --headless --path remake --fixed-fps 60 -- --auto --role=admiral --bot=input --no-pilots --no-jungle --no-admiral-ai --force-hud --seed=7 --map=trace --test=group_move_check
##
## WHO USES IT: main.gd loads it for --test=group_move_check; the lead's check list runs it.

## The point most cases click: open ground on the mid lane, in front of team 0's mothership (no rock within 1,800).
const CLICK := Vector2(10000.0, 35600.0)
## Its half-turn partner, open ground in team 1's base: where the computer team's Move goes (c7).
const THEIRS := Vector2(34600.0, 9000.0)
## Free room the rule keeps between two neighbouring places.
const GAP := 150.0
## Ships of two squadrons are never closer than this once parked.
const APART := 150.0
## A ship this near its squadron's point has arrived.
const ARRIVED := 350.0
## The real seconds after which a run that hangs is stopped.
const WATCHDOG_S := 900

## Counts the errors the engine reports while it is added.
class ErrorCount extends Logger:
	## How many were seen.
	var n := 0

	## The engine reports an error.
	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		n += 1


## The running match (set by setup()).
var world: World
## The command overlay of the HUD.
var ov: CommandOverlay
## The minimap of the HUD.
var minimap: Minimap
## How many checks were made.
var checks := 0
## How many checks failed.
var fails := 0
## When the run began (real milliseconds).
var _t0 := 0


## main.gd calls this once, right after the World is built.
func setup(w: World) -> void:
	world = w
	world.minion_director.next_wave = INF
	process_mode = Node.PROCESS_MODE_ALWAYS
	_t0 = Time.get_ticks_msec()
	_run.call_deferred()


## Stop a run that hangs.
func _process(_dt: float) -> void:
	if world != null and Time.get_ticks_msec() - _t0 > WATCHDOG_S * 1000:
		print("group_move_check: FAIL timeout")
		get_tree().quit()


## Wait for the HUD, run the cases, print the total and quit.
func _run() -> void:
	var hud: Hud = null
	for i in 1200:
		hud = get_tree().root.find_child("Hud", true, false) as Hud
		if hud != null and hud.command_view != null and hud.minimap != null:
			break
		await get_tree().process_frame
	if hud == null or hud.command_view == null or world.human_role != "admiral":
		print("group_move_check: FAIL no HUD (run with --force-hud --role=admiral)")
		get_tree().quit()
		return
	ov = hud.command_view.overlay
	minimap = hud.minimap
	print("group_move_check: INFO map %s, the click %s, the game's free point for it %s" % [str(Game.opt("map")), str(CLICK), str(SquadOrders.free_point(world, Order.point(CLICK), "fighter", 3))])
	await _frames(10)
	await _case_three()
	await _case_rows()
	await _case_shapes()
	await _case_rocks()
	await _case_two_free()
	await _case_turret()
	await _case_unseen()
	await _case_again()
	await _case_docked()
	await _case_who()
	await _case_lists()
	await _case_pause()
	await _case_minimap()
	await _case_kinds()
	await _case_slots()
	await _case_big()
	await _case_mixed()
	await _case_rock_click()
	await _case_part()
	await _case_twelve()
	await _case_back()
	await _case_queued()
	await _case_queued_pause()
	await _case_there_and_back()
	await _case_twice()
	await _case_two_waiting()
	await _case_pause_between()
	await _case_pause_front()
	await _case_pause_again()
	await _case_face_kept()
	await _case_pause_old_dot()
	await _case_pause_cancel()
	await _case_plain_with_waiting()
	await _case_controls()
	print("group_move_check: %d checks, %d failures" % [checks, fails])
	if fails == 0:
		print("group_move_check: 0 failures")
	get_tree().quit()


# --- helpers ----------------------------------------------------------------------

## Print one PASS or FAIL line for the check `case_name`; returns `ok`. In a PASS line " | " stands before the detail.
func _check(case_name: String, ok: bool, detail: String = "") -> bool:
	checks += 1
	if ok:
		print("group_move_check: PASS %s%s" % [case_name, (" | " + detail) if detail != "" else ""])
	else:
		fails += 1
		print("group_move_check: FAIL %s: %s" % [case_name, detail])
	return ok


## Print what a case reached in the match.
func _reached(case_name: String, what: String) -> void:
	print("group_move_check: REACHED %s %s" % [case_name, what])


## Let `n` ticks of the match pass.
func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## Take every bought ship out and clear the records and the queue; team 0 is a person's team, team 1 the computer's,
## and the switch is on.
func _reset() -> void:
	get_tree().paused = false
	RtsSquadOrders.mass_disarm(ov)
	ov.clear_selection()
	for s: Ship in world.ships.duplicate():
		if s.profile != null and s.profile.is_crew:
			world.combat.kill_silently(s)
	for t in 2:
		var p: Production = world.teams[t].production
		p.items.clear()
		p.repeat.clear()
		p.fx.clear()
		p.standins.clear()
		p.capacity.reserved = 0
		p._cap_blocked = false
	for id: int in world.squads.keys():
		world.squads.erase(id)
	world.squad_changes += 1
	world.orders.queue.clear()
	world.teams[0].admiral = "human"
	world.teams[1].admiral = "ai"
	world.teams[0].treasury = 20000.0
	Game.variants["move_group"] = "on"
	await _frames(2)


## A squadron of `count` ships of hull `hull` of team `t` standing at `at`, its rally there too (null with no room).
func _squad(at: Vector2, hull: String = "fighter", count: int = 3, t: int = 0) -> Squad:
	var it: Dictionary = world.teams[t].production.spawn_now(hull, count)
	if it.is_empty():
		return null
	var sq: Squad = world.squads.get(int(it["squad"])) as Squad
	sq.rally = Vector2i(at)
	_put(sq, at)
	return sq


## `n` squadrons of Fighters in columns of three behind `from`, `from` being the middle of the front column.
func _block(n: int, from: Vector2) -> Array:
	var out: Array = []
	for i in n:
		var sq := _squad(from + Vector2(-300.0 * floorf(i / 3.0), 400.0 * float((i % 3) - 1)))
		if sq != null:
			out.append(sq)
	return out


## Three squadrons side by side at `x`, the first the one with the smallest y.
func _three(x: float = CLICK.x - 3000.0, y: float = CLICK.y) -> Array:
	return [_squad(Vector2(x, y - 1200.0)), _squad(Vector2(x, y)), _squad(Vector2(x, y + 1200.0))]


## Set the ships of `sq` down round `at`, at rest.
func _put(sq: Squad, at: Vector2) -> void:
	var ships := SquadronThink.live_ships(world, sq)
	for i in ships.size():
		ships[i].global_position = at + Vector2(0.0, float(i - 1) * 60.0)
		ships[i].velocity = Vector2.ZERO
		ships[i].rotation = 0.0


## The ids of the squadrons `recs`.
func _ids(recs: Array) -> Array[int]:
	var out: Array[int] = []
	for r: Squad in recs:
		out.append(r.id)
	return out


## The middle of the living ships of `sq`.
func _middle(sq: Squad) -> Vector2:
	var sum := Vector2.ZERO
	var ships := SquadronThink.live_ships(world, sq)
	for s: Ship in ships:
		sum += s.global_position
	return sum / maxf(1.0, float(ships.size()))


## The way from the middle of the squadrons `recs` to the point `to`.
func _ahead(recs: Array, to: Vector2) -> Vector2:
	var sum := Vector2.ZERO
	for r: Squad in recs:
		sum += _middle(r)
	return (to - sum / float(recs.size())).normalized()


## Submit one Move of the squadrons `recs` to `to` as a person's screen does (the answer is the refusal text).
func _submit(recs: Array, to: Vector2, mode: String = "replace", settings: Dictionary = {}) -> String:
	var o := Order.make(OrderKinds.MOVE, 0, Rules.ADMIRAL_SEAT, true, settings, _ids(recs), "point", Order.point(to))
	if mode != "replace":
		o["mode"] = mode
	var why := world.orders.submit(o)
	if why != "":
		print("group_move_check: note: the Move was refused: %s" % why)
	return why


## _submit() and let the order be carried out.
func _give(recs: Array, to: Vector2, mode: String = "replace", settings: Dictionary = {}) -> void:
	_submit(recs, to, mode, settings)
	await _frames(3)


## One Move carried out on this very tick, of team `t` from seat `seat`.
func _now(recs: Array, to: Vector2, t: int = 0, seat: int = Rules.ADMIRAL_SEAT, human: bool = true) -> String:
	var o := Order.make(OrderKinds.MOVE, t, seat, human, {}, _ids(recs), "point", Order.point(to))
	var why := world.orders.apply_now(o)
	if why != "":
		print("group_move_check: note: the Move was refused: %s" % why)
	return why


## The point of the standing order of `sq` (INF with none).
func _target(sq: Squad) -> Vector2:
	return SquadronThink.point_of(sq.order.get("target")) if sq.order.has("target") else Vector2.INF


## The points of the standing orders of `recs`.
func _targets(recs: Array) -> Array:
	return recs.map(func(r: Squad) -> Vector2: return _target(r))


## The offsets of the standing orders of `recs` (Vector2.INF for one without a place).
func _offs(recs: Array) -> Array:
	return recs.map(func(r: Squad) -> Vector2: return Vector2(r.order["off"]) if r.order.has("off") else Vector2.INF)


## How many of `recs` were given a place.
func _placed(recs: Array) -> int:
	return recs.filter(func(r: Squad) -> bool: return r.order.has("off")).size()


## How many different points `points` holds.
func _distinct(points: Array) -> int:
	var seen := {}
	for p: Vector2 in points:
		seen[p] = true
	return seen.size()


## The spacing of a ship of hull `hull`.
func _spacing(hull: String) -> float:
	return SquadEngine.spacing(float(Ships.get_def(hull)["radius"]))


## The distance between two places side by side, from the rule's words: the width of the chosen shapes of `recs`, twice
## the largest radius and the gap.
func _across(recs: Array) -> float:
	var lo := INF
	var hi := -INF
	var radius := 0.0
	for r: Squad in recs:
		radius = maxf(radius, float(Ships.get_def(r.hull_id)["radius"]))
		for k in r.max_members:
			var y := SquadEngine.slot_offset(r.formation, k, _spacing(r.hull_id)).y
			lo = minf(lo, y)
			hi = maxf(hi, y)
	return hi - lo + 2.0 * radius + GAP


## The nearest two planned slots of two different squadrons of `recs`, each shape faced along `ahead` round its own point.
func _planned(recs: Array, ahead: Vector2) -> float:
	var all: Array = []
	for r: Squad in recs:
		all.append(_slots(r, _target(r), ahead))
	var least := INF
	for i in all.size():
		for j in range(i + 1, all.size()):
			for a: Vector2 in all[i]:
				for b: Vector2 in all[j]:
					least = minf(least, a.distance_to(b))
	return least


## The places the ships of `r` take once parked round `at`, faced along `ahead` (the first ship too stands at a slot).
func _slots(r: Squad, at: Vector2, ahead: Vector2) -> Array:
	var shape := SquadEngine.effective_formation(r.formation, SquadEngine.in_jungle(world, at))
	var out: Array = []
	for k in r.max_members:
		out.append(at + SquadEngine.frame_to_world(ahead.angle(), SquadEngine.slot_offset(shape, k, _spacing(r.hull_id))))
	return out


## The room a ship of `r` needs round a point.
func _need(r: Squad) -> float:
	return float(Ships.get_def(r.hull_id)["radius"]) + SquadronRules.ROCK_PAD


## How many ship points of the squadrons of `recs` given a place other than the first one `bad` says are bad.
func _bad_slots(recs: Array, ahead: Vector2, bad: Callable) -> int:
	var n := 0
	for r: Squad in recs:
		if not r.order.has("off") or Vector2(r.order["off"]) == Vector2.ZERO:
			continue
		for slot: Vector2 in _slots(r, _target(r), ahead):
			n += 1 if bad.call(slot, _need(r)) else 0
	return n


## The nearest two living ships of two different squadrons of `recs`.
func _closest(recs: Array) -> float:
	var least := INF
	for i in recs.size():
		for j in range(i + 1, recs.size()):
			for a: Ship in SquadronThink.live_ships(world, recs[i]):
				for b: Ship in SquadronThink.live_ships(world, recs[j]):
					least = minf(least, a.global_position.distance_to(b.global_position))
	return least


## Is every ship of every squadron of `recs` within ARRIVED of its squadron's point?
func _arrived(recs: Array) -> bool:
	for r: Squad in recs:
		for s: Ship in SquadronThink.live_ships(world, r):
			if s.global_position.distance_to(_target(r)) > ARRIVED:
				return false
	return true


## How many "squadron_blocked" events of team 0 were filed since `cursor`.
func _blocked_since(cursor: int) -> int:
	var n := 0
	for e: Dictionary in world.events_rts.read_from(0, cursor):
		if str(e["kind"]) == "squadron_blocked":
			n += 1
	return n


## Put a rock of the check's own at `at` with radius `r`; returns its number.
func _rock(at: Vector2, r: float) -> int:
	var a := world.asteroids
	a._add(at, r, false, Mulberry.new(a.pos.size() + 11))
	a.queries.make_room(a.pos.size())
	a.queries.reset_clear()
	return a.pos.size() - 1


## Take the check's own rocks away again.
func _clear_rocks(rocks: Array) -> void:
	for i: int in rocks:
		world.asteroids.destroy(i)
	world.asteroids.queries.reset_clear()


## The arena is open ground: no rock within 1,800 of the click.
func _open_arena(case_name: String) -> void:
	_reached(case_name, "arena_blocked=%s" % str(world.asteroids.blocked(CLICK, 1800.0)))


# --- the cases --------------------------------------------------------------------

## c1: three Fighter squadrons, one Move, from one side and from two opposite sides.
func _case_three() -> void:
	for side_name: String in ["one-side", "two-sides"]:
		await _reset()
		var name := "c1 %s" % side_name
		_open_arena(name)
		var recs: Array
		if side_name == "one-side":
			recs = _three()
		else:
			recs = [_squad(Vector2(CLICK.x - 3000.0,CLICK.y - 600.0)), _squad(Vector2(CLICK.x - 3000.0,CLICK.y + 600.0)), _squad(Vector2(CLICK.x + 3000.0, CLICK.y))]
		var cursor: int = world.events_rts.next_index(0)
		await _give(recs, CLICK)
		_reached(name, "placed=%d targets=%s" % [_placed(recs), str(_targets(recs))])
		if not _check("%s places were given" % name, _placed(recs) == 3, "placed %d of 3" % _placed(recs)):
			continue
		var t := _targets(recs)
		_check("%s three points" % name, _distinct(t) == 3, str(t))
		_check("%s one is the click" % name, t.count(CLICK) == 1, str(t))
		if side_name == "one-side":
			_check("%s the left squadron gets the left point" % name, (t[0] as Vector2).y < (t[1] as Vector2).y and (t[1] as Vector2).y < (t[2] as Vector2).y, str(t))
		var far := 0.0
		for r: Squad in recs:
			far = maxf(far, _middle(r).distance_to(_target(r)))
		var deadline := int((far / 200.0 + 15.0) * 60.0)
		var ticks := 0
		while ticks < deadline and not _arrived(recs):
			await _frames(30)
			ticks += 30
		var alive := 0
		for r: Squad in recs:
			alive += SquadronThink.live_ships(world, r).size()
		_check("%s nine ships alive and arrived by the deadline" % name, alive == 9 and _arrived(recs), "alive %d, arrived %s after %d of %d ticks" % [alive, _arrived(recs), ticks, deadline])
		await _frames(2400)
		var near := _closest(recs)
		_reached(name, "arrived_ticks=%d closest=%.0f blocked=%d" % [ticks, near, _blocked_since(cursor)])
		_check("%s 40 s later no two squadrons' ships are under 150" % name, near >= APART, "%.0f" % near)
		_check("%s no squadron_blocked" % name, _blocked_since(cursor) == 0, str(_blocked_since(cursor)))


## c2: six stand five in front and one behind; nine stand five and four.
func _case_rows() -> void:
	for n: int in [6, 9]:
		await _reset()
		var name := "c2 %d" % n
		var recs := _block(n, Vector2(CLICK.x - 3000.0,CLICK.y))
		_reached(name, "squadrons=%d" % recs.size())
		var to := Vector2(CLICK.x + 1000.0, CLICK.y)
		await _give(recs, to)
		if not _check("%s places were given" % name, recs.size() == n and _placed(recs) == n, "%d squadrons, placed %d" % [recs.size(), _placed(recs)]):
			continue
		var front := 0
		var back := 0
		for off: Vector2 in _offs(recs):
			if absf(off.x) < 2.0:
				front += 1
			else:
				back += 1
		_reached(name, "front=%d back=%d offs=%s" % [front, back, str(_offs(recs))])
		_check("%s five in front, %d behind" % [name, n - 5], front == 5 and back == n - 5, "front %d back %d" % [front, back])
		_check("%s each its own point" % name, _distinct(_targets(recs)) == n, str(_targets(recs)))


## c3: two Line and two Loose squadrons: the planned slots of different squadrons are apart (not flown).
func _case_shapes() -> void:
	await _reset()
	var recs := _block(4, Vector2(CLICK.x - 3000.0,CLICK.y))
	for i in recs.size():
		(recs[i] as Squad).formation = Formations.LINE if i < 2 else Formations.LOOSE
	var ahead := _ahead(recs, CLICK)
	await _give(recs, CLICK)
	_reached("c3", "placed=%d" % _placed(recs))
	if not _check("c3 places were given", _placed(recs) == 4, "placed %d of 4" % _placed(recs)):
		return
	var near := _planned(recs, ahead)
	_reached("c3", "planned_closest=%.0f" % near)
	_check("c3 planned slots of different squadrons are 150 apart", near >= APART, "%.0f" % near)


## c4a: a rock where the second place would be: that place is skipped and three own places are still given.
func _case_rocks() -> void:
	await _reset()
	var recs := _three()
	var ahead := _ahead(recs, CLICK)
	var step := ahead.orthogonal() * _across(recs)
	var rocks := [_rock(CLICK + step, 120.0)]
	await _give(recs, CLICK)
	_reached("c4a", "rock_there=%s placed=%d offs=%s" % [world.asteroids.blocked(CLICK + step, 1.0), _placed(recs), str(_offs(recs))])
	if _check("c4a places were given", _placed(recs) == 3, "placed %d of 3" % _placed(recs)):
		var there := 0
		var in_rock := 0
		for r: Squad in recs:
			there += 1 if _target(r).distance_to(CLICK + step) < 100.0 else 0
			in_rock += 1 if world.asteroids.blocked(_target(r), float(Ships.get_def(r.hull_id)["radius"])) else 0
		_check("c4a three own points, none at the rock", _distinct(_targets(recs)) == 3 and there == 0 and in_rock == 0, "there %d, in rock %d, %s" % [there, in_rock, str(_targets(recs))])
	_clear_rocks(rocks)


## c4b: rocks leave two places only: two squadrons get one, the third takes the click.
func _case_two_free() -> void:
	await _reset()
	var recs := _three()
	var ahead := _ahead(recs, CLICK)
	var d := _across(recs)
	var side := ahead.orthogonal()
	var rocks: Array = [_rock(CLICK + side * d, 100.0), _rock(CLICK - side * (2.0 * d), 100.0)]
	for k in range(-8, 9):
		rocks.append(_rock(CLICK - ahead * 400.0 + side * (150.0 * k), 80.0))
	await _give(recs, CLICK)
	_reached("c4b", "rocks=%d placed=%d targets=%s" % [rocks.size(), _placed(recs), str(_targets(recs))])
	if _check("c4b two places were given", _placed(recs) == 2, "placed %d of 3" % _placed(recs)):
		var on_click := recs.filter(func(r: Squad) -> bool: return not r.order.has("off") and _target(r) == CLICK).size()
		_check("c4b the third squadron takes the click", on_click == 1, str(_targets(recs)))
	_clear_rocks(rocks)


## c4c: a turret ordered just before the Move: its place is skipped (the list of turrets is read, not the hash of units).
func _case_turret() -> void:
	await _reset()
	var node: ResourceNode = null
	var spot := Vector2.ZERO
	var click := Vector2.ZERO
	var recs: Array = []
	for n: ResourceNode in world.nodes:
		if world.command.turret_blocker(0, n.node_id, "pd") != "" or n.free_slot() < 0:
			continue
		var at: Vector2 = n.slot_pos[n.free_slot()]
		# (The squadrons come from the west, so the second place of the table lies north of the click.)
		var c := at + Vector2(0.0, _spacing("fighter") * 2.0 + 2.0 * float(Ships.get_def("fighter")["radius"]) + GAP)
		if world.asteroids.blocked(at, 60.0) or world.asteroids.blocked(c, 60.0) or not world.asteroids.segment_hit(c, at, 60.0).is_empty():
			continue
		node = n
		spot = at
		click = Vector2(Order.point(c))
		break
	if not _check("c4c a node for a turret was found", node != null):
		return
	# Open ground round the click, as c13 makes it: the drawn map's fields lie in the jungle, whose rocks would take a
	# third place away besides the turret's.
	for i in world.asteroids.pos.size():
		if world.asteroids.alive[i] == 1 and world.asteroids.pos[i].distance_to(click) < 2500.0 + world.asteroids.rad[i]:
			world.asteroids.destroy(i)
	world.asteroids.queries.reset_clear()
	recs = _three(click.x - 3000.0, click.y)
	await _give(recs, click)
	var before := recs.filter(func(r: Squad) -> bool: return _target(r).distance_to(spot) < 60.0).size()
	_reached("c4c", "node=%s without_turret_on_the_spot=%d placed=%d" % [node.node_id, before, _placed(recs)])
	if not _check("c4c places were given", _placed(recs) == 3 and before == 1, "placed %d, on the spot %d" % [_placed(recs), before]):
		return
	await _reset()
	recs = _three(click.x - 3000.0, click.y)
	var had := world.turrets.size()
	var why := world.orders.submit(Order.make(OrderKinds.TURRET, 0, Rules.ADMIRAL_SEAT, true, {"ttype": "pd"}, [], "node", node.node_id))
	_submit(recs, click)
	await _frames(3)
	var on_spot := recs.filter(func(r: Squad) -> bool: return _target(r).distance_to(spot) < 60.0).size()
	_reached("c4c", "turret_refusal='%s' turrets_built=%d placed=%d on_the_spot=%d" % [why, world.turrets.size() - had, _placed(recs), on_spot])
	_check("c4c the turret's place is skipped", world.turrets.size() == had + 1 and _placed(recs) == 3 and on_spot == 0, "built %d, placed %d, on the spot %d" % [world.turrets.size() - had, _placed(recs), on_spot])
	for t: Turret in world.turrets.duplicate():
		world.combat.kill_silently(t)


## c4d: an enemy mothership or turret the team does not see changes no place; a seen turret's place is skipped.
func _case_unseen() -> void:
	await _reset()
	var recs := _three()
	await _give(recs, CLICK)
	var plain := _targets(recs)
	if not _check("c4d places were given", _placed(recs) == 3, "placed %d of 3" % _placed(recs)):
		return
	var second: Vector2 = plain[0] if (plain[0] as Vector2) != CLICK else plain[1]
	await _reset()
	recs = _three()
	var ms := world.mothership(1)
	var was := ms.global_position
	ms.global_position = second
	_now(recs, CLICK)
	var seen := ms.visible_to(0)
	ms.global_position = was
	_reached("c4d", "enemy_mothership_seen=%s targets=%s" % [seen, str(_targets(recs))])
	_check("c4d an unseen enemy mothership changes no place", not seen and _targets(recs) == plain, "%s against %s" % [str(_targets(recs)), str(plain)])
	var node: ResourceNode = null
	for n: ResourceNode in world.nodes:
		if n.free_slot() >= 0:
			node = n
			break
	for show: bool in [false, true]:
		await _reset()
		var turret := world.spawn_turret(1, node, node.free_slot(), "pd", true)
		var home: Vector2 = turret.global_position
		turret.global_position = second
		if show:
			turret.visible_mask |= 1
		recs = _three()
		_now(recs, CLICK)
		var on_it := recs.filter(func(r: Squad) -> bool: return _target(r).distance_to(second) < 60.0).size()
		_reached("c4d", "enemy_turret_seen=%s on_it=%d" % [turret.visible_to(0), on_it])
		if show:
			_check("c4d a seen enemy turret's place is skipped", turret.visible_to(0) and on_it == 0 and _placed(recs) == 3, "on it %d, placed %d" % [on_it, _placed(recs)])
		else:
			_check("c4d an unseen enemy turret changes no place", not turret.visible_to(0) and _targets(recs) == plain, "%s against %s" % [str(_targets(recs)), str(plain)])
		turret.global_position = home
		world.combat.kill_silently(turret)


## c5: the same click again keeps the offsets; a change of shape or a far click chooses anew.
func _case_again() -> void:
	for n: int in [2, 3]:
		await _reset()
		var name := "c5 %d" % n
		var recs := _three()
		if n == 2:
			recs = [recs[0], recs[2]]
		await _give(recs, CLICK)
		var first := _offs(recs)
		if not _check("%s places were given" % name, _placed(recs) == n, "placed %d of %d" % [_placed(recs), n]):
			continue
		for i in recs.size():
			_put(recs[i], CLICK + Vector2(400.0 * (i - 1), -3000.0))
		await _give(recs, CLICK)
		_reached(name, "first=%s again=%s" % [str(first), str(_offs(recs))])
		_check("%s the same click keeps the offsets" % name, _offs(recs) == first, "%s against %s" % [str(_offs(recs)), str(first)])
		var near := CLICK + Vector2(0.0, 100.0)
		await _give(recs, near)
		var moved := true
		for i in recs.size():
			moved = moved and _target(recs[i]) == near + (first[i] as Vector2)
		_check("%s a click 100 away keeps the offsets" % name, _offs(recs) == first and moved, "%s against %s" % [str(_offs(recs)), str(first)])
		for r: Squad in recs:
			r.formation = Formations.LINE
		for i in recs.size():
			_put(recs[i], CLICK + Vector2(400.0 * (i - 1), -3000.0))
		var ahead := _ahead(recs, near)
		await _give(recs, near)
		var close := _planned(recs, ahead)
		_reached(name, "after_line offs=%s planned_closest=%.0f" % [str(_offs(recs)), close])
		_check("%s after Wedge to Line chosen anew, 150 apart" % name, _placed(recs) == n and _offs(recs) != first and close >= APART, "%s, %.0f" % [str(_offs(recs)), close])
		var anew := _offs(recs)
		for i in recs.size():
			_put(recs[i], Vector2(CLICK.x + 4000.0, CLICK.y + 400.0 * (i - 1)))
		await _give(recs, near + Vector2(1000.0, 0.0))
		_reached(name, "far offs=%s" % str(_offs(recs)))
		_check("%s a click 1,000 away from another bearing gets other offsets" % name, _placed(recs) == n and _offs(recs) != anew, "%s against %s" % [str(_offs(recs)), str(anew)])


## c6: a mass Move of three with one docked between the submit and the apply: two get places, the docked one is left.
func _case_docked() -> void:
	await _reset()
	var recs := _three()
	await _give(recs, CLICK)
	var kept: Dictionary = (recs[2] as Squad).order.duplicate(true)
	var to := CLICK + Vector2(600.0, 0.0)
	var why := _submit(recs, to, "replace", {"mass": 1})
	(recs[2] as Squad).aboard = 1
	await _frames(3)
	var two := [recs[0], recs[1]]
	var applied := SquadronThink.point_of((recs[0] as Squad).order.get("target")).distance_to(to) < 1200.0 and str((recs[0] as Squad).order.get("click", "")) == str(Order.point(to))
	_reached("c6", "refusal='%s' placed=%d docked_order_same=%s" % [why, _placed(two), (recs[2] as Squad).order == kept])
	if _check("c6 two places were given", why == "" and _placed(two) == 2 and applied, "refusal '%s', placed %d, applied %s" % [why, _placed(two), applied]):
		_check("c6 the docked squadron's order is unchanged", (recs[2] as Squad).order == kept, "%s against %s" % [str((recs[2] as Squad).order), str(kept)])
		_check("c6 the two have different points", _target(recs[0]) != _target(recs[1]), str(_targets(two)))
	(recs[2] as Squad).aboard = 0


## c7: the person's two get two points; a computer team's Move and the Deputy's keep the point.
func _case_who() -> void:
	await _reset()
	var mine := [_squad(Vector2(CLICK.x - 3000.0,CLICK.y - 600.0)), _squad(Vector2(CLICK.x - 3000.0,CLICK.y + 600.0))]
	await _give(mine, CLICK)
	if not _check("c7 places were given", _placed(mine) == 2 and _target(mine[0]) != _target(mine[1]), "placed %d, %s" % [_placed(mine), str(_targets(mine))]):
		return
	var theirs := [_squad(Vector2(THEIRS.x + 3000.0, THEIRS.y - 600.0), "fighter", 3, 1), _squad(Vector2(THEIRS.x + 3000.0, THEIRS.y + 600.0), "fighter", 3, 1)]
	var at := THEIRS
	var why := _now(theirs, at, 1, Deputy.computer_seat(world, 1), false)
	_reached("c7", "computer_refusal='%s' targets=%s" % [why, str(_targets(theirs))])
	_check("c7 a computer team's Move keeps the point", why == "" and _targets(theirs) == [at, at] and _placed(theirs) == 0, "%s, placed %d" % [str(_targets(theirs)), _placed(theirs)])
	if world.orders.deputy != null:
		world.orders.deputy.away = true
	var to := CLICK + Vector2(0.0, 2000.0)
	why = _now(mine, to, 0, OrderKinds.DEPUTY_SEAT, false)
	_reached("c7", "deputy=%s deputy_refusal='%s' targets=%s" % [world.orders.deputy != null, why, str(_targets(mine))])
	_check("c7 the Deputy's Move keeps the point", why == "" and _targets(mine) == [to, to] and _placed(mine) == 0, "%s, placed %d" % [str(_targets(mine)), _placed(mine)])
	if world.orders.deputy != null:
		world.orders.deputy.away = false


## c8: one dot taken off a Shift Move takes it off both placed squadrons; a Merge leaves the host's point.
func _case_lists() -> void:
	await _reset()
	var recs := [_squad(Vector2(CLICK.x - 3000.0,CLICK.y - 600.0)), _squad(Vector2(CLICK.x - 3000.0,CLICK.y + 600.0))]
	await _give(recs, CLICK)
	await _give(recs, CLICK + Vector2(2000.0, 0.0), "append")
	var waiting: Array = recs.map(func(r: Squad) -> int: return r.order_list.size())
	var own: int = recs.filter(func(r: Squad) -> bool: return r.order_list.size() == 1 and (r.order_list[0] as Dictionary).has("off")).size()
	_reached("c8", "waiting=%s placed_waiting=%d" % [str(waiting), own])
	if not _check("c8 places were given", _placed(recs) == 2 and own == 2 and recs[0].order_list[0]["target"] != recs[1].order_list[0]["target"], "placed %d, waiting with a place %d" % [_placed(recs), own]):
		return
	ov.set_selection(_ids(recs), false)
	RtsSquadOrders.remove_at_dot(ov, (recs[1] as Squad).id, 1)
	await _frames(3)
	var left: Array = recs.map(func(r: Squad) -> int: return r.order_list.size())
	_reached("c8", "left_after_the_dot=%s" % str(left))
	_check("c8 both lose the waiting order", left == [0, 0], str(left))
	var host: Squad = recs[0]
	var donor: Squad = recs[1]
	world.combat.kill_silently(SquadronThink.live_ships(world, host)[2])
	await _frames(3)
	var point := _target(host)
	var had := SquadronThink.live_ships(world, host).size()
	var why := world.orders.submit(Order.make(OrderKinds.MERGE, 0, Rules.ADMIRAL_SEAT, true, {}, [donor.id], "squadron", host.id))
	await _frames(3)
	_reached("c8", "merge_refusal='%s' host_ships=%d_to_%d" % [why, had, SquadronThink.live_ships(world, host).size()])
	_check("c8 after a Merge the host's point is unchanged", why == "" and SquadronThink.live_ships(world, host).size() == 3 and _target(host) == point, "%s against %s" % [str(_target(host)), str(point)])


## Call the static function `method` of the script at `path` with the overlay, or null when the script has none.
func _ask(path: String, method: String) -> Variant:
	var script: GDScript = load(path)
	for m: Dictionary in script.get_script_method_list():
		if str(m["name"]) == method:
			return script.call(method, ov)
	return null


## c9: in a pause, each preview shows the points the squadrons then get.
func _case_pause() -> void:
	await _reset()
	var recs := _three()
	await _frames(3)
	get_tree().paused = true
	_submit(recs, CLICK)
	var lines := {}
	var pending: Variant = _ask("res://scripts/ui/command_overlay_draw.gd", "pending_marks")
	for marks: Array in (pending if pending != null else []):
		for pair: Array in marks:
			lines[(pair[0] as Squad).id] = pair[1]
	var map_points: Dictionary = minimap._queued_points()
	get_tree().paused = false
	await _frames(3)
	_reached("c9", "placed=%d pause_lines=%d minimap=%d" % [_placed(recs), lines.size(), map_points.size()])
	if not _check("c9 places were given", _placed(recs) == 3, "placed %d of 3" % _placed(recs)):
		return
	var line_ok := true
	var map_ok := true
	for r: Squad in recs:
		line_ok = line_ok and lines.has(r.id) and (lines[r.id] as Vector2).distance_to(_target(r)) <= 2.0
		map_ok = map_ok and map_points.has(r.id) and (map_points[r.id] as Vector2).distance_to(_target(r)) <= 2.0
	_check("c9 the pause's lines end at the points then got", line_ok, "%s against %s" % [str(lines), str(_targets(recs))])
	_check("c9 the minimap's queued points are those got", map_ok, "%s against %s" % [str(map_points), str(_targets(recs))])
	await _reset()
	recs = _three()
	await _frames(3)
	get_tree().paused = true
	RtsSquadOrders.mass_press(ov, "rally", Time.get_ticks_msec())
	var ends: Variant = _ask("res://scripts/ui/rts/order_lines.gd", "mass_ends")
	var shown: Dictionary = ends if ends != null else {}
	RtsSquadOrders.mass_press(ov, "rally", Time.get_ticks_msec())
	get_tree().paused = false
	await _frames(3)
	var rally_ok := true
	for r: Squad in recs:
		rally_ok = rally_ok and shown.has(r.id) and (shown[r.id] as Vector2).distance_to(_target(r)) <= 2.0
	_reached("c9", "gather_placed=%d gather_lines=%d" % [_placed(recs), shown.size()])
	_check("c9 Gather fleet's first press shows the points then got", _placed(recs) == 3 and rally_ok, "placed %d, %s against %s" % [_placed(recs), str(shown), str(_targets(recs))])


## c11: a second drawing of the minimap on one paused tick shows what the first one showed: it takes the kept answer and
## does not choose again. (The squadrons are swapped by hand in between, so choosing again would swap the points.)
func _case_minimap() -> void:
	await _reset()
	var recs := _three()
	await _frames(3)
	get_tree().paused = true
	_submit(recs, CLICK)
	var first: Dictionary = minimap._queued_points()
	var a := _middle(recs[0])
	var c := _middle(recs[2])
	_put(recs[0], c)
	_put(recs[2], a)
	var again: Dictionary = minimap._queued_points()
	_put(recs[0], a)
	_put(recs[2], c)
	get_tree().paused = false
	await _frames(3)
	_reached("c11", "placed=%d first=%s again=%s" % [_placed(recs), str(first), str(again)])
	if not _check("c11 places were given", _placed(recs) == 3, "placed %d of 3" % _placed(recs)):
		return
	_check("c11 the minimap keeps its answer for the tick", again == first, "%s against %s" % [str(again), str(first)])


## c12: one asking searches once for each hull, size and shape, at the taking of a Move and while Gather fleet is armed.
func _case_kinds() -> void:
	await _reset()
	var recs := _three()
	var path := "res://scripts/rts/move_places.gd"
	var rules: Variant = load(path) if ResourceLoader.exists(path) else null
	if rules != null:
		rules.set("base_searches", 0)
		rules.set("place_tests", 0)
	_now(recs, CLICK)
	var base := int(rules.get("base_searches")) if rules != null else -1
	var tests := int(rules.get("place_tests")) if rules != null else -1
	_reached("c12", "placed=%d base_searches=%d place_tests=%d" % [_placed(recs), base, tests])
	if not _check("c12 places were given", _placed(recs) == 3 and rules != null, "placed %d of 3" % _placed(recs)):
		return
	_check("c12 one free point search for three alike", base == 1, "%d searches" % base)
	_check("c12 each place tested once for three alike", tests == 2, "%d tests for two places" % tests)
	await _reset()
	recs = _three()
	await _frames(3)
	get_tree().paused = true
	rules.set("base_searches", 0)
	RtsSquadOrders.mass_press(ov, "rally", Time.get_ticks_msec())
	_ask("res://scripts/ui/rts/order_lines.gd", "mass_ends")
	_ask("res://scripts/ui/rts/order_lines.gd", "mass_ends")
	var armed := int(rules.get("base_searches"))
	RtsSquadOrders.mass_disarm(ov)
	get_tree().paused = false
	_reached("c12", "armed_base_searches=%d" % armed)
	_check("c12 armed Gather searches once for three alike", armed == 1, "%d searches for two drawings of one tick" % armed)


## c13: no ship of a squadron given a place stands off the map, on a structure or on a mothership (not only clear of rocks).
func _case_slots() -> void:
	await _reset()
	var recs := _three()
	var need := _need(recs[0])
	# (The click lies by the west edge and the squadrons are set down farther west, so the ships behind a place beside the
	# click would be off the map; the point of that place is on it.)
	var click := Vector2(floorf(need) + 50.0, 5000.0)
	var field := world.asteroids
	for i in field.pos.size():
		if field.alive[i] == 1 and field.pos[i].distance_to(click) < 2500.0 + field.rad[i]:
			field.destroy(i)
	field.queries.reset_clear()
	for i in recs.size():
		(recs[i] as Squad).rally = Vector2i(click)
		_put(recs[i], Vector2(-2000.0, click.y + 700.0 * float(i - 1)))
	var ahead := _ahead(recs, click)
	_now(recs, click)
	var inside := Rect2(Vector2.ZERO, Vector2(MapLayout.W, MapLayout.H))
	var off_map := _bad_slots(recs, ahead, func(s: Vector2, n: float) -> bool: return not inside.grow(-n).has_point(s))
	_reached("c13", "edge placed=%d off_map=%d targets=%s" % [_placed(recs), off_map, str(_targets(recs))])
	_check("c13 no ship of a place is off the map", _placed(recs) >= 1 and off_map == 0, "placed %d, off the map %d" % [_placed(recs), off_map])
	# The group coming from the south-west: the place north-west of the click has its point on the map and a ship of its
	# shape off it, the places south-east of it are whole. The ships of the places that are given are counted.
	await _reset()
	recs = _three()
	var across := _across(recs)
	var way := Vector2(1.0, -1.0).normalized()
	click = Vector2(ceilf(across * absf(way.x) + need) + 20.0, 5000.0)
	for i in field.pos.size():
		if field.alive[i] == 1 and field.pos[i].distance_to(click) < 2500.0 + field.rad[i]:
			field.destroy(i)
	field.queries.reset_clear()
	for i in recs.size():
		(recs[i] as Squad).rally = Vector2i(click)
		_put(recs[i], click + Vector2(-2000.0, 2000.0) + Vector2(500.0, 500.0) * float(i - 1))
	ahead = _ahead(recs, click)
	var west := click + ahead.orthogonal() * across
	var centre_on := inside.grow(-need).has_point(west)
	var slots_off := 0
	for slot: Vector2 in _slots(recs[0], west, ahead):
		if not inside.grow(-need).has_point(slot):
			slots_off += 1
	_now(recs, click)
	off_map = _bad_slots(recs, ahead, func(s: Vector2, n: float) -> bool: return not inside.grow(-n).has_point(s))
	var counted := _bad_slots(recs, ahead, func(_s: Vector2, _n: float) -> bool: return true)
	var on_west: int = recs.filter(func(r: Squad) -> bool: return _target(r).distance_to(west) < across * 0.5).size()
	_reached("c13", "diagonal centre_on=%s ships_off=%d placed=%d counted=%d off_map=%d on_that_place=%d targets=%s" % [centre_on, slots_off, _placed(recs), counted, off_map, on_west, str(_targets(recs))])
	_check("c13 a place with a ship off the map is left out", centre_on and slots_off >= 1 and _placed(recs) == 3 and counted > 0 and off_map == 0 and on_west == 0, "centre on %s, ships off %d, placed %d, counted %d, off the map %d, on that place %d" % [centre_on, slots_off, _placed(recs), counted, off_map, on_west])
	await _reset()
	recs = _three()
	ahead = _ahead(recs, CLICK)
	var second := CLICK + ahead.orthogonal() * _across(recs)
	var far := second
	for slot: Vector2 in _slots(recs[0], second, ahead):
		if slot.distance_to(second) > far.distance_to(second):
			far = slot
	var out := (far - second).normalized()
	var node: ResourceNode = null
	for n: ResourceNode in world.nodes:
		if n.free_slot() >= 0:
			node = n
			break
	var turret := world.spawn_turret(0, node, node.free_slot(), "pd", true)
	var home: Vector2 = turret.global_position
	turret.global_position = far + out * (turret.radius + need - 5.0)
	var centre_clear := second.distance_to(turret.global_position) >= turret.radius + need
	_now(recs, CLICK)
	var on_turret := _bad_slots(recs, ahead, func(s: Vector2, n: float) -> bool: return s.distance_to(turret.global_position) < turret.radius + n)
	_reached("c13", "turret centre_clear=%s placed=%d on_turret=%d" % [centre_clear, _placed(recs), on_turret])
	_check("c13 no ship of a place is on a turret", centre_clear and _placed(recs) == 3 and on_turret == 0, "placed %d, on the turret %d" % [_placed(recs), on_turret])
	turret.global_position = home
	world.combat.kill_silently(turret)
	await _reset()
	recs = _three()
	var ms := world.mothership(0)
	var was := ms.global_position
	var found := false
	for step in 800:
		ms.global_position = far + out * (5.0 * step)
		if ms.hull_dist(far) <= need and ms.hull_dist(second) > need:
			found = true
			break
	_now(recs, CLICK)
	var in_hull := _bad_slots(recs, ahead, func(s: Vector2, n: float) -> bool: return ms.hull_dist(s) <= n)
	ms.global_position = was
	_reached("c13", "mothership found=%s placed=%d in_hull=%d" % [found, _placed(recs), in_hull])
	_check("c13 no ship of a place is on the mothership", found and _placed(recs) == 3 and in_hull == 0, "placed %d, on the hull %d" % [_placed(recs), in_hull])


## c14: three Destroyer squadrons get places on the open lane, their ships apart.
func _case_big() -> void:
	await _reset()
	var recs := [_squad(Vector2(CLICK.x - 3000.0,CLICK.y - 700.0), "destroyer", 1), _squad(Vector2(CLICK.x - 3000.0,CLICK.y), "destroyer", 1), _squad(Vector2(CLICK.x - 3000.0,CLICK.y + 700.0), "destroyer", 1)]
	if not _check("c14 three destroyers were bought", not recs.has(null)):
		return
	var ahead := _ahead(recs, CLICK)
	await _give(recs, CLICK)
	if not _check("c14 places were given", _placed(recs) == 3, "placed %d of 3" % _placed(recs)):
		return
	var off_lane: int = recs.filter(func(r: Squad) -> bool: return not world.map.in_open_lane(_target(r))).size()
	var near := _planned(recs, ahead)
	_reached("c14", "offs=%s off_lane=%d planned_closest=%.0f" % [str(_offs(recs)), off_lane, near])
	_check("c14 destroyers get their own points on the lane, apart", _distinct(_targets(recs)) == 3 and off_lane == 0 and near >= APART, "off the lane %d, nearest %.0f" % [off_lane, near])


## c15: two Fighter squadrons and a Battlecruiser: three places, the ships apart. The one step across is the rule's width
## of all their slots (a parked Battlecruiser stands to one side of its point), twice its radius and the gap.
func _case_mixed() -> void:
	await _reset()
	var recs := [_squad(Vector2(CLICK.x - 3000.0,CLICK.y - 1200.0)), _squad(Vector2(CLICK.x - 3000.0,CLICK.y), "battlecruiser", 1), _squad(Vector2(CLICK.x - 3000.0,CLICK.y + 1200.0))]
	if not _check("c15 two fighter squadrons and a battlecruiser were bought", not recs.has(null)):
		return
	var ahead := _ahead(recs, CLICK)
	await _give(recs, CLICK)
	if not _check("c15 places were given", _placed(recs) == 3, "placed %d of 3" % _placed(recs)):
		return
	var expected := _across(recs)
	var across := Vector2((recs[0] as Squad).order["space"]).x
	var near := _planned(recs, ahead)
	_reached("c15", "across=%.0f expected=%.0f fighters_alone=%.0f fighters_here=%.0f planned_closest=%.0f targets=%s" % [across, expected, _across([recs[0], recs[2]]), _target(recs[0]).distance_to(_target(recs[2])), near, str(_targets(recs))])
	_check("c15 the step across is the rule's, from every squadron's slots", absf(across - expected) < 1.0, "%.0f, expected %.0f" % [across, expected])
	_check("c15 three own points, ships apart", _distinct(_targets(recs)) == 3 and near >= APART, "nearest %.0f" % near)


## c16: a click in a rock: places round the free point, none in the rock.
func _case_rock_click() -> void:
	await _reset()
	var recs := _three()
	var rocks := [_rock(CLICK, 150.0)]
	# The point wanted is the one the lead squadron (the first of three alike) picks by its way.
	var spots := SquadOrders.way_spots(world, Order.point(CLICK), SquadOrders.free_point(world, Order.point(CLICK), "fighter", 3, Formations.WEDGE), "fighter", 3, Formations.WEDGE)
	var left: Array[int] = [SquadronRules.WAY_SEARCHES]
	var free := Vector2(SquadronThink.point_of(SquadOrders.way_pick(world, recs[0], spots, false, {}, left)))
	await _give(recs, CLICK)
	_reached("c16", "free_point=%s placed=%d targets=%s" % [str(free), _placed(recs), str(_targets(recs))])
	if _check("c16 places were given", _placed(recs) == 3, "placed %d of 3" % _placed(recs)):
		var in_rock: int = recs.filter(func(r: Squad) -> bool: return world.asteroids.blocked(_target(r), float(Ships.get_def(r.hull_id)["radius"]))).size()
		_check("c16 three own points, one the free point, none in a rock", free != CLICK and _distinct(_targets(recs)) == 3 and _targets(recs).has(free) and in_rock == 0, "in rock %d, %s" % [in_rock, str(_targets(recs))])
	_clear_rocks(rocks)


## c17: a part of a group sent to the same click: without the squadron on the first place the places are chosen anew and
## the one not sent keeps its order; with it, those sent keep their offsets.
func _case_part() -> void:
	await _reset()
	var recs := _three()
	await _give(recs, CLICK)
	if not _check("c17 places were given", _placed(recs) == 3, "placed %d of 3" % _placed(recs)):
		return
	var first := _offs(recs)
	var on_first := first.find(Vector2.ZERO)
	var two: Array = []
	for i in recs.size():
		if i != on_first:
			two.append(recs[i])
	var kept: Dictionary = (recs[on_first] as Squad).order.duplicate(true)
	await _give(two, CLICK)
	var on_standing: int = two.filter(func(r: Squad) -> bool: return _target(r) == _target(recs[on_first])).size()
	_reached("c17", "without_the_first offs=%s on_the_standing_one=%d" % [str(_offs(two)), on_standing])
	_check("c17 a part without the first place is chosen anew, the other keeps its order", _placed(two) == 2 and _offs(two).has(Vector2.ZERO) and _target(two[0]) != _target(two[1]) and (recs[on_first] as Squad).order == kept, "%s, %s" % [str(_offs(two)), str(_targets(two))])
	await _reset()
	recs = _three()
	await _give(recs, CLICK)
	first = _offs(recs)
	on_first = first.find(Vector2.ZERO)
	var other := 1 if on_first == 0 else 0
	await _give([recs[on_first], recs[other]], CLICK)
	_reached("c17", "with_the_first offs=%s before=%s" % [str(_offs(recs)), str(first)])
	_check("c17 a part with the first place keeps its offsets", _offs(recs) == first, "%s against %s" % [str(_offs(recs)), str(first)])


## The largest angle (degrees) between the nose of a living ship of `recs` and `dir`.
func _worst_facing(recs: Array, dir: Vector2) -> float:
	var worst := 0.0
	for r: Squad in recs:
		for s: Ship in SquadronThink.live_ships(world, r):
			worst = maxf(worst, absf(rad_to_deg(Util.ang_diff(s.rotation, dir.angle()))))
	return worst


## The two checks of a parked group: every ship faces within 15 degrees of `dir`, and no two ships of different
## squadrons are under 100 apart.
func _parked(case_name: String, recs: Array, dir: Vector2) -> void:
	var worst := _worst_facing(recs, dir)
	var near := _closest(recs)
	_reached(case_name, "arrived=%s worst_facing=%.0f closest=%.0f targets=%s" % [_arrived(recs), worst, near, str(_targets(recs))])
	_check("%s every ship faces the group's direction" % case_name, _arrived(recs) and worst <= 15.0, "arrived %s, worst %.0f degrees" % [_arrived(recs), worst])
	_check("%s ships of different squadrons are 100 apart" % case_name, _arrived(recs) and near >= 100.0, "%.0f" % near)


## c18: twelve squadrons bunched just behind the click, one Move: seven fly back to their places.
func _case_twelve() -> void:
	await _reset()
	var recs: Array = []
	for row in 3:
		for col in 4:
			recs.append(_squad(CLICK + Vector2(-300.0 + 200.0 * float(col), 60.0 + 100.0 * float(row))))
	if not _check("c18 twelve squadrons were bought", not recs.has(null)):
		return
	var ahead := _ahead(recs, CLICK)
	await _give(recs, CLICK)
	if not _check("c18 places were given", _placed(recs) == 12, "placed %d of 12" % _placed(recs)):
		return
	await _frames(2400)
	_parked("c18", recs, ahead)


## c19: a parked group is sent back the way it came, to a point just behind its own middle.
func _case_back() -> void:
	await _reset()
	var recs := _block(6, Vector2(CLICK.x - 3000.0,CLICK.y))
	await _give(recs, CLICK)
	await _frames(2400)
	var mean := Vector2.ZERO
	for r: Squad in recs:
		mean += _middle(r)
	mean /= float(recs.size())
	var back := Vector2(Order.point(mean + Vector2(-200.0, 0.0)))
	var ahead := _ahead(recs, back)
	await _give(recs, back)
	if not _check("c19 places were given", _placed(recs) == 6, "placed %d of 6" % _placed(recs)):
		return
	var against: int = recs.filter(func(r: Squad) -> bool: return (_target(r) - _middle(r)).dot(ahead) < -50.0).size()
	_reached("c19", "way=%.0f_degrees squadrons_flying_against_it=%d" % [rad_to_deg(ahead.angle()), against])
	await _frames(2400)
	_parked("c19", recs, ahead)


## c20: a second Move waits behind the first: the direction is from the first point to the second, not from where the
## squadrons are when it is given.
func _case_queued() -> void:
	await _reset()
	var recs := _three()
	var second := CLICK + Vector2(-1500.0, 0.0)
	var dir := Vector2.LEFT
	await _give(recs, CLICK)
	await _give(recs, second, "append")
	var faced: int = recs.filter(func(r: Squad) -> bool: return r.order_list.size() == 1 and (r.order_list[0] as Dictionary).has("face") \
		and absf(rad_to_deg(Util.ang_diff(deg_to_rad(float(r.order_list[0]["face"])), dir.angle()))) <= 1.0).size()
	_reached("c20", "placed=%d waiting_with_the_direction=%d" % [_placed(recs), faced])
	_check("c20 the waiting order faces from the first point to the second", faced == 3, "%d of 3" % faced)
	await _frames(4800)
	var there: int = recs.filter(func(r: Squad) -> bool: return r.order_list.is_empty() and _target(r).distance_to(second) < 1200.0).size()
	_check("c20 all three went on to the second point", there == 3, "%d of 3" % there)
	_parked("c20", recs, dir)


## c21: two Moves given in one pause, the second waiting behind the first: the pause's lines and the minimap's points
## of the second are those then got.
func _case_queued_pause() -> void:
	await _reset()
	var recs := _three()
	# A turn of 90 degrees: previews that do not count from the order before turn the table another way.
	var second := CLICK + Vector2(0.0, -900.0)
	await _frames(3)
	get_tree().paused = true
	_submit(recs, CLICK)
	_submit(recs, second, "append")
	var lines := {}
	var pending: Variant = _ask("res://scripts/ui/command_overlay_draw.gd", "pending_marks")
	for marks: Array in (pending if pending != null else []):
		for pair: Array in marks:
			lines[(pair[0] as Squad).id] = pair[1]
	var map_points: Dictionary = minimap._queued_points()
	get_tree().paused = false
	await _frames(3)
	var line_ok := true
	var map_ok := true
	var waiting := true
	for r: Squad in recs:
		if r.order_list.size() != 1:
			waiting = false
			continue
		var got := SquadronThink.point_of((r.order_list[0] as Dictionary).get("target"))
		line_ok = line_ok and lines.has(r.id) and (lines[r.id] as Vector2).distance_to(got) <= 2.0
		map_ok = map_ok and map_points.has(r.id) and (map_points[r.id] as Vector2).distance_to(got) <= 2.0
	_reached("c21", "placed=%d waiting=%s lines=%s minimap=%s" % [_placed(recs), waiting, str(lines), str(map_points)])
	if not _check("c21 places were given", _placed(recs) == 3 and waiting, "placed %d of 3, waiting %s" % [_placed(recs), waiting]):
		return
	_check("c21 the pause's lines of the waiting Move end at the points then got", line_ok, str(lines))
	_check("c21 the minimap's points of the waiting Move are those got", map_ok, str(map_points))


## The last order of `sq`: the last waiting one, else the standing one.
func _last(sq: Squad) -> Dictionary:
	return sq.order if sq.order_list.is_empty() else sq.order_list.back()


## Does the order `o` carry a facing within 1 degree of `dir`?
func _faces(o: Dictionary, dir: Vector2) -> bool:
	return o.has("face") and absf(rad_to_deg(Util.ang_diff(deg_to_rad(float(o["face"])), dir.angle()))) <= 1.0


## Each squadron's orders, copied: the standing one and the waiting ones.
func _orders_of(recs: Array) -> Array:
	return recs.map(func(r: Squad) -> Array: return [r.order.duplicate(true), r.order_list.duplicate(true)])


## The facing each order carries, in degrees (none: -999).
func _faces_of(orders: Array) -> Array:
	return orders.map(func(o: Dictionary) -> int: return roundi(float(o.get("face", -999.0))))


## Submit an order of kind `kind` for `recs` that is not a Move.
func _other(kind: String, recs: Array, target_kind: String, target: Variant, settings: Dictionary = {}, mode: String = "replace") -> void:
	var o := Order.make(kind, 0, Rules.ADMIRAL_SEAT, true, settings, _ids(recs), target_kind, target)
	if mode != "replace":
		o["mode"] = mode
	var why := world.orders.submit(o)
	if why != "":
		print("group_move_check: note: the %s was refused: %s" % [kind, why])


## Submit the orders of `give` in one pause, read the pause's lines and the minimap's points, let the orders be carried
## out and compare both with the point of each squadron's last order, within `near` (a point chosen from where the ships
## are moves a little with them between the pause and the landing). The two drawings must leave the squadrons' orders as
## they were and raise no engine error. `want` squadrons get a place (-1: all of them).
func _pause_shows(case_name: String, recs: Array, give: Callable, near: float = 2.0, want: int = -1) -> void:
	await _frames(3)
	get_tree().paused = true
	give.call()
	var held := _orders_of(recs)
	var errors := ErrorCount.new()
	OS.add_logger(errors)
	var lines := {}
	var pending: Variant = _ask("res://scripts/ui/command_overlay_draw.gd", "pending_marks")
	for marks: Array in (pending if pending != null else []):
		for pair: Array in marks:
			lines[(pair[0] as Squad).id] = pair[1]
	var map_points: Dictionary = minimap._queued_points()
	OS.remove_logger(errors)
	var after := _orders_of(recs)
	_check("%s the drawing leaves the orders as they were" % case_name, after == held, "" if after == held else "%s then %s" % [str(held), str(after)])
	_check("%s the drawing raises no engine error" % case_name, errors.n == 0, "%d errors" % errors.n)
	get_tree().paused = false
	await _frames(3)
	var line_ok := true
	var map_ok := true
	var placed := 0
	var got: Array = []
	for r: Squad in recs:
		var to := SquadronThink.point_of(_last(r).get("target"))
		got.append(to)
		placed += 1 if _last(r).has("off") else 0
		line_ok = line_ok and lines.has(r.id) and (lines[r.id] as Vector2).distance_to(to) <= near
		map_ok = map_ok and map_points.has(r.id) and (map_points[r.id] as Vector2).distance_to(to) <= near
	_reached(case_name, "placed=%d got=%s lines=%s minimap=%s" % [placed, str(got), str(lines), str(map_points)])
	var expected := recs.size() if want < 0 else want
	if not _check("%s places were given" % case_name, placed == expected, "placed %d of %d" % [placed, expected]):
		return
	_check("%s the pause's lines end at the points then got" % case_name, line_ok, "%s against %s" % [str(lines), str(got)])
	_check("%s the minimap's points are those got" % case_name, map_ok, "%s against %s" % [str(map_points), str(got)])


## c24: there and back with Shift: the third order faces from the second point back to the first, not the way the
## standing Move to the first point faces.
func _case_there_and_back() -> void:
	await _reset()
	var recs := _three()
	var second := CLICK + Vector2(0.0, -900.0)
	await _give(recs, CLICK)
	await _give(recs, second, "append")
	await _give(recs, CLICK, "append")
	if not _check("c24 two orders wait", recs.all(func(r: Squad) -> bool: return r.order_list.size() == 2)):
		return
	var orders: Array = recs.map(func(r: Squad) -> Dictionary: return r.order_list[1])
	_reached("c24", "faces=%s" % str(_faces_of(orders)))
	_check("c24 the way back faces from the second point to the first", orders.all(func(o: Dictionary) -> bool: return _faces(o, Vector2.DOWN)), str(_faces_of(orders)))
	if not _check("c24 places were given", _placed(recs) == 3 and orders.all(func(o: Dictionary) -> bool: return o.has("off"))):
		return
	# The places turn with the facing: none of them is the first order's offset kept under the new direction.
	var turn := deg_to_rad(float((orders[0] as Dictionary)["face"]) - float((recs[0] as Squad).order["face"]))
	var table: Array = recs.map(func(r: Squad) -> Vector2: return Vector2(r.order["off"]).rotated(turn))
	var backs: Array = orders.map(func(o: Dictionary) -> Vector2: return Vector2(o["off"]))
	var turned := backs.all(func(b: Vector2) -> bool: return table.any(func(p: Vector2) -> bool: return p.distance_to(b) <= 3.0))
	_check("c24 the places of the way back are the first ones turned with the facing", turned, "%s against %s" % [str(backs), str(table)])


## c25: the same point twice with Shift (a double click): the second keeps the places and the facing of the first.
func _case_twice() -> void:
	await _reset()
	var recs := _three()
	var second := CLICK + Vector2(0.0, -900.0)
	await _give(recs, CLICK)
	await _give(recs, second, "append")
	await _give(recs, second, "append")
	if not _check("c25 two orders wait", recs.all(func(r: Squad) -> bool: return r.order_list.size() == 2)):
		return
	var first: Array = recs.map(func(r: Squad) -> Dictionary: return r.order_list[0])
	var again: Array = recs.map(func(r: Squad) -> Dictionary: return r.order_list[1])
	var same := 0
	for i in recs.size():
		var a: Dictionary = first[i]
		var b: Dictionary = again[i]
		if a.has("off") and b.has("off") and a["off"] == b["off"] and a["target"] == b["target"]:
			same += 1
	_reached("c25", "same_places=%d faces=%s then %s" % [same, str(_faces_of(first)), str(_faces_of(again))])
	_check("c25 the repeated click keeps the places", same == 3, "%d of 3" % same)
	_check("c25 the repeated click keeps the facing", _faces_of(first) == _faces_of(again), "%s then %s" % [str(_faces_of(first)), str(_faces_of(again))])


## c26: two waiting orders: the third counts from the second's point, the end of the list, not from the standing one.
func _case_two_waiting() -> void:
	await _reset()
	var recs := _three()
	var second := CLICK + Vector2(-1500.0, 0.0)
	await _give(recs, CLICK)
	await _give(recs, second, "append")
	await _give(recs, second + Vector2(0.0, -900.0), "append")
	if not _check("c26 two orders wait", recs.all(func(r: Squad) -> bool: return r.order_list.size() == 2)):
		return
	var orders: Array = recs.map(func(r: Squad) -> Dictionary: return r.order_list[1])
	_reached("c26", "faces=%s" % str(_faces_of(orders)))
	_check("c26 the third order faces from the second point", orders.all(func(o: Dictionary) -> bool: return _faces(o, Vector2.UP)), str(_faces_of(orders)))


## c27 to c29: a group flying to the first point, and in a pause an order that leaves the end of its list as it is (a
## stance; a Shift Defend) or takes it off (a dot), then a Shift Move: it counts from the order that is the last then.
func _case_pause_between() -> void:
	var north := CLICK + Vector2(0.0, -900.0)
	await _reset()
	var recs := _three()
	await _give(recs, CLICK)
	await _pause_shows("c27", recs, func() -> void:
		_other(OrderKinds.SET_STANCE, recs, "none", 0, {"fire": 1})
		_submit(recs, north, "append"))
	await _reset()
	recs = _three()
	await _give(recs, CLICK)
	await _pause_shows("c28", recs, func() -> void:
		_other(OrderKinds.DEFEND, recs, "point", Order.point(CLICK + Vector2(-800.0, 0.0)), {}, "append")
		_submit(recs, north, "append"))
	await _reset()
	recs = _three()
	await _give(recs, CLICK)
	await _give(recs, CLICK + Vector2(-1500.0, 0.0), "append")
	await _pause_shows("c29", recs, func() -> void:
		_other(OrderKinds.STOP, recs, "none", 0, {"entry": 1})
		_submit(recs, north, "append"))


## c30: in a pause a Ctrl Move goes in at the front with the old Move behind it, so a Shift Move after it counts from
## the old Move's point.
func _case_pause_front() -> void:
	await _reset()
	var recs := _three()
	await _give(recs, CLICK)
	await _pause_shows("c30", recs, func() -> void:
		_submit(recs, CLICK + Vector2(-1500.0, 0.0), "front")
		_submit(recs, CLICK + Vector2(0.0, -900.0), "append"))


## c31: in a pause, another point and then the first again: the second order is not the same click again, for the order
## standing when it lands is the other one. (The squadrons are set down north of the point, so that a new choice differs
## from the kept one.)
func _case_pause_again() -> void:
	await _reset()
	var recs := _three()
	await _give(recs, CLICK)
	for i in recs.size():
		_put(recs[i], CLICK + Vector2(700.0 * float(i - 1), -900.0))
	await _pause_shows("c31", recs, func() -> void:
		_submit(recs, CLICK + Vector2(-1500.0, 0.0))
		_submit(recs, CLICK), 60.0)


## c33, switch on and off: with an order waiting, a plain Move in a pause and then the waiting order's dot taken off
## (the dot is still on the screen; the resume refuses it, for the plain Move has emptied the list).
func _case_pause_old_dot() -> void:
	for on: String in ["on", "off"]:
		await _reset()
		Game.variants["move_group"] = on
		var recs := _three()
		await _give(recs, CLICK)
		await _give(recs, CLICK + Vector2(-1500.0, 0.0), "append")
		await _pause_shows("c33 %s" % on, recs, func() -> void:
			_submit(recs, CLICK + Vector2(0.0, -900.0))
			_other(OrderKinds.STOP, recs, "none", 0, {"entry": 1}), 2.0, 3 if on == "on" else 0)
	Game.variants["move_group"] = "on"


## c34: retreating squadrons; in a pause a Move, then Cancel retreat (refused at the resume, for the Move has taken the
## Retreat's place), then a Shift Move: it counts from the Move.
func _case_pause_cancel() -> void:
	await _reset()
	var recs := _three()
	_other(OrderKinds.RETREAT, recs, "none", 0)
	await _frames(3)
	if not _check("c34 the three retreat", recs.all(func(r: Squad) -> bool: return str(r.order.get("kind", "")) == OrderKinds.RETREAT)):
		return
	await _pause_shows("c34", recs, func() -> void:
		_submit(recs, CLICK)
		_other(OrderKinds.RETREAT, recs, "none", 0, {"cancel": 1})
		_submit(recs, CLICK + Vector2(0.0, -900.0), "append"))


## c35: a plain Move with an order waiting comes after the standing order, not after the waiting one: clicked at the
## waiting order's point it is a new choice, faced from where the group is.
func _case_plain_with_waiting() -> void:
	await _reset()
	var recs := _three()
	var second := CLICK + Vector2(0.0, -900.0)
	await _give(recs, CLICK)
	await _give(recs, second, "append")
	if not _check("c35 an order waits", recs.all(func(r: Squad) -> bool: return r.order_list.size() == 1)):
		return
	var mid := Vector2.ZERO
	for r: Squad in recs:
		var ships := SquadronThink.live_ships(world, r)
		var one := Vector2.ZERO
		for s: Ship in ships:
			one += s.global_position
		mid += one / float(ships.size())
	mid /= float(recs.size())
	await _give(recs, second)
	var orders: Array = recs.map(func(r: Squad) -> Dictionary: return r.order)
	_reached("c35", "faces=%s from_middle=%d" % [str(_faces_of(orders)), roundi(rad_to_deg((second - mid).angle()))])
	_check("c35 the plain click faces from where the group is", orders.all(func(o: Dictionary) -> bool: return _faces(o, second - mid)), str(_faces_of(orders)))


## c32: the same click again keeps the facing with the places, though the squadrons now stand on the other side.
func _case_face_kept() -> void:
	await _reset()
	var recs := _three()
	await _give(recs, CLICK)
	var offs := _offs(recs)
	var faces := _faces_of(recs.map(func(r: Squad) -> Dictionary: return r.order))
	for i in recs.size():
		_put(recs[i], CLICK + Vector2(900.0, 600.0 * float(i - 1)))
	await _give(recs, CLICK)
	var then := _faces_of(recs.map(func(r: Squad) -> Dictionary: return r.order))
	_reached("c32", "placed=%d faces=%s then %s" % [_placed(recs), str(faces), str(then)])
	if not _check("c32 places were given", _placed(recs) == 3, "placed %d of 3" % _placed(recs)):
		return
	_check("c32 the same click keeps the places and the facing", _offs(recs) == offs and then == faces and faces[0] != -999, "%s %s then %s %s" % [str(offs), str(faces), str(_offs(recs)), str(then)])


## c10, the controls (green without the rule too): one squadron takes the click; with the switch off three take the click;
## Hold keeps each squadron at its own middle.
func _case_controls() -> void:
	await _reset()
	var one := [_squad(Vector2(CLICK.x - 3000.0,CLICK.y))]
	await _give(one, CLICK)
	_reached("c10", "one_target=%s" % str(_targets(one)))
	_check("c10 one squadron takes the click", _targets(one) == [CLICK] and _placed(one) == 0 and not (one[0] as Squad).order.has("face"), str(_targets(one)))
	await _reset()
	Game.variants["move_group"] = "off"
	var recs := _three()
	await _give(recs, CLICK)
	_reached("c10", "switch_off_targets=%s" % str(_targets(recs)))
	_check("c10 switch off: three take the click", _targets(recs) == [CLICK, CLICK, CLICK] and _placed(recs) == 0 and not (recs[0] as Squad).order.has("click") and not (recs[0] as Squad).order.has("face"), str(_targets(recs)))
	await _reset()
	recs = _three()
	await _frames(3)
	var middles: Array = recs.map(func(r: Squad) -> Vector2: return Vector2(Order.point(RtsSelect.centre_of(world, r))))
	ov.set_selection(_ids(recs), false)
	RtsSquadOrders.hold(ov)
	await _frames(3)
	var held := true
	for i in recs.size():
		held = held and str((recs[i] as Squad).order.get("kind", "")) == OrderKinds.HOLD and _target(recs[i]).distance_to(middles[i]) <= 40.0 and not (recs[i] as Squad).order.has("off")
	_reached("c10", "hold_targets=%s" % str(_targets(recs)))
	_check("c10 Hold keeps each at its own middle", held, "%s against %s" % [str(_targets(recs)), str(middles)])
