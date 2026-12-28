class_name TeamWaveCall
extends RefCounted
## WHAT THIS IS: the call home against a minion wave (the switch aiw_home, "off" by default). When a wave that we do not
## hold reaches our mothership, two to four of our computer pilots gather behind the hull and fight it together. At most
## one of the top and the bottom pilot is taken, so one side lane keeps its pilot.
##
## HOW IT WORKS: once a second, with the word on, it counts the enemy minions we see (E) and our own (O) within the
## base alarm's radius of the hull. The bell rings at 8 or more with 6 more than ours, and stops once E - O has been 2
## or less for 5 seconds, or the mothership is gone. While it rings the list (`calls`) holds (E - O) / 4 pilots rounded
## up, 2 to 4: those near already, then the middle lane's, the jungle pilot and a side pilot, the farther three only
## when the flight home fits the word's limit ("near" 30 s, "far" 70 s). A far side pilot is called only while the other
## one is on its lane; a ship with torpedoes (it shoots no small minion) and a pilot with a person's order are not
## called. A called pilot flies to a meeting point behind the hull (PilotGoals._pick_station()), round the wave when its
## straight way passes it; once another of our ships is with it there, or after 10 seconds, it goes on to the fight
## point (TeamDefense.meet_point() of the wave's middle), taking on the way only the shots before its nose
## (PilotCombat.steer(); not while the base alarm has its goal). It never sets the base alarm's defend point.
##
## WHO USES IT: TeamState makes one (TeamState.waves) and ticks it; PilotGoals, PilotCombat, PilotTargeting,
## PilotAI, JungleScaleFeature and ComebackBountiesFeature ask it about one pilot.

## The bell rings at this many enemy minions, with this many more than ours ...
const RING_MINIONS := 8
const RING_OVER := 6
## ... and stops once they were this many more or fewer for CALM_S seconds.
const CALM_OVER := 2
const CALM_S := 5
## The last called are let go once fewer have been wanted for this many seconds.
const FEWER_S := 5
## One pilot wanted for each PER_PILOT minions more than ours, FEWEST to MOST.
const PER_PILOT := 4
const FEWEST := 2
const MOST := 4
## The wave's middle: the mean place of the enemy minions within this of the one nearest the hull.
const CLUSTER := 5000.0
## The meeting point: this far behind the hull (under 600 a ship flying there would not steer round the hull), seats
## this far apart across the line.
const MEET_BACK := 800.0
const MEET_STEP := 300.0
## A straight way to the meeting point that passes this near the wave's middle goes round: by a point BESIDE that far off
## it, at least MAP_EDGE inside the map.
const PASS := 2000.0
const BESIDE := 3000.0
const MAP_EDGE := 1000.0
## With another ship of ours this near, at the meeting point, a pilot goes on; else after MEET_WAIT_S seconds there.
const MATE := 1500.0
const MEET_WAIT_S := 10.0
## The longest flight home (seconds) a far pilot is called for, by the switch's word.
const LIMIT_S := {"near": 30.0, "far": 70.0}
## A lane's name in the decision log.
const LANE_WORDS := {"top": "top", "mid": "middle", "bot": "bottom"}

## True while the bell rings.
var ringing := false
## The called pilots, in the order of the call: PilotProfile -> {"came": the match time it came to the meeting point
## (-1 not yet), "gone": it went on, "there": it reached the fight point}.
var calls := {}
## The wave's middle.
var wave := Vector2.INF
## The places of the enemy minions counted last.
var seen := PackedVector2Array()

## Our team, through a weak link (as TeamDefense keeps it).
var _ts_ref: WeakRef
## Seconds until the next look.
var _check_t := 0.0
## E - O of the last count.
var _over := 0
## The radius of the last count.
var _radius := 0.0
## The number of pilots wanted.
var _wanted := 0
## Seconds it has been calm (-1: it is not).
var _calm := -1
## Seconds fewer pilots have been wanted than the list holds (-1: not so).
var _fewer := -1
## The pilots the decision log has named for this call.
var _told := {}


