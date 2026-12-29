class_name DroneSafe
extends RefCounted
## WHAT THIS IS: the safe way of a person's own mining drones (the rule "drone_safe"). A drone without the person's
## order works only a field whose road has no enemy their team knows of, and waits beside the mothership when there is
## no such field.
##
## HOW IT WORKS: for each team with the rule, tick() looks at one field at a time in turn, each about once a second: it
## lists the enemy that team knows of (ships and minions it sees now, turrets it has seen and not since seen gone, the
## mothership where it last saw it) and holds the field as unsafe for HOLD_S when one is within REACH of its road from
## the drop-off point; it also notes the fields whose road is too long. After each round the drones flying out are seen
## to, one a tick, and turned when they fly into danger. No tick does both, so that the work stays small. pick() is the
## choice a drone makes when it sets out. Nothing is read through fog, no random number is drawn, and no fingerprint
## holds any of it.
##
## WHO USES IT: World keeps one (drone_safe); TeamDrones.tick() calls tick(); MiningDrone calls on() and pick(); Help
## and the drone box call words().

## An enemy this near to any stretch of a road makes it unsafe (world units): the longest turret range.
const REACH := 2300.0
## A field stays unsafe this long after the last look that found an enemy in reach (seconds).
const HOLD_S := 20.0
## A drone in flight turns only to a field at most this many seconds of flight further from it than from home.
const DETOUR_S := 30.0
## With no safe field a drone waits this long, then goes by today's choice (seconds). A safe field's road may also be
## this much flight longer, one way, than the shortest road to a field with ore.
const WAIT_S := 90.0
## The mothership's way (world units) after which a road from the drop-off point is found anew.
const MOVED := 500.0

## Per team: the enemy turrets remembered, place -> field id.
var turrets: Array[Dictionary] = [{}, {}]
## Per team: field id -> the match time until which it is unsafe.
var until: Array[Dictionary] = [{}, {}]
## Per team: the fields whose road is too long, field id -> true.
var far: Array[Dictionary] = [{}, {}]
## Per team: field id -> [the road from the drop-off point (thinned), its length, where the mothership then stood].
var roads: Array[Dictionary] = [{}, {}]
## Per team: field id -> the road's length, for the fields with ore.
var lengths: Array[Dictionary] = [{}, {}]
## Per team: the match time of the last look at a field.
var looked := PackedFloat64Array([0.0, 0.0])
## Per team: the seconds from that look to the next.
var pace := PackedFloat64Array([0.0, 0.0])
## Per team: how many looks have been made, which says whose turn it is.
var count := PackedInt32Array([0, 0])
## Per team: the enemy known at the last look.
var seen: Array[Array] = [[], []]
## Per team: the drones still to be seen to after the last round of looks.
var to_turn: Array[Array] = [[], []]
## The stretches measured against an enemy so far (the check reads it).
var tests := 0


## Does the rule steer the free drones of `team`? "on": a person's team; "all" (trials): a computer's team too.
static func on(w: World, team: int) -> bool:
	var value: String = Game.variant_for(team, "drone_safe")
	return value == "all" or (value == "on" and w.teams[team].admiral == "human")


## The sentence Help and the drone box say of the drones without an order: the rule's only where the person is the
## Admiral and the rule is on.
static func words(team: int) -> String:
	var w := Game.world as World
	return MiningDrone.SAFE_WORDS if w != null and w.teams[team].admiral == "human" and on(w, team) else MiningDrone.STAY_WORDS


## The road a drone flies from `from` to ore field `n`. A home field near the drop-off point has no road (one would
## lead over the base): the drone flies straight (MiningDrone._home_near), and one that is farther off flies the road
## towards the drop-off point and leaves out that point itself.
static func road(w: World, from: Vector2, n: ResourceNode) -> PackedVector2Array:
	if n.home != "":
		var drop := w.drop_off_point(n.side, from)
		if n.global_position.distance_to(drop) <= Rules.HOME_STRAIGHT:
			var out := PackedVector2Array()
			if from.distance_to(drop) > Rules.HOME_STRAIGHT:
				out = w.map.route.path(from, drop, true)
			if out.is_empty():
				out = PackedVector2Array([from, drop])
			out[out.size() - 1] = n.global_position
			return out
	return w.map.route.path(from, n.global_position, n.node_kind.begins_with("jungle"))


