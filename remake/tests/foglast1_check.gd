extends Node
## WHAT THIS IS: the check that the fog shows the enemy's turrets, defense posts and repair bays as they were last seen, not
## as they are now, and that a rock's edge has its true width.
##
## HOW IT WORKS: waves are frozen and a scout of the viewer's team without a driver is stood beside a thing until the team sees
## it, then taken home. The thing is then changed (or killed with no news line, or with it) and the check asks what the screen
## shows: the painter's last look (UnitVisual.shown_look, or the memory's picture, StructureMemory.picture()), the minimap's
## marks and squares, the node's slot circles and the top bar's counts. It reaches the memory by name, so a build without it
## answers from the live units. Each case prints REACHED lines with what the match did (the team saw the thing and then lost
## sight of it), then PASS or FAIL lines that start with "foglast1_check", then "foglast1_check: N failures (M checks)".
## Cases c1 to c4, c6, c7, c9 and c12 are the change; c5, c8, c10, c11, c13 and c14 are guards; r1 is the rocks.
## The command view's marks and words: p1 the push preview and the Full assault preview's end with a turret rebuilt unseen,
## then seen, and with a post gone unseen, then seen, and told back; p2 the goal ring and the wing's brackets on a bay moved
## unseen and on one never seen; p3 the drone box's words with a turret built unseen at an enemy field; p4 (a guard) the
## squadrons' orders, goals and anchors around those redraws; p5 a repair drone's line to a ship that is not seen; c15 the
## place of a bounty's diamond (variant orders:on).
## In the pilot's seat only p2's brackets run (the wing's marks need a pilot).
##
## HOW TO RUN IT ("godot" is the Godot console program, started from the folder that holds remake/):
##   godot --headless --path remake --fixed-fps 60 -- --auto --role=admiral --bot=input --force-hud --no-pilots --no-jungle --no-admiral-ai --seed=7 --test=foglast1_check
##   godot --headless --path remake --fixed-fps 60 -- --auto --role=pilot --force-hud --test-wing --no-pilots --no-jungle --no-admiral-ai --seed=7 --test=foglast1_check
## Pictures need a window (PITFALLS: windowed runs): the same line with --position 30000,30000 --disable-vsync --audio-driver Dummy
## before "--" and --shots=<folder> at the end.
##
## WHO USES IT: main.gd loads it for --test=foglast1_check; run_checks has a row for it.

const MEMORY_PATH := "res://scripts/ui/structure_memory.gd"
## How far from a thing the scout stands to look at it (its sight is 3000, a turret's reach 1500).
const LOOK_FROM := 2200.0
## How far the bay is moved unseen.
const BAY_MOVE := 4000.0
## The width (world units) of the pictures that show a bay's old and new place.
const FRAME_W := 12000.0

## The running match and its HUD.
var world: World
var hud: Hud
## True once the check has started (it runs once).
var started := false
## How many checks failed and how many were made.
var failures := 0
var checks := 0
## The folder the pictures go into (--shots), or "" for none.
var dir := ""
## Pictures saved so far.
var pictures := 0
## The memory script, or null on a build without it.
var memory: Script = null
## The viewer's team and the enemy's.
var vt := 0
var foe := 1
## Our looking scout and where it waits.
var scout: Ship
var home := Vector2.ZERO


## main.gd calls this once, right after the World is built.
func setup(w: World) -> void:
	world = w
	process_mode = Node.PROCESS_MODE_ALWAYS
	if Game.opt("shots") != null and DisplayServer.get_name() != "headless":
		dir = str(Game.opt("shots"))
		DirAccess.make_dir_recursive_absolute(dir)


## Quit after 300 s of real time; start once the match is on.
func _process(_dt: float) -> void:
	if world == null:
		return
	if Time.get_ticks_msec() > 300000:
		print("FAIL foglast1_check: timeout")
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
		print("PASS foglast1_check: %s | %s" % [what.get_slice(" (", 0), what])
	else:
		failures += 1
		print("FAIL foglast1_check: %s" % what)


## What the match did to reach a case.
func _reached(case: String, what: String) -> void:
	print("REACHED %s: %s" % [case, what])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## Wait until the match has run `n` more ticks, then two frames (the pictures).
func _ticks(n: int) -> void:
	var until := world.tick_count + n
	while world.tick_count < until:
		await get_tree().process_frame
	await _frames(2)


## Put the camera over `p` (a view about 3,200 units wide), so the pictures there are drawn.
func _camera(p: Vector2, width: float = 3200.0) -> void:
	var z := get_viewport().get_visible_rect().size.x / width
	world.camera.free = true
	world.camera.set_process(false)
	world.camera.look_at_point(p)
	world.camera.global_position = p
	world.camera.target_zoom = z
	world.camera.zoom = Vector2(z, z)
	await _frames(3)


## The middle of the map.
func _centre() -> Vector2:
	return Vector2(MapLayout.W, MapLayout.H) * 0.5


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


func _put_scout(p: Vector2) -> void:
	scout.global_position = p
	scout.velocity = Vector2.ZERO


## Stand the scout beside unit `u` until the viewer's team sees it. False when no place around it gave sight.
func _see(u: Unit) -> bool:
	for a in 12:
		_put_scout(u.global_position + Vector2.from_angle(TAU * float(a) / 12.0) * LOOK_FROM)
		await _ticks(26)
		if u.visible_to(vt):
			return true
	return false


## Stand the scout where it lights the place `p` (and no nearer than it must). `clear` is a place it must not see.
func _see_place(p: Vector2, clear: Vector2 = Vector2.INF) -> bool:
	for a in 12:
		var at := p + Vector2.from_angle(TAU * float(a) / 12.0) * LOOK_FROM
		if clear != Vector2.INF and at.distance_to(clear) < 4000.0:
			continue
		_put_scout(at)
		await _ticks(26)
		if world.vision.is_visible(vt, p) and (clear == Vector2.INF or not world.vision.is_visible(vt, clear)):
			return true
	return false


## The scout goes home: the team sees nothing of the enemy's.
func _unsee() -> void:
	_put_scout(home)
	await _ticks(30)


func _unit(uid: int) -> Unit:
	var v: Variant = world.by_uid.get(uid)
	if v == null or not is_instance_valid(v) or not (v as Unit).alive:
		return null
	return v as Unit


