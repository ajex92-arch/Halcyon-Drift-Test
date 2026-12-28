class_name JungleRoads
extends RefCounted
## WHAT THIS IS: how a strike craft or a corvette asks the road maps under the switch "jungle_roads": today's
## (World.map.route) and its team's own ships' map (World.map.route_teams), which holds the extra jungle roads and in
## which every link by the enemy's mothership counts ENEMY_COST times in the search. A frigate or bigger asks today's
## map alone. Static and pure but for RouteGraph.no_entry and a team's map, which is made anew when the place moves.
##
## HOW IT WORKS: road A is today's, road B the ships' map's. The enemy's mothership stands where the team knows it
## (TeamState.known_ems(): seen or last seen, its start before that). choose() takes B when it is flown sooner; when A
## passes by that place and neither the ship nor its goal is there, B is taken also when it keeps clear of the place and
## needs at most CAP times A's seconds. time() is always real seconds: each leg over the ship's plain top speed, at
## JungleBigFeature's share of it in the jungle, at twice it along the side's own lane up to its own front
## (WorldSlipstream.on_road()). The ships' map is asked only when today's road is missing, over DETOUR times the straight
## line, or passes by the enemy's mothership. RouteGraph.no_entry of today's map ends true only when both maps say it.
## The choice stays with the road the brain keeps (PilotAI.path) until that road is planned again. graph() is the map a
## ship looks its dots up in.
##
## WHO USES IT: JungleBigFeature.plan_route() (pilots, squadrons, wingmen), PilotEscape, PilotFlight, WingmanAI and
## DockRefit. Mining drones, wards, repair bays and the fields' labels never ask it.

## The ships' map is asked for a longer road only when today's is over this many times the straight line.
const DETOUR := 1.3
## The enemy's mothership: a link with an end this near it is weighed, and a road this near it passes by it ...
const ENEMY_REACH := 6000.0
## ... a weighed link counts this many times its length in the search (never in seconds) ...
const ENEMY_COST := 10.0
## ... a way round a road that passes by it may need this many times that road's seconds ...
const CAP := 1.75
## ... and a team's map is made anew once the place it knows is this far from the place it was made for.
const MOVED := 1000.0

## For counting only: called with (ship, road, from, to, what) for every road a ship plans ("" a way to its goal,
## "dock" or "escape"), when set (tests/lib/roads_part.gd).
static var watch := Callable()


## Do this side's strike craft and corvettes ask their own road map?
static func on_for(world: World, team: int) -> bool:
	return (team == 0 or team == 1) and world.map.route_ships != world.map.route and Game.variant_for(team, "jungle_roads") == "on"


## Where team `team` knows the enemy's mothership to be.
static func enemy_at(world: World, team: int) -> Vector2:
	return world.teams[team].known_ems()["pos"] as Vector2


## Team `team`'s own ships' map for the place it knows the enemy's mothership at (on_for() must hold).
static func team_map(world: World, team: int) -> RouteGraph:
	var map := world.map
	var at := enemy_at(world, team)
	if at.distance_to(map.route_teams_at[team]) > MOVED:
		var g := MapBuilderRoute.avoiding(map.route_ships, at, ENEMY_REACH, ENEMY_COST)
		g.clear_fn = map.route.clear_fn
		g.clear_pad_fn = map.route.clear_pad_fn
		g.tick_fn = map.route.tick_fn
		map.route_teams[team] = g
		map.route_teams_at[team] = at
	return map.route_teams[team]


## The road map `ship` looks dots up in: its team's (today's dots, with the same numbers, and the roads' after them)
## when it asks that one, else today's. The level is the one its brain asks at (PilotAI.route_level).
static func graph(ship: Ship) -> RouteGraph:
	if not on_for(ship.world, ship.team):
		return ship.world.map.route
	var brain := ship.controller as PilotAI
	var lv := brain.route_level(ship) if brain != null else PilotAI.level_of(ship)
	return team_map(ship.world, ship.team) if lv <= RouteGraph.LEVEL_CORVETTE else ship.world.map.route


