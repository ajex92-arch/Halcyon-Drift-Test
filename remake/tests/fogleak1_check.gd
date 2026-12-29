extends Node
## WHAT THIS IS: the check that three pictures keep to what the team sees: the ore arcs of a field (as last seen, full when
## never seen), the wing's brackets (where the target was last seen, none when nothing of it is remembered) and the ore
## number of a field's line on the Admiral board.
##
## HOW IT WORKS: waves are frozen and no mining drone lives. A scout without a driver of the viewer's team is stood where
## it sees a field or a ship and taken home again; the thing is then changed unseen and the check asks what the screen
## shows: what the node last drew (ResourceNode.drawn "ore" and "dots"), WingMarks.shown_at, and the line's words. A build
## without the change records no "ore" or "dots": the live values stand for them, which is what it draws. It prints
## REACHED lines, PASS or FAIL lines that start with "fogleak1_check", and "fogleak1_check: N failures (M checks)".
## The Admiral's seat runs the ore arcs (o0 to o9), the board (b1 to b4) and m1 (nothing asked writes into the match);
## the pilot's seat runs the brackets (w0 to w10). o0, o4, o5, o6, b2, b4, m1, w0, w5 and w10 are guards. On a map with
## no shared field (Trace, the default) the arcs use our own jungle field and are asked once more of an own field
## made shared (lines "shared o0" to "shared o8"), and one more own field is made shared for b3 and b4
## (tests/lib/shared_site.gd).
##
## HOW TO RUN IT ("godot" is the Godot console program, started from the folder that holds remake/):
##   godot --headless --path remake --fixed-fps 60 -- --auto --role=admiral --bot=input --force-hud --no-pilots --no-jungle --no-admiral-ai --map=trace --seed=7 --test=fogleak1_check
##   godot --headless --path remake --fixed-fps 60 -- --auto --role=pilot --force-hud --test-wing --no-pilots --no-jungle --no-admiral-ai --seed=7 --test=fogleak1_check
## Pictures need a window (PITFALLS: windowed runs): the same line with --position 30000,30000 --disable-vsync
## --audio-driver Dummy before "--" and --shots=<folder> at the end.
##
## WHO USES IT: main.gd loads it for --test=fogleak1_check; run_checks has a row for each seat.

## A shared ore field for a map that has none.
const SharedSite := preload("res://tests/lib/shared_site.gd")
## The screen's memory, reached by its path so that a new name in it can be asked for.
const MEMORY_PATH := "res://scripts/ui/structure_memory.gd"
## How far from a place the scout stands to look at it (its sight is 3000).
const LOOK_FROM := 2200.0
## How many checks the Admiral's seat makes.
const EXPECTED_ADMIRAL := 16
## How many checks the pilot's seat makes.
const EXPECTED_PILOT := 11
## How many ore cases are asked a second time of a made shared field (o0, o1, o7, o2, o4, o5, o6 twice, o8).
const SHARED_ORE_CASES := 9

## The running match.
var world: World
## Its HUD.
var hud: Hud
## True once the check has started (it runs once).
var started := false
## How many checks failed.
var failures := 0
## How many checks were made.
var checks := 0
## How many more checks the Admiral's seat makes where a shared field had to be made (the ore cases asked twice).
var shared_asked := 0
## The folder the pictures go into (--shots), or "" for none.
var dir := ""
## The viewer's team.
var vt := 0
## The enemy's team.
var foe := 1
## Our looking scout.
var scout: Ship
## Where the scout waits: at our mothership.
var home := Vector2.ZERO
## The memory script.
var memory: Script = null


## main.gd calls this once, right after the World is built.
func setup(w: World) -> void:
	world = w
	process_mode = Node.PROCESS_MODE_ALWAYS
	if Game.opt("shots") != null and DisplayServer.get_name() != "headless":
		dir = str(Game.opt("shots"))
		DirAccess.make_dir_recursive_absolute(dir)


## Quit after 400 s of real time; start once the match is on.
func _process(_dt: float) -> void:
	if world == null:
		return
	if Time.get_ticks_msec() > 400000:
		print("FAIL fogleak1_check: timeout")
		get_tree().quit()
		return
	if started or world.phase != "play" or world.tick_count < 30:
		return
	started = true
	_run()


