class_name TeamMidCall
extends RefCounted
## WHAT THIS IS: the middle lane keeps its pilots (the switch aiw_mid, "off" by default). From 10:00 the two middle
## pilots fly to their Admiral's waypoint, on whatever lane it stands. With the word "front" a computer Admiral's
## waypoint on another lane takes neither of them while our middle is behind. With "save", after a middle turret of
## ours has fallen, both of them and the jungle pilot hold at our next middle turret for two minutes.
##
## HOW IT WORKS: once a second, with the word on, it takes on every half minute of the match how far our foremost
## middle minion stands (percent of the lane from our own end). The middle is behind once two samples in a row stand
## under FRONT_PCT, and is no longer behind once two stand at it or more. With "save" it also counts our standing
## middle turrets: a fall with one still left, up to SAVE_UNTIL and with our hull whole, begins the hold, which ends
## after SAVE_S, when a sample stands at HALF_PCT or more, or when the last of those turrets is gone. What a person
## says is never touched: a person's waypoint calls as before, and a pilot with a person's accepted order is asked
## nothing.
##
## WHO USES IT: TeamState makes one (TeamState.mid) and ticks it; PilotGoals, PilotLog, ComebackBountiesFeature and
## JungleScaleFeature ask it about one pilot.

## Behind: the middle's front under this many percent of the lane at two samples.
const FRONT_PCT := 45.0
## The hold ends once a sample stands at this many percent or more: our wave is back at the half-way line.
const HALF_PCT := 50.0
## The match seconds between two samples; they fall on 0, 30, 60 and so on.
const SAMPLE_S := 30.0
## How long (match seconds) one fall holds the three pilots.
const SAVE_S := 120.0
## No hold begins after this match second.
const SAVE_UNTIL := 1200.0
## No hold begins with our mothership's hull under this fraction.
const SAVE_HULL := 0.99
## The hold's station: this far (along the lane) on our side of the outermost standing middle turret.
const SAVE_BACK := 600.0
## A minion of ours counts for the front within this of the middle lane's line.
const LANE_NEAR := 2500.0
## The seats of the two middle pilots.
const SEATS := [1, 4]

## The newest sample, in percent of the middle lane (-1: no minion of ours on it).
var front_now := 100.0
## The sample before it.
var front_before := 100.0
## True while our middle is behind.
var behind := false
## The match second the hold runs until (0: none).
var save_until := 0.0
## The hold's station: the distance along the middle lane from our end.
var save_s := 0.0

## Our team, through a weak link (as TeamDefense keeps it).
var _ts_ref: WeakRef
## Seconds until the next look.
var _check_t := 0.0
## The match second of the next sample.
var _next_sample := 0.0
## The decision log has said that this stretch of being behind holds the middle pilots.
var _front_told := false
## Our standing middle turrets at the last look: uid -> distance along the middle lane.
var _turrets := {}
## The match second the running hold began.
var _save_began := 0.0


## TeamState makes this part once.
func _init(owner: TeamState) -> void:
	_ts_ref = weakref(owner)


## One tick of `dt` seconds: update() once a second.
func tick(dt: float) -> void:
	_check_t -= dt
	if _check_t <= 0.0:
		_check_t = 1.0
		update()


## The once-a-second look: the sample of the front, then the word's own part.
func update() -> void:
	var ts := _ts_ref.get_ref() as TeamState
	var word := _word(ts)
	if word == "off":
		_stop()
		return
	var ms: Mothership = ts.world.mothership(ts.team)
	if ms == null or not ms.alive:
		return
	var sampled := ts.world.time >= _next_sample
	if sampled:
		_sample(ts)
	_tell_front(ts, word)
	if word == "save":
		_hold(ts, ms, sampled)


## Does pilot `p` leave the computer's waypoint at `point` and stay with its own lane?
func keeps(p: PilotProfile, point: Vector2) -> bool:
	if holds(p):
		return true
	if not behind or not p.slot in SEATS or p.is_crew:
		return false
	var ts := _ts_ref.get_ref() as TeamState
	return _word(ts) == "front" and ts.world.map.lane_for(point) != "mid" and not _ordered(ts, p)


## Does the hold run for pilot `p`: a middle pilot or the jungle pilot, while it lasts?
func holds(p: PilotProfile) -> bool:
	if save_until <= 0.0 or p.is_crew or not (p.slot in SEATS or p.role == "jungle"):
		return false
	var ts := _ts_ref.get_ref() as TeamState
	return ts.world.time < save_until and _word(ts) == "save" and not _ordered(ts, p)


## The hold's station for `p`, as a distance along the middle lane (-1: not held).
func station_s(p: PilotProfile) -> float:
	return save_s if holds(p) else -1.0


## The rule's word for team `ts`.
func _word(ts: TeamState) -> String:
	return Game.variant_for(ts.team, "aiw_mid")


## Does `p` follow a person's order (the newest one to its seat, accepted)?
func _ordered(ts: TeamState, p: PilotProfile) -> bool:
	var book := ts.world.pings[ts.team] as PingBook
	var order: Ping = null if book == null else book.newest_order_to(p.slot, ts.world.tick_count)
	return order != null and order.state == PingData.STATE_ACCEPTED


