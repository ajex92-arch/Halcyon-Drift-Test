class_name MovePlaces
extends RefCounted
## WHAT THIS IS: the places of a person's one Move to two or more squadrons (the rule variant "move_group"): each
## squadron gets its own point round the clicked one, spaced by the width and the depth of the shapes they fly, instead of
## all of them the one point.
##
## HOW IT WORKS: static functions that read the world and write nothing (but the counters checks read). preview() answers
## what each squadron's order entry gets. Three points are kept apart: the click (the order's target), a squadron's base
## (the point it would get without the rule: the click, or SquadOrders.free_point() for a click in a rock) and its place
## (what its entry gets). The places are a table of rows five wide across the way the squadrons come (the middle of each
## row first, then one either side), the next row behind; the first place is the base of the squadron with the largest
## ships, or, for a click in a rock with "move_free" "way", the free place with that squadron's shortest way
## (SquadOrders.way_pick()). A place is left
## out when a squadron could not stand there: a ship of its shape off the map, in a rock, on a mothership or on a
## structure the team knows of, a rock on the line from the first place, or off the lane for a bigger ship. The free
## points and these tests are done once for each hull, size and shape in one asking. With fewer places than squadrons the
## rearmost take their base. The squadrons furthest forward take the front row, and in each row the sides are kept, so
## that the roads do not cross. The same click again keeps each squadron's offset and its facing: "again" is read from
## the order the new one comes after (for a waiting order the last one waiting, else the standing one; in a pause as the
## orders given so far will leave them, see note()). The places are chosen once, when the order is carried out: nothing
## later moves them. Every squadron of the group is given the group's direction as its heading (the order's "face", read
## by SquadronThink), so that the shapes reach the way the table was spaced for: from the middle of the squadrons at the
## order to the click, for a waiting order from the click before to this one. Fighters park facing it; corvettes and
## Destroyers never come to rest after a Move, so they show none.
##
## WHO USES IT: SquadOrders (the taking of a Move), and the previews through OrderFeedback.group_places(), which keeps an
## answer for one tick: the pause's lines (CommandOverlayDraw), the minimap's queued points and Gather fleet's first press
## (OrderLines); tests/group_move_check.gd checks it from outside.

## The rule variant that turns it on.
const SWITCH := "move_group"
## Free room (world units) between the outer ships of two neighbouring places.
const GAP := 150.0
## A click nearer than this to the squadrons' middle gives no direction: the way from the mothership is taken.
const NEAR_CLICK := 100.0
## A click this near the standing Move's click is the same click again.
const SAME_CLICK := 150.0
## The sideways steps of a row, in places.
const COLUMNS: Array[int] = [0, 1, -1, 2, -2]
## How many places past the number of squadrons the table is walked.
const EXTRA := 20

## How many free points were searched for and how many places were tested for a squadron, counted for the check
## (tests/group_move_check.gd sets them to zero and reads them); the rule reads neither.
static var base_searches := 0
static var place_tests := 0


