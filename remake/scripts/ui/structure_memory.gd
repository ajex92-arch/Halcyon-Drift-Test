class_name StructureMemory
extends RefCounted
## WHAT THIS IS: what each team last saw of the enemy's lane turrets, defense posts and repair bays, which turret slots of
## the enemy's own nodes it last saw taken and which of its posts stood, and how much ore each field had. While the team
## does not see such a thing, its screen shows this memory, never the live one. Display only: it writes no field of a unit, node, team or World, and no rule or computer player reads it.
## (The enemy mothership's ghost is UnitVisual's own, its brackets go where TeamState.known_ems() has it, and pilot ships
## have LastSeen.)
##
## HOW IT WORKS: one memory per match, kept on the World (of()), with a part for each viewing team.
##   - A record is taken once, at the switch: WorldVisibility.refresh(team) calls lost() when an enemy structure's "seen now"
##     switch goes off (not with --sim-only), so the record holds what was on the screen. A record is drawn by a Picture node
##     that holds no unit, in the units' layer, with the same paint functions as a live structure (UnitVisual). Only the team
##     on the screen (World.viewer_team) gets such nodes; the other team's records are kept without a picture.
##   - A structure built or rebuilt out of sight has no record, so nothing of it is drawn.
##   - A record goes: when the news feed tells of its fall (fallen()); when the structure is seen again, or another one is
##     seen on its slot or post site (sighted()); when a turret or post is gone and its place is seen; a bay's also when its
##     old place is seen without it, TeamState.LOST_AFTER_S after the record. An unseen unit is not asked whether it lives
##     before its place is seen.
##   - Node memory: for every node of the other team, one "taken" switch a slot, started from the map's layout (a lane site
##     starts with a turret) and read anew while the slot's place is lit or its turret is seen. Shared nodes stay live.
##     The other team's posts likewise: one "stands" switch a lane, read while the post site is lit or the post is seen, and
##     set again when the news feed tells that a post is back (post_back()); nothing of that post is drawn until it is seen.
##   - Ore memory: each sight update keeps each rock's share of every field the team sees (ResourceNode.seen_by()).
##   - The screen asks:slot_taken(), turrets_on(), holder_of() (a node), ore_seen() (its arcs), ore_left() (the Admiral
##     board), lane_foes() (the order previews), place_of() (goal ring), mark_place() (wing brackets), gone() (the top bar)
##     and unseen() (the minimap). With No fog on (FogOff), for a spectator and for a team's own units they all answer
##     from the live match.
##
## WHO USES IT: WorldVisibility (the records), HudFeed (the falls and the posts told back), UnitVisual (look_of()), the minimap, ResourceNode, the
## HUD top bar, the Admiral board's Build tab, OrderLines, WingMarks and DroneBox (reading), tests/det_hash.gd (the
## counters), tests/foglast1_check.gd and tests/fogleak1_check.gd.

## The World meta the memory is kept under.
const META := "structure_memory"

## The match remembered.
var world: World
## Per viewing team: uid -> the record (see look_of(); "guns" frozen, "at" the match time it was taken).
var _records: Array[Dictionary] = [{}, {}]
## Per viewing team: uid -> Picture (the node that draws the record), for the records taken while that team was on the screen.
var _pictures: Array[Dictionary] = [{}, {}]
## Per viewing team: node id -> Array[bool], the slots of the other team's own nodes it takes to be taken.
var _slots: Array[Dictionary] = [{}, {}]
## Per viewing team: lane id -> whether it takes the other team's post on that lane to stand.
var _posts: Array[Dictionary] = [{}, {}]
## Per viewing team: node id -> each rock's share of its ore when the team last saw the node (none: full).
var _ore: Array[Dictionary] = [{}, {}]
## How many records were taken, and how many a feed line dropped (printed by tests/det_hash.gd).
var taken := 0
var dropped_by_feed := 0


