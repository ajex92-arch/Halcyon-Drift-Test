class_name AdmiralFleet
extends RefCounted
## WHAT THIS IS: the computer Admiral's fleet layer (RT8 build 8a): once a think it plays the bought squadrons as one
## fleet, in four jobs. It exists only while the profile switch fleet_play is on (AdmiralAI makes it then); with the switch
## off no object, no order, no read and no random number is added to the match.
##   1. BASE DEFENCE FIRST. While the base alarm is on (TeamState.defending) the fleet declares no push and sends no order:
##      RT5's react_under_attack (AdmiralReactions) calls the squadrons within reach home. A squadron that reaction has
##      called home or sent to fill in for dead pilots (its _called and _filler_id) is never ordered by this layer. Only
##      the goal lane may change at once (LaneInfluence).
##   2. THE GOAL LANE (LaneInfluence): the lane to push, chosen by advantage and held 60 s.
##   3. ATTACK OR RETREAT (AdmiralPosture): our fleet against the enemy in the fight area of the goal lane. Falling back is
##      a Move to the nearest turret of ours, else the base; going in is a Move to the attack point beyond the front of our
##      minions (not past the lane's middle without two squadrons together, never inside an enemy turret's reach without
##      our minions there).
##   4. HELP BEFORE BEING ASKED: a free group of squadrons goes to the lane where our living pilots are most outnumbered by
##      the enemy ships the team sees (RT5 already covers two or more dead pilots). With two lanes in need the lane in worst
##      need goes first and a human pilot's lane wins a tie (profile fleet_help_pilot_first = 0, the recommended rule), or a
##      human pilot's own lane goes first (= 1).
##
## HOW IT WORKS: think() runs after the Admiral's buying (step 8 of AdmiralAI). The "free" squadrons are our bought
## squadrons and ships with a ship alive that RT5 has not called or sent to fill in, in squadron-id order. They are put in
## GROUPS (lists of squadron ids; squadrons within fleet_group_join of each other form one group), and a group's order is
## one order naming all its squadrons, as a human's box-select is. A squadron whose standing order already is a Move to
## the wanted point (within react_resend_dist), or that was ordered less than react_resend_gap_s ago, is not ordered
## again. Every order is a Move from the Admiral's seat through the outbox (AdmiralOutbox, the seat door), so the match
## log's "a" lines and --admiral-replay carry it. Everything is read through TeamView; there is no Input, no frame time in
## any decision (the think's own run time is only measured for stats()), and no random number.
## Build 8b added: the orders cap, the 0.3 s delay and the waiting list by priority (the outbox's full version; orders are put
## on its list during a think and go out at the end of it, and a squadron whose order was dropped may be ordered again at the
## next think), the helper group left out of our strength in the fight area, a squadron that something else ordered (RT5's
## reactions, the stand-in brain) held from this layer's orders for the resend gap (_note_orders), the waypoint and the "lane"
## rally following the goal lane, and the talk lines on the team feed (at most one every fleet_talk_gap_s, none while the
## base alarm is on: "Pushing <lane>", "Fall back to our turrets", "Going back in", "Help coming to <lane>"; the two posture
## lines only while there is a free squadron, and "Going back in" only after a "Fall back" that was said).
## Replay of the goal lane: every change of influence.goal is written to the match log as an `f` line "goal" (_note_goal), and
## --admiral-replay, which runs no think, sets the goal lane from it (replay_goal), so the "lane" rally reads the same goal there.
## The unpark step (profile row fleet_unpark_s, 0 = off): a free squadron parked on its Move's target for that many seconds with an
## enemy ship or minion in reach (profile row fleet_unpark_reach) gets an Attack order on the nearest of either kind. Apart from that
## this layer sends Moves only, the merge step's Merge, the turret step's Attack and the Retreat of the send-home and
## broken-squadron steps.
## The broken-squadron step (only with damage_model on for the team, see _send_broken): a bought squadron or ship, never a
## capital one, at least half of whose living ships HurtRule would send home (and none that could not get there) is sent
## home with one Retreat to dock, where it comes out new. It is left out of the rest of that think and out of
## free_squads while it flies (for HOME_LIMIT_S, while a ship of it is aboard, or while the assault is on). If it docks
## short of a ship and the yard has not begun its refit after BROKEN_REFIT_WAIT_TICKS, the refit is cancelled and it
## launches short. None is sent while the assault is on, never one of a human Admiral's team.
## The merge step (profile row fleet_merge, 0 = off): when two free squadrons of one ship type have both lost ships (one ship alive or
## more, fewer than the squadron's maximum), stand in one group (fleet_group_join) and no enemy ship or minion the team sees now is within
## fleet_unpark_reach of the group's centre, the one with fewer living ships is merged into the other (the lower id is the host on a tie):
## one Merge order a think, the first pair in squadron-id order. A squadron in the helper group of the last think, on an unpark job or
## ordered less than react_resend_gap_s ago is left alone; the pair gets no Move or Attack from this layer in the think that merged it.
## Ships that do not fit stay in the donor's squadron. Called after the retreat branch of _play; no random number is used.
## The siege step (TeamState.siege_fleet, --no-siege-fleet turns it off; computer Admirals only): while an assault on the enemy
## mothership is on and the mothership is not lost, every free squadron of frigates or capital ships is taken out of help and
## the goal lane: it gets an Attack on the mothership while the team sees it, else a Move to where it is remembered
## (SIEGE_NEAR). It obeys the base alarm and the fall-back like any squadron. When the assault ends it is sent to its rally
## point once, and the goal lane takes it back after the resend gap. No random number is used.
## The send-home step (profile row fleet_sendhome, 0 = off; it needs fleet_merge): when a merge this layer sent has landed (the host has more living ships than when the MERGE was sent) and both squadrons were below half strength before it (living ships x 2 below the maximum), the host is ordered home with one Retreat order (PRI_RETREAT, which "sendhome"), at most once in react_resend_gap_s, so it docks and refills (DockRefit). A squadron on its way home under that Retreat is left out of free_squads for HOME_LIMIT_S seconds from the think that saw the merge land; then it is free again. Never for a human Admiral's team. No random number is used.
## The finishing step (the rule aiw_finish, "off" by default, never for a person's team; see _finish()): while a lane is
## open (TeamView.finish_door()) the squadrons near the enemy mothership wait at the muster (LaneInfluence) until a group
## of them is strong enough, then they are the assault's: Bombers first, the others in time to draw the fire. A squadron
## of the assault is out of help, the goal lane's orders, merging and sending home; the assault ends with the door, a
## retreat, its losses or a mothership whose hull no longer falls. The siege owns its big ships first, and one it has just
## let go is not taken for FINISH_SIEGE_REST_S. No fill-in takes a squadron of the assault. No random number.
## The rule aiw_arrive (arrive_word(), "off" by default, never for a person's team). Word "help": nobody is sent to help
## who cannot be there in HELP_REACH_S; a group sent is kept until every squadron of it has been there HELP_STAY_S (at most
## HELP_MAX_S on the way), its place follows the pilots only HELP_FOLLOW far; the base alarm ends it; a group with no free
## squadron left is not replaced in that think. Word "push": the note of _push_keeps(), by which a fleet that has gone past
## the goal lane's middle together keeps "together" while newcomers are still on their way.
## The turret step (the switch aiw_siegehelp, "off" by default, never for a person's team): when the goal lane's first
## enemy turret is seen with our minions in its range (siege_turret), two or more squadrons near it get one Attack on it
## with the order setting `turret` 1 (_take_turret). While a squadron stands that order it counts for "together" and gets
## no other order of the play; the fall back, help, a Retreat home, the siege and the alarm's calls replace it as any
## order. With no minion of ours left in the turret's range it gets a Move back (_end_turret_jobs).
##
## WHO USES IT: AdmiralAI makes one when fleet_play is on (AdmiralAI.fleet) and calls think() after step 8;
## tests/admiral_fleet_check.gd and tests/aiw_arrive_check.gd check it; tests/admiral_audit.gd prints stats();
## AdmiralReactions asks arrive_word(), in_time() and still_held() for the squadron that fills in.

## How near a pilot is to a lane's path to count as on that lane (world units).
const LANE_BAND := 3000.0
## The share of fleet_help_edge below which a helper group is let go (so help does not flap at the edge).
const HELP_KEEP := 0.5
## Seconds a merged squadron may stay on its way home, counted from the think that saw its merge land; then this layer treats it as free again (a stand-in, the AI week tunes it).
const HOME_LIMIT_S := 240.0
## Ticks the refit of a squadron sent home as broken may wait unstarted before this layer cancels it, and the squadron
## launches short (30 s; DRAFT).
const BROKEN_REFIT_WAIT_TICKS := 30 * 60
## How near to the remembered mothership a squadron of the siege step must be ordered before its Move counts as standing
## (world units; a jammed frigate sees only about 675).
const SIEGE_NEAR := 500.0
## The word help of aiw_arrive: a squadron is sent only when the middle of its ships reaches the place in this many seconds
## at its hull's top speed.
const HELP_REACH_S := 30.0
## ... it is kept this many match seconds after it has been there,
const HELP_STAY_S := 10.0
## ... and at most this many on the way, from the first think that saw it under its Move.
const HELP_MAX_S := 60.0
## ... its place follows our pilots only this far from the place first named (world units).
const HELP_FOLLOW := 8000.0
## The word push: the share of the squadrons that push that has to be in, counted by heads.
const PUSH_KEEP := 0.25
## The two posture lines of the talk.
const FALL_BACK_LINE := "Fall back to our turrets"
const GOING_IN_LINE := "Going back in"
## The talk line when the guard of the middle (aiw_lane) changed the goal lane.
const DEFENDING_MID_LINE := "Defending mid"
## aiw_lane: a Move to THE LINE counts as there already only within this (a first try; see _attack()).
const LINE_NEAR := 300.0
## aiw_finish: the match seconds a squadron the siege step has just let go is not taken into the assault, so that its Move to
## its rally point is not undone.
const FINISH_SIEGE_REST_S := 60.0
## aiw_siegehelp: this many living minions of ours in a turret's range before squadrons are sent at it (they stay until
## none is left); the turret stands this far or more from the enemy mothership's hull; the Move back ends this far past
## fleet_turret_reach of every enemy turret.
const TURRET_MINIONS := 3
const TURRET_HULL_CLEAR := 4000.0
const TURRET_BACK := 50.0