## What the entries of one Move of squadrons `ids` of `team` to the point `click` get, by squadron id: {"kind" (a Move),
## "target" (its place, or its base), "click", "space" (Vector2 of the step across and the step back), "face" (degrees:
## the group's direction, its heading there), and "off" (place minus the first place) for a squadron that got a
## place}. `mass` is true for a mass order, `queued` for one that waits behind the standing order; `prior` holds, by
## squadron id, the orders the squadron will have when the orders given before this one and not carried out yet are
## (the previews in a pause, see note()). The caller says that a person gave the order. {} when the rule does not act:
## the switch off, a computer's team, or fewer than two squadrons taking part.
static func preview(w: World, team: int, ids: Array, click: Variant, mass: bool = false, queued: bool = false, prior: Dictionary = {}) -> Dictionary:
	var out := {}
	if Game.variant(SWITCH) != "on" or not SquadronThink.person_rules(w, team):
		return out
	var recs: Array[Squad] = []
	for sid in ids:
		var rec: Squad = w.squads.get(int(sid))
		if rec == null or rec.team != team or not SquadOrders.is_bought(rec) or (mass and SquadOrders.mass_skips(rec, OrderKinds.MOVE)):
			continue
		if not recs.has(rec):
			recs.append(rec)
	if recs.size() < 2:
		return out
	var at := Order.point(SquadronThink.point_of(click))
	var space := _space(recs)
	# Where each squadron sets out from: its middle now, or, for a waiting order, the place of the Move before it. The
	# group's direction is from the middle of those (for a waiting order: of the clicked points) to the click.
	var mids := {}
	var mean := Vector2.ZERO
	var ms := w.mothership(team)
	var home: Vector2 = ms.global_position if ms != null and is_instance_valid(ms) else Vector2(w.map.mothership_pos[team])
	var before := {}  # squadron id -> the order the new one comes after
	for rec in recs:
		before[rec.id] = _before(rec, prior, queued)
		var leg := _leg(before[rec.id]) if queued else PackedVector2Array()
		mids[rec.id] = leg[0] if not leg.is_empty() else _middle(w, rec, home)
		mean += leg[1] if not leg.is_empty() else mids[rec.id]
	mean /= float(recs.size())
	var ahead := Vector2(at) - mean
	if ahead.length() < NEAR_CLICK:
		ahead = Vector2(at) - home
	ahead = Vector2.RIGHT if ahead.is_zero_approx() else ahead.normalized()
	# The first place is the base of the squadron with the largest ships (the lowest id on a tie).
	var lead: Squad = recs[0]
	for rec in recs:
		if _radius(rec) > _radius(lead) or (_radius(rec) == _radius(lead) and rec.id < lead.id):
			lead = rec
	# What depends only on the hull, the size and the shape is asked once for each: the free points and the place tests.
	var kinds := _kinds(recs)
	var bases := {}
	var fan := SquadOrders.RockFan.new()
	var origin := _base(w, lead, at, bases, fan)
	# With "move_free" "way" the first place of a click in a rock is picked once, by the way of the lead squadron
	# (SquadOrders.way_pick()); every other base stays the nearest free place of its kind, with no search.
	if origin != at and SquadOrders.way_rules(w, team):
		var spots := SquadOrders.way_spots(w, at, origin, lead.hull_id, lead.max_members, lead.formation, fan)
		var left: Array[int] = [SquadronRules.WAY_SEARCHES]
		origin = Order.point(SquadronThink.point_of(SquadOrders.way_pick(w, lead, spots, queued, prior, left)))
	var solids := _solids(w, team)
	var offs := {}  # squadron id -> its offset from the first place
	var faced := ahead  # the way the group faces: with kept offsets the way they were chosen for
	for rec in recs:
		var old: Dictionary = before[rec.id]
		var kept := _kept(old, at, space)
		if kept == Vector2.INF:
			offs.clear()
			break
		offs[rec.id] = Vector2i(kept)
		if kept == Vector2.ZERO and old.has("face"):
			faced = Vector2.from_angle(deg_to_rad(float(old["face"])))
	if not offs.is_empty() and not _still_good(w, team, kinds, origin, faced, offs, solids):
		offs.clear()
	if offs.is_empty():
		faced = ahead
		offs = _choose(w, team, recs, kinds, origin, ahead, space, mids, solids)
	for rec in recs:
		var entry := {"kind": OrderKinds.MOVE, "target": _base(w, rec, at, bases), "click": at, "space": space, "face": rad_to_deg(faced.angle())}
		if offs.has(rec.id):
			entry["target"] = origin + (offs[rec.id] as Vector2i)
			entry["off"] = offs[rec.id]
		out[rec.id] = entry
	return out