func _script_call(method: String, args: Array) -> Variant:
	return memory.callv(method, args)


## The record the memory keeps of `uid` for the viewer's team? (A build without the memory keeps none.)
func _has_record(uid: int) -> bool:
	return memory != null and bool(_script_call("has_record", [world, vt, uid]))


## What the screen shows of the structure `uid` now, as {pos, hull, angle, line}, or {} when nothing is drawn of it: the
## painter's last look for a unit drawn live, else the memory's picture.
func _shown(uid: int) -> Dictionary:
	var u := _unit(uid)
	if u != null and u.visible:
		var v: Node = u.get_node("Visual")
		if "shown_look" in v and not (v.get("shown_look") as Dictionary).is_empty():
			return _norm(v.get("shown_look"))
		return _norm_unit(u)
	if memory == null:
		return {}
	var look: Dictionary = _script_call("picture", [world, uid])
	return {} if look.is_empty() else _norm(look)


func _norm(look: Dictionary) -> Dictionary:
	var angle := 0.0
	for g: Variant in look["guns"]:
		if g is WeaponMount:
			if (g as WeaponMount).mount_type != WeaponMount.FIXED:
				angle = (g as WeaponMount).world_angle()
				break
		else:
			angle = float(g["angle"])
			break
	return {"pos": look["pos"], "hull": float(look["hull"]), "angle": angle, "line": (look["target"] as Vector2) != Vector2.INF}


func _norm_unit(u: Unit) -> Dictionary:
	var out := {"pos": u.global_position, "hull": u.hull_frac(), "angle": 0.0, "line": false}
	if u is Turret:
		var t := u as Turret
		out["angle"] = t.mounts[0].world_angle()
		out["line"] = t.is_built() and t.target != null and is_instance_valid(t.target) and t.target.alive
	return out


func _hull_shown(uid: int) -> float:
	return float(_shown(uid).get("hull", -1.0))


## Where the minimap marks the structure `uid`, or Vector2.INF for no mark.
func _mark(uid: int) -> Vector2:
	var mm: Object = hud.minimap
	if "structure_marks" in mm:
		return (mm.get("structure_marks") as Dictionary).get(uid, Vector2.INF)
	var u := _unit(uid)
	if u != null and (FogOff.is_on() or u.visible_to(vt) or (u.seen_mask & (1 << vt)) != 0):
		return u.global_position
	return Vector2.INF


## The turret squares the minimap draws under node `n`.
func _squares(n: ResourceNode) -> int:
	var mm: Object = hud.minimap
	if "node_squares" in mm:
		return int((mm.get("node_squares") as Dictionary).get(n.node_id, -1))
	return maxi(n.turret_count(0), n.turret_count(1))


## Is slot `i` of node `n` drawn as empty (the faint circle)?
func _open(n: ResourceNode, i: int) -> bool:
	if n.drawn.has("open"):
		return (n.drawn["open"] as Array).has(i)
	var t: Variant = n.slots[i]
	return t == null or not is_instance_valid(t) or not t.alive


## The top bar's count of the enemy's turrets and posts, as the viewer's team.
func _turret_count() -> int:
	var lanes: Dictionary = hud.top_bar._count_turrets(world, foe, vt)
	return int(lanes["top"]) + int(lanes["mid"]) + int(lanes["bot"])


func _post_count() -> int:
	return hud.top_bar._count_posts(world, foe, vt)


func _enemy_turret(kind: String, lane: String) -> Turret:
	for t: Turret in world.turrets:
		if t.alive and t.team == foe and t.node != null and t.node.node_kind == kind and t.node.lane == lane:
			return t
	return null


func _enemy_post(lane: String) -> DefensePost:
	for p: DefensePost in world.posts:
		if p.alive and p.team == foe and p.lane == lane:
			return p
	return null


## A bay of the enemy's, standing anchored at `at`.
func _bay(at: Vector2) -> RepairBay:
	var b := world.spawn_bay(foe, at)
	b.global_position = at
	b.anchor = at
	b.path = PackedVector2Array()
	b.state = "anchored"
	return b


# --- the run ------------------------------------------------------------------------

func _run() -> void:
	world.minion_director.next_wave = INF
	vt = world.viewer_team
	foe = Rules.enemy_of(vt)
	hud = get_tree().root.find_child("Hud", true, false) as Hud
	if ResourceLoader.exists(MEMORY_PATH):
		memory = load(MEMORY_PATH) as Script
	print("foglast1_check: memory %s" % ("present" if memory != null else "not in this build"))
	if vt < 0 or FogOff.is_on() or hud == null:
		_check(false, "setup: a viewer with the fog on and the HUD")
		_finish()
		return
	home = world.mothership(vt).global_position + Vector2(0.0, 900.0)
	scout = _new_ship(vt)
	if scout == null:
		_check(false, "setup: a scout to look with")
		_finish()
		return
	_put_scout(home)
	await _ticks(30)
	if world.human_role == "pilot":
		await _brackets_case()
		_finish()
		return
	await _rocks()
	await _turret_cases()
	await _built_cases()
	await _post_case()
	await _feed_case()
	await _bay_cases()
	await _drone_case()
	await _viewer_case()
	await _preview_case()
	await _box_case()
	await _redraw_case()
	_finish()


func _finish() -> void:
	print("foglast1_check: %d failures (%d checks)" % [failures, checks])
	get_tree().quit()


## r1: the first rock of a chunk's lists: how far its clear border and its solid part lie from the outline.
func _rocks() -> void:
	var field := world.asteroids
	for c: Node in field.get_children():
		var chunk := c as AsteroidFieldChunk
		if chunk == null:
			continue
		var steps := chunk.drawing({})
		if steps.is_empty() or (steps[0] as Dictionary).has("rock"):
			continue
		var i := -1
		for m in chunk.members:
			if field.alive[m] != 0:
				i = m
				break
		var at: PackedVector2Array = steps[0]["at"]
		var poly: PackedVector2Array = field.outline[i]
		var n := poly.size()
		var corner := field.pos[i] + poly[0]
		var normal := (poly[1] - poly[0]).normalized().orthogonal()
		var clear := absf((at[n] - corner).dot(normal))
		var solid := absf((at[n + 1] - corner).dot(normal))
		_reached("r1", "rock %d of a chunk, %d corners" % [i, n])
		_check(absf(clear - 2.66) < 0.02, "r1 the rock edge is clear 2.66 from the outline (%.2f)" % clear)
		_check(absf(solid - 1.42) < 0.02, "r1 the rock edge is solid 1.42 from the outline (%.2f)" % solid)
		await _shot("d1_rocks", corner, 500.0)
		return
	_check(false, "r1 setup: a chunk with a rock list")