## The game world.
var world: World
## Our team: 0 = Aurelian, 1 = Vhorr.
var team := 0
## The lane helper.
var lanes: AdmiralLanes
## What the team knows.
var view: TeamView
## The reactions part: its _called and _filler_id name the squadrons this layer never orders.
var react: AdmiralReactions
## This Admiral's numbers.
var prof: AdmiralProfile
## The goal lane choice, the attack or retreat state and the door the orders go through.
var influence: LaneInfluence
var posture: AdmiralPosture  # the attack or retreat state
var outbox: AdmiralOutbox  # the door the orders go through
## How many times think() has run.
var thinks := 0
## Squad id -> the match second this layer last ordered it (or last saw something else order it: see _note_orders).
var _sent := {}
## Squad id -> the "tick" of the standing order this layer last saw on that squadron (-1 for none).
var _seen := {}
## Squad id -> true while the squadron has had no standing order at two looks in a row (the "unordered" count).
var _unordered := {}
## The talk lines of the think now going, as [rank, text] (rank 0 posture, 1 goal lane, 2 help), and the match second the last
## line was spoken (a long time ago to start with).
var _lines: Array = []
var _said_at := -1000000.0  # the match second the last line was spoken
## The posture line spoken last (FALL_BACK_LINE or GOING_IN_LINE), "" for none yet. Talk only: not hashed, recorded or saved.
var _posture_said := ""
## Squad id -> the match second this layer first saw the squadron parked on its Move's target (the unpark step; empty while the row is 0).
var _parked_since := {}
## Host squad id -> [the host's living ships when the MERGE was sent, the match second it was sent], for a merge of two squadrons that were each below half strength (the send-home step; empty while the row fleet_sendhome is 0).
var _merge_marks := {}
## Squad id -> [the match second its merge was seen to land, the match second its Retreat was last sent (-1000000.0 for none yet)] (the send-home step).
var _home := {}
## The send-home numbers: half a squadron's size and HOME_LIMIT_S, or a test's own.
var _home_share := 0.5
var _home_limit := HOME_LIMIT_S
## Squad id -> [the match second its Retreat as a broken squadron was last sent, true once it was seen under it, the tick
## it was sent].
var _broken := {}
## Squad id -> the entry of _broken a Retreat of the think now going replaced (put back when the order is dropped).
var _broken_before := {}
## The helper group: {"lane": String, "ids": Array, "point": Vector2}; empty for none. With the word help also "since" and
## "there" (the match seconds of the first think that saw it under its Move, and of its arrival; -1.0 for not yet) and
## "first" (the place first named).
var _help := {}
## The word push: the goal lane of the note ("" for none) and who is in (squad id -> true).
var _push_lane := ""
var _push_in := {}
## The match second of the first think in which a test of aiw_arrive answered other than today's rule (-1.0 for never).
var arrive_first_s := -1.0
## Squad id -> the point (as an order holds it) of the last Move the siege step sent it, or null for an Attack: the
## squadrons to call off when the assault ends.
var _siege_ids := {}
## aiw_finish, the assault: squad id -> true once it is released (else it waits at the muster). AN ASSAULT IS ON while the
## list holds an id.
var _finish_ids := {}
## THE DOOR as this think found it (the lanes that count as open; none = closed, and always with the word off).
var _finish_door: Array = []
## The clock of the patience: thinks in which a group had the halves, one less for each without.
var _finish_wait := 0
## The match second before which nobody is taken, after a stall.
var _finish_paused_until := -1000000.0
## Of the assault now on: it has had Bombers; the mothership's hull at the last think; the seconds without a fall (alarm
## thinks do not count); the match second of the last think that looked.
var _finish_had_bombers := false
var _finish_hull_seen := 1.0  # the hull's share at the last think of the assault
var _finish_still := 0.0  # seconds without a fall
var _finish_looked_at := 0.0  # the last think that looked
## This think: there was a party and nobody of it was taken.
var _finish_left_out := false
## Why nobody of the party was taken at the last think that asked ("" when somebody was taken or there was no party).
var finish_why := ""
## aiw_finish: squad id -> the match second the siege step let it go (see FINISH_SIEGE_REST_S).
var _siege_freed := {}
## The last groups, Array of {"ids": Array, "centre": Vector2}.
var groups: Array = []
## Counters by name (see stats()). Those of aiw_finish (finish_*) are whole numbers but for these: finish_first_s and
## finish_door_first_s (the match seconds of the first start and of the first door think; absent for never),
## finish_start_power (the groups' strength at the starts, summed), finish_most_power (the strongest group of any door
## think) and finish_hull (the share of its hull the enemy mothership lost while an assault was on).
var counters := {}
## The longest think and the sum of all thinks, in microseconds (measured, never read by a decision).
var think_us_max := 0
var think_us_sum := 0  # the sum of all think times, in microseconds
## How many thinks took longer than 2 ms (measured wall time, so a busy PC adds to it).
var think_over_2ms := 0
## How many thinks took longer than 2 ms without the time the order queue spent carrying the orders out, the longest of that time in one think, and the time spent on orders in the think now going.
var decide_over_2ms := 0
var send_us_max := 0  # the longest order-carrying time in one think
## How many thinks spent more than 2 ms in end_think (the order-carrying time, _send_us), and the sum of that time over all thinks, in microseconds (for the mean).
var send_over_2ms := 0
var send_us_sum := 0  # the sum of the order-carrying times of all thinks
var _send_us := 0  # the order-carrying time of the think now going
## Our minions' places and the think they were worked out in (see _minion_points).
var _mp: Array = []
var _mp_think := -1  # the think the places were worked out in


## Make the fleet layer of team `t` in world `w`. AdmiralAI makes this once, only while fleet_play is on. `r` is the
## reactions part of the same Admiral (null in a test with no reactions: nothing is then called or filling in).
func _init(w: World, t: int, l: AdmiralLanes, r: AdmiralReactions, p: AdmiralProfile) -> void:
	world = w
	team = t
	lanes = l
	view = l.view
	react = r
	if r != null:
		r.assault = _finish_ids  # aiw_finish: the same list, only ever changed in place
	prof = p
	influence = LaneInfluence.new(w, t, l, p)
	posture = AdmiralPosture.new(w, t, l, p)
	outbox = AdmiralOutbox.new(w, t, p)
	_home_share = AiSet.value(t, "sendhome_share", 0.5)
	_home_limit = AiSet.value(t, "sendhome_limit_s", HOME_LIMIT_S)


## One think, called after step 8 of AdmiralAI's list.
func think(ts: TeamState) -> void:
	var t0 := Time.get_ticks_usec()
	_send_us = 0
	thinks += 1
	var now := world.time
	_note_orders(now)
	outbox.begin_think()
	_lines.clear()
	var alarm := ts.defending(now)
	var goal_before := influence.goal
	var guard_was_open := influence.guard_open
	influence.think(now, alarm, ts.defend_point, ts.siege_lane != "")
	# aiw_lane: an old note of the word push must not hold a squadron after the guard; the fill-in hears of the guard.
	if influence.guard_open and not guard_was_open:
		_wipe_push()
	if react != null:
		react.guard_mid = influence.guard_open
	if influence.goal != goal_before:
		_note_goal()
	var goal_text := goal_line(goal_before, influence.goal)
	# aiw_lane: the guard of the middle changed the lane.
	if goal_text != "" and influence.guard_open and influence.goal == "mid":
		goal_text = DEFENDING_MID_LINE
	if goal_text != "":
		_line(1, goal_text)
	# First, in an alarm too: an assault that is over lets its squadrons go.
	_release_siege(ts, now)
	# aiw_finish: the door, what the assault has done since the last think, and who leaves it, in an alarm too.
	_finish_door = view.finish_door()
	_finish_watch(now, alarm)
	# aiw_siegehelp: a squadron at a turret our minions have left comes back, in an alarm too.
	_end_turret_jobs(now)
	if alarm:
		# Base defence first: RT5's reaction calls the squadrons within reach; this layer declares no push and orders nobody.
		_bump("alarm_thinks")
		# aiw_arrive: the alarm ends the help group (today it lies here and lives on) and the note of the push.
		if _arrive("help") and not _help.is_empty():
			_help = {}
			_differs(now)
		if _arrive("push"):
			_wipe_push()
	else:
		_play(now)
	# (In an alarm too: a docked squadron waits for nobody.)
	_cancel_broken_refits()
	_finish_tally(now, alarm)  # aiw_finish: every door think is counted once
	# The waiting list goes out now (the cap, the delay and the priorities are the outbox's); a squadron whose order was
	# dropped may be ordered again at the next think, not only after the resend gap.
	var s0 := Time.get_ticks_usec()
	var dropped := outbox.end_think()
	_send_us += Time.get_ticks_usec() - s0
	for id: int in dropped:
		_sent.erase(id)
		# (A Retreat home that was dropped is asked for again. A dropped renewal leaves the old one standing: its entry
		# comes back.)
		if _broken.has(id) and float((_broken[id] as Array)[0]) == now:
			if _broken_before.has(id):
				_broken[id] = _broken_before[id]
			else:
				_broken.erase(id)
	if outbox.last_refused > 0:
		_bump("refused", outbox.last_refused)
	# One talk line at most, the lowest rank of the think; none while the base alarm is on (RT5 speaks its own then).
	if not alarm:
		_speak(now)
	_lines.clear()
	var us := Time.get_ticks_usec() - t0
	think_us_sum += us
	think_us_max = maxi(think_us_max, us)
	if us > 2000:
		think_over_2ms += 1
	# The part of the think that was the order queue carrying the orders out (not this layer's own deciding).
	send_us_max = maxi(send_us_max, _send_us)
	send_us_sum += _send_us
	if _send_us > 2000:
		send_over_2ms += 1
	if us - _send_us > 2000:
		decide_over_2ms += 1


## Look at the standing order of every bought squadron of ours that has a ship alive (the start of every think, the alarm's
## included). A standing order of a bought squadron holds no id, only its "tick" (the apply tick, SquadOrders._handle_bought).
## One whose tick changed since the last look and is not among the apply ticks of this layer's own orders
## (AdmiralOutbox.own_ticks) was ordered by something else (RT5's reactions or the stand-in brain): it is marked as just
## ordered, so the resend gap holds it from the fleet's orders. A squadron seen for the first time is only recorded.
func _note_orders(now: float) -> void:
	var ids: Array = world.squads.keys()
	ids.sort()
	for id: int in ids:
		var rec: Squad = world.squads[id]
		if rec.team != team or not SquadOrders.is_bought(rec) or _ships_of(rec).is_empty():
			continue
		var tk := int(rec.order.get("tick", -1)) if not rec.order.is_empty() else -1
		if _seen.has(id) and tk != int(_seen[id]) and tk != -1 and not outbox.own_ticks(id).has(tk):
			_sent[id] = now
		# No order at this look and none at the last one either: a whole think went by without the squadron getting one (an order
		# of this think is only carried out at its end, or 18 ticks later, so the count cannot be taken at the end of the think).
		if tk == -1 and _seen.has(id) and int(_seen[id]) == -1:
			_unordered[id] = true
		else:
			_unordered.erase(id)
		_seen[id] = tk


## The squadrons this layer may order, in id order: our bought squadrons and ships with a ship alive that RT5 has not
## called home and has not sent to fill in.
## On a human Admiral's team (the deputy plays it while the human is away) a squadron whose standing order is a Retreat, the
## pull-back rule's or the human's own, is not free either: a Move from this layer would replace the Retreat, and the rule
## would read that as the Admiral's cancel. A computer team's squadron under a Retreat stays free (its own send-home
## squadrons are left out by _going_home). Nor, while SquadronRules.DEPUTY_LEAVES_ORDERED is true, is one under a
## person's Move, Hold, Attack or Stop free to the deputy, running or waiting behind another order.
func free_squads() -> Array[Squad]:
	var out: Array[Squad] = []
	var ids: Array = world.squads.keys()
	ids.sort()
	for id: int in ids:
		var rec: Squad = world.squads[id]
		if rec.team != team or not SquadOrders.is_bought(rec) or _ships_of(rec).is_empty():
			continue
		if react != null and (react._called.has(rec.id) or react._filler_id == rec.id or react.wave_holds(rec.id) or react.post_holds(rec.id)):
			continue
		if str(world.teams[team].admiral) == "human" and str(rec.order.get("kind", "")) == OrderKinds.RETREAT:
			continue
		if _going_home(rec):
			continue
		# The deputy leaves what the person placed: their Move, Hold, Attack or Stop, running or waiting (the mark "person",
		# which no computer team's order carries).
		if SquadronRules.DEPUTY_LEAVES_ORDERED and Deputy.computer_seat(world, team) == OrderKinds.DEPUTY_SEAT \
				and SquadronThink.person_rules(world, team) and SquadronThink.has_persons_order(rec):
			continue
		out.append(rec)
	return out


## The groups of `recs`: squadrons within fleet_group_join of a squadron of a group join it (squadron-id order, so the same
## match always makes the same groups). Each group is {"ids": Array of squad ids, "centre": Vector2 (the mean of its
## squadrons' places)}.
func make_groups(recs: Array[Squad]) -> Array:
	var join := prof.f("fleet_group_join")
	var sets: Array = []
	for rec: Squad in recs:
		var c := _centre_of(_ships_of(rec))
		var placed := false
		for g: Dictionary in sets:
			for gc: Vector2 in g["cs"]:
				if gc.distance_to(c) <= join:
					(g["ids"] as Array).append(rec.id)
					(g["cs"] as Array).append(c)
					placed = true
					break
			if placed:
				break
		if not placed:
			sets.append({"ids": [rec.id], "cs": [c]})
	var out: Array = []
	for g: Dictionary in sets:
		var sum := Vector2.ZERO
		for gc: Vector2 in g["cs"]:
			sum += gc
		out.append({"ids": g["ids"], "centre": sum / float((g["cs"] as Array).size())})
	return out


## Our side's strength for the posture: every ship of the free squadrons `free` wherever it is (it is ours to bring), and every
## other ship of ours in the fight area around `area`. The helper group that is out now (_help["ids"] as the last think left
## it; none when _help is empty) is not in the fight area: its ships add no power, and are marked so the second loop does not
## count them either. So are the ships of the broken squadrons: those being sent home now (`leaving`) and those on the way.
## While aiw_lane guards the middle help goes to the middle only and only to a place in the fight area (_help_think), so a
## helper's ship counts wherever it is, as a free squadron's does. (Without that the posture read our strength as 0.00 beside
## the helpers and turned the fleet back.)
func own_strength(free: Array[Squad], area: Vector2, leaving: Array = []) -> float:
	var r := prof.f("fleet_area_radius")
	var helping := {}
	for hid: int in _help.get("ids", []):
		helping[hid] = true
	var members := {}
	for id: int in world.squads:
		var gone: Squad = world.squads[id]
		if leaving.has(id) or _broken_home(gone):
			for s: Ship in _ships_of(gone):
				members[s.uid] = true
	var own := 0.0
	for rec: Squad in free:
		var away := helping.has(rec.id)
		for s: Ship in _ships_of(rec):
			members[s.uid] = true
			if not away or influence.guard_open:
				own += _power(s)
	for s: Ship in view.own_ships():
		if not members.has(s.uid) and s.global_position.distance_to(area) <= r:
			own += _power(s)
	return own