## For the previews in a pause, which look at the orders one after another: note in `prior` (by squadron id) the orders
## each squadron of `o`, not carried out yet, will have after it: {"order": the standing one, "list": the waiting ones};
## `group` is preview()'s answer for it, {} if none. They are changed by the rules of SquadOrders' carrying out: a plain,
## Shift or Ctrl order goes where it would, a dot taken off leaves the list, a stance, a formation, a Merge or a goal in
## a list mode changes no order.
static func note(w: World, prior: Dictionary, o: Dictionary, group: Dictionary) -> void:
	var kind := str(o.get("kind", ""))
	var settings: Dictionary = o.get("settings", {})
	var mode := str(o.get("mode", "replace"))
	var goal := kind == OrderKinds.DEFEND or kind == OrderKinds.ESCORT or kind == OrderKinds.PUSH_LANE
	if kind == OrderKinds.SET_STANCE or kind == OrderKinds.SET_FORMATION or kind == OrderKinds.MERGE or (goal and mode != "replace"):
		return
	for sid in o.get("subjects", []):
		var rec: Squad = w.squads.get(int(sid))
		if rec == null or (int(settings.get("mass", 0)) == 1 and SquadOrders.mass_skips(rec, kind)):
			continue
		# A record of its own that only carries the orders, so that SquadOrders' own list rules work on it.
		var then := _then(rec, prior)
		var ghost := Squad.new()
		ghost.order = then["order"]
		ghost.order_list = (then["list"] as Array).duplicate(true)
		var entry: Dictionary = group.get(rec.id, {"kind": kind, "target": o.get("target")})
		if goal:
			ghost.order = {}
			ghost.order_list = []
		elif kind == OrderKinds.RETREAT and int(settings.get("cancel", 0)) == 1:
			# A Move noted before it has taken the Retreat's place: the cancel will be refused, and that Move stays.
			if str(ghost.order.get("kind", "")) == OrderKinds.RETREAT:
				ghost.order = {}
		elif kind == OrderKinds.STOP and settings.has("entry"):
			# A dot still on the screen can be gone from the noted list: the resume refuses that Stop.
			if int(settings["entry"]) <= ghost.order_list.size():
				SquadOrders._remove_entry(ghost, int(settings["entry"]), 0)
		elif kind == OrderKinds.STOP:
			ghost.order = entry
			ghost.order_list = []
		else:
			SquadOrders._place_order(ghost, entry, mode)
		prior[rec.id] = {"order": ghost.order, "list": ghost.order_list}


## The orders `rec` has when an order given now lands: its own, or as the orders noted in `prior` leave them.
static func _then(rec: Squad, prior: Dictionary) -> Dictionary:
	return prior.get(rec.id, {"order": rec.order, "list": rec.order_list})


## The order a new one for `rec` comes after: for one that waits (`queued`) the last one waiting, else the standing one.
static func _before(rec: Squad, prior: Dictionary, queued: bool) -> Dictionary:
	var then := _then(rec, prior)
	var list: Array = then["list"]
	return list.back() if queued and not list.is_empty() else then["order"]


## A new choice: the first places of the table that are free, one for each squadron, and who takes which. Returns squadron
## id -> offset from `origin`, for those that got one.
static func _choose(w: World, team: int, recs: Array[Squad], kinds: Array[Squad], origin: Vector2i, ahead: Vector2, space: Vector2, mids: Dictionary, solids: Array[Unit]) -> Dictionary:
	var side := ahead.orthogonal()
	var n := recs.size()
	var places: Array[Vector2i] = [Vector2i.ZERO]
	var rows: Array[int] = [0]
	for k in range(1, n + EXTRA + 1):
		if places.size() >= n:
			break
		@warning_ignore("integer_division")
		var row := k / COLUMNS.size()
		var q := Order.point(Vector2(origin) + side * (space.x * float(COLUMNS[k % COLUMNS.size()])) - ahead * (space.y * float(row)))
		if _free(w, team, kinds, origin, q, ahead, solids):
			places.append(q - origin)
			rows.append(row)
	# Foremost first (the lower id on a tie), cut to the sizes of the rows taken.
	var queue: Array[Squad] = recs.duplicate()
	queue.sort_custom(func(a: Squad, b: Squad) -> bool:
		var da: float = (mids[a.id] as Vector2).dot(ahead)
		var db: float = (mids[b.id] as Vector2).dot(ahead)
		return a.id < b.id if is_equal_approx(da, db) else da > db)
	var offs := {}
	var i := 0
	while i < places.size() and i < queue.size():
		var j := i
		while j < places.size() and rows[j] == rows[i]:
			j += 1
		var there := places.slice(i, j)
		var who := queue.slice(i, j)
		there.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return Vector2(a).dot(side) > Vector2(b).dot(side))
		who.sort_custom(func(a: Squad, b: Squad) -> bool:
			var da: float = (mids[a.id] as Vector2).dot(side)
			var db: float = (mids[b.id] as Vector2).dot(side)
			return a.id < b.id if is_equal_approx(da, db) else da > db)
		for k in who.size():
			offs[(who[k] as Squad).id] = there[k]
		i = j
	return offs