## c1 to c5: one lane turret seen, changed unseen, killed with no line, then looked at.
func _turret_cases() -> void:
	var t := _enemy_turret("inner", "mid")
	var decoy := _new_ship(foe)
	if t == null or decoy == null:
		_check(false, "c1 setup: the enemy's mid inner turret and a ship for it to aim at")
		return
	var uid := t.uid
	var node := t.node
	var slot := t.slot
	var rest := t.rotation
	var aimed := rest + 1.0
	decoy.global_position = t.global_position + Vector2.from_angle(aimed) * 2000.0
	t.think_t = 1.0e9
	t.target = decoy
	t.hull = t.hull_max * 0.7
	await _ticks(90)
	var saw := await _see(t)
	await _camera(t.global_position)
	# The head aims from its own place on the tower, so the angle it settles at is a little off the decoy's 1.0.
	var seen_off := angle_difference(rest, t.mounts[0].world_angle())
	_reached("c1-c3", "seen %s, gun %.2f rad off rest, hull %.2f, aiming at a ship" % [saw, seen_off, t.hull_frac()])
	await _shot("a1_seen", t.global_position)
	await _unsee()
	var lost := not t.visible_to(vt)
	t.hull = t.hull_max * 0.4
	t.target = null
	await _ticks(90)
	await _camera(t.global_position)
	_reached("c1-c3", "switched to unseen %s, then hull %.2f and gun %.2f rad off rest, no target" % [lost, t.hull_frac(), angle_difference(rest, t.mounts[0].world_angle())])
	await _shot("a2_unseen_changed", t.global_position)
	var s := _shown(uid)
	_check(absf(_hull_shown(uid) - 0.7) < 0.005, "c1 the turret is shown at the hull last seen, 0.70 (%.2f)" % _hull_shown(uid))
	var off := angle_difference(rest, float(s.get("angle", rest)))
	_check(absf(seen_off) > 0.5 and absf(off - seen_off) < 0.05, "c2 its gun is shown where it was last seen (%.2f rad off rest, now %.2f)" % [seen_off, off])
	_check(bool(s.get("line", false)), "c3 the line to the ship it aimed at stays")
	# c4: it falls with no line.
	var turrets := _turret_count()
	var squares := _squares(node)
	var open := _open(node, slot)
	_reached("c4", "before the fall: count %d, squares %d, slot open %s" % [turrets, squares, open])
	world.combat.kill_silently(t)
	await _ticks(30)
	await _camera(node.global_position)
	_reached("c4", "the turret is gone from the match: %s" % (_unit(uid) == null))
	_check(absf(_hull_shown(uid) - 0.7) < 0.005, "c4 fallen with no line it stands as last seen (%.2f)" % _hull_shown(uid))
	_check(_turret_count() == turrets, "c4 the top bar's count as before (%d, now %d)" % [turrets, _turret_count()])
	_check(_squares(node) == squares, "c4 the minimap's squares as before, %d (%d)" % [squares, _squares(node)])
	_check(_open(node, slot) == open and not open, "c4 the slot as before, taken (open %s)" % _open(node, slot))
	_check(_mark(uid) != Vector2.INF, "c4 the minimap still marks it")
	# c5: the scout looks there.
	var looked := await _see_place(node.slot_pos[slot])
	await _camera(node.global_position)
	_reached("c5", "the place is lit %s" % looked)
	_check(_shown(uid).is_empty() and _mark(uid) == Vector2.INF, "c5 seen place: the turret is gone from the picture and the minimap")
	_check(_turret_count() == turrets - 1, "c5 and from the count (%d)" % _turret_count())
	_check(_squares(node) == 0 and _open(node, slot), "c5 and from the node: squares %d, slot open %s" % [_squares(node), _open(node, slot)])
	await _unsee()


## c6 and c11: a turret built unseen in a free slot of an enemy field, then sighted.
func _built_cases() -> void:
	var node: ResourceNode = null
	for n: ResourceNode in world.nodes:
		if n.node_kind == "jungle_team" and n.side == foe and n.turret_count(foe) == 0:
			node = n
			break
	if node == null:
		_check(false, "c6 setup: an enemy field with no turret")
		return
	await _camera(node.global_position)
	await _ticks(30)
	var squares := _squares(node)
	var open := _open(node, 0)
	var turrets := _turret_count()
	var lit := world.vision.is_visible(vt, node.slot_pos[0])
	var t := world.spawn_turret(foe, node, 0, "pd", true)
	await _ticks(30)
	await _camera(node.global_position)
	_reached("c6", "built in %s while its place is lit %s, seen %s" % [node.node_id, lit, t.visible_to(vt)])
	_check(_shown(t.uid).is_empty(), "c6 a turret built unseen is not drawn")
	_check(_squares(node) == squares and squares == 0, "c6 the minimap's squares unchanged, %d (%d)" % [squares, _squares(node)])
	_check(_open(node, 0) == open and open, "c6 the slot circle unchanged, open (%s)" % _open(node, 0))
	_check(_turret_count() == turrets, "c6 the top bar's count unchanged (%d, now %d)" % [turrets, _turret_count()])
	# c11: sighted by a reveal though its place is not lit.
	t.revealed_until = world.visibility.ticks + 100000
	await _ticks(30)
	await _camera(node.global_position)
	_reached("c11", "seen %s with its place lit %s" % [t.visible_to(vt), world.vision.is_visible(vt, node.slot_pos[0])])
	_check(not _shown(t.uid).is_empty() and t.visible, "c11 a turret sighted by a reveal is drawn live")
	_check(_squares(node) == 1 and not _open(node, 0), "c11 and takes its slot: squares %d, open %s" % [_squares(node), _open(node, 0)])
	t.revealed_until = -1
	await _ticks(30)


