extends RefCounted
## WHAT THIS IS: the count of the big ships' trips from lane to lane (FUN_JSON "big_trips", one block a side, in it
## "pilot", "bought" and "admiral"): how often a ship of SIZE_LARGE or bigger is sent from one lane to another, and what
## becomes of it.
##
## HOW IT WORKS: it only reads. Once a second look() takes every live big ship of world.ships (a computer pilot's, a
## bought squadron's or ship's, an admiral's; no wingman): its place "at" and its controller's goal "to" (no goal: no
## look). on_unit_killed() is told of deaths. A bought ship whose squadron stands blocked counts for nothing that second
## (an open trip counts it in "held_s"). A ship is going home while its brain is in "retreat" or "home", its squadron
## retreats, or its goal is by its own mothership. The goal's lane is the lane of "to"; by the enemy's mothership it is the
## side's siege lane, else the open trip's lane. A ship is fresh from its launch until it has stood away from its own
## mothership on its goal's lane. A trip begins at the third look in a row at which the ship is not going home, its goal's
## lane is not the lane it is on, the two places are over 5,000 apart and it is by neither mothership. It is counted in
## one place: "from_dock" (still fresh), else "siege" (the side has a siege on), else "trips". It ends "there" on its lane
## near the goal or with a target, "turned" after three looks going home or for another lane, "lost" with the ship or
## "docked" when the ship is gone without a death; "open" are those under way. Of "trips" alone are "past" (by the enemy's
## mothership on the way, the goal not there), "secs", "held_s" and "straight" (the sum of the straight distances at the
## beginning). Of all big ships: "min" (minutes flown), "died", "died_near", "off_lane".
##
## WHO USES IT: tests/fun_probe.gd, which makes it only where it makes the jungle roads' part (a side with jungle_roads
## on, or --roads-count), and tests/bigtrips_check.gd.

## This near a mothership (where it is now) a place is by it.
const NEAR := 6000.0
## A trip: the ship and its goal further apart than this.
const FAR := 5000.0
## This near its goal a ship on the trip's lane is there.
const HERE := 3000.0
## Looks in a row that begin a trip, or turn one.
const LOOKS := 3
## The kinds of big ships, each a block of its own.
const KINDS := ["pilot", "bought", "admiral"]

## The match being counted (set by start()).
var _world: World
## Time since the last look.
var _t := 0.0
## One dictionary a side: kind -> its counters.
var _rows: Array = []
## The big ships seen, by uid: {"ship", "team", "kind", "fresh", "out", "turn", "trip", "foe"}.
var _ships := {}
## Uids whose death is counted.
var _dead := {}
## Microseconds the part has used (the BIG_COST line; not in FUN_JSON).
var spent_us := 0


## Count the match `w`, from nothing.
func start(w: World) -> void:
	_world = w
	for t in 2:
		var row := {}
		for kind: String in KINDS:
			row[kind] = {"looks": 0, "died": 0, "died_near": 0, "off_lane": 0, "from_dock": 0, "siege": 0, "trips": 0,
				"there": 0, "turned": 0, "lost": 0, "lost_near": 0, "docked": 0, "past": 0, "secs": 0, "held_s": 0, "straight": 0.0}
		_rows.append(row)


## A tick of `dt` seconds: a look once a second.
func tick(dt: float) -> void:
	_t += dt
	if _t < 1.0:
		return
	_t -= 1.0
	var from := Time.get_ticks_usec()
	look()
	spent_us += Time.get_ticks_usec() - from


## One look at every big ship, and the end of those that are gone.
func look() -> void:
	var seen := {}
	for s: Ship in _world.ships:
		if not s.alive or s.team > 1 or s.size_class < Rules.SIZE_LARGE:
			continue
		var kind := _kind(s)
		if kind == "":
			continue
		seen[s.uid] = true
		var goal: Variant = null if s.controller == null else s.controller.get("goal")
		if goal is Vector2 and goal != Vector2.INF:
			_look_at(_record(s, kind), s, goal)
	for uid: int in _ships.keys():
		if seen.has(uid):
			continue
		var r: Dictionary = _ships[uid]
		var s: Variant = r["ship"]
		if is_instance_valid(s) and (s as Ship).wreck != null:
			_died(uid, r)
		else:
			_end(r, "docked")
		_ships.erase(uid)


## A unit died (tests/fun_probe.gd hands on every death).
func on_unit_killed(u: Unit) -> void:
	var from := Time.get_ticks_usec()
	var s := u as Ship
	if s != null and s.team <= 1 and s.size_class >= Rules.SIZE_LARGE and not _dead.has(s.uid):
		var r: Dictionary = _ships.get(s.uid, {})
		if r.is_empty() and _kind(s) != "":
			r = _record(s, _kind(s))
			r["foe"] = _by(1 - s.team, s.global_position)
		if not r.is_empty():
			_died(s.uid, r)
			_ships.erase(s.uid)
	spent_us += Time.get_ticks_usec() - from


## "pilot", "bought", "admiral" or "" (not counted: a person, a wingman).
func _kind(s: Ship) -> String:
	var p := s.profile
	if p == null:
		return ""
	if p.role == "admiral":
		return "admiral"
	if p.is_ai_pilot():
		return "pilot"
	if p.is_crew:
		var rec := _world.squads.get(p.squad_id) as Squad
		if rec != null and (rec.kind == "ship" or rec.kind == "squadron"):
			return "bought"
	return ""