# --- helpers ------------------------------------------------------------------------

## Count one check and print its line. A PASS line's label is the text up to its first " (" (the case ID and what
## it asks); the whole text, with the values, follows " | ".
func _check(ok: bool, what: String) -> void:
	checks += 1
	if ok:
		print("PASS fogleak1_check: %s | %s" % [what.get_slice(" (", 0), what])
	else:
		failures += 1
		print("FAIL fogleak1_check: %s" % what)


## What the match did to reach a case.
func _reached(case: String, what: String) -> void:
	print("REACHED %s: %s" % [case, what])


## Wait `n` frames.
func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## Wait until the match has run `n` more ticks, then two frames (the pictures). No minion lives.
func _ticks(n: int) -> void:
	var until := world.tick_count + n
	while world.tick_count < until:
		await get_tree().process_frame
		_no_minions()
	await _frames(2)


## Kill every minion without a trace.
func _no_minions() -> void:
	for m: Minion in world.minions.duplicate():
		if m.alive:
			world.combat.kill_silently(m)


## No mining drone lives, and neither mothership builds one.
func _no_drones() -> void:
	for d: MiningDrone in world.mining_drones.duplicate():
		if d.alive:
			world.combat.kill_silently(d)
	for t in 2:
		(world.teams[t] as TeamState).free_drone_t = 1.0e9
		(world.teams[t] as TeamState).drone_queue.clear()


## Wait until the viewer's team has just taken its sight sample.
func _after_sample() -> void:
	while world.visibility.vision_team != vt:
		await get_tree().process_frame
	while world.visibility.vision_team == vt:
		await get_tree().process_frame


## Put the camera over `p` (a view about `width` units wide), so the pictures there are drawn.
func _camera(p: Vector2, width: float = 3200.0) -> void:
	var z := get_viewport().get_visible_rect().size.x / width
	world.camera.free = true
	world.camera.set_process(false)
	world.camera.look_at_point(p)
	world.camera.global_position = p
	world.camera.target_zoom = z
	world.camera.zoom = Vector2(z, z)
	await _frames(3)


## With --shots: the window as it is now, saved under `shot_name`.
func _save(shot_name: String) -> void:
	if dir == "":
		return
	await _frames(6)
	await RenderingServer.frame_post_draw
	var path := dir.path_join("fogleak1_%s.png" % shot_name)
	get_viewport().get_texture().get_image().save_png(path)
	print("shot ", path)


## A new ship of `team` that nothing drives and nothing kills, or null.
func _new_ship(team: int) -> Ship:
	var made: Dictionary = (world.teams[team] as TeamState).production.spawn_now("scout", 1)
	if made.is_empty():
		return null
	var rec: Squad = world.squads.get(int(made["squad"])) as Squad
	if rec == null or rec.member_uids.is_empty():
		return null
	var s := world.by_uid.get(int(rec.member_uids[0])) as Ship
	if s != null:
		s.controller = null
		s.hull_max = 1.0e9
		s.hull = 1.0e9
	return s


## Stand ship `s` at `p`, at rest.
func _put(s: Ship, p: Vector2) -> void:
	s.global_position = p
	s.velocity = Vector2.ZERO
	world.registry.rebuild_hashes()


## Stand the scout where the viewer's team sees the place `p`. False when no spot around it gave sight.
func _see_place(p: Vector2) -> bool:
	for a in 12:
		_put(scout, p + Vector2.from_angle(TAU * float(a) / 12.0) * LOOK_FROM)
		await _ticks(26)
		if world.vision.is_visible(vt, p):
			return true
	return false


## The scout goes home.
func _unsee() -> void:
	_put(scout, home)
	await _ticks(30)


## The share of rock `i` in the pattern L.
func _l(i: int) -> float:
	return maxf(0.1, 0.9 - 0.1 * i)


## Write every rock of `n` to `share` of its most; a share below 0 writes the pattern L.
func _ore(n: ResourceNode, share: float) -> void:
	for i in n.ore.size():
		n.ore[i] = n.ore_max[i] * (share if share >= 0.0 else _l(i))