## c7: a defense post seen at 0.70, then 0.40.
func _post_case() -> void:
	var p := _enemy_post("mid")
	if p == null:
		_check(false, "c7 setup: the enemy's mid post")
		return
	p.hull = p.hull_max * 0.7
	var saw := await _see(p)
	await _camera(p.global_position)
	await _shot("a3_post_seen", p.global_position)
	await _unsee()
	var lost := not p.visible_to(vt)
	p.hull = p.hull_max * 0.4
	await _ticks(30)
	await _camera(p.global_position)
	_reached("c7", "seen %s at 0.70, switched to unseen %s, now %.2f" % [saw, lost, p.hull_frac()])
	_check(absf(_hull_shown(p.uid) - 0.7) < 0.005, "c7 the post is shown at the hull last seen, 0.70 (%.2f)" % _hull_shown(p.uid))


## c8: a turret, a post and a bay fall with their feed lines.
func _feed_case() -> void:
	var t := _enemy_turret("inner", "top")
	var p := _enemy_post("top")
	var spot := _enemy_turret("inner", "bot")
	if t == null or p == null or spot == null:
		_check(false, "c8 setup: the enemy's top turret and post")
		return
	var b := _bay(spot.global_position + Vector2(0.0, 900.0).rotated(spot.rotation))
	await _ticks(30)
	var all: Array[Unit] = [t, p, b]
	var seen := 0
	for u: Unit in all:
		if await _see(u):
			seen += 1
		await _unsee()
	var turrets := _turret_count()
	var posts := _post_count()
	var lost := 0
	for u: Unit in all:
		if not u.visible_to(vt):
			lost += 1
	var kept := 0
	for u: Unit in all:
		if _has_record(u.uid):
			kept += 1
	_reached("c8", "seen then unseen %d and %d of 3, records %d, count %d turrets %d posts, marks %s %s %s" % [seen, lost, kept, turrets, posts, _mark(t.uid) != Vector2.INF, _mark(p.uid) != Vector2.INF, _mark(b.uid) != Vector2.INF])
	# (With the memory there is something for the kill to drop; a build without it keeps no record.)
	if memory != null:
		_check(kept == 3, "c8 before the kill a record of each is kept (%d of 3)" % kept)
	# (The turret is freed by the kill below: its place is kept here.)
	var at := t.global_position
	await _camera(at)
	await _shot("b1_before_fall", at)
	var uids := [t.uid, p.uid, b.uid]
	var lines := hud.feed.get_child_count()
	for u: Unit in all:
		world.combat.kill(u, DamageInfo.new())
	var records := 0
	for uid: int in uids:
		if _has_record(uid):
			records += 1
	_reached("c8", "the feed has %d new lines" % (hud.feed.get_child_count() - lines))
	_check(records == 0, "c8 that tick no record is left (%d)" % records)
	await _ticks(20)
	await _camera(at)
	await _shot("b2_after_fall", at)
	var pictures_left := 0
	var marks := 0
	for uid: int in uids:
		if not _shown(uid).is_empty():
			pictures_left += 1
		if _mark(uid) != Vector2.INF:
			marks += 1
	_check(pictures_left == 0, "c8 no picture is left (%d)" % pictures_left)
	_check(marks == 0, "c8 no minimap mark is left (%d)" % marks)
	_check(_turret_count() == turrets - 1 and _post_count() == posts - 1, "c8 the counts drop (%d and %d turrets, %d and %d posts)" % [turrets, _turret_count(), posts, _post_count()])


## c9 and c10: a bay moved unseen, then its old place looked at.
func _bay_cases() -> void:
	var spot := _enemy_turret("outer", "bot")
	if spot == null:
		_check(false, "c9 setup: a place for a bay")
		return
	var from := spot.global_position + Vector2(0.0, 900.0).rotated(spot.rotation)
	var b := _bay(from)
	await _ticks(30)
	var saw := await _see(b)
	await _camera(from)
	await _shot("c1_bay_seen", from)
	var seen_ring := _ring_on(b)
	# c15: a bounty's diamond on the bay, as the orders:on variant marks it.
	var gold := _gold_mark(b, from)
	var seen_gold := _mark_place(gold)
	world.command.marks.erase(gold)
	await _unsee()
	var lost := not b.visible_to(vt)
	var at := world.time
	var to := from + (_centre() - from).normalized() * BAY_MOVE
	b.global_position = to
	b.anchor = to
	await _ticks(30)
	await _camera(from)
	_reached("c9", "seen %s, switched to unseen %s, moved %.0f" % [saw, lost, b.global_position.distance_to(from)])
	await _shot("c2_bay_moved", from)
	_check((_shown(b.uid).get("pos", Vector2.INF) as Vector2).distance_to(from) < 10.0, "c9 the bay's picture stays at the old place")
	_check(_mark(b.uid).distance_to(from) < 10.0, "c9 and so does its minimap mark")
	# p2: the ring of a goal on that bay (a goal the orders do not give on an enemy: it is set by hand).
	var ring := _ring_on(b)
	_reached("p2", "bay moved unseen %s, goal ring %.0f from where it was seen" % [lost and not b.visible_to(vt), ring.distance_to(from)])
	_check(seen_ring.distance_to(from) < 10.0, "p2 control: the goal ring is on a bay that is seen")
	_check(ring.distance_to(from) < 10.0, "p2 the goal ring stays where the bay was last seen (%.0f from it)" % ring.distance_to(from))
	var other := _bay(from + Vector2(0.0, 1200.0).rotated(spot.rotation))
	await _ticks(30)
	_reached("p2", "a second bay never seen %s" % (not other.visible_to(vt) and not _has_record(other.uid)))
	_check(_ring_on(other) == Vector2.INF, "p2 no goal ring on a bay never seen")
	# (The marks are drawn for a few frames, the map's and the minimap's, then taken away.)
	gold = _gold_mark(b, from)
	var blind := _gold_mark(other, other.global_position)
	await _camera(from)
	var kept := _mark_place(gold)
	var none := _mark_place(blind)
	world.command.marks.erase(gold)
	world.command.marks.erase(blind)
	_reached("c15", "bay seen %s, bounty diamond %.0f from where it was seen" % [saw, kept.distance_to(from)])
	_check(seen_gold.distance_to(from) < 10.0, "c15 control: the diamond is on a bay that is seen")
	_check(kept.distance_to(from) < 10.0, "c15 the diamond stays where the bay was last seen (%.0f from it)" % kept.distance_to(from))
	_check(none == Vector2.INF, "c15 no diamond on a bay never seen")
	world.combat.kill_silently(other)
	await _shot_lines("e1_goal_ring", {"kind": OrderKinds.DEFEND, "target_kind": "unit", "target": b.uid}, _framing(from), FRAME_W)
	# c10: the old place is looked at, 8 s after the sighting.
	while world.time < at + TeamState.LOST_AFTER_S + 1.0:
		await get_tree().process_frame
	var looked := await _see_place(from, to)
	await _ticks(30)
	await _camera(from)
	_reached("c10", "old place lit %s, bay seen %s, %.1f s after the sighting" % [looked, b.visible_to(vt), world.time - at])
	_check((_shown(b.uid).get("pos", Vector2.INF) as Vector2).distance_to(from) > 1000.0, "c10 the picture at the old place is gone")
	_check(_mark(b.uid).distance_to(from) > 1000.0, "c10 and so is the mark there")
	await _unsee()


