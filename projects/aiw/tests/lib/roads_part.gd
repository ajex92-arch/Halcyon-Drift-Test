extends RefCounted
## WHAT THIS IS: the counters of the jungle roads in FUN_JSON ("roads", one block a team, bought squadrons and pilots
## apart): how straight the long journeys are, the roads planned (how many, how many come by the enemy's mothership,
## their seconds, how many use a new road), stops in the jungle, time by the enemy's mothership with business elsewhere,
## ways not found, and ore in the first ten minutes.
##
## HOW IT WORKS: it only reads. tick() looks once a second at each squadron's leading
## ship and each pilot's ship (a journey begins when its goal moves to a place over LONG away, and is closed on arrival,
## on a new goal or with the ship). JungleRoads.watch hands it every road a ship plans.
##
## WHO USES IT: tests/fun_probe.gd, when the switch "jungle_roads" is on for a team or with --roads-count.

## A journey or a plan counts from this straight length.
const LONG := 5000.0
## This near the goal, a journey has arrived.
const ARRIVED := 1500.0
## By the enemy's mothership: a squadron there with a goal elsewhere is within this ...
const AT_ENEMY := 4500.0
## ... and a planned road past it comes within this (the rule's own reach).
const PAST := 6000.0
## A goal that has moved over this is a new one.
const NEW_GOAL := 2000.0
## A ship under this speed stands ...
const STANDS := 40.0
## ... and this many seconds of it in the jungle, with a goal elsewhere, is a stop.
const STOP_SECS := 10

var _world: World
var _t := 0.0
var _journeys := {}
var _still := {}
var _teams: Array = []
var _ore: Array = [-1.0, -1.0]
## The places of the dots that only the ships' map has.
var _new := {}
## The goal counted last of each squadron (by its number) and pilot's ship.
var _goals := {}
## The goal counted last of each ship's dock or escape way ([ship, what]).
var _apart := {}


func start(w: World) -> void:
	_world = w
	for t in 2:
		var row := {"squad": [], "pilot": [], "stops": 0, "jungle_secs": 0, "enemy_secs": 0, "no_way": 0, "plans_dock": 0, "plans_escape": 0}
		for kind: String in ["squad", "pilot"]:
			row[kind + "_plans"] = {"plans": 0, "plans_past": 0, "plans_s": 0.0, "plans_new": 0, "over_straight": []}
		_teams.append(row)
	for i in range(w.map.route.node_count(), w.map.route_ships.node_count()):
		_new[w.map.route_ships.pos[i]] = true
	JungleRoads.watch = _planned


## A ship planned `road` from `from` to `to` (`what` "": a way to its goal; "dock"; "escape"). A way to a goal is
## counted for a bought squadron's leading ship or a pilot's ship, of level 0 or 1, once a goal: again only when the
## goal has moved over NEW_GOAL or a new order came. A goal is one over LONG away, neither end by the enemy's
## mothership where the team knows it (JungleRoads.enemy_at(), switch on or off). Dock and escape ways are counted apart.
func _planned(ship: Ship, road: PackedVector2Array, from: Vector2, to: Vector2, what: String) -> void:
	if ship.team > 1 or ship.profile == null:
		return
	var row: Dictionary = _teams[ship.team]
	if road.is_empty():
		row["no_way"] += 1
		return
	if what != "":
		var was: Vector2 = _apart.get([ship, what], Vector2.INF)
		if was.distance_to(to) > NEW_GOAL:
			_apart[[ship, what]] = to
			row["plans_" + what] += 1
		return
	if PilotAI.level_of(ship) > RouteGraph.LEVEL_CORVETTE:
		return
	var kind := "pilot"
	var key: Variant = ship
	var order := -1
	if ship.profile.is_crew:
		var brain := ship.controller as SquadronBrain
		if brain == null or brain.sq == null:
			return
		var live := SquadronThink.live_ships(_world, brain.sq)
		if live.is_empty() or live[0] != ship:
			return
		kind = "squad"
		key = brain.sq.id
		order = int(brain.sq.order.get("tick", -1))
	var block: Dictionary = row[kind + "_plans"]
	var enemy := JungleRoads.enemy_at(_world, ship.team)
	var clear_ends := from.distance_to(enemy) > PAST and to.distance_to(enemy) > PAST
	var goal: Dictionary = _goals.get(key, {})
	if goal.is_empty() or (goal["to"] as Vector2).distance_to(to) > NEW_GOAL or goal["order"] != order:
		var straight := from.distance_to(to)
		if straight <= LONG or not clear_ends:
			return
		goal = {"to": to, "order": order, "past": false, "new": false}
		_goals[key] = goal
		block["plans"] += 1
		block["plans_s"] += JungleRoads.time(road, ship)
		(block["over_straight"] as Array).append(RouteGraph.road_length(road) / straight)
	if not goal["past"] and clear_ends and JungleRoads.comes_by(enemy, road):
		goal["past"] = true
		block["plans_past"] += 1
	if not goal["new"]:
		for p in road:
			if _new.has(p):
				goal["new"] = true
				block["plans_new"] += 1
				break