## What node `n` draws of its rocks with the camera over it: {"ore": shares, "dots": colours}. A build that records
## neither draws the live values, which then stand here.
func _drawn(n: ResourceNode) -> Dictionary:
	await _camera(n.global_position)
	await _ticks(3)
	var ore: Array = []
	var dots: Array = []
	for i in n.ore.size():
		var left := n.ore[i] / n.ore_max[i] if n.ore_max[i] > 0.0 else 0.0
		ore.append(left)
		dots.append(Palette.ORE_ROCK if left > 0.05 else Palette.ORE_DRY)
	var d: Dictionary = n.drawn
	return {"ore": Array(d.get("ore", ore)), "dots": Array(d.get("dots", dots))}


## Are the drawn shares `got` all within 0.03 of `share` (below 0: the pattern L)?
func _shares(got: Array, share: float) -> bool:
	if got.is_empty():
		return false
	for i in got.size():
		if absf(float(got[i]) - (share if share >= 0.0 else _l(i))) > 0.03:
			return false
	return true


## The drawn shares as text, to two places.
func _text(got: Array) -> String:
	return ", ".join(got.map(func(v: Variant) -> String: return "%.2f" % float(v)))


## Are all the drawn dots of colour `want`?
func _all_dots(d: Dictionary, want: Color) -> bool:
	for c: Variant in d["dots"]:
		if c != want:
			return false
	return not (d["dots"] as Array).is_empty()


## The field of `kind` and `side` that neither team sees now and that is not in `taken`, the one farthest from both
## motherships, or null.
func _field(kind: String, side: int, taken: Array) -> ResourceNode:
	var best: ResourceNode = null
	var far := -1.0
	for n: ResourceNode in world.nodes:
		if n.node_kind != kind or (side >= 0 and n.side != side) or n.ore.is_empty() or n in taken:
			continue
		if world.vision.is_visible(vt, n.global_position) or world.vision.is_visible(foe, n.global_position):
			continue
		var d := minf(n.global_position.distance_to(world.mothership(0).global_position), n.global_position.distance_to(world.mothership(1).global_position))
		if d > far:
			far = d
			best = n
	return best


## Does this map have a shared field with ore? (Trace has none.)
func _has_shared() -> bool:
	return world.nodes.any(func(n: ResourceNode) -> bool: return n.node_kind == "jungle_shared" and not n.ore.is_empty())


## The ore percent in the board's line of node `n`, or -1, after a refresh; the whole line in `line`[0].
func _board_ore(n: ResourceNode, line: Array) -> int:
	hud.board._refresh()
	var l := hud.board._cards.get("node:" + n.node_id) as Label
	if l == null:
		line.append("no line")
		return -1
	line.append(l.text)
	var at := l.text.find("ore ")
	return int(l.text.substr(at + 4).get_slice("%", 0)) if at >= 0 else -1


## What the match holds that a look at the screen's memory must not write.
func _match_state() -> Array:
	var hauls: Array = []
	var ore: Array = []
	for n: ResourceNode in world.nodes:
		hauls.append(str(n.get("_hauls")))
		ore.append(str(n.ore))
	var masks := PackedInt32Array()
	for u: Unit in world.units:
		masks.append(u.uid)
		masks.append(u.visible_mask)
		masks.append(u.seen_mask)
	var squads: Array = []
	for rec: Squad in world.squads.values():
		squads.append(str([rec.id, rec.order, rec.goal]))
	return [hauls, ore, hash(masks), squads]


## Where the brackets would go on `u`: the memory's answer for marks, or on a build without it its place_of().
func _lookup(u: Unit) -> Vector2:
	for m: Dictionary in memory.get_script_method_list():
		if str(m["name"]) == "mark_place":
			return memory.call("mark_place", world, u)
	return memory.call("place_of", world, u)


# --- the run ------------------------------------------------------------------------

## Set the match up and run the seat's cases.
func _run() -> void:
	world.minion_director.next_wave = INF
	vt = world.viewer_team
	foe = Rules.enemy_of(vt)
	hud = get_tree().root.find_child("Hud", true, false) as Hud
	memory = load(MEMORY_PATH)
	home = world.mothership(vt).global_position
	_no_minions()
	_no_drones()
	scout = _new_ship(vt)
	var want := EXPECTED_PILOT if world.human_role == "pilot" else EXPECTED_ADMIRAL
	if hud == null or scout == null or vt < 0:
		_check(false, "setup: no HUD, scout or viewer team")
	else:
		await _unsee()
		if world.human_role == "pilot":
			await _brackets_cases()
		else:
			await _ore_cases()
			await _board_cases()
			await _match_case()
	if checks != want + shared_asked:
		failures += 1
		print("FAIL fogleak1_check: count: %d checks ran, want %d" % [checks, want + shared_asked])
	print("fogleak1_check: %d failures (%d checks)" % [failures, checks])
	get_tree().quit()


