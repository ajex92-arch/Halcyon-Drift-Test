class_name LaneInfluence
extends RefCounted
## WHAT THIS IS: the computer Admiral's choice of the GOAL LANE (RT8 build 8a): the lane its fleet pushes. The old push
## lane (AdmiralLanes.push_lane) is simply where our furthest minion is; the goal lane is chosen by advantage. It is read
## only while the profile switch fleet_play is on; push_lane() itself is unchanged.
##
## HOW IT WORKS: each lane gets a score from four things, all read through the team view (own units exactly, the enemy as
## far as the team has seen it, faded over memory_fade_s):
##   own strength    our flying ships within the fight area (fleet_area_radius) of the lane's front, by size (1 strike
##                   craft, 2 corvette, 3 frigate, 4 capital, times 0.4 + 0.6 x hull);
##   enemy strength  the enemy ships the team has seen there (TeamView.enemy_near, the view's fade included);
##   own turret cover  our standing lane turrets on the lane (a lane we can fall back into);
##   route danger    the enemy strength seen ahead of the front on the way to their base, and their standing turrets.
## score = own - enemy + COVER x cover - DANGER x (route enemy + TURRET x enemy turrets) + FRONT x front + STICKY (the
## lane held now). The goal lane changes at most once every fleet_goal_hold_s (60 s) unless the base alarm is on: then it
## is the lane the defend point is on, at once. On an exact tie the first of top, middle, bottom wins; with the profile
## row fleet_tie_mid, or for a computer's Admiral with the switch aiw_tie on "mid", the first of middle, top, bottom. The
## lane's "front" is the place of our furthest minion (kept between 15% and 85% of the lane; 30% when we have no minion
## there).
## The part draws no random number and sends no order; of the world it reads one thing, whether a person is the team's
## Admiral (the switch aiw_tie).
##
## THE GUARD OF THE MIDDLE (the rule aiw_lane, "off" | "mid" | "turret", one word for each team): while the middle is
## being lost the goal lane is "mid". Two signs open the guard. A: a finished turret of the middle is gone or fell under
## half its hull (GUARD_HULL) since the last think, one that no enemy wave had passed (TeamView.passed); it holds GUARD_S.
## B (word "mid" only): no finished turret of the middle stands that is not passed, and an enemy wave is or was lately
## under OPEN_LINE. A siege of ours closes it; winning the race on the goal lane keeps it from opening. While it is open
## the fleet stands on THE LINE, the foremost of our places no wave has passed (TeamView.own_places), or goes with our own
## wave while that is farther on and no enemy wave stands behind it.
##
## THE MUSTER (the rule aiw_finish, part B; the row finish_muster, 0 = off): while THE DOOR is open (TeamView.finish_door:
## lanes whose enemy lane turrets are gone), the front of each of its lanes is its MUSTER, whatever our minions do: the
## place finish_muster before the enemy mothership, less fleet_advance_step (which the attack point adds again). The goal
## lane is today's pick when THE DOOR has it, else THE DOOR's best lane, at once; the base alarm and the guard of the
## middle go before it. While the guard is open it keeps the middle's front and area as it sets them.
##
## WHO USES IT: AdmiralFleet (one per team, made only while fleet_play is on); tests/admiral_fleet_check.gd.

## Weights of the score (points of the size count): our cover per turret, the danger per point of enemy strength ahead and
## per enemy turret, the progress bonus (times the front's fraction) and the bonus of the lane held now.
const COVER := 0.5
const DANGER := 0.5  # the danger per point of enemy strength ahead
const TURRET := 1.5  # the danger per enemy turret
const FRONT := 3.0  # the progress bonus (times the front's fraction)
const STICKY := 1.0  # the bonus of the lane held now
## Where along a lane (as fractions beyond the front) the route danger is sampled.
const ROUTE_STEPS := [0.15, 0.30, 0.45]
## The guard of the middle: how long a sign A holds (match seconds), the share of a turret's full hull under which it counts
## as falling, and the share of the middle under which an enemy wave has the road open.
const GUARD_S := 120.0
const GUARD_HULL := 0.5  # under this share of its full hull a turret counts as falling
const OPEN_LINE := 0.30  # a wave under this share of the middle has the road open
## After the fleet has fallen back while it went with our wave, the guard goes with no wave for this long (match seconds):
## it stands on THE LINE. (Without it the posture was asked about THE LINE and about the front of the wave by turns, and the
## fleet flew to and fro.) A guard that closes forgets it.
const GUARD_WAVE_PAUSE_S := 60.0
## The order in which a tie of the goal lane is settled with the profile row fleet_tie_mid or the switch aiw_tie.
const TIE_MID := ["mid", "top", "bot"]