## The play of a quiet think (no base alarm): posture, then retreat or help and attack.
func _play(now: float) -> void:
	# aiw_lane: while the guard of the middle is open a group out for another lane is let go first, so that its ships are
	# counted again before the posture is asked (one that aiw_arrive's word help keeps, too), and so is every fill-in,
	# one on the middle too. (The reactions ran first in this think and saw the guard of the last one: this layer lets it
	# go.)
	if influence.guard_open:
		if not _help.is_empty() and str(_help.get("lane", "")) != "mid":
			_help = {}
		if react != null:
			react.let_filler_go()
	var free := free_squads()
	# Broken squadrons go home first: the rest of the play is made without them, the helper group too.
	# (aiw_fleetwave: a squadron held at a wave is not free, but its Retreat for damage goes first: it is let go. So is
	# one held at a post or home turret, aiw_postcall.)
	var due := free
	if react != null:
		var held := react.wave_squads()
		held.append_array(react.post_held_squads())
		held = held.filter(func(rec: Squad) -> bool: return not _going_home(rec))
		if not held.is_empty():
			due = free.duplicate()
			due.append_array(held)
	var broken := _send_broken(due, now)
	for id: int in broken:
		if react != null:
			react.wave_let_go(id)
			react.post_let_go(id)
	if not broken.is_empty():
		free = free.filter(func(rec: Squad) -> bool: return not broken.has(rec.id))
		for id: int in broken:
			_finish_ids.erase(id)  # aiw_finish: it goes home (its Retreat keeps its resend gap)
		if not _help.is_empty():
			var helping: Array = (_help["ids"] as Array).filter(func(id: int) -> bool: return not broken.has(id))
			# (With the word help an emptied group is passed on: _help_think picks nobody new in this think.)
			if helping.is_empty() and not _arrive("help"):
				_help = {}
			else:
				_help["ids"] = helping
	groups = make_groups(free)
	var goal := influence.goal
	var area: Vector2 = influence.areas[goal] if influence.areas.has(goal) else influence.area_point(goal)
	# aiw_lane: a group that may not be out under the guard (see _help_may_be_out) is let go before it is counted. Counted
	# are the free squadrons that are still in it, out of all the free ones; _help_think takes its half of the same number.
	if influence.guard_open and not _help.is_empty():
		var there := free.filter(func(rec: Squad) -> bool: return (_help["ids"] as Array).has(rec.id)).size()
		if not _help_may_be_out(_help["point"], there, free.size()):
			_help = {}
	var own := own_strength(free, area, broken)
	var enemy := posture.enemy_power(area)
	var switches_before := posture.switches
	var state := posture.think(now, own, enemy)
	# The line is about the fleet falling back or going in, so with no free squadron there is nothing to say.
	if posture.switches != switches_before and not free.is_empty():
		_talk_posture(now)
	_bump(state + "_thinks")
	if free.is_empty():
		# (aiw_postcall: the squadron held at a post or home turret may still go home to refill.)
		if react != null and not react.post_held_squads().is_empty():
			_send_home_held(free, now)
		_finish_end()
		if _arrive("help") and not _help.is_empty():
			_help = {}
			_differs(now)
		if _arrive("push"):
			_wipe_push()
		return
	# aiw_lane: a fall back made while the guard went with our wave ends that for a while, from this think on, when the front
	# is the cause: against the enemy at THE LINE the same strength would have held. (An empty fleet starts nothing.)
	if posture.switches != switches_before and state == AdmiralPosture.RETREAT and influence.guard_open and influence.guard_with_wave \
			and AdmiralPosture.ratio_of(own, posture.enemy_power(influence.point_at("mid", influence.line_share))) >= prof.f("fleet_retreat_below"):
		influence.pause_wave(now)
	if state == AdmiralPosture.RETREAT:
		_help = {}
		_wipe_push()
		# aiw_finish: a retreat ends the assault before the fall-back is ordered (the pause after a stall stays).
		_finish_end()
		_finish_wait = 0
		_retreat(free, now)
		return
	var homed := _send_home_held(free, now)
	var merged := _merge_short(free, now)
	merged.append_array(homed)
	var left: Array[Squad] = []
	for rec: Squad in free:
		if not merged.has(rec.id):
			left.append(rec)
	var sieging := _siege_bigs(left, now)
	if not sieging.is_empty():
		left = left.filter(func(rec: Squad) -> bool: return not sieging.has(rec.id))
	# aiw_finish: the assault, behind the siege's step. Its squadrons are out of `left` as the siege's are.
	_finish(left, sieging, now)
	if not _finish_ids.is_empty():
		left = left.filter(func(rec: Squad) -> bool: return not _finish_ids.has(rec.id))
	if not merged.is_empty() or not sieging.is_empty() or not _finish_ids.is_empty():
		# The helper group is picked from the groups: the squadrons that were just merged, the siege's and the assault's
		# leave them for this think.
		groups = make_groups(left)
	var helpers := _help_think(left, now, {}, free.size())
	var rest: Array[Squad] = []
	var jobs: Array[Squad] = []
	var released: Array[Squad] = []  # under orders of their own (aiw_finish: the assault's; aiw_siegehelp: a turret job)
	var turrets_on := view.rule_word("aiw_siegehelp") == "on"
	for rec: Squad in free:
		# aiw_siegehelp: a squadron at a turret comes first here: it counts for "together" and gets no order of this play.
		if turrets_on and turret_job(world, rec) != null:
			released.append(rec)
		elif _finish_ids.get(rec.id, false):
			released.append(rec)
		elif not helpers.has(rec.id) and not _on_unpark_job(rec) and not merged.has(rec.id) and not sieging.has(rec.id):
			rest.append(rec)
		elif SquadronThink.is_unpark_job(rec.order):
			jobs.append(rec)
	if turrets_on:
		_take_turret(rest, released, goal, now)
	_attack(rest, goal, now, jobs, released)
	_unpark(rest, now)
	_end_jobs_under_turret(jobs, now)
	# The idle count: a free squadron that has had no standing order for a whole think (see _note_orders).
	for rec: Squad in free:
		if _unordered.has(rec.id):
			_bump("unordered_squad_thinks")


## Fall back: every group goes to the nearest turret of ours (the base when none stands); groups with the same place
## are one order.
func _retreat(free: Array[Squad], now: float) -> void:
	var by_point := {}
	var order_of_points: Array = []
	for g: Dictionary in make_groups(free):
		var dest := posture.fall_back_point(g["centre"], "mid" if influence.guard_open else "")
		var key := "%d,%d" % [roundi(dest.x), roundi(dest.y)]
		if not by_point.has(key):
			by_point[key] = {"dest": dest, "ids": []}
			order_of_points.append(key)
		(by_point[key]["ids"] as Array).append_array(g["ids"])
	for key: String in order_of_points:
		var entry: Dictionary = by_point[key]
		var ids: Array = entry["ids"]
		ids.sort()
		_dispatch(AdmiralOutbox.PRI_RETREAT, "retreat", entry["dest"], ids, now,
			"sends %d squadrons back to the nearest turret of ours or the base" % ids.size(), "holding the lane",
			"our fleet is %d%% of the strength in the fight area, under the %d%% line" % [roundi(posture.ratio * 100.0), roundi(prof.f("fleet_retreat_below") * 100.0)],
			# (aiw_lane: with the guard open the place is taken exactly, tolerance 0. Behind the home point lies the
			# mothership, and the home point is 1,800 from it, under the 2,000 resend distance: a squadron standing on the home
			# point would count as there already and the Move to the mothership would never be sent.)
			0.0 if influence.guard_open else -1.0)


## Go in: the squadrons `rest` all go to the attack point of the goal lane. The squadrons `jobs`, away on an unpark job, are
## not ordered but count with them for "together", each at the place where its job began (the engine's note unpark_from), so
## that sending one does not call the others back. The squadrons `released`, under orders of their own (aiw_finish: attacking
## the mothership; aiw_siegehelp: at a turret), count for "together" too, so that a newcomer does not wait at the lane's
## middle for them, and get no order here.
func _attack(rest: Array[Squad], goal: String, now: float, jobs: Array[Squad] = [], released: Array[Squad] = []) -> void:
	var pushes := _arrive("push")
	if goal == "":
		if pushes:
			_wipe_push()
		return
	# (With the word push the note is looked after in a think with nobody to order too.)
	if rest.is_empty() and not pushes:
		return
	var centres: Array = []
	var strengths: Array = []
	var ids: Array = []
	# (aiw_finish: one squadron with a ship aboard gets a whole order refused, the waiting escorts' Move with it.)
	var skip_docked := view.rule_word("aiw_finish") != "off" and prof.on("finish_assault")
	for rec: Squad in rest + jobs + released:
		var ships := _ships_of(rec)
		var strength := 0.0
		for s: Ship in ships:
			strength += _power(s)
		var at := _centre_of(ships)
		if rest.has(rec):
			if not (skip_docked and rec.aboard > 0):
				ids.append(rec.id)
		elif not released.has(rec) and int(rec.engine.get("unpark_tick", -1)) == int(rec.order.get("tick", -1)):
			at = rec.engine["unpark_from"]
		centres.append(at)
		strengths.append(strength)
	var together := AdmiralPosture.gathered(centres, strengths, prof.f("fleet_together_dist"))
	# (aiw_lane: not asked while the guard of the middle is open.)
	if pushes and not influence.guard_open and _push_keeps(goal, now, together) and not together:
		together = true
		_bump("push_kept")
		_differs(now)
	if rest.is_empty():
		return
	# aiw_lane: the open guard of the middle holds THE LINE, unless it goes with our own wave.
	var holds := goal == "mid" and influence.guard_open and not influence.guard_with_wave
	var dest := Vector2.ZERO
	if holds:
		dest = influence.point_at("mid", influence.line_share)
	else:
		dest = posture.attack_point(goal, influence.front_of(goal), together, view.enemy_turret_points(), _minion_points())
		# aiw_lane: with our own wave too, never nearer home than THE LINE.
		if goal == "mid" and influence.guard_open and view.lane_share("mid", dest) < influence.line_share:
			dest = influence.point_at("mid", influence.line_share)
			holds = true
	_dispatch(AdmiralOutbox.PRI_ATTACK, "attack", dest, ids, now,
		"sends %d squadrons to push the %s lane" % [ids.size(), goal], "holding where they are",
		"our fleet is %d%% of the strength in the fight area, over the %d%% line" % [roundi(posture.ratio * 100.0), roundi(prof.f("fleet_return_above") * 100.0)],
		# (aiw_lane: on THE LINE the place is taken nearly exactly: the home point lies nearer to our mothership than the
		# resend distance, so after a retreat behind it the standing Move would count as there and nobody would go back.)
		LINE_NEAR if holds else -1.0)


## The word of the rule aiw_arrive for team `t` of world `w`: "off" | "help" | "push" | "both". Never for a team whose
## Admiral is a person, with a Deputy too.
static func arrive_word(w: World, t: int) -> String:
	if str(w.teams[t].admiral) == "human":
		return "off"
	return Game.variant_for(t, "aiw_arrive")


## Does squadron `rec`, the middle of its ships at `centre`, reach `place` in HELP_REACH_S at its hull's top speed?
static func in_time(rec: Squad, centre: Vector2, place: Vector2) -> bool:
	return centre.distance_to(place) <= Handling.top_speed(rec.hull_id) * HELP_REACH_S


## Is a squadron sent to help still held at the match second `now`: `since` the second it stood under its Move, `there`
## the second it arrived (-1.0 for not yet, both)?
static func still_held(since: float, there: float, now: float) -> bool:
	if there >= 0.0:
		return now - there < HELP_STAY_S
	return since < 0.0 or now - since < HELP_MAX_S


## Is the word `which` ("help" or "push") of aiw_arrive on for this team now (read at each asking)?
func _arrive(which: String) -> bool:
	var word := arrive_word(world, team)
	return word == which or word == "both"


## A test of aiw_arrive has answered other than today's rule.
func _differs(now: float) -> void:
	if arrive_first_s < 0.0:
		arrive_first_s = now


## Forget the note of the word push.
func _wipe_push() -> void:
	_push_lane = ""
	_push_in = {}