# --- the ore arcs -------------------------------------------------------------------

## o0 to o9: the arcs and dots of a field's rocks. On a map with no shared field (Trace) the field is our own jungle
## one, and the cases of that field are asked once more of an own field made shared (their lines start with "shared ").
func _ore_cases() -> void:
	var a := _field("jungle_shared", -1, []) if _has_shared() else _field("jungle_team", vt, [])
	if a == null:
		_check(false, "setup: no unseen field")
		return
	await _ore_run(a, "")
	if _has_shared():
		return
	await _unsee()
	var other: ResourceNode = null
	for f: ResourceNode in SharedSite.own_fields(world, vt):
		if f != a and not f.ore.is_empty() and not world.vision.is_visible(vt, f.global_position) and not world.vision.is_visible(foe, f.global_position):
			other = f
			break
	if other == null:
		_check(false, "shared setup: no unseen own field to make shared")
		return
	var was := SharedSite.make(other)
	shared_asked = SHARED_ORE_CASES
	await _ore_run(other, "shared ")
	SharedSite.put_back(other, was)


## The cases of one field `a`; `tag` starts their lines. The cases on an enemy field (o3, o9) are asked with no tag only.
func _ore_run(a: ResourceNode, tag: String) -> void:
	_reached(tag + "o0", "%s field %s with %d rocks, seen by neither team" % [a.node_kind, a.node_id, a.ore.size()])
	var seen := await _see_place(a.global_position)
	_ore(a, -1.0)
	await _ticks(26)
	var d: Dictionary = await _drawn(a)
	_check(seen and _shares(d["ore"], -1.0), tag + "o0 seen: live (%s)" % _text(d["ore"]))
	await _unsee()
	for i in a.ore.size():
		a.ore[i] *= 0.5
	await _ticks(26)
	d = await _drawn(a)
	_check(not world.vision.is_visible(vt, a.global_position) and _shares(d["ore"], -1.0), tag + "o1 out of sight, every rock halved: as last seen (%s)" % _text(d["ore"]))
	world.viewer_team = foe
	d = await _drawn(a)
	var theirs := _shares(d["ore"], 1.0)
	var theirs_text := _text(d["ore"])
	world.viewer_team = vt
	d = await _drawn(a)
	_check(theirs and _shares(d["ore"], -1.0), tag + "o7 the other team, which never saw it: full (%s); ours again: as last seen (%s)" % [theirs_text, _text(d["ore"])])
	_ore(a, 0.0)
	await _ticks(26)
	d = await _drawn(a)
	_check(_shares(d["ore"], -1.0) and _all_dots(d, Palette.ORE_ROCK), tag + "o2 emptied unseen: the arcs as last seen and no dot dry (%s)" % _text(d["ore"]))
	await _save("a_o2")
	_ore(a, 0.6)
	seen = await _see_place(a.global_position)
	await _ticks(14)
	d = await _drawn(a)
	_check(seen and _shares(d["ore"], 0.6), tag + "o4 the scout looks again: live (%s)" % _text(d["ore"]))
	await _unsee()
	if tag == "":
		await _enemy_field_cases()
	await _worked_case(a, tag)
	await _watcher_case(a, tag)
	await _sample_case(a, tag)


## o3 and o9: an enemy field never seen, and one seen and then changed out of sight.
func _enemy_field_cases() -> void:
	var b := _field("jungle_team", foe, [])
	if b == null:
		_check(false, "setup: no unseen enemy jungle field")
		return
	_ore(b, 0.3)
	await _ticks(26)
	var d: Dictionary = await _drawn(b)
	_check(_shares(d["ore"], 1.0), "o3 an enemy field never seen, rocks at 0.30: full (%s)" % _text(d["ore"]))
	_ore(b, 0.6)
	var seen := await _see_place(b.global_position)
	await _ticks(14)
	await _unsee()
	_ore(b, 0.1)
	await _ticks(26)
	d = await _drawn(b)
	_check(seen and not world.vision.is_visible(vt, b.global_position) and _shares(d["ore"], 0.6), "o9 an enemy field seen at 0.60, then 0.10 out of sight: as last seen (%s)" % _text(d["ore"]))