func tick(dt: float) -> void:
	_t += dt
	if _t < 1.0:
		return
	_t -= 1.0
	for t in 2:
		if _ore[t] < 0.0 and _world.time >= 600.0:
			_ore[t] = _world.teams[t].ore_delivered
	var leads := {}
	for id: int in _world.squads.keys():
		var live := SquadronThink.live_ships(_world, _world.squads[id])
		if not live.is_empty():
			leads[live[0]] = true
	var seen := {}
	for s: Ship in _world.ships:
		if not s.alive or s.team > 1 or s.profile == null or s.controller == null:
			continue
		var brain: Variant = s.controller
		var goal: Variant = brain.get("goal")
		var to: Vector2 = goal if goal is Vector2 else Vector2.INF
		var at := s.global_position
		var row: Dictionary = _teams[s.team]
		# Stops in the jungle: every ship.
		if not _world.map.in_open_lane(at):
			row["jungle_secs"] += 1
			if s.velocity.length() < STANDS and to != Vector2.INF and at.distance_to(to) > ARRIVED:
				_still[s] = int(_still.get(s, 0)) + 1
				if _still[s] == STOP_SECS:
					row["stops"] += 1
			else:
				_still.erase(s)
		else:
			_still.erase(s)
		var kind := ""
		if leads.has(s):
			kind = "squad"
		elif not s.profile.is_crew:
			kind = "pilot"
		if kind == "":
			continue
		if kind == "squad" and to != Vector2.INF:
			var enemy := _world.mothership(1 - s.team).global_position
			if at.distance_to(enemy) <= AT_ENEMY and to.distance_to(enemy) > AT_ENEMY:
				row["enemy_secs"] += 1
		seen[s] = true
		var j: Dictionary = _journeys.get(s, {})
		if not j.is_empty():
			var step := at.distance_to(j["last"])
			if step < 2500.0:
				j["flown"] += step
			j["last"] = at
			if at.distance_to(j["to"]) <= ARRIVED:
				_close(j, true)
				j = {}
		if to != Vector2.INF and (j.is_empty() or to.distance_to(j["to"]) > ARRIVED):
			if not j.is_empty():
				_close(j, false)
				j = {}
			if at.distance_to(to) > LONG:
				j = {"team": s.team, "kind": kind, "from": at, "to": to, "flown": 0.0, "last": at}
		if j.is_empty():
			_journeys.erase(s)
		else:
			_journeys[s] = j
	for s: Variant in _journeys.keys():
		if not seen.has(s):
			_close(_journeys[s], false)
			_journeys.erase(s)


func _close(j: Dictionary, arrived: bool) -> void:
	var straight: float = (j["from"] as Vector2).distance_to(j["to"])
	(_teams[j["team"]][j["kind"]] as Array).append([float(j["flown"]) / maxf(1.0, straight), arrived])


## Middle and 9 of 10 of `values`.
func _spread(values: Array) -> Array:
	if values.is_empty():
		return [null, null]
	values.sort()
	return [snappedf(values[values.size() / 2], 0.01), snappedf(values[mini(values.size() - 1, values.size() * 9 / 10)], 0.01)]


func results() -> Array:
	var out: Array = []
	for t in 2:
		var row: Dictionary = _teams[t]
		var block := {"stops": row["stops"], "jungle_ship_min": snappedf(row["jungle_secs"] / 60.0, 0.1), "enemy_ms_squad_min": snappedf(row["enemy_secs"] / 60.0, 0.1),
			"no_way": row["no_way"], "plans_dock": row["plans_dock"], "plans_escape": row["plans_escape"],
			"ore_per_min_10": null if _ore[t] < 0.0 else snappedf(_ore[t] / 10.0, 0.1)}
		for kind: String in ["squad", "pilot"]:
			var ratios: Array = []
			var arrived := 0
			var over := 0
			for r: Array in row[kind]:
				if r[1]:
					arrived += 1
					ratios.append(r[0])
				if float(r[0]) > 2.5:
					over += 1
			var planned: Dictionary = row[kind + "_plans"]
			block[kind] = {"journeys": (row[kind] as Array).size(), "arrived": arrived, "flown_over_straight": _spread(ratios), "over_2_5": over,
				"plans": planned["plans"], "plans_past": planned["plans_past"], "plans_s": snappedf(planned["plans_s"], 0.1), "plans_new": planned["plans_new"],
				"planned_over_straight": _spread((planned["over_straight"] as Array).duplicate())}
		out.append(block)
	return out