## The word push: is the fleet "in" on lane `goal` at this think (`gathered_now` = the squadrons are together by today's test)?
## The note is set while they are together and the front plus the step lies beyond the lane's middle. It holds while at least
## two squadrons are in, at least PUSH_KEEP of all that push, and one of them stands there in person; else it is wiped, and
## only the first test sets it again. A squadron comes in when it stands on the lane beyond the middle; it stays in while
## it is sent to help or to fill in.
func _push_keeps(goal: String, now: float, gathered_now: bool) -> bool:
	if _push_lane != "" and _push_lane != goal:
		_wipe_push()
	if gathered_now and influence.front_of(goal) + prof.f("fleet_advance_step") > prof.f("fleet_mid_frac"):
		_push_lane = goal
	if _push_lane == "":
		return false
	var helping := {}
	for hid: int in _help.get("ids", []):
		helping[hid] = true
	var pts := influence.lane_pts(goal)
	# (The fleet waits exactly at the middle, so the line is a little short of it.)
	var line := (prof.f("fleet_mid_frac") - 0.02) * Util.polyline_length(pts)
	var all := 0
	var listed := {}
	var in_person := false
	var ids: Array = world.squads.keys()
	ids.sort()
	for id: int in ids:
		var rec: Squad = world.squads[id]
		if rec.team != team or not SquadOrders.is_bought(rec):
			continue
		var ships := _ships_of(rec)
		if ships.is_empty() or _going_home(rec) or (react != null and (react._called.has(id) or react.wave_holds(id) or react.post_holds(id))):
			continue
		# (A broken one sent home at this very think stands no Retreat yet.)
		if _broken.has(id) and float((_broken[id] as Array)[0]) == now:
			continue
		all += 1
		var away := helping.has(id) or (react != null and react._filler_id == id)
		var at := Util.project_on_polyline(_centre_of(ships), pts)
		var stands := float(at["dist"]) <= LANE_BAND and float(at["s"]) >= line
		if stands or (away and _push_in.has(id)):
			listed[id] = true
			in_person = in_person or (stands and not away)
	_push_in = listed
	if listed.size() < 2 or float(listed.size()) < PUSH_KEEP * float(all) or not in_person:
		_wipe_push()
		return false
	return true


## The unpark step (profile row fleet_unpark_s; 0 = off): a free squadron that has stood parked on its Move's target (the centre
## of its ships within react_resend_dist of the point) for fleet_unpark_s seconds or more, while an enemy ship or minion the team
## sees now is within fleet_unpark_reach of its centre, gets a standing Attack order on the nearest of either kind (the lower
## instance id on a tie; TeamView.nearest_seen_enemy_unit). An enemy turret is never the target, and a foe that stands in an
## uncovered turret's reach is passed over (AdmiralPosture.in_reach, as the attack point asks); a squadron ordered less than react_resend_gap_s ago waits. `rest` holds only free squadrons, so one the reactions
## called or sent to fill in is never ordered here.
func _unpark(rest: Array[Squad], now: float) -> void:
	var wait := prof.f("fleet_unpark_s")
	if wait <= 0.0:
		_parked_since.clear()
		return
	var arrived := prof.f("react_resend_dist")
	var gap := prof.f("react_resend_gap_s")
	var reach := prof.f("fleet_unpark_reach")
	var live := {}
	# A foe under an enemy turret is passed over: the goal lane's own question (the chase asks it again, SquadronThink).
	var turrets := view.enemy_turret_points()
	var turret_reach := prof.f("fleet_turret_reach")
	var clear := func(p: Vector2) -> bool: return not AdmiralPosture.in_reach(p, turrets, _minion_points(), turret_reach)
	for rec: Squad in rest:
		if _finish_ids.has(rec.id):  # aiw_finish: a waiting escort is sent at nothing else
			continue
		var centre := _centre_of(_ships_of(rec))
		if str(rec.order.get("kind", "")) != OrderKinds.MOVE or not (rec.order.get("target") is Vector2i):
			continue
		if centre.distance_to(Vector2(rec.order["target"] as Vector2i)) > arrived:
			continue
		live[rec.id] = true
		if not _parked_since.has(rec.id):
			_parked_since[rec.id] = now
		if now - float(_parked_since[rec.id]) < wait or now - float(_sent.get(rec.id, -1000000.0)) < gap:
			continue
		var foe := view.nearest_seen_enemy_unit(centre, reach, true, true, clear)
		if foe == null:
			continue
		AdmiralLog.of(world).expect(team, "ATTACK", "fleet.unpark", "sends squadron %d at an enemy unit in reach" % rec.id, "standing parked",
			"parked %d s with an enemy ship or minion in reach" % roundi(now - float(_parked_since[rec.id])))
		# The setting marks the job as this step's own: the squadron engine ends its chase (SquadronThink.is_unpark_job).
		outbox.send(AdmiralOutbox.PRI_MOVE, "unpark", OrderKinds.ATTACK, {"unpark": 1}, [rec.id], "unit", foe.uid)
		_sent[rec.id] = now
		_parked_since.erase(rec.id)
		live.erase(rec.id)
		_bump("unpark_orders")
		_bump("unpark_orders_ship" if foe is Ship else "unpark_orders_minion")
	for id: int in _parked_since.keys():
		if not live.has(id):
			_parked_since.erase(id)


## The turret end of an unpark job, asked at this layer's think while the job runs: a target the team sees in the reach of an
## uncovered enemy turret (the attack point's own question, AdmiralPosture.in_reach) ends the job with a Stop order of this
## layer. The order is logged, so a playback without Admiral thinks plays the same Stop. `jobs` are the free squadrons on a job.
## A squadron with a standing goal or a list of waiting orders gets no Stop, which would erase them (a person's orders on a
## deputy-covered team): the other two ends of the job are enough for it.
func _end_jobs_under_turret(jobs: Array[Squad], now: float) -> void:
	if jobs.is_empty():
		return
	var turrets := view.enemy_turret_points()
	var turret_reach := prof.f("fleet_turret_reach")
	for rec: Squad in jobs:
		if not rec.goal.is_empty() or not rec.order_list.is_empty():
			continue
		var foe := world.orders.unit_by_uid(int(rec.order.get("target", 0)))
		if foe == null or not foe.alive or not view.sees_unit(foe) or not AdmiralPosture.in_reach(foe.global_position, turrets, _minion_points(), turret_reach):
			continue
		AdmiralLog.of(world).expect(team, "STOP", "fleet.unpark", "stops squadron %d" % rec.id, "letting it chase on", "its target is in an enemy turret's reach")
		outbox.send(AdmiralOutbox.PRI_MOVE, "unpark_stop", OrderKinds.STOP, {}, [rec.id], "none", 0)
		_sent[rec.id] = now
		_bump("unpark_stops")


## (aiw_siegehelp.) The enemy turret our squadrons may shoot on `lane` now, or null: TeamView.enemy_front_lane_turret(),
## with TURRET_MINIONS or more living minions of ours within its range and TURRET_HULL_CLEAR or more from the enemy
## mothership's hull as team `t` knows it. Reads only: the rule and the probe (tests/lib/fun_probe_aiw.gd) both ask it.
static func siege_turret(w: World, t: int, v: TeamView, lane: String) -> Turret:
	var tu := v.enemy_front_lane_turret(lane)
	if tu == null or turret_minions(v, tu) < TURRET_MINIONS or w.teams[t].known_ems_hull_dist(tu.global_position) < TURRET_HULL_CLEAR:
		return null
	return tu


## (aiw_siegehelp.) Our living minions within turret `tu`'s range (without the enemy's research on it).
static func turret_minions(v: TeamView, tu: Turret) -> int:
	var n := 0
	for m in v.own_minions():
		if (m as Node2D).global_position.distance_to(tu.global_position) <= tu.range_r:
			n += 1
	return n


## (aiw_siegehelp.) The turret squadron `rec` is at work on: its standing order is an Attack with `turret` 1 and the
## target is an enemy turret on a lane site. Else null. The order alone says so: no list of these squadrons is kept.
static func turret_job(w: World, rec: Squad) -> Turret:
	if str(rec.order.get("kind", "")) != OrderKinds.ATTACK or int((rec.order.get("settings", {}) as Dictionary).get("turret", 0)) != 1:
		return null
	var tu := w.orders.unit_by_uid(int(rec.order.get("target", 0))) as Turret
	if tu == null or tu.team == rec.team or tu.node == null or not MapLayout.is_lane_site_kind(tu.node.node_kind):
		return null
	return tu


## (aiw_siegehelp.) The new jobs: of the squadrons `rest`, those with no ship aboard, no standing Retreat, no person's
## order, not of the assault's list (a waiting escort neither), within fleet_together_dist of the turret and not ordered
## within the resend gap. With the squadrons `released` already at this turret they must be 2 or more. One Attack with
## `turret` 1 names them; they leave `rest` and join `released`.
func _take_turret(rest: Array[Squad], released: Array[Squad], lane: String, now: float) -> void:
	var tu := siege_turret(world, team, view, lane)
	if tu == null:
		return
	var near := prof.f("fleet_together_dist")
	var gap := prof.f("react_resend_gap_s")
	var take: Array[Squad] = []
	for rec: Squad in rest:
		if rec.aboard > 0 or str(rec.order.get("kind", "")) == OrderKinds.RETREAT or SquadronThink.has_persons_order(rec) or _finish_ids.has(rec.id):
			continue
		if _centre_of(_ships_of(rec)).distance_to(tu.global_position) > near or now - float(_sent.get(rec.id, -1000000.0)) < gap:
			continue
		take.append(rec)
	var there := released.filter(func(rec: Squad) -> bool: return turret_job(world, rec) == tu).size()
	if take.is_empty() or take.size() + there < 2:
		return
	var ids: Array = take.map(func(rec: Squad) -> int: return rec.id)
	AdmiralLog.of(world).expect(team, "ATTACK", "fleet.turret", "sends squadrons %s at the turret on the %s lane" % [str(ids), lane],
		"going on along the lane", "%d minions of ours are at it" % turret_minions(view, tu))
	outbox.send(AdmiralOutbox.PRI_ATTACK, "turret", OrderKinds.ATTACK, {"turret": 1}, ids, "unit", tu.uid)
	for rec: Squad in take:
		_sent[rec.id] = now
		rest.erase(rec)
		released.append(rec)
	_bump("turret_orders", take.size())


## (aiw_siegehelp.) The end of the jobs, at every think, an alarm's too: a squadron whose turret lives with none of our
## minions within its range, or within TURRET_HULL_CLEAR of the enemy mothership's hull, gets one Move back along its
## lane, out of every enemy turret's reach, whatever the resend gap. A dead turret ends the Attack by itself
## (SquadronThink._end_finished_order).
func _end_turret_jobs(now: float) -> void:
	if view.rule_word("aiw_siegehelp") != "on":
		return
	var ids: Array = world.squads.keys()
	ids.sort()
	for id: int in ids:
		var rec: Squad = world.squads[id]
		if rec.team != team or not SquadOrders.is_bought(rec) or _ships_of(rec).is_empty():
			continue
		var tu := turret_job(world, rec)
		if tu == null or not tu.alive:
			continue
		var why := ""
		if turret_minions(view, tu) == 0:
			why = "no minion of ours is in the turret's range"
		elif world.teams[team].known_ems_hull_dist(tu.global_position) < TURRET_HULL_CLEAR:
			why = "the turret is within the enemy mothership's guns"
		else:
			continue
		var back := AdmiralPosture.back_along_lane(tu.global_position, view.enemy_turret_points(), prof.f("fleet_turret_reach") + TURRET_BACK, world.map.mothership_pos[team])
		AdmiralLog.of(world).expect(team, "MOVE", "fleet.turret_end", "sends squadron %d back from the turret" % rec.id, "leaving it shooting there", why)
		outbox.send(AdmiralOutbox.PRI_RETREAT, "turret_end", OrderKinds.MOVE, {}, [rec.id], "point", Order.point(back))
		_sent[rec.id] = now
		_bump("turret_ends")


## Is squadron `rec` to be left as one on an unpark job (a standing Attack order while the row fleet_unpark_s is above 0)? Not
## every such Attack is the unpark step's job: an aiw_siegehelp turret job passes this test too (so it is not merged or sent
## home), and _end_turret_jobs ends it. For the step's own job the attack point's Move leaves the squadron alone until the
## target is gone, or the chase is over (unseen 3 s, or 4,000 from where it began: SquadronThink._chase_over, where the
## squadron engine turns the order into a Stop; the target under an enemy turret: _end_jobs_under_turret). A computer Admiral's Attack
## on the mothership is the siege step's, not an unpark job (while TeamState.siege_fleet is on), and with the word of
## aiw_finish on no Attack on a mothership is one.
func _on_unpark_job(rec: Squad) -> bool:
	if prof.f("fleet_unpark_s") <= 0.0 or str(rec.order.get("kind", "")) != OrderKinds.ATTACK:
		return false
	if _on_mothership(rec) and view.rule_word("aiw_finish") != "off":
		return false
	var ts := world.teams[team]
	return not (ts.siege_fleet and str(ts.admiral) != "human" and _on_mothership(rec))