## o5: our drone at work there, out of everyone else's sight.
func _worked_case(a: ResourceNode, tag: String) -> void:
	_ore(a, 0.3)
	var drone := world.spawn_mining_drone(vt, a.node_id)
	drone.vision_radius = 0.0
	drone.mine_rate = 0.0
	drone.global_position = a.global_position
	drone.node_id = a.node_id
	drone.rock = 0
	drone.state = "mine"
	await _ticks(26)
	var d: Dictionary = await _drawn(a)
	_check(not world.vision.is_visible(vt, a.global_position) and drone.state == "mine" and _shares(d["ore"], 0.3), tag + "o5 our drone at work there, out of sight: live (%s, drone %s)" % [_text(d["ore"]), drone.state])
	world.combat.kill_silently(drone)
	await _ticks(14)


## o6: no viewing team, and No fog: live.
func _watcher_case(a: ResourceNode, tag: String) -> void:
	_ore(a, 0.45)
	world.viewer_team = -1
	var d: Dictionary = await _drawn(a)
	var none := _shares(d["ore"], 0.45)
	var none_text := _text(d["ore"])
	world.viewer_team = vt
	_check(none, tag + "o6 no viewing team: live (%s)" % none_text)
	Game.fog_off = true
	d = await _drawn(a)
	var off := _shares(d["ore"], 0.45)
	var off_text := _text(d["ore"])
	Game.fog_off = false
	_check(off, tag + "o6 No fog: live (%s)" % off_text)
	await _ticks(14)


## o8: the last sight sample is what is remembered, also when the field is mined dry right after it.
func _sample_case(a: ResourceNode, tag: String) -> void:
	var seen := await _see_place(a.global_position)
	await _camera(a.global_position)
	_ore(a, 0.2)
	await _after_sample()
	_ore(a, 0.02)
	_put(scout, home)
	await _after_sample()
	var d: Dictionary = await _drawn(a)
	_check(seen and not world.vision.is_visible(vt, a.global_position) and _shares(d["ore"], 0.2) and _all_dots(d, Palette.ORE_ROCK), tag + "o8 0.20 at our sample, 0.02 and out of sight after it: 0.20, not dry (%s)" % _text(d["ore"]))


# --- the board ----------------------------------------------------------------------

## b1 to b4: the ore of a field's line on the Build tab.
func _board_cases() -> void:
	await _unsee()
	hud.panels.open_board_at("Build")
	await _frames(4)
	var own := _field("jungle_team", vt, [])
	# The drawn map has no shared ore field: another of our own unseen fields is made one for b3 and b4.
	var made: ResourceNode = null
	var was_made := {}
	if not _has_shared():
		for f: ResourceNode in SharedSite.own_fields(world, vt):
			if f != own and not f.ore.is_empty() and not world.vision.is_visible(vt, f.global_position):
				made = f
				was_made = SharedSite.make(f)
				print("fogleak1_check: INFO made shared for b3 and b4: %s" % f.node_id)
				break
	var shared := _field("jungle_shared", -1, [])
	# Without a shared field b3 could not be asked and this row is its only guard: that fails here, never skips.
	if own == null or shared == null or hud.board == null or not hud.board.visible:
		_check(false, "setup: no board, or no unseen fields")
		return
	var seen := await _see_place(own.global_position)
	_ore(own, 0.8)
	await _ticks(26)
	await _unsee()
	_ore(own, 0.3)
	await _ticks(14)
	var line: Array = []
	var got := _board_ore(own, line)
	_check(seen and absi(got - 80) <= 1, "b1 our own field out of sight: ore as last seen, 80 (%d: %s)" % [got, line[0]])
	if dir != "":
		# The field's line must be on the picture: scroll the list to it.
		await hud.board.show_card("node:" + own.node_id)
	await _save("c_b1")
	seen = await _see_place(own.global_position)
	line = []
	got = _board_ore(own, line)
	_check(seen and absi(got - 30) <= 1, "b2 the same field seen: live, 30 (%d: %s)" % [got, line[0]])
	await _unsee()
	seen = await _see_place(shared.global_position)
	_ore(shared, 0.7)
	await _ticks(26)
	await _unsee()
	var slot := shared.free_slot()
	var turret: Turret = world.spawn_turret(foe, shared, slot, "pd", true) if slot >= 0 else null
	_ore(shared, 0.3)
	await _ticks(26)
	line = []
	got = _board_ore(shared, line)
	var words: String = line[0]
	_check(seen and turret != null and absi(got - 70) <= 1 and "ENEMY" in words and "turrets 1/" in words, "b3 a shared field out of sight with a new enemy turret: holder and count live, ore as last seen, 70 (%d: %s)" % [got, words])
	Game.fog_off = true
	line = []
	got = _board_ore(shared, line)
	Game.fog_off = false
	_check(absi(got - 30) <= 1, "b4 No fog: live, 30 (%d: %s)" % [got, line[0]])
	if turret != null:
		world.combat.kill_silently(turret)
	await _ticks(14)
	if made != null:
		SharedSite.put_back(made, was_made)


