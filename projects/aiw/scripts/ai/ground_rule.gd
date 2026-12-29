class_name GroundRule
extends RefCounted
## WHAT THIS IS: the numbers and the sums of the rules of the switches aiw_ground, aiw_post and aiw_dock
## (Rules.VARIANT_DEFAULTS): when a computer pilot gives ground, which way it goes near its own mothership, and when the
## pilots that wait in the dock of a besieged mothership launch.
## HOW IT WORKS: why() answers for one think. The word d's reason ("danger") counts bodies: the enemy minions and ships
## our team sees near us, against our own, our ship counted, and only while our shields are below full. The word w's
## reason weighs the enemy's wave at our place (WaveRule) in the first seconds after the launch. away() is the way out
## near our mothership: straight away from the enemy, and along the hull instead of into it. The rest of the rules is
## in PilotGoals (the hold itself and the post), PilotAI (the soft retreat's plain number, the wait in the dock, the
## log) and PilotCombat (the word run). The team's one decision of aiw_dock is dock_tick(), here.
## WHO USES IT: PilotGoals, PilotAI and World; tests/aiw_ground_check.gd and tests/aiw_dock_check.gd read the rules
## only through the game, tests/aiw_home_scene.gd asks bow().

## The words n35 and n45 of aiw_ground: the share of hull and shields under which the soft retreat begins. (How long a
## hold lasts, how often the log says it and how far nearer home the goal is are aiw_hunt's: WaveRule.KEEP_S,
## WaveRule.QUIET_S and WaveRule.GIVE.)
const SOFT := {"n35": 0.35, "n45": 0.45}
## Danger: how far (world units) enemy minions and our own count...
const MINION_R := 900.0
## ...and ships.
const SHIP_R := 1500.0
## Danger: the enemies are at least this many times our own...
const RATIO := 2
## ...and at least this many bodies, or two ships.
const MANY := 3
## The word w: it asks only for this long after the launch (seconds)...
const FIRST_S := 30.0
## ...and answers yes from this weight of the waves (WaveRule.weight()); the post of aiw_post asks the same weight.
const W_LIMIT := 2
## The word dwm: a pilot that is alone (_lone()) with this many seen enemy minions within MINION_R, at any time (a
## mob), gives ground...
const MOB := 5
## ...and once begun goes on while this many are...
const MOB_KEEP := 4
## ...within this distance.
const MOB_KEEP_R := 1050.0
## A goal that leads away from the enemy stays this far inside the map's edge.
const MAP_KEEP := 300.0
## Within this much of our mothership's hull the goal is straight away from the enemy instead...
const HULL_NEAR := 2500.0
## ...at this distance from the ship...
const HULL_STEP := 1000.0
## ...and, this close to the hull, without the part of that direction that points into it.
const HULL_SLIDE := 600.0
## The post (aiw_post) stays this far short of the enemy minion nearest our end along the lane...
const POST_SHORT := 900.0
## ...and never nearer our end than this in front of our mothership (PilotFlight.avoid_hulls() rests for a goal under
## 600 from a hull).
const POST_CLEAR := 700.0
## The dock (the word t): a wave at the bow is this many seen enemy minions...
const BOW_MINIONS := 8
## ...within this of the launch point (a flying ship of ours this near means we are not alone).
const BOW_R := 2500.0
## A mate is worth waiting for when due within this many seconds...
const DUE_S := 10.0
## ...all go this long after it is back...
const BOW_AFTER_S := 1.0
## ...and this long after the wait began at most: the shop timer adds up to 1 second, so 10 with everything.
const BOW_MOST_S := 9.0
## aiw_dock: the bow is besieged while the team sees an enemy minion this near its launch point...
const DOCK_NEAR := 900.0
## ...or this many, or an enemy ship, within DOCK_R...
const DOCK_MINIONS := 3
## ...of it (an own pilot flying this near counts as ready).
const DOCK_R := 1500.0
## A hold ends once none of the three has been so for this long (seconds).
const DOCK_CLEAR_S := 2.0
## The longest hold, counted from the first pilot held (seconds).
const DOCK_MOST_S := 20.0
## No hold begins this long after a release.
const DOCK_FREE_S := 5.0
## Under this share of its hull our mothership holds nobody.
const DOCK_HULL := 0.15
## The pilots ready that the words g3 and g4 wait for; "clear" waits for a clear bow only.
const DOCK_SIZE := {"g3": 3, "g4": 4}