## Does squadron `rec` stand an Attack on a mothership?
func _on_mothership(rec: Squad) -> bool:
	return str(rec.order.get("kind", "")) == OrderKinds.ATTACK and world.orders.unit_by_uid(int(rec.order.get("target", 0))) is Mothership


# --- the finishing of a mothership (aiw_finish) ------------------------------------------------------------------------

## At every think, an alarm's too: follow the hull of the enemy mothership while an assault is on, and let go of it who is
## no longer free (dead, called home, filling in, on the way home) or has a ship aboard; everybody when THE DOOR is closed
## (which also sets the patience's clock back).
func _finish_watch(now: float, alarm: bool) -> void:
	_finish_left_out = false
	if _finish_door.is_empty():
		_finish_wait = 0
	if _finish_ids.is_empty():
		return
	var hull := view.enemy_ms_hull()
	if hull < _finish_hull_seen:
		counters["finish_hull"] = float(counters.get("finish_hull", 0.0)) + _finish_hull_seen - hull
		_finish_still = 0.0
	elif not alarm:
		_finish_still += now - _finish_looked_at
	_finish_hull_seen = hull
	_finish_looked_at = now
	if _finish_door.is_empty() or not prof.on("finish_assault"):
		_finish_end()
		return
	var free := {}
	for rec: Squad in free_squads():
		if rec.aboard == 0:
			free[rec.id] = true
	for id: int in _finish_ids.keys():
		if not free.has(id):
			_finish_drop(id)


## Squadron `id` leaves the assault. It loses its resend gap, so that this think's order goes out at once.
func _finish_drop(id: int) -> void:
	_finish_ids.erase(id)
	_sent.erase(id)


## The assault is over: everybody leaves it.
func _finish_end() -> void:
	for id: int in _finish_ids.keys():
		_finish_drop(id)


## The finishing step (the rule aiw_finish, part C), in a quiet think behind the siege's. `left` are the free squadrons
## without the merged and the siege's, `sieging` those the siege took in this think (one owner, the siege's). In turn: the
## assault's two ends of its own; the question, asked of each group of the party (the squadrons near the mothership that
## are not in the assault yet); the taking of the strongest group that has enough; the release, Bombers first; the orders
## to the released. With the row finish_assault at 0 nobody is taken and everything is counted.
func _finish(left: Array[Squad], sieging: Array, now: float) -> void:
	finish_why = ""
	for id: int in sieging:
		if _finish_ids.has(id):
			_finish_drop(id)
	if _finish_door.is_empty():
		return
	var target := view.enemy_ms_pos()
	_finish_ends(now)
	var party: Array[Squad] = []
	var mids: Array[Vector2] = []
	var near := prof.f("finish_near")
	for rec: Squad in left:
		if rec.hull_id == Ships.FREE_HULL or rec.aboard > 0 or _finish_ids.has(rec.id) or now - float(_siege_freed.get(rec.id, -1000000.0)) < FINISH_SIEGE_REST_S:
			continue
		var mid := _centre_of(_ships_of(rec))
		if mid.distance_to(target) <= near:
			party.append(rec)
			mids.append(mid)
	# Counted with every group: the assault's squadrons, and the siege's big ships that stand an Attack on the mothership.
	var beside := _finish_squads()
	for id: int in _siege_ids:
		var big: Squad = world.squads.get(id) as Squad
		if big != null and _on_mothership(big):
			beside.append(big)
	var want_bombers := prof.f("finish_bombers")
	var want_power := prof.f("finish_power")
	var mass := prof.f("finish_mass") - 0.000001
	var together := prof.f("fleet_together_dist")
	# Each is {} or {"recs", "bombers", "power"}: the strongest group, the strongest with enough and with the halves.
	var best := {}
	var full := {}
	var half := {}
	for i in party.size():
		var recs: Array = []
		for j in party.size():
			if mids[j].distance_to(mids[i]) <= together:
				recs.append(party[j])
		var count := _finish_count(beside + recs, target, near)
		var bombers: int = count[0]
		var power: float = count[1]
		var group := {"recs": recs, "bombers": bombers, "power": power}
		counters["finish_most_bombers"] = maxi(int(counters.get("finish_most_bombers", 0)), bombers)
		counters["finish_most_power"] = maxf(float(counters.get("finish_most_power", 0.0)), power)
		# (Never one squadron alone: it takes two, the assault's counted.)
		var two := recs.size() + _finish_ids.size() >= 2
		if best.is_empty() or power > float(best["power"]) + 0.000001:
			best = group
		if two and ((bombers >= want_bombers and power >= want_power - 0.000001) or power >= mass) and (full.is_empty() or power > float(full["power"]) + 0.000001):
			full = group
		if two and bombers >= ceilf(want_bombers * 0.5) and power >= want_power * 0.5 - 0.000001 and (half.is_empty() or power > float(half["power"]) + 0.000001):
			half = group
	if not full.is_empty():
		_bump("finish_ready")
	var paused := now < _finish_paused_until - 0.001
	if _finish_ids.is_empty():
		_finish_wait = 0 if paused else (_finish_wait + 1 if not half.is_empty() else maxi(0, _finish_wait - 1))
	var patience := prof.f("finish_patience_s")
	var take := {}
	var patient := false
	if prof.on("finish_assault") and not paused:
		if not full.is_empty():
			take = full
		elif _finish_ids.is_empty() and patience > 0.0 and float(_finish_wait) >= patience and not half.is_empty():
			take = half
			patient = true
	if not take.is_empty():
		_finish_take(take, patient, now)
	elif not party.is_empty():
		_finish_left_out = true
		finish_why = "holds back from the enemy mothership: the best group has %d Bombers and strength %.1f, it needs %d and %.1f, or %.1f without Bombers (%d s waited)" % [
				int(best["bombers"]), float(best["power"]), roundi(want_bombers), want_power, prof.f("finish_mass"), _finish_wait]
		AdmiralLog.of(world).not_yet(team, "fleet.finish", "weak %d" % int(best["bombers"]), finish_why)
	if not _finish_ids.is_empty():
		_finish_release(target)
		_finish_orders(now)


## The assault's two ends of its own: it had Bombers, none of them lives and what lives has less than finish_mass strength
## (Fighters alone only feed the guns); or the mothership's hull has not fallen for finish_stall_s, and then nobody is
## taken for as long again (the same group would have enough in the very next think).
func _finish_ends(now: float) -> void:
	if _finish_ids.is_empty():
		return
	# (Every living ship of the list, near and healthy or not.)
	var count := _finish_count(_finish_squads(), Vector2.ZERO, INF, -1.0)
	var bombers: int = count[0]
	var power: float = count[1]
	_finish_had_bombers = _finish_had_bombers or bombers > 0
	var stall := prof.f("finish_stall_s")
	if _finish_had_bombers and bombers == 0 and power < prof.f("finish_mass") - 0.000001:
		_finish_end()
	elif stall > 0.0 and _finish_still >= stall - 0.001:
		_finish_end()
		_finish_paused_until = now + stall
		_finish_wait = 0
		_bump("finish_stalls")


## The squadron records of the assault's list.
func _finish_squads() -> Array:
	return _finish_ids.keys().map(func(id: int) -> Squad: return world.squads[id])


## [Bombers, strength] of the living ships of `recs` that are within `near` of `target` and have more than `over` of their
## hull (as they stand: HEALTHY), every ship once.
func _finish_count(recs: Array, target: Vector2, near: float, over: float = TeamView.FINISH_HEALTHY) -> Array:
	var seen := {}
	var bombers := 0
	var power := 0.0
	for rec: Squad in recs:
		for s: Ship in _ships_of(rec):
			if seen.has(s.uid) or s.hull_frac() <= over or s.global_position.distance_to(target) > near:
				continue
			seen[s.uid] = true
			bombers += 1 if s.hull_id == TeamView.FINISH_BOMBER else 0
			power += _power(s)
	return [bombers, power]


## The group `take` goes into the assault whole: a start when none was on (`patient` = with the halves), else a join.
func _finish_take(take: Dictionary, patient: bool, now: float) -> void:
	var recs: Array = take["recs"]
	if _finish_ids.is_empty():
		_bump("finish_starts")
		_bump("finish_patient", 1 if patient else 0)
		_bump("finish_start_bombers", int(take["bombers"]))
		counters["finish_start_power"] = float(counters.get("finish_start_power", 0.0)) + float(take["power"])
		if not counters.has("finish_first_s"):
			counters["finish_first_s"] = now
		_finish_wait = 0
		_finish_had_bombers = false
		_finish_hull_seen = view.enemy_ms_hull()
		_finish_still = 0.0
		_finish_looked_at = now
	else:
		_bump("finish_joins", recs.size())
	for rec: Squad in recs:
		_finish_ids[rec.id] = false
		_finish_had_bombers = _finish_had_bombers or rec.hull_id == TeamView.FINISH_BOMBER


## The seconds squadron `rec` flies to `target` from the middle of its ships, at its hull's top speed.
func _finish_flight(rec: Squad, target: Vector2) -> float:
	return _centre_of(_ships_of(rec)).distance_to(target) / Handling.top_speed(rec.hull_id)


## Bombers first. A Bomber squadron of the assault is released at once; so is one on an unpark job, and everybody when the
## assault holds no Bombers. Any other when its flight is at most finish_lead_s shorter than the shortest of the Bomber
## squadrons' (so nobody waits for Bombers that join later). Released stays released.
func _finish_release(target: Vector2) -> void:
	var shortest := INF
	for id: int in _finish_ids:
		var bomber: Squad = world.squads[id]
		if bomber.hull_id == TeamView.FINISH_BOMBER:
			shortest = minf(shortest, _finish_flight(bomber, target))
	var lead := prof.f("finish_lead_s")
	for id: int in _finish_ids.keys():
		var rec: Squad = world.squads[id]
		if not _finish_ids[id] and (rec.hull_id == TeamView.FINISH_BOMBER or _on_unpark_job(rec) or shortest == INF or shortest - _finish_flight(rec, target) <= lead):
			_finish_ids[id] = true


## The orders to the released, given as the siege's (_order_at_ms). Nothing goes into the siege's list.
func _finish_orders(now: float) -> void:
	var send: Array = []
	for id: int in _finish_ids:
		if _finish_ids[id]:
			send.append(id)
	send.sort()
	var before := send.filter(func(id: int) -> bool: return float(_sent.get(id, -1000000.0)) != now)
	var sent := _order_at_ms("finish", send, now, "squadrons", "leaving them at the muster",
		"its lane is open and they are enough", "they are enough and the team does not see the mothership")
	_bump("finish_attacks", (sent["attacked"] as Array).size())
	_bump("finish_moves", before.filter(func(id: int) -> bool: return (sent["away"] as Array).has(id) and float(_sent.get(id, -1000000.0)) == now).size())


## The orders at the enemy mothership, the siege step's and the assault's: seen, one Attack (no settings: never the unpark
## step's) for the squadrons of `ids` not under one on it already and not ordered within the resend gap; not seen, those
## under it are left to it and the others get a Move to where it is remembered. `which` names the step, `squads`, `over`
## and the two reasons are the decision log's words. Returns {"attacked": the ids of the Attack, "away": the ids not on it
## while it is not seen (those the Move went to have `now` in _sent)}.
func _order_at_ms(which: String, ids: Array, now: float, squads: String, over: String, why_seen: String, why_unseen: String) -> Dictionary:
	var off := ids.filter(func(id: int) -> bool: return not _on_mothership(world.squads[id] as Squad))
	var uid := view.enemy_ms_uid_if_seen()
	if uid != 0:
		var gap := prof.f("react_resend_gap_s")
		var need := off.filter(func(id: int) -> bool: return now - float(_sent.get(id, -1000000.0)) >= gap)
		if not need.is_empty():
			AdmiralLog.of(world).expect(team, "ATTACK", "fleet." + which, "sends %d %s at the enemy mothership" % [need.size(), squads], over, why_seen)
			outbox.send(AdmiralOutbox.PRI_ATTACK, which, OrderKinds.ATTACK, {}, need, "unit", uid)
			for id: int in need:
				_sent[id] = now
		return {"attacked": need, "away": []}
	_dispatch(AdmiralOutbox.PRI_ATTACK, which, view.enemy_ms_pos(), off, now,
		"sends %d %s to where the enemy mothership is remembered" % [off.size(), squads], over, why_unseen, SIEGE_NEAR)
	return {"attacked": [], "away": off}