## A record drawn where its structure was last seen.
class Picture extends Node2D:
	## The match the record is of.
	var world: World
	## The team whose memory this is.
	var team := 0
	## See StructureMemory.look_of(); "guns" are frozen and "at" is the match time the record was taken.
	var record := {}
	## The record as last painted ({} before the first drawing).
	var drawn := {}
	## The zoom and the DrawParts switches of that drawing.
	var _zoom := 0.0
	var _version := -1

	## Godot calls this once the picture is among the units: it takes its place.
	func _ready() -> void:
		# A paused camera may zoom: the lines and words keep their size on the screen then too.
		process_mode = Node.PROCESS_MODE_ALWAYS
		global_position = record["pos"]
		visible = _shows()

	## Shown to its own team only, with the fog on, while the structure itself is not seen.
	func _shows() -> bool:
		if world.viewer_team != team or FogOff.is_on():
			return false
		var u: Variant = world.by_uid.get(record["uid"])
		return u == null or not is_instance_valid(u) or not (u as Unit).alive or not (u as Unit).visible_to(team)

	## The camera's zoom (1 with no camera).
	func _zoom_now() -> float:
		var cam := get_viewport().get_camera_2d()
		return cam.zoom.x if cam != null else 1.0

	## The record never changes, so it is drawn anew only for another zoom (or a test's drawing switch).
	func _process(_dt: float) -> void:
		var shows := _shows()
		if shows != visible:
			visible = shows
		if visible and (_zoom != _zoom_now() or _version != DrawParts.version):
			# (A picture far from the view waits until it comes near; the widest thing drawn is a bay's range ring.)
			if ViewCull.near(get_viewport(), global_position, float(Structures.REPAIR_BAY["range"]) + 200.0):
				queue_redraw()

	## Godot calls this to draw the record (after queue_redraw()).
	func _draw() -> void:
		_zoom = _zoom_now()
		_version = DrawParts.version
		UnitVisual.paint_record(self, record, 1.0 / maxf(0.02, _zoom))
		drawn = record


## The memory of match `w` (made and kept on the World the first time it is asked for).
static func of(w: World) -> StructureMemory:
	if w.has_meta(META):
		return w.get_meta(META) as StructureMemory
	var m := StructureMemory.new(w)
	w.set_meta(META, m)
	return m


## The memory of match `w` as it starts: no records, and each enemy node's slots and posts as the map lays them out.
func _init(w: World) -> void:
	world = w
	for team in 2:
		for lane: String in MapLayout.LANE_ORDER:
			_posts[team][lane] = true
		for n: ResourceNode in w.nodes:
			if n.side == Rules.enemy_of(team):
				var s: Array[bool] = []
				s.resize(n.slot_pos.size())
				s.fill(false)
				if MapLayout.is_lane_site_kind(n.node_kind):
					s[0] = true
				_slots[team][n.node_id] = s


## What the paint functions read of turret, post or bay `u` as it stands now; "guns" are its live mounts (a record freezes
## them). "target" is where a finished turret's line goes, from the turret (Vector2.INF: no line).
static func look_of(u: Unit) -> Dictionary:
	var out := {"uid": u.uid, "kind": u.kind, "team": u.team, "type": "", "pos": CameraRig.pos(u), "rot": CameraRig.rot(u),
		"radius": u.radius, "lane": "", "node": "", "slot": -1, "hull": u.hull_frac(),
		"shield": u.shields.fraction() if u.shields != null else -1.0, "built": true, "left": 0.0, "guns": [],
		"target": Vector2.INF, "ship": false, "anchored": false, "anchor": Vector2.ZERO, "repairs": false}
	if u is Turret:
		var t := u as Turret
		out["type"] = t.ttype
		if t.node != null:
			out["lane"] = t.node.lane
			out["node"] = t.node.node_id
			out["slot"] = t.slot
		out["built"] = t.is_built()
		out["left"] = t.build_left
		out["guns"] = t.mounts
		if t.is_built() and t.target != null and is_instance_valid(t.target) and t.target.alive:
			out["target"] = CameraRig.pos(t.target) - CameraRig.pos(t)
			out["ship"] = t.target.kind == Unit.K_SHIP
	elif u is DefensePost:
		var p := u as DefensePost
		out["lane"] = p.lane
		out["built"] = p.is_built()
		out["left"] = p.build_left
	elif u is RepairBay:
		var b := u as RepairBay
		out["guns"] = b.mounts
		out["anchored"] = b.is_anchored()
		out["anchor"] = b.anchor
		out["repairs"] = b.can_repair()
	return out


## Is `u` of a kind that is remembered?
static func keeps(u: Unit) -> bool:
	return u.kind == Unit.K_TURRET or u.kind == Unit.K_POST or u.kind == Unit.K_BAY


# --- the records (WorldVisibility and the feed) ------------------------------------

## Team `team` has just lost sight of enemy structure `u`: take its record.
func lost(team: int, u: Unit) -> void:
	_drop(team, u.uid)
	var record := look_of(u)
	var guns: Array = []
	for m: WeaponMount in record["guns"]:
		if m.mount_type != WeaponMount.FIXED:
			guns.append({"cls": TurretPaint.class_of(m), "offset": m.offset, "angle": m.world_angle()})
	record["guns"] = guns
	record["at"] = world.time
	_records[team][u.uid] = record
	taken += 1
	# Nobody looks at the other team's screen (nor, for a spectator, at either), so its records get no node. A match
	# names its viewer once, as it is set up (WorldSetup); were the viewer changed later, a record taken before the change
	# back would have its minimap mark but no picture on the map.
	if team != world.viewer_team:
		return
	var p := Picture.new()
	p.world = world
	p.team = team
	p.record = record
	# Just before the unit among the units, so it is drawn in that layer.
	world.units_root.add_child(p)
	world.units_root.move_child(p, u.get_index())
	_pictures[team][u.uid] = p