## The game world.
var world: World
## Our team: 0 = Aurelian, 1 = Vhorr.
var team := 0
## The lane helper (fronts and lane points).
var lanes: AdmiralLanes
## What the team knows.
var view: TeamView
## This Admiral's numbers.
var prof: AdmiralProfile
## The goal lane now ("" before the first choice), the match second it was chosen, and how many times it has changed (the
## first choice is not a change).
var goal := ""
var goal_since := -1.0  # the match second it was chosen
var changes := 0  # how many times it has changed
## The last scores, lane -> float, and the last fight-area point of each lane, for the log and the tests.
var scores := {}
var areas := {}  # the last fight-area point of each lane
## Each lane's path and length as our team walks it, kept (they never change), and the fronts worked out at the start of a think.
var _pts := {}  # lane -> its path
var _len := {}  # lane -> its length
var _fronts := {}  # lane -> its front as a fraction, from the last think
## The guard of the middle now: is it open, the share of THE LINE, does the fleet go with our own wave instead, and the
## share of the place the marker goes to.
var guard_open := false
var line_share := 0.0  # THE LINE
var guard_with_wave := false  # the fleet goes with our own wave
var marker_share := 0.0  # where the marker goes
var _wave_after := -INF  # the match second from which the guard may go with a wave again (see GUARD_WAVE_PAUSE_S)
var wave_pauses := 0  # how many such pauses have begun (AdmiralAI places the marker again when one does)
## The thinks with an open guard, in three (their sum is guard_thinks): with our wave, in a pause, holding without either.
var guard_wave_thinks := 0
var guard_pause_thinks := 0
var guard_hold_thinks := 0
## The counts: thinks with an open guard, times it opened, thinks in which only the race question kept it shut, and the
## match second of the first opening (-1.0 for never).
var guard_thinks := 0
var guards := 0  # times it opened
var guard_refused := 0  # only the race question kept it shut
var guard_first_s := -1.0  # the first opening
## The rule aiw_finish: how often part B changed the goal lane to another than today's pick.
var finish_lane_turns := 0
## Our finished turrets of the middle at the last think (uid -> [share, hull share]), whether that list was filled since
## the word was read, and the match second of the last sign A.
var _turrets_before := {}
var _listed := false  # the list was filled since the word was read
var _sign_at := -INF  # the last sign A


## Make the lane choice of team `t` in world `w`. AdmiralFleet makes this once.
func _init(w: World, t: int, l: AdmiralLanes, p: AdmiralProfile) -> void:
	world = w
	team = t
	lanes = l
	view = l.view
	prof = p
	for lane: String in MapLayout.LANE_ORDER:
		_pts[lane] = MapLayout.lane_points(lane, t)
		_len[lane] = Util.polyline_length(_pts[lane])


## The path of `lane` as our team walks it (kept).
func lane_pts(lane: String) -> PackedVector2Array:
	return _pts[lane]


## The point `frac` of the way along `lane` (the same answer as AdmiralLanes.lane_point, from the kept path).
func point_at(lane: String, frac: float) -> Vector2:
	return Util.polyline_at(_pts[lane], float(_len[lane]) * frac)


## The lane the defend point `p` is on: the lane whose path is nearest (the first in the lane order on a tie).
func lane_of_point(p: Vector2) -> String:
	var best := ""
	var best_d := INF
	for lane: String in MapLayout.LANE_ORDER:
		var d := Util.dist_to_polyline(p, _pts[lane])
		if d < best_d:
			best_d = d
			best = lane
	return best


## The fronts of all lanes in one pass over our minions (the same numbers AdmiralLanes.front_frac gives), kept until the next
## think.
func _work_out_fronts() -> void:
	var best := {}
	for lane: String in MapLayout.LANE_ORDER:
		best[lane] = 0.0
	for m in view.own_minions():
		if best.has(m.lane):
			best[m.lane] = maxf(float(best[m.lane]), float(Util.project_on_polyline(m.global_position, _pts[m.lane])["s"]))
	_fronts.clear()
	for lane: String in MapLayout.LANE_ORDER:
		_fronts[lane] = float(best[lane]) / float(_len[lane])


## The front of `lane` as a fraction (our furthest minion; 0.30 for none, kept between 0.15 and 0.85).
func front_of(lane: String) -> float:
	var f: float = float(_fronts[lane]) if _fronts.has(lane) else lanes.front_frac(lane)
	if f <= 0.0:
		return 0.30
	return clampf(f, 0.15, 0.85)


## How far along the path `pts` the first place lies that is within `r` of `p` (25 units late at most), or -1.0 when none
## does. A walk: the distance to `p` falls by no more than the step, so it may jump by what is still missing.
static func first_within(pts: PackedVector2Array, p: Vector2, r: float) -> float:
	var total := Util.polyline_length(pts)
	var s := 0.0
	while true:
		var short := Util.polyline_at(pts, s).distance_to(p) - r
		if short <= 0.0:
			return s
		if s >= total:
			break
		s = minf(s + maxf(short, 25.0), total)
	return -1.0