## The count of the door thinks, at the end of a think: a DOOR THINK is one of a team whose word is on, with a lane OPEN and
## the enemy mothership not known lost. It goes into exactly one class, the first that holds; finish_door is their sum.
func _finish_tally(now: float, alarm: bool) -> void:
	if view.finish_open_lanes().is_empty():
		return
	var which := "finish_none"  # (those near were merged or sent home, are the siege's, Scouts, docking, called or filling in)
	if alarm:
		which = "finish_alarm"
	elif posture.state == AdmiralPosture.RETREAT:
		which = "finish_retreat"
	elif _finish_door.is_empty():
		which = "finish_parked"
	elif not _finish_ids.is_empty():
		which = "finish_thinks"
	elif not _finish_anyone_near():
		which = "finish_away"
	elif _finish_left_out:
		which = "finish_weak"
	_bump(which)
	_bump("finish_door")
	if not counters.has("finish_door_first_s"):
		counters["finish_door_first_s"] = now


## Is a bought squadron of ours with a living ship near the enemy mothership (the middle of its ships within finish_near)?
func _finish_anyone_near() -> bool:
	var target := view.enemy_ms_pos()
	var near := prof.f("finish_near")
	for rec: Squad in world.squads.values():
		if rec.team == team and SquadOrders.is_bought(rec):
			var ships := _ships_of(rec)
			if not ships.is_empty() and _centre_of(ships).distance_to(target) <= near:
				return true
	return false


# --- the siege --------------------------------------------------------------------------------------------------------

## The siege step (see the top): take every squadron of `left` whose first living ship is a frigate or a capital ship and
## order it at the enemy mothership. Only for a computer Admiral, in the assault phase, while the mothership is not lost
## (TeamState.known_ems). Seen: one Attack for those not already under it and not ordered within the resend gap. Not
## seen: those already under an Attack on it are left to it, the others get a Move to where it is remembered. Returns the
## ids taken, which the helper group and the goal lane leave alone.
func _siege_bigs(left: Array[Squad], now: float) -> Array:
	var taken: Array = []
	var ts := world.teams[team]
	if not ts.siege_fleet or str(ts.admiral) == "human" or ts.siege_lane == "" or ts.siege_phase != "assault":
		return taken
	if view.enabled() and bool(ts.known_ems()["lost"]):
		return taken
	for rec: Squad in left:
		if _ships_of(rec)[0].size_class >= Rules.SIZE_LARGE:
			taken.append(rec.id)
	if taken.is_empty():
		return taken
	for id: int in taken:
		if _on_mothership(world.squads[id] as Squad):
			_siege_ids[id] = null
	var sent := _order_at_ms("siege", taken, now, "squadrons of big ships", "leaving them on the lane",
		"the assault is on and the team sees the mothership", "the assault is on and the team does not see the mothership")
	for id: int in sent["attacked"]:
		_siege_ids[id] = null
	if not (sent["attacked"] as Array).is_empty():
		_bump("siege_orders")
	for id: int in sent["away"]:
		if float(_sent.get(id, -1000000.0)) == now:
			_siege_ids[id] = Order.point(view.enemy_ms_pos())
	return taken


## When the assault is no longer on: each squadron the siege step still has on it (under an Attack on a mothership, or
## under the step's Move) gets one Move to its own rally point, whatever the resend gap, and the list is emptied. A person
## who has taken the Admiral's seat meanwhile is sent nothing: the squadrons are theirs.
func _release_siege(ts: TeamState, now: float) -> void:
	if str(ts.admiral) == "human":
		_siege_ids.clear()
	if _siege_ids.is_empty() or (ts.siege_lane != "" and ts.siege_phase == "assault"):
		return
	var ids: Array = _siege_ids.keys()
	ids.sort()
	for id: int in ids:
		var rec: Squad = world.squads.get(id) as Squad
		if rec == null or _ships_of(rec).is_empty():
			continue
		var moving: bool = _siege_ids[id] != null and str(rec.order.get("kind", "")) == OrderKinds.MOVE and rec.order.get("target") == _siege_ids[id]
		if not moving and not _on_mothership(rec):
			continue
		AdmiralLog.of(world).expect(team, "MOVE", "fleet.siege_off", "sends squadron %d back to its rally point" % id, "leaving it at the mothership", "the assault is over")
		outbox.send(AdmiralOutbox.PRI_RETREAT, "siege_off", OrderKinds.MOVE, {}, [id], "point", Order.point(Vector2(rec.rally)))
		_sent[id] = now
		_siege_freed[id] = now  # aiw_finish: not taken into an assault for a while
	_siege_ids.clear()


## The merge step (profile row fleet_merge; 0 = off): of the free squadrons `free`, two of one ship type that have both lost ships
## (a "squadron" record with one ship alive or more, fewer than its maximum, none aboard), stand in one group of make_groups, with no
## enemy ship or minion the team sees now within fleet_unpark_reach of the group's centre (TeamView.nearest_seen_enemy_unit), and
## neither ordered less than react_resend_gap_s ago, are merged: the one with fewer living ships (the lower id is the host on a tie)
## is merged into the other by a Merge order from the Admiral's seat. At most one merge a think, the first pair in squadron-id
## order. A squadron in the helper group of the last think or on an unpark job is left alone. Returns the ids it ordered (the
## donor's and the host's), or an empty Array; _play leaves those squadrons out of this think's other orders.
func _merge_short(free: Array[Squad], now: float) -> Array:
	var ordered: Array = []
	if not prof.on("fleet_merge"):
		return ordered
	var helping: Array = _help.get("ids", [])
	var short: Array[Squad] = []
	for rec: Squad in free:
		var living := _ships_of(rec).size()
		if rec.kind != "squadron" or rec.aboard > 0 or living < 1 or living >= rec.max_members:
			continue
		if helping.has(rec.id) or _on_unpark_job(rec) or _finish_ids.has(rec.id):
			continue
		short.append(rec)
	if short.size() < 2:
		return ordered
	var gap := prof.f("react_resend_gap_s")
	var reach := prof.f("fleet_unpark_reach")
	var no_foe := {}  # group index -> true when no enemy the team sees is within reach of the group's centre
	for i in short.size():
		var a: Squad = short[i]
		if now - float(_sent.get(a.id, -1000000.0)) < gap:
			continue
		for j in range(i + 1, short.size()):
			var b: Squad = short[j]
			if b.hull_id != a.hull_id or now - float(_sent.get(b.id, -1000000.0)) < gap:
				continue
			var gi := -1
			for k in groups.size():
				var gids: Array = (groups[k] as Dictionary)["ids"]
				if gids.has(a.id) and gids.has(b.id):
					gi = k
					break
			if gi < 0:
				continue
			if not no_foe.has(gi):
				no_foe[gi] = view.nearest_seen_enemy_unit((groups[gi] as Dictionary)["centre"] as Vector2, reach) == null
			if not no_foe[gi]:
				continue
			# `a` has the lower id (free is in id order): it is the host unless `b` has more living ships.
			var host: Squad = b if _ships_of(b).size() > _ships_of(a).size() else a
			var donor: Squad = a if host == b else b
			AdmiralLog.of(world).expect(team, "MERGE", "fleet.merge", "merges squadron %d into squadron %d" % [donor.id, host.id], "leaving both short",
				"two squadrons of one ship type lost ships, stand together and no enemy is in reach")
			outbox.send(AdmiralOutbox.PRI_MOVE, "merge", OrderKinds.MERGE, {}, [donor.id], "squadron", host.id)
			_sent[donor.id] = now
			_sent[host.id] = now
			if prof.on("fleet_sendhome") and _below_home_share(host) and _below_home_share(donor):
				_merge_marks[host.id] = [_ships_of(host).size(), now]
			_bump("merge_orders")
			ordered.append(donor.id)
			ordered.append(host.id)
			return ordered
	return ordered


## Is squadron `rec` below the send-home share of its size (half unless a test set another)?
func _below_home_share(rec: Squad) -> bool:
	return float(_ships_of(rec).size()) < float(rec.max_members) * _home_share


## The send-home step for `free` and for the squadron held at a post or home turret (aiw_postcall): that one is not free,
## but it may go home to refill, and then it is let go. Returns _send_home()'s ids.
func _send_home_held(free: Array[Squad], now: float) -> Array:
	var due := free
	if react != null:
		var held := react.post_held_squads()
		if not held.is_empty():
			due = free.duplicate()
			due.append_array(held)
	var homed := _send_home(due, now)
	for id: int in homed:
		if react != null:
			react.post_let_go(id)
	return homed


## The send-home step (profile row fleet_sendhome; 0 = off): of the merges this layer sent between two squadrons that were each below
## half strength (_merge_marks), the ones that have landed (the host has more living ships than when the MERGE was sent) put the host
## on the way-home list (_home); a squadron on that list that is short, free, not aboard, not on a job of this layer and not already
## under a Retreat is sent home with one Retreat order (PRI_RETREAT), at most once in react_resend_gap_s, so a dropped or refused one is
## sent again. An entry ends when its squadron is gone, full, docked, or HOME_LIMIT_S seconds old. A human Admiral's team is left alone
## (the marks and the list are emptied). Returns the ids it ordered, sorted; _play leaves them out of this think's other orders.
func _send_home(free: Array[Squad], now: float) -> Array:
	var ordered: Array = []
	if not prof.on("fleet_sendhome"):
		return ordered
	if Deputy.computer_seat(world, team) != Rules.ADMIRAL_SEAT:
		_merge_marks.clear()
		_home.clear()
		return ordered
	var host_ids: Array = _merge_marks.keys()
	host_ids.sort()
	for hid: int in host_ids:
		var mark: Array = _merge_marks[hid]
		if float(mark[1]) >= now:
			continue
		_merge_marks.erase(hid)
		var host: Squad = world.squads.get(hid) as Squad
		if host != null and _ships_of(host).size() > int(mark[0]):
			_home[hid] = [now, -1000000.0]
	var free_ids := {}
	for rec: Squad in free:
		free_ids[rec.id] = true
	var helping: Array = _help.get("ids", [])
	var gap := prof.f("react_resend_gap_s")
	var home_ids: Array = _home.keys()
	home_ids.sort()
	for id: int in home_ids:
		var entry: Array = _home[id]
		var rec: Squad = world.squads.get(id) as Squad
		var living := 0 if rec == null else _ships_of(rec).size()
		if rec == null or now - float(entry[0]) >= _home_limit or living < 1 or (free_ids.has(id) and living >= rec.max_members):
			_home.erase(id)
			continue
		if not free_ids.has(id) or rec.kind != "squadron" or rec.aboard > 0 or helping.has(id) or _on_unpark_job(rec) or _finish_ids.has(id):
			continue
		if str(rec.order.get("kind", "")) == OrderKinds.RETREAT or now - float(entry[1]) < gap:
			continue
		ordered.append(id)
	if ordered.is_empty():
		return ordered
	AdmiralLog.of(world).expect(team, "RETREAT", "fleet.sendhome", "sends %d merged squadrons home to refill" % ordered.size(), "leaving them out short of full strength",
		"the squadron this layer merged from two under-half squadrons is still short")
	outbox.send(AdmiralOutbox.PRI_RETREAT, "sendhome", OrderKinds.RETREAT, {}, ordered, "none", 0)
	for id: int in ordered:
		_sent[id] = now
		(_home[id] as Array)[1] = now
	_bump("sendhome_orders")
	return ordered