## Team `team` sees enemy structure `u` now: its record goes, and so does that of one that stood on its slot or post site.
func sighted(team: int, u: Unit) -> void:
	var mine := _records[team]
	if mine.is_empty():
		return
	_drop(team, u.uid)
	var t := u as Turret
	var p := u as DefensePost
	for uid: int in mine.keys():
		var r: Dictionary = mine[uid]
		if t != null and t.node != null and r["kind"] == Unit.K_TURRET and r["node"] == t.node.node_id and r["slot"] == t.slot:
			_drop(team, uid)
		elif p != null and r["kind"] == Unit.K_POST and r["team"] == p.team and r["lane"] == p.lane:
			_drop(team, uid)


## After team `team`'s units were looked at: drop the records its sight disproves and read the seen ore and the lit slots
## and post sites anew.
func look_around(team: int) -> void:
	var bit := 1 << team
	var mine := _records[team]
	for uid: int in mine.keys():
		var r: Dictionary = mine[uid]
		if r["kind"] == Unit.K_BAY:
			if world.time - float(r["at"]) >= TeamState.LOST_AFTER_S and world.vision.is_visible(team, r["pos"]):
				var b := _alive(uid)
				if b == null or (b.visible_mask & bit) == 0:
					_drop(team, uid)
		elif world.vision.is_visible(team, r["pos"]) and _alive(uid) == null:
			_drop(team, uid)
	for n: ResourceNode in world.nodes:
		if not n.ore.is_empty() and n.seen_by(team):
			_ore[team][n.node_id] = n.ore_shares()
		if not _slots[team].has(n.node_id):
			continue
		var s: Array = _slots[team][n.node_id]
		for i in s.size():
			var t: Variant = n.slots[i]
			var there: bool = t != null and is_instance_valid(t) and t.alive
			if world.vision.is_visible(team, n.slot_pos[i]) or (there and ((t as Unit).visible_mask & bit) != 0):
				s[i] = there
	if world.defense_posts == null:
		return
	for lane: String in MapLayout.LANE_ORDER:
		var site := world.defense_posts.site_of(Rules.enemy_of(team), lane)
		var stands := site.is_standing()
		if world.vision.is_visible(team, site.pos) or (stands and (site.post.visible_mask & bit) != 0):
			_posts[team][lane] = stands


## The news feed told of the fall of `u`: what was shown of it is forgotten, and a turret's slot or a post's site is free,
## also of one never seen. The fall lines are told to both teams, so both forget.
func fallen(u: Unit) -> void:
	var t := u as Turret
	var p := u as DefensePost
	for team in 2:
		if _records[team].has(u.uid):
			_drop(team, u.uid)
			dropped_by_feed += 1
		if t != null and t.node != null and _slots[team].has(t.node.node_id):
			_slots[team][t.node.node_id][t.slot] = false
		if p != null and team != p.team:
			_posts[team][p.lane] = false


## The news feed told everyone that team `team`'s post on lane `lane` is back: the other team takes it to stand again, also
## unseen. This is told, not seen, so no record or picture is made of it.
func post_back(team: int, lane: String) -> void:
	_posts[Rules.enemy_of(team)][lane] = true


## Team `team`'s record of `uid`, if it has one, is off the screen at once and gone.
func _drop(team: int, uid: int) -> void:
	_records[team].erase(uid)
	var p: Picture = _pictures[team].get(uid)
	if p == null:
		return
	p.visible = false
	p.queue_free()
	_pictures[team].erase(uid)


## The live unit `uid`, or null when it is gone from the match.
func _alive(uid: int) -> Unit:
	var u: Variant = world.by_uid.get(uid)
	if u == null or not is_instance_valid(u) or not (u as Unit).alive:
		return null
	return u as Unit


# --- what the screen asks -------------------------------------------------------------

## Does the screen read node `n` from memory? The other team's own node, seen by a team with the fog on.
static func remembers(w: World, n: ResourceNode) -> bool:
	return w.viewer_team >= 0 and n.side >= 0 and n.side != w.viewer_team and not FogOff.is_on() and not Game.sim_only


## Does the screen take slot `i` of node `n` to hold a turret?
static func slot_taken(w: World, n: ResourceNode, i: int) -> bool:
	if remembers(w, n):
		return of(w)._slots[w.viewer_team][n.node_id][i]
	var t: Variant = n.slots[i]
	return t != null and is_instance_valid(t) and t.alive


## How many turrets the screen takes node `n` to hold (of the team that has the most).
static func turrets_on(w: World, n: ResourceNode) -> int:
	if remembers(w, n):
		return (of(w)._slots[w.viewer_team][n.node_id] as Array).count(true)
	return maxi(n.turret_count(0), n.turret_count(1))