## Why ship `ship` gives ground under the word `word`, `age` seconds after its launch: {} for no reason, else
## {"text": the words for the log, "middle": the middle of the enemies counted, "near": the nearest of them}, with "mob"
## too when the reason is dwm's own. `scratch` is the caller's list for the spatial hashes; `mobbed` says the pilot
## already gives ground over a mob (MOB_KEEP).
static func why(world: World, ship: Ship, word: String, age: float, scratch: Array, mobbed: bool = false) -> Dictionary:
	var at := ship.global_position
	var foes: Array = []
	if word == "dwm":
		around(world.unit_hash, Unit.K_MINION, at, MOB_KEEP_R if mobbed else MINION_R, ship.team, scratch, foes)
		if foes.size() >= (MOB_KEEP if mobbed else MOB) and _lone(world, ship, scratch):
			var mob := _answer(at, foes, "gives ground over flying into a wave: %d enemy minions near and none of ours" % foes.size())
			mob["mob"] = true
			return mob
		foes.clear()
	if word != "w" and ship.shields != null and ship.shields.total() < ship.shields.max_total * 0.999:
		var own := around(world.unit_hash, Unit.K_MINION, at, MINION_R, ship.team, scratch, foes)
		var minions := foes.size()
		own += around(world.ship_hash, Unit.K_SHIP, at, SHIP_R, ship.team, scratch, foes)
		# (A live turret of ours that reaches us counts as one of ours.)
		for t: Turret in world.turrets:
			if t.team == ship.team and t.alive and t.is_built() and at.distance_to(t.global_position) <= t.range_r:
				own += 1
		if foes.size() >= RATIO * own and (foes.size() >= MANY or foes.size() - minions >= 2):
			return _answer(at, foes, "gives ground over fighting on: %d enemies against %d of ours, shields at %d percent" % [foes.size(), own, roundi(100.0 * ship.shields.total() / ship.shields.max_total)])
	var weight := 0 if word == "d" or age >= FIRST_S else WaveRule.weight(world, at, ship.team, scratch)
	if weight < W_LIMIT:
		return {}
	foes.clear()
	around(world.unit_hash, Unit.K_MINION, at, MINION_R, ship.team, scratch, foes)
	return _answer(at, foes, "gives ground over fighting on: %d seconds after launch the enemy's wave outweighs ours by %d points (limit %d)" % [roundi(age), weight, W_LIMIT])


## dwm: is `ship` alone: no minion of ours within MINION_R, no other ship of ours within SHIP_R and no turret of ours
## that reaches it?
static func _lone(world: World, ship: Ship, scratch: Array) -> bool:
	var at := ship.global_position
	if around(world.unit_hash, Unit.K_MINION, at, MINION_R, ship.team, scratch, []) > 0:
		return false
	for u: Unit in world.ship_hash.query(at, SHIP_R, scratch):
		if u != ship and u.kind == Unit.K_SHIP and u.team == ship.team and u.alive and u.global_position.distance_to(at) <= SHIP_R:
			return false
	return not world.turrets.any(func(t: Turret) -> bool: return t.team == ship.team and t.alive and t.is_built() and at.distance_to(t.global_position) <= t.range_r)


## The live units of kind `kind` within `r` of `at` in the spatial hash `grid`: returns how many are team `team`'s, and
## adds to `foes` the enemy's that the team sees.
static func around(grid: Variant, kind: int, at: Vector2, r: float, team: int, scratch: Array, foes: Array) -> int:
	var own := 0
	for u: Unit in grid.query(at, r, scratch):
		if u.kind == kind and u.alive and u.global_position.distance_to(at) <= r:
			if u.team == team:
				own += 1
			elif u.team == Rules.enemy_of(team) and u.visible_to(team):
				foes.append(u)
	return own


## aiw_dock: what stands before the launch point of mothership `ms` as its team sees it: [enemy minions within DOCK_R,
## enemy ships there, true while the bow is besieged].
static func bow(world: World, ms: Mothership) -> Array:
	var at := ms.launch_point(2)
	var minions: Array = []
	var ships: Array = []
	around(world.unit_hash, Unit.K_MINION, at, DOCK_R, ms.team, [], minions)
	around(world.ship_hash, Unit.K_SHIP, at, DOCK_R, ms.team, [], ships)
	var besieged := minions.size() >= DOCK_MINIONS or not ships.is_empty() or minions.any(func(m: Unit) -> bool: return at.distance_to(m.global_position) <= DOCK_NEAR)
	return [minions.size(), ships.size(), besieged]