## The broken-squadron step (see the top): every squadron of `free` that is due gets one Retreat order, one for them all
## (PRI_RETREAT, "broken"). Due: no capital ship, none aboard, not ordered within react_resend_gap_s, and at least half of
## its living ships hurt (HurtRule has a reason to go home, and the ship could get there). Returns the ids it ordered.
func _send_broken(free: Array[Squad], now: float) -> Array:
	var ordered: Array = []
	if Game.variant_for(team, "damage_model") != "on":
		return ordered
	var ids: Array = _broken.keys()
	ids.sort()
	for id: int in ids:
		var held: Squad = world.squads.get(id) as Squad
		# (A docked squadron stays listed: its refit may have to be cancelled.)
		if held == null or (_ships_of(held).is_empty() and held.aboard <= 0):
			_broken.erase(id)
			continue
		var entry: Array = _broken[id]
		var under := str(held.order.get("kind", "")) == OrderKinds.RETREAT
		# (An order from before this send is the old Retreat: a refused renewal leaves it standing.)
		if under and not bool(entry[1]) and int(held.order.get("tick", -1)) >= int(entry[2]):
			entry[1] = true
			_bump("broken_applied")
		elif not under and held.aboard <= 0 and (bool(entry[1]) or now - float(entry[0]) >= _home_limit):
			_broken.erase(id)  # (Out again, or ordered elsewhere: the trip is over.)
	if Deputy.computer_seat(world, team) != Rules.ADMIRAL_SEAT:
		_broken.clear()
		return ordered
	var ts: TeamState = world.teams[team]
	var ms := view.own_ms()
	if ms == null or (ts.siege_lane != "" and ts.siege_phase == "assault"):
		return ordered
	var gap := prof.f("react_resend_gap_s")
	# Reason -> the squadrons it sends (a squadron counts under its first hurt ship's reason).
	var reasons := {}
	for rec: Squad in free:
		# (A capital never docks; one id with a ship aboard would get the whole order refused. aiw_fleetwave: a squadron held
		# at a wave, or a post or home turret, does not wait out the gap behind that rule's own Move.)
		if RtsHulls.is_capital(rec.hull_id) or rec.aboard > 0 \
				or (now - float(_sent.get(rec.id, -1000000.0)) < gap and not (react != null and (react.wave_holds(rec.id) or react.post_holds(rec.id)))):
			continue
		var ships := _ships_of(rec)
		var hurt := 0
		var left := ships.size()
		var first := ""
		for s: Ship in ships:
			# (Half is reached, or the ships not looked at cannot reach it: the answer is known.)
			if (hurt > 0 and hurt * 2 >= ships.size()) or (hurt + left) * 2 < ships.size():
				break
			left -= 1
			# (A mended ship has no reason to go: spare it the rest of the questions.)
			if not HurtRule.on(s) or HurtRule.mended(s):
				continue
			var way := HurtRule.way_home(s, ms)
			# (One that cannot get home fights on. A Retreat flies to no bay.)
			if HurtRule.doomed(s, way, -1):
				continue
			var why := HurtRule.why(s, way, -1, false)
			if why != "":
				hurt += 1
				if first == "":
					first = why
		if hurt > 0 and hurt * 2 >= ships.size():
			ordered.append(rec.id)
			reasons[first] = int(reasons.get(first, 0)) + 1
	if ordered.is_empty():
		return ordered
	AdmiralLog.of(world).expect(team, "RETREAT", "fleet.broken", "sends %d broken squadrons home to dock" % ordered.size(), "keeping them on the lane",
		"at least half of their ships are holed, short of crew, or without an engine or a gun")
	outbox.send(AdmiralOutbox.PRI_RETREAT, "broken", OrderKinds.RETREAT, {}, ordered, "none", 0)
	for id: int in ordered:
		_sent[id] = now
		if _broken.has(id):
			_broken_before[id] = _broken[id]
		else:
			_broken_before.erase(id)
		_broken[id] = [now, false, world.tick_count]
	_bump("broken_orders")
	_bump("broken_squads", ordered.size())
	for why: String in reasons:
		_bump("broken_" + why, int(reasons[why]))
	return ordered


## A squadron sent home as broken and docked, whose refit the yard has not begun after BROKEN_REFIT_WAIT_TICKS: the refit
## is cancelled through the queue's own CANCEL, and the squadron launches with the ships it has (DockRefit.tick).
func _cancel_broken_refits() -> void:
	if _broken.is_empty() or Deputy.computer_seat(world, team) != Rules.ADMIRAL_SEAT:
		return
	var ts: TeamState = world.teams[team]
	var prod: Production = ts.production
	var ids: Array = _broken.keys()
	ids.sort()
	for id: int in ids:
		var rec: Squad = world.squads.get(id) as Squad
		if prod == null or rec == null or rec.aboard <= 0 or rec.refit_item == "":
			continue
		var item := prod.find(rec.refit_item)
		if item.is_empty() or bool(item["started"]) or world.tick_count - int(item["queued"]) < BROKEN_REFIT_WAIT_TICKS:
			continue
		outbox.send(AdmiralOutbox.PRI_RETREAT, "refit", OrderKinds.CANCEL, {}, [], "item", rec.refit_item)
		_bump("broken_refits_cancelled")


## Is squadron `rec` on its way home under this layer's Retreat as a broken one: a Retreat standing, and sent less than
## the way-home limit ago or with a ship of it aboard already (half docked is not free)? While the assault is on the limit
## frees nobody: those on the way fly on.
func _broken_home(rec: Squad) -> bool:
	if not _broken.has(rec.id) or str(rec.order.get("kind", "")) != OrderKinds.RETREAT:
		return false
	var ts: TeamState = world.teams[team]
	if ts.siege_lane != "" and ts.siege_phase == "assault":
		return true
	return rec.aboard > 0 or world.time - float((_broken[rec.id] as Array)[0]) < _home_limit


## Is squadron `rec` on its way home under this layer's Retreat: as a broken one (_broken_home), or (profile row
## fleet_sendhome on) on the way-home list, a Retreat standing, and less than HOME_LIMIT_S seconds since its merge was
## seen to land? free_squads leaves such a squadron out.
func _going_home(rec: Squad) -> bool:
	if _broken_home(rec):
		return true
	return prof.on("fleet_sendhome") and _home.has(rec.id) and str(rec.order.get("kind", "")) == OrderKinds.RETREAT and world.time - float((_home[rec.id] as Array)[0]) < _home_limit


# --- help before being asked ------------------------------------------------------------------------------------------

## The need of each lane that has living pilots of ours: lane -> {"need": the enemy strength the team sees around them minus
## theirs (the size count), "centre": the mean place of the pilots there, "human": a human pilot is among them}. Only lanes
## with at least one living pilot appear.
func help_needs() -> Dictionary:
	var by_lane := {}
	for s: Ship in view.own_ships():
		var p := s.profile
		if p == null or p.is_crew or p.role == "admiral":
			continue
		var best := ""
		var best_d := LANE_BAND
		for lane: String in MapLayout.LANE_ORDER:
			var d := Util.dist_to_polyline(s.global_position, influence.lane_pts(lane))
			if d <= best_d:
				best_d = d
				best = lane
		if best == "":
			continue
		if not by_lane.has(best):
			by_lane[best] = {"own": 0.0, "sum": Vector2.ZERO, "n": 0, "human": false}
		var e: Dictionary = by_lane[best]
		e["own"] = float(e["own"]) + _power(s)
		e["sum"] = (e["sum"] as Vector2) + s.global_position
		e["n"] = int(e["n"]) + 1
		e["human"] = bool(e["human"]) or p.is_human
	var out := {}
	var r := prof.f("fleet_area_radius")
	for lane: String in MapLayout.LANE_ORDER:
		if not by_lane.has(lane):
			continue
		var e2: Dictionary = by_lane[lane]
		var centre: Vector2 = (e2["sum"] as Vector2) / float(int(e2["n"]))
		var enemy := float(view.enemy_near(centre, r)) / 1000.0
		out[lane] = {"need": enemy - float(e2["own"]), "centre": centre, "human": bool(e2["human"])}
	return out


## The lane that gets help from `needs` (help_needs()): among the lanes whose need is at least `edge`, the lane in worst
## need (a human pilot's lane wins a tie, then the lane order) when `pilot_first` is false, or the lane of a human pilot
## first (the lane order among them) when it is true. "" when no lane is in need.
static func help_lane(needs: Dictionary, edge: float, pilot_first: bool) -> String:
	var best := ""
	var best_need := -INF
	var best_human := false
	for lane: String in MapLayout.LANE_ORDER:
		if not needs.has(lane):
			continue
		var e: Dictionary = needs[lane]
		var need := float(e["need"])
		if need < edge:
			continue
		var human := bool(e["human"])
		var better := false
		if best == "":
			better = true
		elif pilot_first and human != best_human:
			better = human
		elif need > best_need + 0.000001:
			better = true
		elif absf(need - best_need) <= 0.000001 and human and not best_human:
			better = true
		if better:
			best = lane
			best_need = need
			best_human = human
	return best


## aiw_lane, with the guard of the middle open: may a help group of `size` squadrons, out of `free` free ones, be out for
## the place `place`? It takes half of the free squadrons at most, and its place is within fleet_area_radius of the fight area.
@warning_ignore("integer_division")
func _help_may_be_out(place: Vector2, size: int, free: int) -> bool:
	var area: Vector2 = influence.areas.get("mid", influence.area_point("mid"))
	return size <= free / 2 and place.distance_to(area) <= prof.f("fleet_area_radius")


## Help for outnumbered pilots (see the top): keep, pick or let go of the helper group, and send it. Returns the set of squad
## ids that are helping now (squad id -> true), which the attack order leaves alone.
@warning_ignore("integer_division")
func _help_think(free: Array[Squad], now: float, given: Dictionary = {}, of: int = -1) -> Dictionary:
	# `given` is for a test: the needs to act on in place of the ones read from the pilots. `of` is the number of free
	# squadrons before the merge and siege steps took theirs (-1: as many as `free`), for aiw_lane's half.
	var all_free := of if of >= 0 else free.size()
	var needs := given if not given.is_empty() else help_needs()
	# aiw_lane: while the guard of the middle is open help goes to the middle only. The other lanes leave the needs here,
	# before anything of aiw_arrive reads or counts them.
	if influence.guard_open:
		var mid_only := {}
		if needs.has("mid"):
			mid_only["mid"] = needs["mid"]
		needs = mid_only
	var edge := prof.f("fleet_help_edge")
	var pilot_first := prof.on("fleet_help_pilot_first")
	var free_ids := {}
	for rec: Squad in free:
		free_ids[rec.id] = true
	# aiw_arrive, word help: a group none of whose squadrons is free ends here, and nobody new is picked in this think;
	# else is it still held? (Asked before the need is: a kept group keeps its lane whatever the needs say.)
	var arrive := _arrive("help")
	var kept := false
	if arrive and not _help.is_empty():
		var still: Array = (_help["ids"] as Array).filter(func(id: int) -> bool: return free_ids.has(id))
		if still.is_empty():
			# (Today's rule would pick a new group for a lane in need, and for the held lane from half the edge, unless the
			# group was emptied of its broken squadrons.)
			var was := str(_help["lane"])
			var held: bool = not (_help["ids"] as Array).is_empty() and needs.has(was) and float((needs[was] as Dictionary)["need"]) >= edge * HELP_KEEP
			if not groups.is_empty() and (held or help_lane(needs, edge, pilot_first) != ""):
				_differs(now)
			_help = {}
			return {}
		_note_help(still, now)
		kept = still_held(float(_help.get("since", -1.0)), float(_help.get("there", -1.0)), now)
	var all := needs
	if arrive:
		needs = _needs_in_time(all, free, str(_help["lane"]) if kept else "", edge, now)
	var lane := help_lane(needs, edge, pilot_first)
	# A helper group already out stays while its lane's need is still half the edge.
	if kept:
		lane = str(_help["lane"])
		if not (all.has(lane) and float((all[lane] as Dictionary)["need"]) >= edge * HELP_KEEP):
			_bump("help_kept")
			_differs(now)
	elif not _help.is_empty():
		var held_lane := str(_help["lane"])
		if needs.has(held_lane) and float((needs[held_lane] as Dictionary)["need"]) >= edge * HELP_KEEP:
			lane = held_lane
		elif lane == "" or lane != held_lane:
			_help = {}
	if lane == "":
		_help = {}
		return {}
	var turrets := view.enemy_turret_points()
	var reach := prof.f("fleet_turret_reach")
	var home := MapLayout.mothership_pos(team)
	var dest := Vector2.ZERO
	if kept:
		# Its place does not jump: it follows our pilots only near the place first named, else the last one stands. Either
		# way it is put out of the turrets' reach again.
		var last: Vector2 = _help["point"]
		dest = AdmiralPosture.clear_of_reach(last, turrets, _minion_points(), reach, home)
		if all.has(lane):
			var today := AdmiralPosture.clear_of_reach((all[lane] as Dictionary)["centre"], turrets, _minion_points(), reach, home)
			if today.distance_to(_help.get("first", last)) <= HELP_FOLLOW:
				dest = today
			else:
				_differs(now)
	else:
		dest = AdmiralPosture.clear_of_reach((needs[lane] as Dictionary)["centre"], turrets, _minion_points(), reach, home)
	# aiw_lane: with the guard open help goes, and stays out, only while its place is in the fight area, and with half of the
	# free squadrons at most: the last squadron stays with the lane. (Both are asked in every think, of a group that
	# aiw_arrive's word help keeps too.)
	if influence.guard_open and not _help_may_be_out(dest, 0, all_free):
		_help = {}
		return {}
	var most := all_free / 2 if influence.guard_open else maxi(1, free.size() / 2)
	# Keep the helper ids that are still free; pick the nearest group when there are none.
	var ids: Array = []
	if not _help.is_empty():
		for id: int in _help["ids"]:
			if free_ids.has(id):
				ids.append(id)
	if influence.guard_open and ids.size() > most:
		ids.resize(most)
	var carried := not ids.is_empty()
	if ids.is_empty():
		var best_g := {}
		var best_d := INF
		var any_g := {}  # the nearest group at all: today's choice
		var any_d := INF
		for g: Dictionary in groups:
			var d := (g["centre"] as Vector2).distance_to(dest)
			if d < any_d:
				any_d = d
				any_g = g
			# (With the word help a group with no squadron that can be there in time is passed over.)
			if d < best_d and not (arrive and _helpers_of(g, dest, 1, true).is_empty()):
				best_d = d
				best_g = g
		# The nearest group helps, but never more than half of the free squadrons (at least one; none of one under
		# aiw_lane's guard): the push goes on.
		if not best_g.is_empty():
			ids = _helpers_of(best_g, dest, most, arrive)
		if arrive and not any_g.is_empty() and ids != _helpers_of(any_g, dest, most, false):
			_differs(now)
		if ids.is_empty():
			_help = {}
			return {}
		_bump("help_groups")
		_line(2, help_line(lane))
	var entry := {"lane": lane, "ids": ids, "point": dest}
	if arrive:
		# (The times and the first place go on as long as the lane and a squadron of the group stay.)
		var same := carried and str(_help.get("lane", "")) == lane
		entry["named"] = float(_help.get("named", now)) if same else now
		entry["since"] = float(_help.get("since", -1.0)) if same else -1.0
		entry["there"] = float(_help.get("there", -1.0)) if same else -1.0
		entry["first"] = _help.get("first", _help.get("point", dest)) if same else dest
	_help = entry
	# (A kept group's squadron whose standing Move points into a turret's reach is ordered however near the new place is.)
	var in_gun: Array = []
	var others: Array = []
	for id: int in ids:
		var rec: Squad = world.squads.get(id) as Squad
		if kept and rec != null and str(rec.order.get("kind", "")) == OrderKinds.MOVE and rec.order.get("target") is Vector2i \
				and AdmiralPosture.in_reach(Vector2(rec.order["target"] as Vector2i), turrets, _minion_points(), reach):
			in_gun.append(id)
			if Vector2(rec.order["target"] as Vector2i).distance_to(dest) <= prof.f("react_resend_dist"):
				_differs(now)
		else:
			others.append(id)
	var need := roundi(float((all.get(lane, {}) as Dictionary).get("need", 0.0)))
	for part: Array in [[in_gun, 0.0], [others, -1.0]]:
		_dispatch(AdmiralOutbox.PRI_HELP, "help", dest, part[0], now,
			"sends %d squadrons to help our pilots on the %s lane" % [(part[0] as Array).size(), lane], "keeping them with the fleet",
			"our pilots there are outnumbered by %d points of ships the team sees" % need, part[1])
	var helping := {}
	for id: int in ids:
		helping[id] = true
	return helping