## Does road `pts` come within ENEMY_REACH of the place `at`?
static func comes_by(at: Vector2, pts: PackedVector2Array) -> bool:
	for i in range(1, pts.size()):
		if at.distance_to(Geometry2D.get_closest_point_to_segment(at, pts[i - 1], pts[i])) <= ENEMY_REACH:
			return true
	return false


## Does road `pts` pass by the enemy's mothership while neither `from` nor `to` is there?
static func passes(ship: Ship, pts: PackedVector2Array, from: Vector2, to: Vector2) -> bool:
	var at := enemy_at(ship.world, ship.team)
	return from.distance_to(at) > ENEMY_REACH and to.distance_to(at) > ENEMY_REACH and comes_by(at, pts)


## Is today's road `usual` (from `from` to `to`, for a ship asking at level `lv`) one the ships' map may better?
static func worth_asking(ship: Ship, usual: PackedVector2Array, from: Vector2, to: Vector2, lv: int) -> bool:
	if lv > RouteGraph.LEVEL_CORVETTE or not on_for(ship.world, ship.team):
		return false
	return usual.is_empty() or RouteGraph.road_length(usual) > DETOUR * from.distance_to(to) or passes(ship, usual, from, to)


## Of today's road `usual` and the ships' map's `other`: `other` when it is flown sooner, or, round a road that passes by
## the enemy's mothership, when it keeps clear of it and needs at most CAP times the seconds. An empty one never wins.
static func choose(ship: Ship, usual: PackedVector2Array, other: PackedVector2Array, from: Vector2, to: Vector2) -> PackedVector2Array:
	if other.is_empty() or other == usual:
		return usual
	if usual.is_empty():
		return other
	var seconds := time(other, ship)
	var today := time(usual, ship)
	if seconds < today or (seconds <= CAP * today and passes(ship, usual, from, to) and not passes(ship, other, from, to)):
		return other
	return usual


## RouteGraph.path_level() over both maps, for the way to a dock (`what` "dock") or out of the rocks ("escape"). From a
## dot that only the ships' map has, only that map is asked.
static func path(ship: Ship, from: Vector2, to: Vector2, lv: int, radius := 0.0, banned := PackedInt32Array(), see := -1.0, what := "") -> PackedVector2Array:
	var first := ship.world.map.route
	var asks := lv <= RouteGraph.LEVEL_CORVETTE and on_for(ship.world, ship.team)
	var road: PackedVector2Array
	if asks and team_map(ship.world, ship.team).dot_at(from) >= first.node_count():
		road = team_map(ship.world, ship.team).path_level(from, to, lv, radius, banned, see)
	else:
		road = first.path_level(from, to, lv, radius, banned, see)
		if asks and worth_asking(ship, road, from, to, lv):
			var usual_no_entry := first.no_entry
			var second := team_map(ship.world, ship.team)
			road = choose(ship, road, second.path_level(from, to, lv, radius, banned, see), from, to)
			first.no_entry = usual_no_entry and second.no_entry
	if watch.is_valid():
		watch.call(ship, road, from, to, what)
	return road


## The rough flying time (real seconds) of road `pts` for `ship`.
static func time(pts: PackedVector2Array, ship: Ship) -> float:
	# A slipping ship's f_max is the lane speed already: its plain one is the measure here.
	var speed := maxf(30.0, ship.f_max_plain if ship.slip else ship.f_max)
	var map: MapInfo = ship.world.map
	var lane_part: WorldSlipstream = ship.world.get_meta(&"slipstream", null)
	var t := 0.0
	for i in range(1, pts.size()):
		var mid := (pts[i - 1] + pts[i]) * 0.5
		var factor := 1.0
		if not map.in_open_lane(mid):
			factor = JungleBigFeature.JUNGLE_SPEED
		elif lane_part != null and lane_part.on_road(ship.team, mid):
			factor = WorldSlipstream.SPEED_MULT
		t += pts[i - 1].distance_to(pts[i]) / (speed * factor)
	return t