## c12: a repair drone in sight heals a turret that is not.
func _drone_case() -> void:
	var t := _enemy_turret("outer", "mid")
	if t == null:
		_check(false, "c12 setup: a turret to heal")
		return
	var at := home + Vector2(0.0, 300.0)
	# (The bay stands beside the drone, in our scout's sight: it is the control below.)
	var bay := _bay(at + Vector2(400.0, 0.0))
	var d := world.spawn_repair_drone(bay, foe, at, RepairDrone.MODE_BAY)
	# (An enemy ship at its own mothership, out of our sight.)
	var ship := _new_ship(foe)
	# Our own guns are close: the two stay alive for the case.
	for u: Unit in [bay, d]:
		u.hull_max = 1.0e9
		u.hull = 1.0e9
	await _ticks(20)
	await _camera(at)
	# The match stands still while the drawing is read: a tick would set "healing" anew.
	get_tree().paused = true
	d.global_position = at
	# (The control: the line to its bay, which we see, is drawn, so the drawing is being read.)
	var control := await _heal_line(d, bay)
	var line := await _heal_line(d, t)
	_reached("c12", "drone seen %s and drawn %s, bay seen %s, turret seen %s" % [d.visible_to(vt), d.visible, bay.visible_to(vt), t.visible_to(vt)])
	_check(control, "c12 control: the line to a bay that is seen is drawn")
	_check(not line, "c12 no healing line to a turret that is not seen")
	if ship == null:
		_check(false, "p5 setup: an enemy ship")
	else:
		var far := await _heal_line(d, ship)
		_reached("p5", "enemy ship %.0f away, seen %s" % [ship.global_position.distance_to(d.global_position), ship.visible_to(vt)])
		_check(not far and not ship.visible_to(vt), "p5 no healing line to a ship that is not seen")
		# (The control: the same ship brought beside the drone, where we see it.)
		get_tree().paused = false
		ship.global_position = at + Vector2(-400.0, 0.0)
		ship.velocity = Vector2.ZERO
		await _ticks(26)
		get_tree().paused = true
		d.global_position = at
		var near := await _heal_line(d, ship)
		_check(near and ship.visible_to(vt), "p5 control: the line to a ship that is seen is drawn")
	get_tree().paused = false


## Have repair drone `d` heal `u`, draw it, and say whether the drawing holds a healing line.
func _heal_line(d: RepairDrone, u: Unit) -> bool:
	var v := d.get_node("Visual") as CanvasItem
	d.target = u
	d.healing = true
	v.queue_redraw()
	for i in 3:
		await get_tree().process_frame
	if "drawn_heal" in v:
		return bool(v.get("drawn_heal"))
	return d.healing and d.target == u and d.visible


## c13: the viewer changes side, to none and back, and No fog.
func _viewer_case() -> void:
	var t := _enemy_turret("outer", "top")
	if t == null:
		_check(false, "c13 setup: a turret")
		return
	t.hull = t.hull_max * 0.7
	var saw := await _see(t)
	await _unsee()
	t.hull = t.hull_max * 0.4
	await _ticks(30)
	await _camera(t.global_position)
	var before := _hull_shown(t.uid)
	_reached("c13", "seen %s, unseen %s, shown %.2f before, now %.2f" % [saw, not t.visible_to(vt), before, t.hull_frac()])
	var human := vt
	for other: int in [foe, -1]:
		world.viewer_team = other
		await _ticks(30)
		await _camera(t.global_position)
		var got := _hull_shown(t.uid) if t.visible else -1.0
		_check(absf(got - 0.4) < 0.005, "c13 viewer %d sees it live, 0.40 (%.2f)" % [other, got])
	world.viewer_team = human
	await _ticks(30)
	await _camera(t.global_position)
	# (The hull last seen with the memory; a build without it shows the same as before the switches.)
	var want := 0.7 if memory != null else before
	_check(absf(_hull_shown(t.uid) - want) < 0.005, "c13 back: the team's own picture, %.2f (%.2f)" % [want, _hull_shown(t.uid)])
	Game.fog_off = true
	await _ticks(30)
	await _camera(t.global_position)
	var live := _hull_shown(t.uid) if t.visible else -1.0
	_check(absf(live - 0.4) < 0.005, "c13 with No fog it is live, 0.40 (%.2f)" % live)
	Game.fog_off = false
	await _ticks(30)


## With --shots: the scout's squadron is given `goal`, its lines show, and the picture is taken over `p`.
func _shot_lines(name: String, goal: Dictionary, p: Vector2, width: float) -> void:
	var box: Node = get_tree().root.find_child("DroneBox", true, false)
	var ov: CommandOverlay = box.get("overlay") if box != null else null
	var rec := _scout_squad()
	if dir == "" or ov == null or rec == null:
		return
	rec.goal = goal
	ov.sel_squads.assign([rec.id])
	OrderLines.note_append(ov)
	ov.queue_redraw()
	await _shot(name, p, width)
	rec.goal = {}
	ov.sel_squads.clear()


## Where the camera stands for a FRAME_W picture that shows `p` right of and below the middle, clear of the panels, with room
## up and to the left for the place the bay moved to.
func _framing(p: Vector2) -> Vector2:
	return p - Vector2(0.125, 0.055) * FRAME_W