## Where a squadron sets out from for an order that waits behind `o`: [the point of that Move, its clicked point]. Empty
## when `o` is no Move to a point (the squadron then counts from where it is).
static func _leg(o: Dictionary) -> PackedVector2Array:
	var t: Variant = o.get("target")
	if str(o.get("kind", "")) != OrderKinds.MOVE or not (t is Vector2 or t is Vector2i):
		return PackedVector2Array()
	return PackedVector2Array([Vector2(t), Vector2(o.get("click", t))])


## The offset the order `o` holds, if it is a Move whose click is near `click`, with the same spacing; else
## Vector2.INF.
static func _kept(o: Dictionary, click: Vector2i, space: Vector2) -> Vector2:
	if str(o.get("kind", "")) != OrderKinds.MOVE or not o.has("off") or not o.has("click") or not o.has("space"):
		return Vector2.INF
	if Vector2(o["click"]).distance_to(Vector2(click)) > SAME_CLICK or not (o["space"] as Vector2).is_equal_approx(space):
		return Vector2.INF
	return Vector2(o["off"])


## May the kept offsets `offs` be used again round `origin`: all different, one of them zero, and each place still free.
static func _still_good(w: World, team: int, kinds: Array[Squad], origin: Vector2i, ahead: Vector2, offs: Dictionary, solids: Array[Unit]) -> bool:
	var seen := {}
	for off: Vector2i in offs.values():
		seen[off] = true
	if seen.size() != offs.size() or not seen.has(Vector2i.ZERO):
		return false
	for off: Vector2i in offs.values():
		if off != Vector2i.ZERO and not _free(w, team, kinds, origin, origin + off, ahead, solids):
			return false
	return true


## The step across and the step back between two places, from the slots of every squadron of `recs`: across, the chosen
## shapes' width, twice the largest radius and GAP; back, how far the chosen or the jungle shape reaches behind, twice
## the radius and GAP. A parked ship stands at a slot of its shape, the first ship too (SquadronThink.slot_from()), so a
## one-ship squadron's slot counts. One step for the whole order: two small squadrons beside a big one stand as far apart
## as the big one needs.
static func _space(recs: Array[Squad]) -> Vector2:
	var lo := INF
	var hi := -INF
	var back := 0.0
	var radius := 0.0
	for rec in recs:
		var r := _radius(rec)
		var s := SquadEngine.spacing(r)
		radius = maxf(radius, r)
		for k in rec.max_members:
			var off := SquadEngine.slot_offset(rec.formation, k, s)
			lo = minf(lo, off.y)
			hi = maxf(hi, off.y)
			back = maxf(back, maxf(-off.x, -SquadEngine.slot_offset(Formations.JUNGLE, k, s).x))
	return Vector2(hi - lo + 2.0 * radius + GAP, back + 2.0 * radius + GAP)


## The radius of one ship of `rec`.
static func _radius(rec: Squad) -> float:
	return float(Ships.get_def(rec.hull_id)["radius"])


## The middle of `rec`'s ships outside the mothership (`home` with none).
static func _middle(w: World, rec: Squad, home: Vector2) -> Vector2:
	var ships := SquadronThink.live_ships(w, rec)
	if ships.is_empty():
		return home
	var sum := Vector2.ZERO
	for s: Ship in ships:
		sum += s.global_position
	return sum / float(ships.size())