## aiw_dock: the team's one decision, once a tick after every docked pilot's update (World). The pilots of
## TeamState.dock_group go at once while no hold runs and the bow is not besieged. Else a hold runs until enough are
## ready, the bow has been clear for DOCK_CLEAR_S, the hull is nearly gone or DOCK_MOST_S are over, and all then go.
static func dock_tick(ts: TeamState) -> void:
	var world := ts.world
	var word := Game.variant_for(ts.team, "aiw_dock")
	var ms := world.mothership(ts.team)
	ts.dock_group = ts.dock_group.filter(func(p: PilotProfile) -> bool: return p.state == "docked" and not p.is_human and p.hull_id != "" and world.pilot_ai.has(p))
	if ts.dock_group.is_empty() or word == "off" or ms == null or not ms.available():
		_dock_end(ts, false)
		return
	var seen := bow(world, ms)
	ts.dock_clear_since = -1.0 if seen[2] else (world.time if ts.dock_clear_since < 0.0 else ts.dock_clear_since)
	var low := ms.hull_frac() < DOCK_HULL
	var begins := ts.dock_hold_until <= 0.0
	if begins:
		if low or not seen[2]:
			_dock_end(ts, true)
			return
		ts.dock_hold_until = world.time + DOCK_MOST_S
	# (Ready: who waits, and our own flying by the launch point: people too, not the Admiral, not a crew, and not a
	# computer pilot that is going home or falling back.)
	var at := ms.launch_point(2)
	var ready := ts.dock_group.size() + world.profiles.filter(func(p: PilotProfile) -> bool:
		return p.team == ts.team and p.state == "flying" and not p.is_crew and p.role != "admiral" and p.ship != null and is_instance_valid(p.ship) and p.ship.alive and at.distance_to(p.ship.global_position) <= DOCK_R \
			and not (world.pilot_ai.has(p) and (world.pilot_ai[p] as PilotAI).state in ["home", "retreat"])).size()
	var size := int(DOCK_SIZE.get(word, 0))
	if low or (not seen[2] and world.time - ts.dock_clear_since >= DOCK_CLEAR_S) or (size > 0 and ready >= size) or world.time >= ts.dock_hold_until:
		var after := roundi(world.time - ts.dock_hold_until + DOCK_MOST_S)
		_dock_say(ts, word, "launches as a group of %d after %d seconds" % [_dock_end(ts, true), after])
	elif begins:
		var count := "%d ready" % ready if size == 0 else "%d of %d ready" % [ready, size]
		_dock_say(ts, word, "waits in the dock for %s: %d enemy minions%s at the bow, %s" % ["a group" if size > 0 else "the bow to clear", seen[0], "" if seen[1] == 0 else " and %d enemy ships" % seen[1], count])


## aiw_dock: the end of the waiting group: with `go` every one of it launches now. How many did; a hold's end is noted
## with that number, and after a release no new hold begins for DOCK_FREE_S.
static func _dock_end(ts: TeamState, go: bool) -> int:
	var n := 0
	for p: PilotProfile in ts.dock_group:
		var brain := ts.world.pilot_ai.get(p) as PilotAI
		if go and brain != null and ts.world.launch(p) != null:
			brain._reset_after_launch()
			n += 1
	if ts.dock_hold_until > 0.0:
		ts.dock_releases.append(n)
		ts.dock_free_until = ts.world.time + (DOCK_FREE_S if go else 0.0)
	ts.dock_group.clear()
	ts.dock_hold_until = 0.0
	return n


## aiw_dock: one line of the decision log for the team.
static func _dock_say(ts: TeamState, word: String, text: String) -> void:
	var lg := AdmiralLog.of(ts.world)
	if lg != null and lg.enabled:
		lg.pilot(ts.team, "the team", text, "plan", {"rule": "pilot.dock", "word": word})


## why()'s answer for the enemies `foes` (at least one) round `at`.
static func _answer(at: Vector2, foes: Array, text: String) -> Dictionary:
	var middle := Vector2.ZERO
	var near: Unit = foes[0]
	for u: Unit in foes:
		middle += u.global_position
		if at.distance_to(u.global_position) < at.distance_to(near.global_position):
			near = u
	return {"text": text, "middle": middle / float(foes.size()), "near": near}


## The direction (length 1) from `p` away from the point `from`, near mothership `ms`: within HULL_SLIDE of its hull,
## a way that points into the hull becomes the way along it. The side chosen first is kept in `keep` ("side"), so it
## does not flip from think to think when the enemies stand almost dead ahead.
static func away(ms: Mothership, p: Vector2, from: Vector2, keep: Dictionary) -> Vector2:
	var dir := (p - from).normalized()
	if ms.hull_dist(p) < HULL_SLIDE:
		var out := (p - Util.closest_on_segment(p, ms.global_position + ms.keel_arrow(), ms.global_position - ms.keel_arrow())).normalized()
		if dir.dot(out) < 0.0:
			if not keep.has("side"):
				keep["side"] = -1.0 if dir.dot(out.orthogonal()) <= -0.1 else 1.0
			dir = out.orthogonal() * float(keep["side"])
	return dir