## The squadrons of group `g` that would help at `dest`: the nearest first, at most `most`; with `timed` only those that can
## be there in time.
func _helpers_of(g: Dictionary, dest: Vector2, most: int, timed: bool) -> Array:
	var near: Array = []
	for id: int in g["ids"]:
		var rec: Squad = world.squads.get(id) as Squad
		var centre := _centre_of(_ships_of(rec))
		if not timed or in_time(rec, centre, dest):
			near.append([centre.distance_to(dest), id])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	var out: Array = []
	for i in mini(near.size(), most):
		out.append(near[i][1])
	return out


## Note what the helper group `ids` has done by this think: "since" once one of them stands under a Move to the place,
## "there" once every one of them is at it.
func _note_help(ids: Array, now: float) -> void:
	var point: Vector2 = _help["point"]
	var near := prof.f("react_resend_dist")
	var want := Vector2(Order.point(point))
	var under := false
	var arrived := true
	for id: int in ids:
		var rec: Squad = world.squads.get(id) as Squad
		if str(rec.order.get("kind", "")) == OrderKinds.MOVE and rec.order.get("target") is Vector2i and Vector2(rec.order["target"] as Vector2i).distance_to(want) <= near:
			under = true
		if _centre_of(_ships_of(rec)).distance_to(point) > near:
			arrived = false
	# (A group never seen under its Move has its minute from the second it was named.)
	var named := float(_help.get("named", now))
	if float(_help.get("since", -1.0)) < 0.0 and (under or now - named >= HELP_MAX_S):
		_help["since"] = now if under else named
	if arrived and float(_help.get("there", -1.0)) < 0.0:
		_help["there"] = now


## The needs without the lanes whose place no squadron of `free` can reach in time (the lane `held` stays). A lane in need
## that falls out counts once a think as "help_too_far".
func _needs_in_time(needs: Dictionary, free: Array[Squad], held: String, edge: float, now: float) -> Dictionary:
	if free.is_empty():
		return needs
	var turrets := view.enemy_turret_points()
	var reach := prof.f("fleet_turret_reach")
	var home := MapLayout.mothership_pos(team)
	var out := {}
	var late := false
	for lane: String in needs:
		var e: Dictionary = needs[lane]
		if lane != held:
			var place := AdmiralPosture.clear_of_reach(e["centre"], turrets, _minion_points(), reach, home)
			if not free.any(func(rec: Squad) -> bool: return in_time(rec, _centre_of(_ships_of(rec)), place)):
				var need := float(e["need"])
				if need >= edge or (str(_help.get("lane", "")) == lane and need >= edge * HELP_KEEP):
					late = true
				continue
		out[lane] = e
	if late:
		_bump("help_too_far")
		_differs(now)
	return out


# --- the talk lines ----------------------------------------------------------------------------------------------------------

## The posture switched (called by _play while there is a free squadron): the line for the state now (retreat "Fall back to our
## turrets", attack "Going back in") goes on the think's candidates with rank 0, the first to be spoken. "Going back in" is only
## an answer: it is queued when the last posture line said was the fall back. Returns the text queued, "" for none.
func _talk_posture(_now: float) -> String:
	var text := FALL_BACK_LINE if posture.state == AdmiralPosture.RETREAT else GOING_IN_LINE
	if text == GOING_IN_LINE and _posture_said != FALL_BACK_LINE:
		return ""
	_line(0, text)
	return text


## The goal lane's talk line: "Pushing <lane word>" when the goal lane `now` is not "" and differs from `before` (the first pick from
## "" counts), else "" (no line: a goal that went back to no lane says nothing).
static func goal_line(before: String, now: String) -> String:
	if now != "" and now != before:
		return "Pushing " + lane_word(now)
	return ""


## A lane id in the words the talk lines say: "bottom" for "bot", else the id itself.
static func lane_word(lane: String) -> String:
	return "bottom" if lane == "bot" else lane


## The talk line of a help group sent to lane `lane`.
static func help_line(lane: String) -> String:
	return "Help coming to " + lane_word(lane)


## Write a change of the goal lane to the match log (an `f` line "goal" with the lane, OrderQueue.record_field), so that a
## replay of the computer Admirals (--admiral-replay), which runs no think, can set the same goal lane: the "lane" rally
## (Production.rally_point) reads it. Does nothing when no log is open.
func _note_goal() -> void:
	if world.orders != null:
		world.orders.record_field(team, "goal", influence.goal, "")


## A replay of the computer Admirals calls this for each `f` line "goal" of the match log, on the line's tick, in place of
## the think: the goal lane is set as the log has it. Nothing is decided here.
func replay_goal(lane: String) -> void:
	influence.goal = lane
	influence.goal_since = world.time


## Add a candidate line of rank `rank` (0 posture, 1 goal lane, 2 help) to the think now going.
func _line(rank: int, text: String) -> void:
	_lines.append([rank, text])


## Speak the candidate of the lowest rank of this think (the first one added on a tie), if there is one.
func _speak(now: float) -> void:
	var best: Array = []
	for line: Array in _lines:
		if best.is_empty() or int(line[0]) < int(best[0]):
			best = line
	if not best.is_empty():
		_say(str(best[1]), now)


## Put `text` on the team's own feed (AdmiralLog.feed: only while the profile's decision_log and log_feed are on) unless the last
## line was spoken less than fleet_talk_gap_s ago: then the line is dropped, not queued.
func _say(text: String, now: float) -> void:
	if now - _said_at < prof.f("fleet_talk_gap_s"):
		return
	_said_at = now
	if text == FALL_BACK_LINE or text == GOING_IN_LINE:
		_posture_said = text
	_bump("talk_lines")
	AdmiralLog.feed(world, team, text)


# --- the orders --------------------------------------------------------------------------------------------------------------

## Send a Move of the squadrons `ids` to `dest` unless each already stands that order (within react_resend_dist, or within
## `near` when that is given) or was ordered less than react_resend_gap_s ago. One order names every squadron that needs it.
## `chose`, `over` and `why` are the decision log's words.
func _dispatch(priority: int, which: String, dest: Vector2, ids: Array, now: float, chose: String, over: String, why: String, near: float = -1.0) -> void:
	var tolerance := near if near >= 0.0 else prof.f("react_resend_dist")
	var gap := prof.f("react_resend_gap_s")
	var want := Order.point(dest)
	var need: Array = []
	for id: int in ids:
		var rec: Squad = world.squads.get(id) as Squad
		if rec == null:
			continue
		var cur: Dictionary = rec.order
		if str(cur.get("kind", "")) == OrderKinds.MOVE and cur.get("target") is Vector2i and Vector2(cur["target"] as Vector2i).distance_to(Vector2(want)) <= tolerance:
			continue
		if now - float(_sent.get(id, -1000000.0)) < gap:
			continue
		need.append(id)
	if need.is_empty():
		return
	need.sort()
	AdmiralLog.of(world).expect(team, "MOVE", "fleet." + which, chose, over, why)
	outbox.send(priority, which, OrderKinds.MOVE, {}, need, "point", want)
	for id: int in need:
		_sent[id] = now


# --- small helpers -----------------------------------------------------------------------------------------------------------

## The ships of `rec` that are alive, in the record's order.
func _ships_of(rec: Squad) -> Array[Ship]:
	var out: Array[Ship] = []
	for uid: int in rec.member_uids:
		var u: Variant = world.by_uid.get(uid)
		if u != null and is_instance_valid(u) and (u as Unit).alive and u is Ship:
			out.append(u as Ship)
	return out


## The middle of `ships` (the origin for none).
func _centre_of(ships: Array[Ship]) -> Vector2:
	if ships.is_empty():
		return Vector2.ZERO
	var sum := Vector2.ZERO
	for s: Ship in ships:
		sum += s.global_position
	return sum / float(ships.size())


## One ship's strength, the size count: 1, 2, 3, 4 times 0.4 + 0.6 x its hull.
func _power(s: Ship) -> float:
	return float(1 + Rules.size_index(s.size_class)) * (0.4 + 0.6 * s.hull_frac())


## The places of our living minions, worked out once a think.
func _minion_points() -> Array:
	if _mp_think != thinks:
		_mp_think = thinks
		_mp.clear()
		for m in view.own_minions():
			_mp.append((m as Node2D).global_position)
	return _mp


## Add `n` to counter `name`.
func _bump(name: String, n: int = 1) -> void:
	counters[name] = int(counters.get(name, 0)) + n


## Everything the audit prints, as one Dictionary of numbers: the goal lane's changes, the posture's switches, the thinks, the
## orders the outbox sent and refused, the longest and the mean think in microseconds.
func stats() -> Dictionary:
	var out := counters.duplicate()
	out["thinks"] = thinks
	out["arrive_first_s"] = arrive_first_s
	out["goal_changes"] = influence.changes
	out["guard_thinks"] = influence.guard_thinks
	out["guards"] = influence.guards
	out["guard_refused"] = influence.guard_refused
	out["guard_first_s"] = influence.guard_first_s
	out["wave_pauses"] = influence.wave_pauses
	out["guard_wave_thinks"] = influence.guard_wave_thinks
	out["guard_pause_thinks"] = influence.guard_pause_thinks
	out["guard_hold_thinks"] = influence.guard_hold_thinks
	out["posture_switches"] = posture.switches
	# aiw_finish: its counts are counters; part B's is the lane helper's, part A's the yard's own.
	if influence.finish_lane_turns > 0:
		out["finish_lane_turns"] = influence.finish_lane_turns
	for k: String in outbox.stats():
		out["outbox_" + k] = int(outbox.stats()[k])
	out["think_us_max"] = think_us_max
	out["think_over_2ms"] = think_over_2ms
	out["decide_over_2ms"] = decide_over_2ms
	out["send_us_max"] = send_us_max
	out["send_over_2ms"] = send_over_2ms
	out["send_us_mean"] = roundi(float(send_us_sum) / float(maxi(thinks, 1)))
	out["think_us_mean"] = roundi(float(think_us_sum) / float(maxi(thinks, 1)))
	return out