## `way` without the points that lie on the straight line between their neighbours (within 10 units), such as the dots
## along a lane: the same road in a few long stretches.
static func thin(way: PackedVector2Array) -> PackedVector2Array:
	var out := way.duplicate()
	for i in range(out.size() - 2, 0, -1):
		if out[i].distance_to(Util.closest_on_segment(out[i], out[i - 1], out[i + 1])) < 10.0:
			out.remove_at(i)
	return out


## Of `road_lengths` (field id -> the road's length from the drop-off point), the fields more than WAIT_S of flight
## longer than the shortest, as id -> true.
static func too_far(road_lengths: Dictionary) -> Dictionary:
	var out := {}
	for id: String in road_lengths:
		if float(road_lengths[id]) - float(road_lengths.values().min()) > WAIT_S * float(Structures.MINING_DRONE["speed"]):
			out[id] = true
	return out


## May a drone in flight turn to a field `now` away from it, when the field is `home` from the drop-off point?
static func may_turn(now: float, home: float) -> bool:
	return now - home <= DETOUR_S * float(Structures.MINING_DRONE["speed"])


## Is any enemy of `known` ([place, reach] pairs) within its reach of any stretch of `way`? An enemy outside the road's
## box grown by its reach is not measured.
func near(way: PackedVector2Array, known: Array) -> bool:
	if way.is_empty():
		return false
	var box := Rect2(way[0], Vector2.ZERO)
	for p in way:
		box = box.expand(p)
	for e: Array in known:
		var at: Vector2 = e[0]
		if not box.grow(float(e[1])).has_point(at):
			continue
		tests += way.size() - 1
		for i in range(1, way.size()):
			if at.distance_to(Util.closest_on_segment(at, way[i - 1], way[i])) <= float(e[1]):
				return true
	return false


## Is field `id` unsafe for `team` now?
func blocked(w: World, team: int, id: String) -> bool:
	return w.time < float(until[team].get(id, 0.0))


## The enemy `team` knows of now, as [place, reach] pairs. A place is read only after the sight test.
func known_enemy(w: World, team: int) -> Array:
	var out: Array = []
	var enemy := Rules.enemy_of(team)
	for list: Array in [w.ships, w.minions]:
		for u: Unit in list:
			if u.team == enemy and u.alive and u.visible_to(team):
				out.append([u.global_position, REACH])
	for t in w.turrets:
		if t.team == enemy and t.alive and (t.seen_mask & (1 << team)) != 0:
			turrets[team][t.global_position] = t.node.node_id
	# A remembered turret is forgotten when its place is in sight and no turret of theirs stands there.
	for at: Vector2 in turrets[team].keys():
		if w.vision.is_visible(team, at) and not w.turrets.any(func(t: Turret) -> bool: return t.alive and t.team == enemy and t.global_position == at):
			turrets[team].erase(at)
		else:
			out.append([at, REACH])
	# The mothership where it was last seen, never its live place.
	var ts: TeamState = w.teams[team]
	if ts.ems_t >= 0.0 and not ts.ems_lost:
		out.append([ts.ems_at, REACH + w.mothership(enemy).half_len])
	return out