## TeamState makes this part once.
func _init(owner: TeamState) -> void:
	_ts_ref = weakref(owner)


## How many pilots are wanted against `over` enemy minions more than ours.
static func wanted_for(over: int) -> int:
	return clampi(ceili(over / float(PER_PILOT)), FEWEST, MOST)


## One tick of `dt` seconds: update() once a second.
func tick(dt: float) -> void:
	_check_t -= dt
	if _check_t <= 0.0:
		_check_t = 1.0
		update()


## The once-a-second look: ring or stop the bell, then fill the list.
func update() -> void:
	var ts := _ts_ref.get_ref() as TeamState
	var word := Game.variant_for(ts.team, "aiw_home")
	var ms: Mothership = ts.world.mothership(ts.team) if LIMIT_S.has(word) else null
	if ms == null or not ms.alive:
		_stop()
		return
	_count(ts, ms)
	if not ringing:
		if seen.size() < RING_MINIONS or _over < RING_OVER:
			return
		ringing = true
	_calm = _calm + 1 if _over <= CALM_OVER else -1
	if _calm >= CALM_S:
		var lg := AdmiralLog.of(ts.world)
		if lg != null and lg.enabled and not calls.is_empty():
			lg.pilot(ts.team, "the team", "lets %d pilot%s go back: the wave at the mothership is held, %d enemy minions more than ours" % [calls.size(), "" if calls.size() == 1 else "s", maxi(0, _over)], "plan", {"rule": "pilot.wave_over"})
		_stop()
		return
	var now := wanted_for(_over)
	_fewer = _fewer + 1 if now < _wanted else -1
	if now >= _wanted or _fewer >= FEWER_S:
		_wanted = now
		_fewer = -1
	_fill(ts, ms, word)


## Count the minions about the hull and find the wave's middle (kept while we see none).
func _count(ts: TeamState, ms: Mothership) -> void:
	_radius = float(Rules.tune("defend_radius", TeamDefense.DEFEND_RADIUS))
	if ms.global_position.distance_to(ts.world.map.mothership_pos[ts.team]) > 2500.0:
		_radius = minf(_radius, TeamDefense.FORWARD_DEFEND_RADIUS)
	seen = PackedVector2Array()
	var ours := 0
	var lead := Vector2.INF
	var lead_d := INF
	for m: Minion in ts.world.minions:
		if not m.alive:
			continue
		var d := ms.hull_dist(m.global_position)
		if d >= _radius:
			continue
		if m.team == ts.team:
			ours += 1
		elif m.visible_to(ts.team):
			seen.append(m.global_position)
			if d < lead_d:
				lead_d = d
				lead = m.global_position
	_over = seen.size() - ours
	if lead == Vector2.INF:
		return
	var sum := Vector2.ZERO
	var n := 0
	for p: Vector2 in seen:
		if p.distance_to(lead) < CLUSTER:
			sum += p
			n += 1
	wave = sum / float(n)


## The bell stops: the list is emptied and the counts begin anew.
func _stop() -> void:
	ringing = false
	calls.clear()
	_told.clear()
	_wanted = 0
	_calm = -1
	_fewer = -1


## May pilot `p` be on the list? A computer pilot in flight on the lane or jungle job; never the Admiral's ship, a
## crew, a ship with torpedoes, a ship called to a siege, a pilot that follows a person's order, or a seat that follows a
## person's waypoint.
func _may(ts: TeamState, p: PilotProfile) -> bool:
	var s := p.ship
	var brain := ts.world.pilot_ai.get(p) as PilotAI
	if brain == null or p.state != "flying" or s == null or not is_instance_valid(s) or not s.alive or s.controller != brain:
		return false
	if p.is_crew or p.role == "admiral" or (brain.state != "lane" and brain.state != "jungle"):
		return false
	if Ships.has_role(s.hull_id, "torpedo") or (ts.siege_lane != "" and (not s.is_small() or Ships.has_role(s.hull_id, "siege"))):
		return false
	var book := ts.world.pings[ts.team] as PingBook
	var order: Ping = null if book == null else book.newest_order_to(p.slot, ts.world.tick_count)
	if order != null and order.state == PingData.STATE_ACCEPTED:
		return false
	return not (ts.has_waypoint() and ts.waypoint_by_human and (p.slot in [1, 4] or p.role == "flex") and (ts.world.time > 600.0 or not brain.opening_done))