## m1: what the screen asks of the memory writes nothing the match reads.
func _match_case() -> void:
	var enemy := _new_ship(foe)
	await _ticks(14)
	get_tree().paused = true
	var hauls: Array = []
	for n: ResourceNode in world.nodes:
		var h: Dictionary = n.get("_hauls")
		hauls.append(h.duplicate(true))
		h.clear()
	var before := _match_state()
	var m := StructureMemory.of(world)
	m.look_around(0)
	m.look_around(1)
	hud.board._refresh()
	if enemy != null:
		_lookup(enemy)
	var after := _match_state()
	for i in world.nodes.size():
		var h: Dictionary = world.nodes[i].get("_hauls")
		h.clear()
		h.merge(hauls[i])
	get_tree().paused = false
	var same: Array = []
	for i in before.size():
		same.append(before[i] == after[i])
	_check(enemy != null and before == after, "m1 the memory, the board and the brackets' place write no haul, ore, mask, order or goal (%s)" % str(same))


# --- the wing's brackets ------------------------------------------------------------

## Give the wing an attack on `u` with the match standing still, draw the marks and say where the brackets are
## (Vector2.INF: none). With `shot`, a picture with the camera over `over`.
func _bracket(lead: Squad, u: Unit, shot: String = "", over: Vector2 = Vector2.ZERO) -> Vector2:
	get_tree().paused = true
	var order: Dictionary = lead.order
	lead.order = {"kind": OrderKinds.ATTACK, "target": u.uid}
	if shot != "" and dir != "":
		await _camera(over, 9000.0)
	hud.wing_marks.queue_redraw()
	await _frames(3)
	var at: Vector2 = hud.wing_marks.shown_at
	if shot != "":
		await _save(shot)
	lead.order = order
	get_tree().paused = false
	return at


## A place as text: "none", or how far it is from `from`.
func _far(at: Vector2, from: Vector2) -> String:
	return "none" if at == Vector2.INF else "%.0f off" % at.distance_to(from)


## The wing's ships (without the leader's).
func _wing_ships(lead: Squad) -> Array[Ship]:
	var out: Array[Ship] = []
	for rec: Squad in Squads.wing_records(world, lead.wing_id):
		var crew := Squads.crew_of(world, rec)
		if crew == null:
			continue
		var s: Variant = crew.ship
		if s != null and is_instance_valid(s) and (s as Ship).alive and s != world.human.ship:
			out.append(s as Ship)
	return out


## Stand the scout at `from` until the viewer's team sees `u`, and give the minimap time to note it.
func _show(u: Unit, from: Vector2) -> bool:
	_put(scout, from)
	await _ticks(30)
	return u.visible_to(vt)