## The record of ship `s`, made at its first look or its death.
func _record(s: Ship, kind: String) -> Dictionary:
	if not _ships.has(s.uid):
		_ships[s.uid] = {"ship": s, "team": s.team, "kind": kind, "fresh": true, "out": 0, "turn": 0, "trip": {}, "foe": false}
	return _ships[s.uid]


## Is `p` by team `team`'s mothership?
func _by(team: int, p: Vector2) -> bool:
	var ms := _world.mothership(team)
	return ms != null and p.distance_to(ms.global_position) <= NEAR


## One second of ship `s` (its record `r`) with its goal at `to`: the counters, and the trip begun, kept or ended.
func _look_at(r: Dictionary, s: Ship, to: Vector2) -> void:
	var brain: Object = s.controller
	var c: Dictionary = _rows[s.team][r["kind"]]
	var trip: Dictionary = r["trip"]
	var rec: Squad = _world.squads.get(s.profile.squad_id) as Squad if r["kind"] == "bought" else null
	if rec != null and bool(rec.engine.get("blocked", false)):
		if not trip.is_empty() and trip["what"] == "trips":
			c["held_s"] += 1
		return
	var at := s.global_position
	var own_at := _by(s.team, at)
	var foe_at := _by(1 - s.team, at)
	var foe_to := _by(1 - s.team, to)
	r["foe"] = foe_at
	c["looks"] += 1
	if not _world.map.in_open_lane(to):
		c["off_lane"] += 1
	var home: bool = _by(s.team, to) or str(brain.get("state")) in ["retreat", "home"] or (rec != null and str(rec.engine.get("mode", "")) == "retreat")
	var siege: String = (_world.teams[s.team] as TeamState).siege_lane
	var lane: String
	if foe_to and siege != "":
		lane = siege
	elif foe_to and not trip.is_empty():
		lane = trip["lane"]
	else:
		lane = _world.map.lane_for(to)
	var at_lane: String = _world.map.lane_for(at)
	if not own_at and lane == at_lane:
		r["fresh"] = false
	var starts := not home and lane != at_lane and at.distance_to(to) > FAR and not own_at and not foe_at
	r["out"] = int(r["out"]) + 1 if starts else 0
	if not trip.is_empty():
		if trip["what"] == "trips":
			c["secs"] += 1
			if foe_at and not foe_to and not trip["past"]:
				trip["past"] = true
				c["past"] += 1
		var aim: Variant = brain.get("target")
		if at_lane == trip["lane"] and not own_at and not foe_at and (at.distance_to(to) <= HERE or (aim != null and is_instance_valid(aim))):
			_end(r, "there")
		elif home or lane != trip["lane"]:
			r["turn"] = int(r["turn"]) + 1
			if int(r["turn"]) >= LOOKS:
				_end(r, "turned")
		else:
			r["turn"] = 0
	if (r["trip"] as Dictionary).is_empty() and int(r["out"]) >= LOOKS:
		var what := "from_dock" if r["fresh"] else ("siege" if siege != "" else "trips")
		r["trip"] = {"lane": lane, "what": what, "past": false}
		r["turn"] = 0
		c[what] += 1
		if what == "trips":
			c["straight"] += at.distance_to(to)


## Close the open trip of `r`, if it has one, as `how` (only a trip of "trips" is counted by its end).
func _end(r: Dictionary, how: String) -> void:
	var trip: Dictionary = r["trip"]
	if not trip.is_empty() and trip["what"] == "trips":
		_rows[r["team"]][r["kind"]][how] += 1
	r["trip"] = {}
	r["turn"] = 0


## The ship of `uid` died: counted once, with its open trip as lost.
func _died(uid: int, r: Dictionary) -> void:
	if _dead.has(uid):
		return
	_dead[uid] = true
	var c: Dictionary = _rows[r["team"]][r["kind"]]
	var trip: Dictionary = r["trip"]
	c["died"] += 1
	if r["foe"]:
		c["died_near"] += 1
		if not trip.is_empty() and trip["what"] == "trips":
			c["lost_near"] += 1
	_end(r, "lost")


## FUN_JSON "big_trips": one block a side. It changes nothing (it is asked twice).
func results() -> Array:
	var out: Array = []
	for t in 2:
		var block := {}
		for kind: String in KINDS:
			var c: Dictionary = _rows[t][kind]
			var open := 0
			for uid: int in _ships:
				var r: Dictionary = _ships[uid]
				var trip: Dictionary = r["trip"]
				open += int(r["team"] == t and r["kind"] == kind and not trip.is_empty() and trip["what"] == "trips")
			block[kind] = {"min": snappedf(int(c["looks"]) / 60.0, 0.1), "died": c["died"], "died_near": c["died_near"], "off_lane": c["off_lane"],
				"from_dock": c["from_dock"], "siege": c["siege"], "trips": c["trips"], "there": c["there"], "turned": c["turned"],
				"lost": c["lost"], "lost_near": c["lost_near"], "docked": c["docked"], "open": open, "past": c["past"],
				"secs": c["secs"], "held_s": c["held_s"], "straight": roundi(float(c["straight"]))}
		out.append(block)
	return out