## The team the screen takes to hold node `n` (-1: nobody).
static func holder_of(w: World, n: ResourceNode) -> int:
	if remembers(w, n):
		return n.side if turrets_on(w, n) > 0 else -1
	return n.owner_team()


## Team `vt`'s records of team `t`'s structures of kind `kind` whose unit is gone from the match (none with No fog on).
static func gone(w: World, vt: int, t: int, kind: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if vt < 0 or FogOff.is_on():
		return out
	var m := of(w)
	for uid: int in m._records[vt]:
		var r: Dictionary = m._records[vt][uid]
		if r["team"] == t and r["kind"] == kind and m._alive(uid) == null:
			out.append(r)
	return out


## Team `vt`'s records of the structures it does not see now.
static func unseen(w: World, vt: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var m := of(w)
	for uid: int in m._records[vt]:
		var u := m._alive(uid)
		if u == null or not u.visible_to(vt):
			out.append(m._records[vt][uid])
	return out


## Each rock's share (0 to 1) of its ore as team `vt` last saw node `n`: full for a node it never saw.
static func ore_seen(w: World, vt: int, n: ResourceNode) -> PackedFloat32Array:
	var kept: Variant = of(w)._ore[vt].get(n.node_id)
	if kept != null:
		return kept
	var full := PackedFloat32Array()
	full.resize(n.ore.size())
	full.fill(1.0)
	return full


## The share (0 to 1) of node `n`'s whole ore that team `vt` takes to be left: the live one while it sees the node, else
## as it last saw it.
static func ore_left(w: World, vt: int, n: ResourceNode) -> float:
	var total := n.total_ore_max()
	if n.seen_by(vt) or total <= 0.0:
		return n.total_ore() / maxf(1.0, total)
	var shares := ore_seen(w, vt, n)
	var left := 0.0
	for i in shares.size():
		left += shares[i] * n.ore_max[i]
	return left / total


## Where the wing's brackets go on `u`: an enemy turret, post or bay as place_of() has it. Any other unit where it is
## while the screen's team sees it or with No fog. Unseen: the enemy mothership where the team knows it
## (TeamState.known_ems()), a ship where `ships` (the minimap's LastSeen) last saw it; Vector2.INF when the mothership is
## lost to the team or nothing has a place for it.
static func mark_place(w: World, u: Unit, ships: LastSeen = null) -> Vector2:
	if keeps(u) or FogOff.is_on() or u.visible_to(w.viewer_team):
		return place_of(w, u)
	if u is Mothership:
		var known: Dictionary = w.teams[w.viewer_team].known_ems()
		return Vector2.INF if bool(known["lost"]) else known["pos"]
	return Vector2.INF if ships == null else ships.place_of(u, w.time)


## Where the screen may mark unit `u`: where it is, or, for an enemy turret, post or bay that the screen's team does not
## see, the place remembered (Vector2.INF when none is).
static func place_of(w: World, u: Unit) -> Vector2:
	var vt := w.viewer_team
	if vt < 0 or FogOff.is_on() or Game.sim_only or not keeps(u) or u.visible_to(vt):
		return CameraRig.pos(u)
	var r: Dictionary = of(w)._records[vt].get(u.uid, {})
	return r.get("pos", Vector2.INF)


## The places of the other team's lane turrets and post on `lane` as `team`'s screen takes them: the order previews give
## this list to GoalPoints.push_point() in place of the live one, so a preview does not move with what the team cannot see.
static func lane_foes(w: World, team: int, lane: String) -> Array:
	var enemy := Rules.enemy_of(team)
	if team != w.viewer_team or FogOff.is_on() or Game.sim_only:
		return GoalPoints.lane_structures(w, enemy, lane)
	var m := of(w)
	var out := []
	for n: ResourceNode in w.nodes:
		if n.side == enemy and n.lane == lane and MapLayout.is_lane_site_kind(n.node_kind):
			for i in n.slot_pos.size():
				if m._slots[team][n.node_id][i]:
					out.append(n.slot_pos[i])
	if w.defense_posts != null and m._posts[team][lane]:
		out.append(w.defense_posts.site_of(enemy, lane).pos)
	return out


## Does team `team` keep a record of `uid`? (The check asks.)
static func has_record(w: World, team: int, uid: int) -> bool:
	return of(w)._records[team].has(uid)


## The record the screen's team is shown for `uid`, as last painted; {} when none is shown. (The check asks.)
static func picture(w: World, uid: int) -> Dictionary:
	if w.viewer_team < 0:
		return {}
	var p: Picture = of(w)._pictures[w.viewer_team].get(uid)
	if p == null or not p.visible:
		return {}
	return p.drawn