## The word off: the start values come back.
func _stop() -> void:
	front_now = 100.0
	front_before = 100.0
	behind = false
	_next_sample = 0.0
	_front_told = false
	save_until = 0.0
	save_s = 0.0
	_turrets = {}


## The hold of "save": end a running one when its time or its reason is over, and begin one when a middle turret has
## fallen since the last look: one that stood then and does not now, whatever was built meanwhile.
func _hold(ts: TeamState, ms: Mothership, sampled: bool) -> void:
	var standing := _standing(ts)
	var fell := false
	for uid: int in _turrets:
		fell = fell or not standing.has(uid)
	_turrets = standing
	if save_until > 0.0:
		if ts.world.time >= save_until:
			_let_go(ts, "the time is up")
		elif sampled and front_now >= HALF_PCT:
			_let_go(ts, "our wave is back at the half-way line")
		elif standing.is_empty():
			_let_go(ts, "the last middle turret fell")
	if not fell:
		return
	if not standing.is_empty() and ts.world.time <= SAVE_UNTIL and ms.hull_frac() >= SAVE_HULL:
		save_until = ts.world.time + SAVE_S
		save_s = maxf(0.0, float(standing.values().max()) - SAVE_BACK)
		_save_began = ts.world.time
		_log(ts, "holds the middle with its middle pilots and the jungle pilot over the waypoint and the camps: a middle turret fell, %d still stand, hull %d percent, %d seconds at most" % [standing.size(), int(ms.hull_frac() * 100.0), int(SAVE_S)], "pilot.mid", "save")
	elif save_until > 0.0:
		_let_go(ts, "another middle turret fell and no new hold may begin")


## The hold ends, for the reason `why`.
func _let_go(ts: TeamState, why: String) -> void:
	save_until = 0.0
	_log(ts, "lets the middle's hold go after %d seconds: %s" % [int(ts.world.time - _save_began), why], "pilot.mid_end", "save")


## Our finished, standing turrets of the middle's lane sites: uid -> how far along the lane.
func _standing(ts: TeamState) -> Dictionary:
	var line := MapLayout.lane_points("mid", ts.team)
	var out := {}
	for t: Turret in ts.world.turrets:
		if t.team == ts.team and t.alive and t.is_built() and t.node != null and t.node.lane == "mid" and MapLayout.is_lane_site_kind(t.node.node_kind):
			out[t.uid] = float(Util.project_on_polyline(t.global_position, line)["s"])
	return out


## Take one sample of the front and judge whether we are behind (between the two it stays what it was).
func _sample(ts: TeamState) -> void:
	_next_sample = (floorf(ts.world.time / SAMPLE_S) + 1.0) * SAMPLE_S
	front_before = front_now
	front_now = _front(ts)
	behind = judged(behind, front_before, front_now)


## Behind or not after the two newest samples `before` and `now`, having been `was` (between the two it stays).
static func judged(was: bool, before: float, now: float) -> bool:
	if now < FRONT_PCT and before < FRONT_PCT:
		return true
	if now >= FRONT_PCT and before >= FRONT_PCT:
		return false
	return was


## How far our foremost living middle minion stands, in percent of the lane from our end (-1: none near the line).
func _front(ts: TeamState) -> float:
	var line := MapLayout.lane_points("mid", ts.team)
	var full := Util.polyline_length(line)
	var best := -1.0
	for m: Minion in ts.world.minions:
		if m.team != ts.team or not m.alive or m.lane != "mid":
			continue
		var at := Util.project_on_polyline(m.global_position, line)
		if float(at["dist"]) <= LANE_NEAR:
			best = maxf(best, float(at["s"]) / full * 100.0)
	return best


## One line when the computer's waypoint on another lane first meets a stretch of being behind (from second 600 on:
## before it no pilot follows that waypoint), and one when that stretch ends.
func _tell_front(ts: TeamState, word: String) -> void:
	if word != "front":
		return
	if not behind:
		if _front_told:
			_front_told = false
			_log(ts, "lets its middle pilots follow the waypoint again: our middle wave stands at %d percent" % int(front_now), "pilot.mid_end", word)
		return
	if _front_told or ts.world.time <= 600.0 or not ts.has_waypoint() or ts.waypoint_by_human or ts.siege_lane != "":
		return
	var lane := ts.world.map.lane_for(ts.waypoint)
	if lane == "mid":
		return
	_front_told = true
	var stands := "no middle wave of ours is out"
	if front_now >= 0.0:
		stands = "our middle wave stands at %d percent of its lane, under %d at two samples" % [int(front_now), int(FRONT_PCT)]
	_log(ts, "keeps its middle pilots at the middle over the waypoint on the %s lane: %s" % [TeamWaveCall.LANE_WORDS.get(lane, lane), stands], "pilot.mid", word)


## A line of the team in the decision log.
func _log(ts: TeamState, text: String, rule: String, word: String) -> void:
	var lg := AdmiralLog.of(ts.world)
	if lg != null and lg.enabled:
		lg.pilot(ts.team, "the team", text, "plan", {"rule": rule, "word": word})