## The squadron the scout is in, or null.
func _scout_squad() -> Squad:
	for r: Squad in world.squads.values():
		if r.team == vt and r.member_uids.has(scout.uid):
			return r
	return null


## Where the order lines draw the ring of a goal on unit `u` (Vector2.INF: none).
func _ring_on(u: Unit) -> Vector2:
	var rec := Squad.new()
	rec.team = vt
	rec.goal = {"kind": OrderKinds.DEFEND, "target_kind": "unit", "target": u.uid}
	return OrderLines.goal_point(world, rec)


## A bounty's diamond on `u`, shown to both teams, as AdmiralOrdersFeature marks one.
func _gold_mark(u: Unit, p: Vector2) -> Dictionary:
	return CommandOrders.add_mark(world, {"pos": p, "unit": u, "r": u.radius + 120.0, "col": Color.GOLD, "until": world.time + 600.0,
		"teams": [0, 1], "kind": "gold"})


## Where the screen draws the order mark `m` (a build before the change asks the mark alone).
func _mark_place(m: Dictionary) -> Vector2:
	var s := load("res://scripts/features/command_orders.gd") as Script
	for f: Dictionary in s.get_script_method_list():
		if f["name"] == "mark_pos" and (f["args"] as Array).size() == 2:
			return s.callv("mark_pos", [world, m])
	return s.callv("mark_pos", [m])


## Stand the match still with minion `m` at `at` (two ticks first, so that sight is read with the scout where it is).
func _hold(m: Minion, at: Vector2) -> void:
	m.global_position = at
	await _ticks(2)
	get_tree().paused = true
	m.global_position = at


## Where an armed Full assault draws the end of the scout's squadron's line, the match standing still (the scout stands at
## `at` while it is drawn, so its nearest lane is the one there). A build that does not record the ends draws them where
## lane_point() says.
func _assault_end(at: Vector2) -> Vector2:
	var box: Node = get_tree().root.find_child("DroneBox", true, false)
	var ov: CommandOverlay = box.get("overlay") if box != null else null
	var rec := _scout_squad()
	if ov == null or rec == null:
		return Vector2.INF
	var was := scout.global_position
	_put_scout(at)
	ov.set_meta(RtsSquadOrders.META_ARMED, {"which": "assault", "ms": Time.get_ticks_msec(), "said": ""})
	ov.queue_redraw()
	await _frames(3)
	var end := Vector2.INF
	if ov.has_meta("mass_ends"):
		end = (ov.get_meta("mass_ends") as Dictionary).get(rec.id, Vector2.INF)
		ov.remove_meta("mass_ends")
	elif memory == null:
		end = OrderLines.lane_point(world, vt, OrderKinds.PUSH_LANE, RtsSquadOrders.nearest_lane(world, rec))
	ov.remove_meta(RtsSquadOrders.META_ARMED)
	_put_scout(was)
	return end


## p1: what is rebuilt or gone out of sight does not move the push preview or the Full assault preview's end; once it is
## seen, or the news feed tells of it, both are the squadrons' own point.
func _preview_case() -> void:
	# The enemy's turret on the middle lane nearest our end.
	var front: Turret = null
	var best := INF
	for t: Turret in world.turrets:
		if t.alive and t.team == foe and t.node != null and t.node.lane == "mid" and MapLayout.is_lane_site_kind(t.node.node_kind):
			var along := GoalPoints.along(vt, "mid", t.global_position)
			if along < best:
				best = along
				front = t
	if front == null:
		_check(false, "p1 setup: an enemy turret on the middle lane")
		return
	var node := front.node
	var slot := front.slot
	# It falls with its news line.
	world.combat.kill(front, DamageInfo.new())
	await _unsee()
	for m: Minion in world.minions.duplicate():
		if m.alive and m.team == vt and m.lane == "mid":
			world.combat.kill_silently(m)
	# Our minion stands out of that turret's reach and the push point, ahead of it, inside.
	var at := Util.polyline_at(GoalPoints.lane_line(vt, "mid"), best - SquadronRules.TURRET_REACH - 300.0)
	var minion := world.spawn_minion(vt, "fighter", "mid", at)
	# (It stays alive under the enemy's guns while the scout looks.)
	minion.hull_max = 1.0e9
	minion.hull = 1.0e9
	await _hold(minion, at)
	var push := {"kind": OrderKinds.PUSH_LANE, "target_kind": "lane", "target": "mid"}
	var shown_before := OrderLines.lane_point(world, vt, OrderKinds.PUSH_LANE, "mid")
	var live_before := GoalPoints.push_point(world, vt, "mid")
	var end_before := await _assault_end(at)
	await _shot_lines("e2_push_before", push, shown_before, 4000.0)
	var built := world.spawn_turret(foe, node, slot, "pd", true)
	var shown := OrderLines.lane_point(world, vt, OrderKinds.PUSH_LANE, "mid")
	var live := GoalPoints.push_point(world, vt, "mid")
	var end := await _assault_end(at)
	_reached("p1", "a turret rebuilt at %s, seen %s, live push point moved %.0f" % [node.node_id, built.visible_to(vt), live.distance_to(live_before)])
	_check(live.distance_to(live_before) > 100.0 and not built.visible_to(vt), "p1 control: the squadrons' own push point moves (%.0f)" % live.distance_to(live_before))
	_check(shown.distance_to(shown_before) < 10.0, "p1 the preview point stays (%.0f)" % shown.distance_to(shown_before))
	_check(end_before.distance_to(live_before) < 10.0, "p1 control: the assault preview's end is drawn, at the push point (%.0f from it)" % end_before.distance_to(live_before))
	_check(end.distance_to(end_before) < 10.0, "p1 the assault preview's end stays (%.0f)" % end.distance_to(end_before))
	await _shot_lines("e3_push_rebuilt", push, shown_before, 4000.0)
	# The scout looks at the rebuilt turret and goes home: the previews keep what it saw.
	get_tree().paused = false
	built.hull_max = 1.0e9
	built.hull = 1.0e9
	var saw := await _see(built)
	await _unsee()
	await _hold(minion, at)
	shown = OrderLines.lane_point(world, vt, OrderKinds.PUSH_LANE, "mid")
	live = GoalPoints.push_point(world, vt, "mid")
	end = await _assault_end(at)
	_reached("p1", "the rebuilt turret seen %s, then unseen %s" % [saw, not built.visible_to(vt)])
	_check(saw and shown.distance_to(live) < 10.0 and live.distance_to(live_before) > 100.0, "p1 once the rebuilt turret is seen, the preview is the live point (%.0f from it)" % shown.distance_to(live))
	_check(end.distance_to(live) < 10.0, "p1 and so is the assault preview's end (%.0f from it)" % end.distance_to(live))
	get_tree().paused = false
	world.combat.kill(built, DamageInfo.new())
	await _preview_post_case(minion, push)
	world.combat.kill_silently(minion)
	get_tree().paused = false
	await _ticks(2)