## Is `p` the top or the bottom pilot?
static func _side(p: PilotProfile) -> bool:
	return p.role == "top" or p.role == "bot"


## Is the other side pilot than `p` flying, on the lane job?
func _other_side_held(ts: TeamState, p: PilotProfile) -> bool:
	return ts.world.pilot_ai.keys().any(func(q: PilotProfile) -> bool:
		return q != p and q.team == ts.team and _side(q) and q.state == "flying" and (ts.world.pilot_ai[q] as PilotAI).state == "lane")


## Let go who may not stay and the last called past the number wanted, then call up to that number.
func _fill(ts: TeamState, ms: Mothership, word: String) -> void:
	for p: PilotProfile in calls.keys():
		if not _may(ts, p):
			calls.erase(p)
	while calls.size() > _wanted:
		calls.erase(calls.keys().back())
	var found: Array = []
	var there := 0
	for p: PilotProfile in ts.world.profiles:
		if p.team == ts.team and p.ship != null and is_instance_valid(p.ship) and p.ship.alive and not p.is_crew and ms.hull_dist(p.ship.global_position) < _radius:
			there += 1
	for p: PilotProfile in ts.world.pilot_ai:
		if p.team != ts.team or calls.has(p) or not _may(ts, p):
			continue
		var d := ms.hull_dist(p.ship.global_position)
		var flight := d / Handling.top_speed(p.ship.hull_id)
		var group := 1 if d < _radius else (4 if _side(p) else (3 if p.role == "jungle" else 2))
		if group > 1 and (flight > float(LIMIT_S[word]) or (group == 4 and (p.ship.hull_frac() < 0.5 or not _other_side_held(ts, p)))):
			continue
		found.append([group, flight, p.slot, p])
	found.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] < b[0] if a[0] != b[0] else (a[1] < b[1] if a[1] != b[1] else a[2] < b[2]))
	for row: Array in found:
		var p: PilotProfile = row[3]
		if calls.size() >= _wanted:
			break
		if _side(p) and calls.keys().any(_side):
			continue
		# (One already at the fight stays in it: called again, it does not turn back to the meeting point.)
		var at_fight := p.ship.global_position.distance_to(TeamDefense.meet_point(wave, ms)) < MATE
		calls[p] = {"came": -1.0, "gone": at_fight, "there": at_fight}
		_log_call(ts, p, row[0] == 1, row[1], there, word)


## The decision log's line for a pilot called, once a pilot and call.
func _log_call(ts: TeamState, p: PilotProfile, near: bool, flight: float, there: int, word: String) -> void:
	var lg := AdmiralLog.of(ts.world)
	if lg == null or not lg.enabled or _told.has(p):
		return
	_told[p] = true
	var brain := ts.world.pilot_ai[p] as PilotAI
	var lane: String = LANE_WORDS[brain.goals.lane_id()]
	var job := "clearing camps" if brain.state == "jungle" else "holding the %s lane" % lane
	if near:
		job = "flying to its camps" if brain.state == "jungle" else "flying to the %s lane" % lane
	var text := "%s against a wave over %s: %d enemy minions against %d of ours at the mothership, %d pilots wanted, %d there; its flight takes %d seconds" % [
		"stays at the mothership" if near else "comes home", job, seen.size(), seen.size() - _over, _wanted, there, roundi(flight)]
	lg.pilot(ts.team, PilotLog.who_of(brain), text, "plan", {"rule": "pilot.wave_home", "word": word, "flight": roundi(flight)})