## The rule aiw_finish, part B: the front of each lane of `lanes_open` is its muster (see the top). A lane that never comes
## within finish_muster of the mothership keeps its front.
func _muster_fronts(lanes_open: Array) -> void:
	var at := view.enemy_ms_pos()
	var step := prof.f("fleet_advance_step")
	var far := prof.f("finish_muster")
	for lane: String in lanes_open:
		var s := first_within(_pts[lane], at, far)
		if s >= 0.0:
			_fronts[lane] = maxf(0.15, s / float(_len[lane]) - step)


## The fight-area point of `lane`: its front.
func area_point(lane: String) -> Vector2:
	return point_at(lane, front_of(lane))


## Our flying ships' strength within `r` of `p` (the size count: 1, 2, 3, 4 times 0.4 + 0.6 x hull), from `ships` (our ships,
## read once by the caller).
static func own_near(ships: Array, p: Vector2, r: float) -> float:
	var sum := 0.0
	for s: Ship in ships:
		if s.global_position.distance_to(p) <= r:
			sum += float(1 + Rules.size_index(s.size_class)) * (0.4 + 0.6 * s.hull_frac())
	return sum


## The scores of all lanes (see the top), lane -> float. `ships` is our live ships, read once by the caller. The enemy
## strength of every place asked about (each lane's front and its route samples) comes from one pass (TeamView.enemy_near_many).
func score_all(ships: Array) -> Dictionary:
	var r := prof.f("fleet_area_radius")
	var points: Array = []
	var fronts := {}
	for lane: String in MapLayout.LANE_ORDER:
		var front := front_of(lane)
		fronts[lane] = front
		points.append(point_at(lane, front))
		for step: float in ROUTE_STEPS:
			points.append(point_at(lane, clampf(front + step, 0.0, 1.0)))
	var enemy_at := view.enemy_near_many(points, r)
	var out := {}
	var k := 0
	for lane: String in MapLayout.LANE_ORDER:
		var area: Vector2 = points[k]
		areas[lane] = area
		var own := own_near(ships, area, r)
		var enemy := float(int(enemy_at[k])) / 1000.0
		k += 1
		var route := 0.0
		for step: float in ROUTE_STEPS:
			route += float(int(enemy_at[k])) / 1000.0
			k += 1
		var cover := float(view.own_turret_points(lane).size())
		var danger := route + TURRET * float(view.enemy_turrets(lane))
		var s := own - enemy + COVER * cover - DANGER * danger + FRONT * float(fronts[lane])
		if lane == goal:
			s += STICKY
		out[lane] = s
	return out


## The score of `lane` alone (the same number score_all gives it).
func score(lane: String, ships: Array) -> float:
	return float(score_all(ships)[lane])


## The goal lane to hold, from the scores (lane -> float). A base alarm with a known lane (`alarm_lane` not "") gives that
## lane at once. With no goal yet the best lane is taken. A goal younger than `hold` seconds (`now - since`) is kept.
## Otherwise the best lane (the first in `order` on a tie).
static func pick(lane_scores: Dictionary, current: String, since: float, now: float, hold: float, alarm_lane: String, order: Array = MapLayout.LANE_ORDER) -> String:
	if alarm_lane != "":
		return alarm_lane
	if current != "" and now - since < hold:
		return current
	var best := current
	var best_s := -INF
	for lane: String in order:
		if lane_scores.has(lane) and float(lane_scores[lane]) > best_s:
			best_s = float(lane_scores[lane])
			best = lane
	return best