## p1 with the enemy's middle post: gone out of sight, then seen; rebuilt out of sight, then told back by the news feed.
func _preview_post_case(minion: Minion, push: Dictionary) -> void:
	var post := _enemy_post("mid")
	if post == null:
		_check(false, "p1 setup: the enemy's mid post")
		return
	var site := post.site
	# The lane's turrets fall with their lines first, so that the post alone holds the point.
	for t: Turret in world.turrets.duplicate():
		if t.alive and t.team == foe and t.node != null and t.node.lane == "mid" and MapLayout.is_lane_site_kind(t.node.node_kind):
			world.combat.kill(t, DamageInfo.new())
	var at := Util.polyline_at(GoalPoints.lane_line(vt, "mid"), GoalPoints.along(vt, "mid", site.pos) - SquadronRules.TURRET_REACH - 300.0)
	await _hold(minion, at)
	var shown_before := OrderLines.lane_point(world, vt, OrderKinds.PUSH_LANE, "mid")
	var live_before := GoalPoints.push_point(world, vt, "mid")
	var unseen := not post.visible_to(vt) and not world.vision.is_visible(vt, site.pos)
	_check(unseen and shown_before.distance_to(live_before) < 10.0, "p1 post control: the preview holds at the live point (%.0f from it)" % shown_before.distance_to(live_before))
	# Gone with no line in the news.
	world.combat.kill_silently(post)
	var shown := OrderLines.lane_point(world, vt, OrderKinds.PUSH_LANE, "mid")
	var live := GoalPoints.push_point(world, vt, "mid")
	_reached("p1", "the post gone unseen %s, live push point moved %.0f" % [unseen, live.distance_to(live_before)])
	_check(live.distance_to(live_before) > 100.0, "p1 post control: the squadrons' own push point moves (%.0f)" % live.distance_to(live_before))
	_check(shown.distance_to(shown_before) < 10.0, "p1 a post gone out of sight: the preview stays (%.0f)" % shown.distance_to(shown_before))
	get_tree().paused = false
	var lit := await _see_place(site.pos)
	await _unsee()
	await _hold(minion, at)
	shown = OrderLines.lane_point(world, vt, OrderKinds.PUSH_LANE, "mid")
	live = GoalPoints.push_point(world, vt, "mid")
	_reached("p1", "the post's place looked at %s" % lit)
	_check(lit and shown.distance_to(live) < 10.0 and live.distance_to(live_before) > 100.0, "p1 once the post's place is seen, the preview is the live point (%.0f from it)" % shown.distance_to(live))
	# A post that falls with its line, then is rebuilt: the feed tells everybody when it is back.
	get_tree().paused = false
	world.combat.kill(world.defense_posts.rebuild(foe, "mid"), DamageInfo.new())
	var again := world.defense_posts.rebuild(foe, "mid")
	await _hold(minion, at)
	var building := OrderLines.lane_point(world, vt, OrderKinds.PUSH_LANE, "mid")
	live = GoalPoints.push_point(world, vt, "mid")
	_check(building.distance_to(live) < 10.0, "p1 post control: while it is being rebuilt the preview is the live point (%.0f from it)" % building.distance_to(live))
	get_tree().paused = false
	again.build_left = 0.0
	await _ticks(2)
	await _hold(minion, at)
	shown = OrderLines.lane_point(world, vt, OrderKinds.PUSH_LANE, "mid")
	live = GoalPoints.push_point(world, vt, "mid")
	var hidden := not again.visible_to(vt) and not world.vision.is_visible(vt, site.pos)
	_reached("p1", "the post finished unseen %s, live push point moved %.0f" % [hidden, live.distance_to(building)])
	_check(hidden and live.distance_to(building) > 100.0 and shown.distance_to(live) < 10.0, "p1 a post the feed calls back is in the preview (%.0f from the live point)" % shown.distance_to(live))
	_check(_shown(again.uid).is_empty() and _mark(again.uid) == Vector2.INF, "p1 and nothing of it is drawn before it is seen")
	await _shot_lines("e6_post_back", push, shown, 4000.0)


## p3: a turret built out of sight at an enemy field does not change the drone box's words.
func _box_case() -> void:
	var box: Node = get_tree().root.find_child("DroneBox", true, false)
	var field: ResourceNode = null
	for n: ResourceNode in world.nodes:
		if n.node_kind == "jungle_team" and n.side == foe and n.turret_count(foe) == 0:
			field = n
			break
	if box == null or field == null:
		_check(false, "p3 setup: the drone box and an enemy field with no turret (box %s)" % (box != null))
		return
	var lit := await _see_place(field.global_position)
	await _unsee()
	var before := _box_words(box, field)
	var t := world.spawn_turret(foe, field, 0, "pd", true)
	await _ticks(30)
	var after := _box_words(box, field)
	var explored := world.vision.is_explored(vt, field.global_position)
	_reached("p3", "%s looked at %s, turret built there, seen %s, explored %s" % [field.node_id, lit, t.visible_to(vt), explored])
	_check(lit and explored, "p3 setup: the field was looked at and counts as explored")
	_check(not before and not after and not t.visible_to(vt), "p3 the box's words stay after a build out of sight")
	var ov: CommandOverlay = box.get("overlay")
	if dir != "" and ov != null:
		ov.drone_node = field.node_id
		await _shot("e4_drone_box", field.global_position, 4000.0)
		ov.drone_node = ""
	var saw := await _see(t)
	_check(saw and _box_words(box, field), "p3 control: the words come once the turret is seen")
	await _unsee()
	world.combat.kill_silently(t)