## What the free point and the place tests of `rec` depend on: its hull, its size and its shape.
static func _kind(rec: Squad) -> Array:
	return [rec.hull_id, rec.max_members, rec.formation]


## One squadron of each hull, size and shape of `recs`.
static func _kinds(recs: Array[Squad]) -> Array[Squad]:
	var seen := {}
	var out: Array[Squad] = []
	for rec in recs:
		if not seen.has(_kind(rec)):
			seen[_kind(rec)] = true
			out.append(rec)
	return out


## Where `rec` would go without the rule: the click, or its free point for a click in a rock (kept in `bases` by kind).
## `fan`, when given, gets the rocks fetched round the click (SquadOrders.free_point()).
static func _base(w: World, rec: Squad, click: Vector2i, bases: Dictionary, fan: SquadOrders.RockFan = null) -> Vector2i:
	if not SquadronThink.move_rules(w, rec.team):
		return click
	var key := _kind(rec)
	if not bases.has(key):
		base_searches += 1
		bases[key] = Order.point(SquadronThink.point_of(SquadOrders.free_point(w, click, rec.hull_id, rec.max_members, rec.formation, fan)))
	return bases[key]


## The structures a place keeps off: every turret, post, bay, ward and extractor that is `team`'s own or that it sees.
## The world's list of units is read, not the hash of units, which is rebuilt after the orders of a tick have run.
static func _solids(w: World, team: int) -> Array[Unit]:
	var out: Array[Unit] = []
	for u: Unit in w.units:
		if u.alive and (u.kind == Unit.K_TURRET or u.kind == Unit.K_POST or u.kind == Unit.K_BAY or u.kind == Unit.K_WARD or u.kind == Unit.K_EXTRACTOR) \
				and (u.team == team or u.visible_to(team)):
			out.append(u)
	return out


## May a squadron of each of `kinds` stand at `q`, facing `ahead`, coming from the first place `origin`? The point and
## every ship's own place in the shape are tried.
static func _free(w: World, team: int, kinds: Array[Squad], origin: Vector2i, q: Vector2i, ahead: Vector2, solids: Array[Unit]) -> bool:
	var p := Vector2(q)
	for rec in kinds:
		place_tests += 1
		var def := Ships.get_def(rec.hull_id)
		var radius := float(def["radius"])
		var need := radius + SquadronRules.ROCK_PAD
		if not _room(w, team, p, need, solids) or not w.asteroids.segment_hit(Vector2(origin), p, need).is_empty():
			return false
		var shape := SquadEngine.effective_formation(rec.formation, SquadEngine.in_jungle(w, p))
		for k in rec.max_members:
			var slot := p + SquadEngine.frame_to_world(ahead.angle(), SquadEngine.slot_offset(shape, k, SquadEngine.spacing(radius)))
			if not _room(w, team, slot, need, solids):
				return false
		if int(def["size"]) > Rules.SIZE_SMALL and not JungleBigFeature.new_map_levels() \
				and w.map.in_open_lane(Vector2(origin)) and not w.map.in_open_lane(p):
			return false
	return true


## Is there room at `p` for a ship that needs `need` round it: inside the map, in no rock, on no mothership (the enemy's
## only where the team knows it, never where it is hidden) and on none of the structures `solids`?
static func _room(w: World, team: int, p: Vector2, need: float, solids: Array[Unit]) -> bool:
	if not Rect2(Vector2.ZERO, Vector2(MapLayout.W, MapLayout.H)).grow(-need).has_point(p) or w.asteroids.blocked(p, need):
		return false
	var own := w.mothership(team)
	if own != null and is_instance_valid(own) and own.hull_dist(p) <= need:
		return false
	var enemy := w.mothership(Rules.enemy_of(team))
	if enemy != null and is_instance_valid(enemy) and (w.teams[team] as TeamState).known_ems_hull_dist(p) <= need:
		return false
	for u in solids:
		if p.distance_to(u.global_position) < u.radius + need:
			return false
	return true