## One think of the guard of the middle (see the top): the signs, the guard, THE LINE. `siege` is true while a siege of ours is
## on. It runs before score_all(), and reads the goal lane of the last think.
func _guard_think(now: float, siege: bool) -> void:
	var was_with_wave := guard_with_wave  # (false after a think with no open guard: the state is forgotten then)
	guard_with_wave = false
	var word := view.rule_word("aiw_lane")
	if word == "off":
		guard_open = false
		_listed = false
		_sign_at = -INF
		_wave_after = -INF
		return
	var turrets := view.own_lane_turrets("mid")
	if _listed:
		for uid: int in _turrets_before:
			var was: Array = _turrets_before[uid]
			var lost := not turrets.has(uid) or (float(was[1]) >= GUARD_HULL and float((turrets[uid] as Array)[1]) < GUARD_HULL)
			if lost and not view.passed("mid", float(was[0])):
				_sign_at = now
	_turrets_before = turrets
	_listed = true
	var sign_a := now - _sign_at <= GUARD_S
	var sign_b := word == "mid" and view.wave_near("mid") < OPEN_LINE \
			and not turrets.values().any(func(t: Array) -> bool: return not view.passed("mid", float(t[0])))
	if siege or not (sign_a or sign_b):
		guard_open = false
	elif not guard_open:
		# (We are winning the race: fewer enemy defences on our goal lane than ours on the middle.)
		if goal != "" and goal != "mid" and view.enemy_turrets(goal) < view.own_defences("mid"):
			guard_refused += 1
		else:
			guard_open = true
			guards += 1
			if guard_first_s < 0.0:
				guard_first_s = now
	if not guard_open:
		_wave_after = -INF
		return
	guard_thinks += 1
	line_share = float(view.own_places("mid")[0])
	marker_share = line_share
	var wave := view.own_wave("mid")
	# (With our own wave: taken up when it is ahead of THE LINE with no enemy wave behind it, and then left only when
	# theirs stands more than PASS_BY nearer to our end than ours, when ours stands more than PASS_BY behind THE LINE (the
	# leading wave died and the third minion is a fresh one), or when we have no wave left. The two values cross again and
	# again in a melee, and no squadron is to turn for that. With the wave the place is never nearer home than THE LINE.)
	var theirs := view.enemy_wave("mid")
	if now >= _wave_after and ((wave > line_share and theirs >= wave) or (was_with_wave and wave > 0.0 \
			and not view.beyond("mid", wave, theirs) and not view.beyond("mid", line_share, wave))):
		guard_with_wave = true
		marker_share = maxf(wave, line_share)
		_fronts["mid"] = wave
	if guard_with_wave:
		guard_wave_thinks += 1
	elif now < _wave_after:
		guard_pause_thinks += 1
	else:
		guard_hold_thinks += 1


## The fleet has fallen back while it went with our wave (the posture turned in this think): for GUARD_WAVE_PAUSE_S the guard
## stands on THE LINE, in this think too (the fight area and the marker; the fall back goes there already).
func pause_wave(now: float) -> void:
	_wave_after = now + GUARD_WAVE_PAUSE_S
	wave_pauses += 1
	# (This think was counted as one with a wave; it is the pause's first.)
	guard_wave_thinks -= 1
	guard_pause_thinks += 1
	guard_with_wave = false
	marker_share = line_share
	areas["mid"] = point_at("mid", line_share)


## One think: work out the fronts, settle the guard of the middle, score the lanes and settle the goal lane. `alarm` is
## TeamState.defending (the base alarm); `defend_point` its place; `siege` a siege of ours. Returns the goal lane.
func think(now: float, alarm: bool, defend_point: Vector2, siege: bool = false) -> String:
	_work_out_fronts()
	# aiw_finish, part B: the open lanes' fronts are their musters.
	var door: Array = view.finish_door() if prof.f("finish_muster") > 0.0 else []
	if not door.is_empty():
		_muster_fronts(door)
	var was_open := guard_open
	_guard_think(now, siege)
	scores = score_all(view.own_ships())
	if guard_open and (not guard_with_wave or float(_fronts["mid"]) < line_share):
		areas["mid"] = point_at("mid", line_share)
	# (A guard that closed leaves the goal lane free in this same think.)
	if was_open and not guard_open:
		goal_since = now - prof.f("fleet_goal_hold_s") - 1.0
	var alarm_lane := lane_of_point(defend_point) if alarm and defend_point != Vector2.INF else ""
	if alarm_lane == "" and guard_open:
		alarm_lane = "mid"
	# (With the row fleet_tie_mid, or the switch aiw_tie on "mid" and a computer as the team's Admiral, a tie goes to the
	# middle, then top, then bottom, in all three picks. The switch never while a person is Admiral, a Deputy's think included.)
	var tie_mid: bool = prof.on("fleet_tie_mid") or (Game.variant_for(team, "aiw_tie") == "mid" and str(world.teams[team].admiral) != "human")
	var order: Array = TIE_MID if tie_mid else MapLayout.LANE_ORDER
	# aiw_finish, part B: with no alarm and no guard the goal lane is one of THE DOOR's, at once.
	var turned := false
	if alarm_lane == "" and not door.is_empty():
		var today := pick(scores, goal, goal_since, now, prof.f("fleet_goal_hold_s"), "", order)
		var of_door := {}
		for lane: String in door:
			of_door[lane] = scores[lane]
		# (pick() with no goal takes the best score, `order` on a tie.)
		alarm_lane = today if door.has(today) else pick(of_door, "", 0.0, 0.0, 0.0, "", order)
		turned = alarm_lane != today
	var chosen := pick(scores, goal, goal_since, now, prof.f("fleet_goal_hold_s"), alarm_lane, order)
	if chosen != goal:
		if turned:
			finish_lane_turns += 1
		if goal != "":
			changes += 1
		goal = chosen
		goal_since = now
	return goal