## Does the drone box warn of enemy turrets at `field`?
func _box_words(box: Node, field: ResourceNode) -> bool:
	return (box.call("_warnings", field, true) as PackedStringArray).has("Enemy turrets here")


## Every squadron's order, goal and anchor.
func _squad_state() -> int:
	var out := []
	for id: int in world.squads:
		var rec: Squad = world.squads[id]
		out.append([id, rec.order, rec.goal, rec.engine.get("anchor", Vector2.INF)])
	return hash(out)


## c14 and p4: forcing every picture anew, the command view's lines among them, changes nothing of the match.
func _redraw_case() -> void:
	var t := _enemy_turret("outer", "top")
	if t == null:
		_check(false, "c14 setup: a turret")
		return
	var box: Node = get_tree().root.find_child("DroneBox", true, false)
	var ov: CommandOverlay = box.get("overlay") if box != null else null
	var rec := _scout_squad()
	get_tree().paused = true
	if ov != null and rec != null:
		# A goal for the scout's squadron, its lines showing.
		rec.goal = {"kind": OrderKinds.PUSH_LANE, "target_kind": "lane", "target": "mid"}
		ov.sel_squads.assign([rec.id])
		OrderLines.note_append(ov)
	var orders := _squad_state()
	var before := [t.hull, t.visible_mask, t.seen_mask, t.mounts[0].world_angle(), _masks()]
	await _camera(t.global_position, 2000.0)
	for u: Unit in world.units:
		var v := u.get_node_or_null("Visual") as CanvasItem
		if v != null:
			v.queue_redraw()
	for n: ResourceNode in world.nodes:
		n.queue_redraw()
	hud.minimap.forget_still()
	hud.minimap.queue_redraw()
	hud.top_bar.refresh(world)
	if ov != null:
		ov.queue_redraw()
	await _frames(4)
	var after := [t.hull, t.visible_mask, t.seen_mask, t.mounts[0].world_angle(), _masks()]
	_reached("c14", "%d units redrawn" % world.units.size())
	_check(before == after, "c14 hull, masks and gun angle are the same around a redraw")
	_reached("p4", "squadron with a goal %s, its lines shown %s" % [rec != null, ov != null and OrderLines.shown(ov)])
	_check(ov != null and rec != null and _squad_state() == orders, "p4 orders, goals and anchors are the same around a redraw")
	if ov != null and rec != null:
		rec.goal = {}
		ov.sel_squads.clear()
	get_tree().paused = false


## p2 in the pilot's seat: the wing's brackets on an attacked bay.
func _brackets_case() -> void:
	var lead := Squads.lead_record(world, vt, world.human.slot)
	var spot := _enemy_turret("outer", "bot")
	var marks: Object = hud.wing_marks
	if lead == null or spot == null or marks == null:
		_check(false, "p2 setup: the pilot's wing and a place for a bay (wing %s)" % (lead != null))
		return
	var from := spot.global_position + Vector2(0.0, 900.0).rotated(spot.rotation)
	var b := _bay(from)
	await _ticks(30)
	var saw := await _see(b)
	var seen_at := await _bracket_at(lead, b)
	await _unsee()
	var lost := not b.visible_to(vt)
	var to := from + (_centre() - from).normalized() * BAY_MOVE
	b.global_position = to
	b.anchor = to
	await _ticks(30)
	await _camera(from)
	var at := await _bracket_at(lead, b, "e5_brackets", _framing(from))
	_reached("p2", "bay seen %s, switched to unseen %s, moved %.0f, brackets %.0f from where it was seen" % [saw, lost and not b.visible_to(vt), to.distance_to(from), at.distance_to(from)])
	_check(seen_at.distance_to(from) < 10.0, "p2 control: the brackets are on a bay that is seen")
	_check(at.distance_to(from) < 10.0, "p2 the brackets stay where the bay was last seen (%.0f from it)" % at.distance_to(from))
	var other := _bay(from + Vector2(0.0, 1200.0).rotated(spot.rotation))
	await _ticks(30)
	var unseen := not other.visible_to(vt) and not _has_record(other.uid)
	var none := await _bracket_at(lead, other)
	_reached("p2", "a second bay never seen %s" % unseen)
	_check(unseen and none == Vector2.INF, "p2 no brackets on a bay never seen")
	world.combat.kill_silently(other)


## Give the wing an attack on `u`, with the match standing still, draw the marks and say where the brackets are (Vector2.INF:
## none). A build without WingMarks.shown_at draws them on the unit. With --shots and a `shot` name, a picture over `over`.
func _bracket_at(lead: Squad, u: Unit, shot: String = "", over: Vector2 = Vector2.ZERO) -> Vector2:
	var marks: Object = hud.wing_marks
	get_tree().paused = true
	var order: Dictionary = lead.order
	lead.order = {"kind": OrderKinds.ATTACK, "target": u.uid}
	# (The marks take their size on the screen from the camera at the moment they are drawn.)
	if shot != "" and dir != "":
		await _camera(over, FRAME_W)
	marks.call("queue_redraw")
	await _frames(3)
	var at := CameraRig.pos(u)
	if "shown_at" in marks:
		at = marks.get("shown_at")
	if shot != "" and dir != "":
		# (The hangar opens over the map in the pilot's seat.)
		if hud.hangar != null:
			hud.hangar.visible = false
		await _shot(shot, over, FRAME_W)
	lead.order = order
	get_tree().paused = false
	return at


func _masks() -> int:
	var m := PackedInt32Array()
	for u: Unit in world.units:
		m.append(u.uid)
		m.append(u.visible_mask)
		m.append(u.seen_mask)
	return hash(m)


## With --shots: the window with the camera over `p`.
func _shot(name: String, p: Vector2, width: float = 3200.0) -> void:
	if dir == "":
		return
	await _camera(p, width)
	# (A case that holds the match still waits frames: no tick would come.)
	if get_tree().paused:
		await _frames(6)
	else:
		await _ticks(14)
	await RenderingServer.frame_post_draw
	pictures += 1
	var path := dir.path_join("foglast1_%02d_%s.png" % [pictures, name])
	get_viewport().get_texture().get_image().save_png(path)
	print("shot ", path)