## w0 to w10: the brackets of an attack target.
func _brackets_cases() -> void:
	for i in 600:
		if world.human.ship != null and is_instance_valid(world.human.ship):
			break
		await _ticks(1)
	var lead := Squads.lead_record(world, world.human.team, world.human.slot)
	var me: Ship = world.human.ship
	if lead == null or me == null or _wing_ships(lead).is_empty():
		_check(false, "setup: no leader or no wing")
		return
	if hud.hangar != null:
		hud.hangar.visible = false
	var toward := (world.mothership(foe).global_position - home).normalized()
	var aside := toward.orthogonal()
	var spot := Vector2.INF
	var centre := Vector2(MapLayout.W, MapLayout.H) * 0.5
	for k: float in [0.0, 2000.0, -2000.0, 4000.0, -4000.0, 6000.0, -6000.0]:
		var p := centre + aside * k
		var dark := true
		for q: Vector2 in [p, p + toward * 4000.0, p + aside * 3500.0, p - toward * 2800.0]:
			dark = dark and not world.vision.is_visible(vt, q)
		if dark:
			spot = p
			break
	var enemy := _new_ship(foe)
	var second := _new_ship(foe)
	if spot == Vector2.INF or enemy == null or second == null:
		_check(false, "setup: no quiet place or no enemy ships")
		return
	var a := spot
	var b := a + toward * 4000.0
	var c := a + aside * 3500.0
	var look := a - toward * LOOK_FROM
	var controllers := {}
	for s in _wing_ships(lead):
		controllers[s] = s.controller
		s.controller = null
	me.hull_max = 1.0e9
	me.hull = 1.0e9
	var park := func() -> void:
		_put(me, home)
		for s: Ship in controllers:
			if is_instance_valid(s):
				_put(s, home)
	park.call()
	_put(enemy, a)
	_put(second, c)
	var seen := await _show(enemy, look)
	park.call()
	var noted: bool = hud.minimap.is_visible_in_tree() and hud.minimap.last_seen.count() > 0
	_reached("w0", "a quiet place, the enemy scout seen there: %s, in the minimap's memory: %s" % [seen, noted])
	var at := await _bracket(lead, enemy)
	_check(seen and noted and at.distance_to(a) < 50.0, "w0 seen: on the ship (%s from A)" % _far(at, a))
	await _unsee()
	_put(enemy, b)
	await _ticks(20)
	park.call()
	at = await _bracket(lead, enemy, "b_w1", (a + b) * 0.5)
	_check(not enemy.visible_to(vt) and at.distance_to(a) < 50.0, "w1 unseen and moved 4,000: where it was last seen (%s from A)" % _far(at, a))
	at = await _bracket(lead, second)
	_check(not second.visible_to(vt) and at == Vector2.INF, "w2 a ship never seen: no brackets (%s from it)" % _far(at, second.global_position))
	_put(enemy, a)
	seen = await _show(enemy, look)
	if hud.hangar != null:
		hud.hangar.visible = true
	await _ticks(6)
	var hidden: bool = not hud.minimap.is_visible_in_tree()
	_put(scout, home)
	var until := world.tick_count + 540
	while world.tick_count < until:
		await get_tree().process_frame
		_no_minions()
		park.call()
		hidden = hidden and not hud.minimap.is_visible_in_tree()
	at = await _bracket(lead, enemy)
	_check(seen and hidden and not enemy.visible_to(vt) and at == Vector2.INF, "w3 9 s after sight was lost, the minimap hidden all that time (%s): no brackets (%s from A)" % [hidden, _far(at, a)])
	# w7: seen and lost with the minimap hidden all the time, so the memory has to be fed without it.
	_put(enemy, a)
	seen = await _show(enemy, look)
	hidden = not hud.minimap.is_visible_in_tree()
	await _unsee()
	_put(enemy, b)
	await _ticks(20)
	park.call()
	hidden = hidden and not hud.minimap.is_visible_in_tree()
	at = await _bracket(lead, enemy)
	_check(seen and hidden and not enemy.visible_to(vt) and at.distance_to(a) < 50.0, "w7 seen and lost with the minimap hidden (%s): where it was last seen (%s from A)" % [hidden, _far(at, a)])
	if hud.hangar != null:
		hud.hangar.visible = false
	var minion: Minion = world.spawn_minion(foe, "fighter", "mid", c + aside * 200.0)
	get_tree().paused = true
	var unseen := minion != null and not minion.visible_to(vt)
	at = await _bracket(lead, minion) if minion != null else Vector2.ZERO
	_check(unseen and at == Vector2.INF, "w4 an enemy minion out of sight: no brackets (%s from it)" % _far(at, c + aside * 200.0))
	_put(enemy, b)
	Game.fog_off = true
	at = await _bracket(lead, enemy)
	Game.fog_off = false
	_check(at.distance_to(b) < 50.0, "w5 No fog: on the ship (%s from it)" % _far(at, b))
	await _mothership_cases(lead, aside)
	await _order_case(lead, me, enemy, controllers, a, toward, look)