## Each tick for a team with the rule: look at one field when one is due, else see to one drone that may have to turn.
func tick(w: World, team: int) -> void:
	if not on(w, team):
		return
	if w.time - looked[team] < pace[team]:
		if not to_turn[team].is_empty():
			var waiting: Variant = to_turn[team].pop_back()
			if is_instance_valid(waiting) and waiting.alive:
				_turn(waiting, seen[team])
		return
	var ours := w.nodes.filter(func(node: ResourceNode) -> bool: return not node.ore.is_empty() and not (MapLayout.is_team_kind(node.node_kind) and node.side != team))
	if ours.is_empty():
		return
	var n: ResourceNode = ours[count[team] % ours.size()]
	count[team] += 1
	seen[team] = known_enemy(w, team)
	var at := w.mothership(team).global_position
	var got: Array = roads[team].get(n.node_id, [])
	if got.is_empty() or at.distance_to(got[2]) > MOVED:
		var way := road(w, w.drop_off_point(team, at), n)
		got = [thin(way), RouteGraph.road_length(way), at]
		roads[team][n.node_id] = got
	if near(got[0], seen[team]):
		until[team][n.node_id] = w.time + HOLD_S
	if n.total_ore() >= 80.0:
		lengths[team][n.node_id] = got[1]
	else:
		lengths[team].erase(n.node_id)
	far[team] = too_far(lengths[team])
	# The test match's counter: seconds from 5:00 on in which no field with ore had a safe road.
	if lengths[team].keys().all(func(id: String) -> bool: return blocked(w, team, id)):
		w.teams[team].drone_road["all_blocked_s"] += maxf(0.0, w.time - maxf(looked[team], 300.0))
	looked[team] = w.time
	pace[team] = 1.0 / maxf(4.0, ours.size())
	# A round is done, every field's answer under a second old: the drones may be seen to.
	if count[team] % ours.size() == 0:
		to_turn[team] = w.mining_drones.filter(func(d: MiningDrone) -> bool: return d.team == team)


## The field drone `d` sets out for: the one it keeps while that is safe, else today's score over the safe fields that
## are not too far, which it then keeps. "" = there is none: it waits, WAIT_S at most, then goes by today's choice and
## is not turned round on that trip.
func pick(d: MiningDrone) -> String:
	var w := d.world
	var keeps := d._stays() and not d._lost(w.node_by_id(d.kept))
	if not keeps or blocked(w, d.team, d.kept):
		var got := _best(d)
		if got == "":
			d.wait_since = w.time if d.wait_since < 0.0 else d.wait_since
			if w.time - d.wait_since < WAIT_S:
				return ""
			d.turned = true
			got = d.kept if keeps else WorldMining.best_node_for_drone(w, d.team, d.global_position, d, {}, turrets[d.team].values())
		d.kept = got
	d.wait_since = -1.0
	return d.kept


## Today's score over the fields `d` may pick: safe, and the road not too long.
func _best(d: MiningDrone) -> String:
	var skip: Dictionary = far[d.team].duplicate()
	for id: String in until[d.team]:
		if blocked(d.world, d.team, id):
			skip[id] = true
	return WorldMining.best_node_for_drone(d.world, d.team, d.global_position, d, skip, turrets[d.team].values())


## A drone flying out to a field that has become unsafe, with a known enemy on the road still ahead, turns to the best
## safe field. It goes home when there is none, or when the way there from here has a known enemy in reach or is too
## long. One turn a trip.
func _turn(d: MiningDrone, known: Array) -> void:
	var w := d.world
	var n := w.node_by_id(d.node_id)
	if d.assign != "" or d.state != "out" or d.turned or d.left_out or n == null or not blocked(w, d.team, d.node_id):
		return
	var ahead := PackedVector2Array([d.global_position])
	ahead.append_array(d.path.slice(d.path_i, d.path.size() - 1))
	ahead.append(n.ore_pos[d.rock] if d.rock >= 0 else n.global_position)
	if not near(thin(ahead), known):
		return
	d.turned = true
	w.teams[d.team].drone_road["changes"] += 1
	var to := w.node_by_id(_best(d))
	if to != null:
		var way := road(w, d.global_position, to)
		if not near(thin(way), known) and may_turn(RouteGraph.road_length(way), roads[d.team][to.node_id][1]):
			d.kept = to.node_id
			d.node_id = to.node_id
			d.rock = -1
			d.path = way
			d.path_i = 0
			return
	d._go_home()