# --- what the pilots ask -----------------------------------------------------------

## Is `p` called?
func holds(p: PilotProfile) -> bool:
	return calls.has(p)


## Is `p` called and not yet at the fight point? PilotCombat.steer() then flies it on past its target. Not while the base
## alarm has its goal: there it fights as ever.
func coming(p: PilotProfile) -> bool:
	var e: Variant = calls.get(p)
	return e != null and not e["there"] and not PilotGoals.alarm_takes(_ts_ref.get_ref() as TeamState, p.ship)


## While the bell rings a docked middle or jungle pilot does not jump away (PilotAI.update_docked()).
func holds_home(p: PilotProfile) -> bool:
	return ringing and (p.role == "mid" or p.role == "jungle")


## Where the called pilot of `ship` flies now (the meeting point, maybe by a point beside the wave; or the fight point
## once it has gone on and is not `falling` back), or Vector2.INF when it is not called.
func goal_of(ship: Ship, falling: bool) -> Vector2:
	var ts := _ts_ref.get_ref() as TeamState
	var e: Variant = calls.get(ship.profile)
	var ms: Mothership = ts.world.mothership(ts.team) if e != null else null
	if ms == null:
		return Vector2.INF
	var away := wave - ms.global_position
	if away.length() < 1.0:
		away = (ts.known_ems()["pos"] as Vector2) - ms.global_position
	var back := -away.normalized()
	var meet := ms.global_position + back * (ms.half_len + MEET_BACK) + back.orthogonal() * float(ship.profile.slot - 2) * MEET_STEP
	var p := ship.global_position
	if not e["gone"] and p.distance_to(meet) < MATE:
		if e["came"] < 0.0:
			e["came"] = ts.world.time
		e["gone"] = ts.world.time - float(e["came"]) >= MEET_WAIT_S or ts.world.ships.any(func(s: Ship) -> bool:
			return s != ship and s.team == ts.team and s.alive and s.global_position.distance_to(p) < MATE)
	if not e["gone"] or falling:
		return _way(p, meet, ms)
	var fight := TeamDefense.meet_point(wave, ms)
	e["there"] = e["there"] or p.distance_to(fight) < MATE
	return fight


## Where a pilot at `p` steers for the meeting point `meet`: there, or, when it is farther from the hull than the wave and
## the straight way passes it, first to a point beside the wave, on the shorter side that is on the map.
func _way(p: Vector2, meet: Vector2, ms: Mothership) -> Vector2:
	if ms.hull_dist(p) <= ms.hull_dist(wave) or Geometry2D.get_closest_point_to_segment(wave, p, meet).distance_to(wave) >= PASS:
		return meet
	var across := (wave - meet).orthogonal().normalized() * BESIDE
	var map := Rect2(0.0, 0.0, MapLayout.W, MapLayout.H).grow(-MAP_EDGE)
	var best := meet
	var best_length := INF
	for side: Vector2 in [wave + across, wave - across]:
		var length := p.distance_to(side) + side.distance_to(meet)
		if map.has_point(side) and length < best_length:
			best = side
			best_length = length
	return best


## The goal of a called pilot with nothing in range: at the fight point, the enemy minion counted nearest to it, else
## `goal` as it is (another order's goal stays).
func hunt_goal(ship: Ship, goal: Vector2) -> Vector2:
	var ts := _ts_ref.get_ref() as TeamState
	var e: Variant = calls.get(ship.profile)
	if e == null or not e["there"] or not goal.is_equal_approx(TeamDefense.meet_point(wave, ts.world.mothership(ts.team))):
		return goal
	var best := goal
	var bd := INF
	for p: Vector2 in seen:
		var d := p.distance_to(ship.global_position)
		if d < bd:
			bd = d
			best = p
	return best