## w8 to w10: the brackets of the enemy mothership. What the team knows of it and its sight mask are set by hand, just
## before each mark is drawn with the match standing still, and put back at the end.
func _mothership_cases(lead: Squad, aside: Vector2) -> void:
	var ms := world.mothership(foe)
	var ts: TeamState = world.teams[vt]
	var kept: Array = [ts.ems_at, ts.ems_rot, ts.ems_t, ts.ems_lost, ms.visible_mask]
	var live := ms.global_position
	var known := live + aside * 3000.0
	ts.ems_at = known
	ts.ems_t = world.time
	ts.ems_lost = false
	ms.visible_mask &= ~(1 << vt)
	var at := await _bracket(lead, ms)
	_check(at.distance_to(known) < 50.0, "w8 an unseen enemy mothership: where the team knows it (%s from there, %s from the live place)" % [_far(at, known), _far(at, live)])
	ts.ems_at = known
	ts.ems_lost = true
	ms.visible_mask &= ~(1 << vt)
	at = await _bracket(lead, ms)
	_check(at == Vector2.INF, "w9 the enemy mothership lost: no brackets (%s from the live place)" % _far(at, live))
	ts.ems_lost = false
	ms.visible_mask |= 1 << vt
	at = await _bracket(lead, ms)
	_check(at.distance_to(live) < 50.0, "w10 the enemy mothership in sight: on the ship (%s from it)" % _far(at, live))
	ts.ems_at = kept[0]
	ts.ems_rot = kept[1]
	ts.ems_t = kept[2]
	ts.ems_lost = kept[3]
	ms.visible_mask = kept[4]


## w6: the match runs; the order is the game's own, and it lapses by the game's rule.
func _order_case(lead: Squad, me: Ship, enemy: Ship, controllers: Dictionary, a: Vector2, toward: Vector2, look: Vector2) -> void:
	for s: Ship in controllers:
		if is_instance_valid(s):
			s.controller = controllers[s]
	var lead_at := a - toward * 2800.0
	var hold := func() -> void:
		_put(me, lead_at)
		for s: Ship in controllers:
			if is_instance_valid(s):
				_put(s, home)
	hold.call()
	_put(enemy, a)
	var seen := await _show(enemy, look)
	hold.call()
	var made := SquadOrders.gesture(world, world.human, "attack", 0, enemy.global_position)
	var order: Dictionary = made.get("order", {})
	if not order.is_empty():
		world.orders.submit(order)
	for i in 4:
		await _ticks(1)
		hold.call()
	var ordered := str(lead.order.get("kind", "")) == OrderKinds.ATTACK and int(lead.order.get("target", 0)) == enemy.uid
	_reached("w6", "the game's attack order stands: %s; the leader %.0f from the target" % [ordered, me.global_position.distance_to(enemy.global_position)])
	_put(scout, home)
	# The target moves only once the team's sight has lost it: moved in the same tick, the next look could still have it
	# at the new place.
	var left := world.tick_count
	while enemy.visible_to(vt) and world.tick_count < left + 120:
		await get_tree().process_frame
		_no_minions()
		hold.call()
	var lost := not enemy.visible_to(vt)
	_put(enemy, a + toward * 300.0)
	var from := world.tick_count
	var at2 := Vector2.ZERO
	while world.tick_count < from + 240:
		await get_tree().process_frame
		_no_minions()
		hold.call()
		if world.tick_count <= from + 120:
			at2 = hud.wing_marks.shown_at
	await _frames(3)
	var at4: Vector2 = hud.wing_marks.shown_at
	_check(seen and ordered and lost and at2.distance_to(a) < 50.0 and at4 == Vector2.INF, "w6 the order runs on: at 2 s where it was last seen (%s from A), at 4 s none (%s); sight lost before the move: %s" % [_far(at2, a), _far(at4, a), lost])
