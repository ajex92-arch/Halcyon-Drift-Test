class_name AdmiralReactions
extends RefCounted
## WHAT THIS IS: the computer Admiral's reactions to what happens to its team (RT5 build 4a): a build that
## cannot start, a fleet at its limit, the base under attack, a pilot's ship lost. Each reaction is one switch of
## the Admiral's profile (react_build_blocked, react_cap_full, react_under_attack, react_ship_lost). All four are
## off in the table, on for the computer seats of a match since T-144; with a switch off its reaction sends no order, writes
## no log line and changes nothing in the match. The one exception: while the Deputy leads a person's team it answers the
## base alarm with its switch off (lead_home()); not in a match with "order_hold" off (an older recording plays the old
## rules, under which the Deputy calls nobody home).
##
## HOW IT WORKS: once a think, before step 1 of AdmiralAI's list, think() reads this team's new records from the
## match's event stream (World.events_rts) with a cursor of its own, counts them (a record the stream dropped before
## it could be read goes into `missed`), and then lets each reaction whose switch is on act; the fleet's answer to a
## minion wave (the rule aiw_fleetwave, "off" by default) acts behind the base alarm's.
## The answer to a hit post or home turret (the rule aiw_postcall, "off" by default) acts behind that one. A reaction never runs
## inside the event push: it runs at the next think, up to a second late, so it is part of the Admiral's own turn and
## draws no random number. Squadrons are always taken in id order. Every order goes through send(), the order queue's
## same-tick door from the Admiral's seat, exactly like the Admiral's other orders, so the match log's "a" lines and
## --admiral-replay carry it. Nothing here reads hidden enemy state: the inputs are the team's own yard, squadrons and
## pilots, the records of its own stream and the team's defend point (which TeamDefense builds only from ships the team
## sees).
##
## WHO USES IT: AdmiralAI makes one (AdmiralAI.react) and calls think() at the start of every think; the numbers are
## keys of the team's AdmiralProfile; tests/react_check.gd checks it and tests/admiral_audit.gd prints stats().

## The four switches, in the order the reactions run.
const SWITCHES := ["react_build_blocked", "react_cap_full", "react_under_attack", "react_ship_lost"]

## The game world.
var world: World
## Our team: 0 = Aurelian, 1 = Vhorr.
var team := 0
## This admiral's numbers and switches.
var prof: AdmiralProfile
## The lane helper (the front of a lane).
var lanes: AdmiralLanes
## The field-trip part (how many pilots are down, which lane to cover).
var field: AdmiralField
## The running index of the next record of our stream that think() has not read.
var cursor := 0
## Records the stream dropped (its ring is 512) before think() read them.
var missed := 0
## How many times think() has run.
var thinks := 0
## Counters by name: "seen_<what>" for the records read, "<reaction>_<ORDER>_ok" and "_fail" for the orders sent.
var counters := {}
## The treasury added up over the thinks at which the fleet was full (credit-seconds), the most it held, and how many
## thinks it was full: the ore that sat unspent at a full cap. Counted whether the switches are on or off.
var float_ore_sum := 0.0
var float_ore_max := 0.0
var float_thinks := 0
## Item id -> the match second its "unlock" block was first read (build blocked: cancelled after react_cancel_s).
var _unlock_since := {}
## True from a "cap_full" record until the cap-full reaction has looked at it.
var _cap_pending := false
## The squadrons called to the defend point: squad id -> {"point": the Vector2 it was last sent to, "t": the match second}.
var _called := {}
## True while the Deputy leads this team (the person who plays the Admiral is away): see lead_home().
var deputy_leads := false
## True from a pilot's "ship_lost" record until fewer than field_min_down pilots are down.
var _lost_armed := false
## The squadron that fills in for dead pilots (0 for none), the point it was last sent to and the match second of that order.
var _filler_id := 0
var _filler_point := Vector2.ZERO
var _filler_t := 0.0
## The rule aiw_arrive, word help (AdmiralFleet.arrive_word), for that squadron: the match seconds of its first sending and
## of its arrival (-1.0 for not yet), the point first named and the lane it was sent for.
var _filler_since := -1.0
var _filler_there := -1.0
var _filler_first := Vector2.ZERO
var _filler_lane := ""
## The guard of the middle (aiw_lane) is open, as the fleet layer's last think left it: no new fill-in is sent.
var guard_mid := false
## The rule aiw_finish: the fleet layer's own list of its assault (squad id -> released or not), as its last think left
## it (AdmiralFleet hands it over once; always empty with the word off). No fill-in takes a squadron of it.
var assault := {}
## The match second of the first think in which a test of that rule answered other than today's (-1.0 for never).
var arrive_first_s := -1.0
## The rule aiw_fleetwave: true for the match's own Admiral. Its Moves then wait for wave_send(), which AdmiralAI calls
## after the siege step, so that a siege declared in the same think wins over the wave call. Elsewhere think() sends them.
var wave_late := false
## The squadrons held at a wave: squad id -> {"point": the Vector2 it was last sent to, "t": the match second}.
var _wave := {}
## The Moves of that rule not yet sent: squad id -> {"p": Vector2, "take": bool, "chose", "over", "why"}.
var _wave_due := {}
## The bell (null while the rule is off).
var _bell: WaveBell
## The match second of the bell's last look.
var _bell_t := -INF
## The match second of the rule's last think (-1.0 for none).
var _wave_t := -1.0
## Squadron-seconds held so far.
var _wave_held_s := 0.0
## The number that could be held (R) at the last taking.
var _wave_r := 0
## The rule aiw_postcall holds a squadron until its place has been calm this long [match seconds] (the wave bell's number).
const POST_CALM_S := 5.0
## The squadron held at a hit post or home turret, at most one: squad id -> {"place": the building, "lane", "what": "post"
## or "turret", "point": where its Move goes, "calm": the match second of the first calm think (-1.0 for none)}.
var _post := {}
## The Move of that rule not yet sent (it waits for post_send(), behind the siege step): squad id -> {"p", "take", "chose",
## "over", "why", "info": the entry of _post it belongs to}.
var _post_due := {}


## Make the reactions of team `t` in world `w`. AdmiralAI makes this once.
func _init(w: World, t: int, l: AdmiralLanes, f: AdmiralField, p: AdmiralProfile = null) -> void:
	world = w
	team = t
	lanes = l
	field = f
	prof = p if p != null else AdmiralProfile.for_team(t, Game.options)
	# Only what happens from now on (a replacement Admiral after a mutiny does not react to the old Admiral's records).
	if w.events_rts != null:
		cursor = w.events_rts.next_index(t)


## True when at least one reaction is on.
func any_on() -> bool:
	for key: String in SWITCHES:
		if prof.on(key):
			return true
	return false


## One think, called before step 1: read the new records, then let each reaction that is on act.
func think(ts: TeamState) -> void:
	thinks += 1
	var recs := _read()
	_count_float(ts)
	for rec: Dictionary in recs:
		_see(rec)
	if prof.on("react_build_blocked"):
		_blocked_act(ts)
	if prof.on("react_cap_full"):
		_cap_act(ts)
	if prof.on("react_under_attack") or deputy_leads:
		_attack_act(ts)
	_wave_act(ts)
	_post_act(ts)
	if prof.on("react_ship_lost"):
		_lost_act()
	if not wave_late:
		wave_send(ts)
		post_send(ts)


## The new records of our stream since the last read, oldest first; the cursor moves to the end of them.
func _read() -> Array:
	if world.events_rts == null:
		return []
	var next := world.events_rts.next_index(team)
	var recs := world.events_rts.read_from(team, cursor)
	var owed := next - cursor
	if recs.size() < owed:
		missed += owed - recs.size()
	cursor = next
	return recs


## Count one record of the kinds the reactions care about.
func _see(rec: Dictionary) -> void:
	var rt := int(rec.get("team", -1))
	if rt != team and rt != -1:
		return
	var data: Dictionary = rec.get("data", {})
	match str(rec.get("kind", "")):
		"build_blocked":
			var reason := str(data.get("reason", "?"))
			_bump("seen_blocked_" + reason)
			if prof.on("react_build_blocked"):
				_note_blocked(reason, str(data.get("item", "")))
		"cap_full":
			_bump("seen_cap_full")
			if prof.on("react_cap_full"):
				_cap_pending = true
		"mothership_under_attack":
			_bump("seen_under_attack")
		"ship_lost":
			# Every lost ship files one (bought and wing ships too): only a pilot's ship counts, and not the Admiral's own.
			_bump("seen_ship_lost")
			if int(data.get("squad", 0)) == 0 and int(data.get("wing", 0)) == 0:
				# (An abandoned ship's record says whose it was: ShipWreck.)
				if bool(data.get("admiral", false)) or _is_admiral_ship(int(rec.get("uid", 0))):
					_bump("seen_admiral_lost")
				else:
					_bump("seen_pilot_lost")
					if prof.on("react_ship_lost"):
						_lost_armed = true


# --- build blocked (note A1) ---------------------------------------------------------------------------------------

## A "build_blocked" record was read: one "not yet" line for the item and the reason (the log keeps it to one per
## reason every 60 s and never repeats an item), and an "unlock" block starts its clock. Nothing else is done: a queued
## item is never ordered twice, and the other reasons (ore, room, line, mothership) are answered by the yard or clear
## themselves.
func _note_blocked(reason: String, id: String) -> void:
	var prod: Production = world.teams[team].production
	var it := prod.find(id)
	if it.is_empty():
		return
	if reason == "unlock" and not _unlock_since.has(id):
		_unlock_since[id] = world.time
	var what := prod.label(it)
	var text := ""
	match reason:
		"ore":
			text = "has %s waiting for ore: %d more credits are needed" % [what, int(it["need"])]
		"room":
			text = "has %s waiting for room: the fleet is at its limit" % what
		"line":
			text = "has %s waiting for a free build line" % what
		"unlock":
			text = "has %s that cannot be built yet: it needs %s" % [what, str(it["need_text"])]
		"mothership":
			text = "has %s built but the mothership cannot launch it yet" % what
		_:
			text = "has %s waiting (%s)" % [what, reason]
	AdmiralLog.of(world).not_yet(team, "react.blocked." + reason, id, text)


## Cancel an item that has been blocked by a missing unlock for react_cancel_s seconds (it refunds what it paid). The
## Admiral buys only unlocked hulls, so this is a safety net; an item that is gone, started or blocked by something
## else drops out of the list.
func _blocked_act(ts: TeamState) -> void:
	var prod := ts.production
	for id: String in _unlock_since.keys():
		var it := prod.find(id)
		if it.is_empty() or it["started"] or str(it["why"]) != "unlock":
			_unlock_since.erase(id)
			continue
		var waited := world.time - float(_unlock_since[id])
		if waited < prof.f("react_cancel_s"):
			continue
		AdmiralLog.of(world).expect(team, "CANCEL", "react.blocked", "cancels %s" % prod.label(it), "waiting on", "it has been blocked for %d seconds by a missing unlock (%s)" % [int(waited), str(it["need_text"])])
		send("blocked", OrderKinds.CANCEL, {}, [], "item", id)
		_unlock_since.erase(id)


# --- cap full (note A2) -------------------------------------------------------------------------------------------------

## True while some item of `prod` has not started and waits for room in the fleet.
static func waits_for_room(prod: Production) -> bool:
	for it: Dictionary in prod.items:
		if not it["started"] and str(it["why"]) == "room":
			return true
	return false


## After a "cap_full" record, or while an item waits for room: turn the Fighter repeat off (a repeat would only queue
## a squadron that waits for room). AdmiralProduction keeps it off while an item waits; once none does, its own repeat
## rule turns it back on if the fleet is below its target.
func _cap_act(ts: TeamState) -> void:
	var prod := ts.production
	if not (_cap_pending or waits_for_room(prod)):
		return
	_cap_pending = false
	if int(prod.repeat.get(Ships.DEFAULT_HULL, 0)) != 1:
		return
	AdmiralLog.of(world).expect(team, "SET_REPEAT", "react.cap_full", "turns the Fighter repeat off", "keeping it on", "the fleet is at its limit (%d of %d places), so another squadron would only wait for room" % [prod.capacity.used(), prod.capacity.limit()])
	send("cap_full", OrderKinds.SET_REPEAT, {"repeat": 0}, [], "id", Ships.DEFAULT_HULL)


# --- base under attack (note A3, nearby ones) -----------------------------------------------------------------------------

## While the alarm is on (TeamState.defending: 2 or more visible enemy frigates or bigger at the base), every bought
## squadron or ship inside the pilots' reach (react_reach_small for strike craft, react_reach_big for the rest; the
## pilots' own 12,000 and 18,000) gets a Move to the defend point, one order each in squad-id order. A squadron that
## comes into reach later joins at the next think. A called squadron is sent again when the defend point has moved more
## than react_resend_dist, at most once every react_resend_gap_s. Nothing is sent while our siege survives the alarm
## (siege_lane still set: the assault is close to winning). At the first think without the alarm each called squadron
## gets a Move back to its own rally point. A squadron that _leaves() names is never sent, to the base or back.
func _attack_act(ts: TeamState) -> void:
	var now := world.time
	for id: int in _called.keys():
		var gone: Squad = world.squads.get(id) as Squad
		if gone == null or _ships_of(gone).is_empty() or _leaves(gone):
			_called.erase(id)
	if not ts.defending(now):
		_recall()
		return
	if ts.siege_lane != "":
		return
	var point := ts.defend_point
	var first := _called.is_empty()
	var sent := 0
	for rec: Squad in _own_squads():
		if _leaves(rec):
			continue
		var info: Dictionary = _called.get(rec.id, {})
		var ships := _ships_of(rec)
		if info.is_empty():
			var far := _reach_of(ships)
			if _centre_of(ships).distance_to(point) >= far:
				continue
			if _move(rec, point, "react.attack", "sends %s to the defend point" % _name_of(rec), "leaving it where it is",
					"the base is under attack and the squadron is within %d of the defend point" % roundi(far)):
				_called[rec.id] = {"point": point, "t": now}
				sent += 1
		elif point.distance_to(info["point"] as Vector2) > prof.f("react_resend_dist") and now - float(info["t"]) >= prof.f("react_resend_gap_s"):
			info["t"] = now
			if _move(rec, point, "react.attack", "sends %s to the defend point again" % _name_of(rec), "leaving it where it is",
					"the defend point has moved more than %d since the last order" % roundi(prof.f("react_resend_dist"))):
				info["point"] = point
	if first and sent > 0:
		AdmiralLog.feed(world, team, "The %s Admiral calls its fleet home to defend the base." % Rules.TEAM_DISPLAY[team])


## The Deputy takes the lead or gives it back (AdmiralAI.set_fleet): while it leads, the base alarm is answered although the
## switch react_under_attack is off; when it gives the lead back the calls are forgotten, so no further order is sent. With
## the variant "order_hold" off (the old rules of an older recording) it stays off, so such a recording plays as it did.
func lead_home(on: bool) -> void:
	deputy_leads = on and Game.variant("order_hold") != "off"
	if not on:
		_called.clear()


## A squadron of a person's team that the call home leaves as it is: one going home (a Retreat) and, while
## SquadronRules.DEPUTY_LEAVES_ORDERED is true, one with a person's Move, Hold, Attack or Stop, running or waiting. Never one of
## a computer's team.
func _leaves(rec: Squad) -> bool:
	if str(world.teams[team].admiral) != "human":
		return false
	return str(rec.order.get("kind", "")) == OrderKinds.RETREAT \
			or (SquadronRules.DEPUTY_LEAVES_ORDERED and SquadronThink.person_rules(world, team) and SquadronThink.has_persons_order(rec))


## The alarm is over: every called squadron goes back to its own rally point.
func _recall() -> void:
	if _called.is_empty():
		return
	var ids: Array = _called.keys()
	ids.sort()
	var back := 0
	for id: int in ids:
		var rec: Squad = world.squads.get(id) as Squad
		if rec != null and not _ships_of(rec).is_empty():
			if _move(rec, Vector2(rec.rally), "react.attack", "sends %s back to its rally point" % _name_of(rec), "leaving it at the base",
					"the alarm is over"):
				back += 1
		_called.erase(id)
	if back > 0:
		AdmiralLog.feed(world, team, "The %s Admiral sends its fleet back to the lanes." % Rules.TEAM_DISPLAY[team])


## Send squadron `rec` a Move to `p`, with the log's note for it. Returns true when the order was carried out.
func _move(rec: Squad, p: Vector2, rule: String, chose: String, over: String, why: String) -> bool:
	AdmiralLog.of(world).expect(team, "MOVE", rule, chose, over, why)
	return send(rule.trim_prefix("react."), OrderKinds.MOVE, {}, [rec.id], "point", Order.point(p)) == ""


## Our bought squadrons and ships that have a ship alive, in id order.
func _own_squads() -> Array[Squad]:
	var out: Array[Squad] = []
	var ids: Array = world.squads.keys()
	ids.sort()
	for id: int in ids:
		var rec: Squad = world.squads[id]
		if rec.team == team and SquadOrders.is_bought(rec) and not _ships_of(rec).is_empty():
			out.append(rec)
	return out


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


## How far from the defend point a squadron of `ships` still answers the alarm: the pilots' rule (strike craft 12,000,
## the rest 18,000, read from the profile).
func _reach_of(ships: Array[Ship]) -> float:
	if ships.is_empty():
		return 0.0
	return prof.f("react_reach_small") if ships[0].is_small() else prof.f("react_reach_big")


## The squadron's name for the log: its hull and its ship count.
func _name_of(rec: Squad) -> String:
	return "the %s x%d" % [str(Ships.HULLS[rec.hull_id]["label"]), _ships_of(rec).size()]


# --- a minion wave at our mothership (the switch aiw_fleetwave) -------------------------------------------------------------------
#
# A computer Admiral only, with react_under_attack on and the word "home". While the bell (WaveBell) rings, the nearest
# free bought squadrons within the pilots' reach of TeamDefense.meet_point() of the wave get a Move there and are held:
# half of those that could be, at least one. They are sent again under the call home's two numbers, and go back to their
# rally points once the bell stops. The base alarm and our own siege empty the list with no order, as does a person in the
# Admiral's seat. It never touches the defend point, the siege, a pilot or the player's feed.

## Is squadron `id` held at a wave, or about to get the Move that takes or releases it? The fleet layer and the fill-in
## leave such a squadron alone.
func wave_holds(id: int) -> bool:
	return _wave.has(id) or _wave_due.has(id)


## The held squadrons that have a ship alive, in id order.
func wave_squads() -> Array[Squad]:
	var out: Array[Squad] = []
	for rec: Squad in _own_squads():
		if _wave.has(rec.id):
			out.append(rec)
	return out


## The fleet layer has sent a held squadron home to dock: it is let go.
func wave_let_go(id: int) -> void:
	_wave_due.erase(id)
	if _wave.erase(id):
		_wave_note("released squadron %d to go home and refill" % id)


## One think of the rule, after the call home and before the fill-in.
func _wave_act(ts: TeamState) -> void:
	var now := world.time
	if _wave_t >= 0.0 and not _wave.is_empty():
		_wave_held_s += float(_wave.size()) * (now - _wave_t)
		counters["wave_call_s"] = snappedf(_wave_held_s, 0.1)
	_wave_t = now
	var person := str(ts.admiral) == "human"
	if Game.variant_for(team, "aiw_fleetwave") != "home" or person or not prof.on("react_under_attack"):
		if not _wave.is_empty():
			_wave_empty("person" if person else "switch")
		_bell = null
		_bell_t = -INF
		return
	if _bell == null:
		_bell = WaveBell.new(ts)
	# (One look a second: a think comes once a second, give or take a tick's rounding.)
	if now - _bell_t >= 0.99:
		_bell_t = now
		var rang := _bell.ringing
		_bell.look(ts)
		if _bell.ringing and not rang:
			_bump("wave_bells_own")
	for id: int in _wave.keys():
		var held: Squad = world.squads.get(id) as Squad
		if held == null or _ships_of(held).is_empty():
			_wave.erase(id)
			_wave_note("released squadron %d, which has no ship left" % id)
		elif str(held.order.get("kind", "")) == OrderKinds.RETREAT:
			_wave.erase(id)
			_wave_note("released squadron %d, which is going home" % id)
	if ts.defending(now) or ts.siege_lane != "":
		var why := "alarm" if ts.defending(now) else "siege"
		if _bell.ringing:
			_bump("wave_gate_" + why)
		if not _wave.is_empty():
			_wave_empty(why)
		return
	if not _bell.ringing:
		_wave_release()
		return
	var point := TeamDefense.meet_point(_bell.middle(), lanes.view.own_ms())
	_wave_resend(point, now)
	_wave_take(point, now)


## Each held squadron is sent again when the point has moved far enough, at most once in the gap (the call home's numbers).
func _wave_resend(point: Vector2, now: float) -> void:
	var ids: Array = _wave.keys()
	ids.sort()
	for id: int in ids:
		var info: Dictionary = _wave[id]
		if point.distance_to(info["point"] as Vector2) <= prof.f("react_resend_dist") or now - float(info["t"]) < prof.f("react_resend_gap_s"):
			continue
		info["t"] = now
		var rec: Squad = world.squads.get(id) as Squad
		_wave_due[id] = {"p": point, "take": false, "chose": "sends %s to meet the wave again" % _name_of(rec), "over": "leaving it where it is",
				"why": "the wave has moved more than %d since the last order" % roundi(prof.f("react_resend_dist"))}


## Why squadron `rec` may not be taken for the point `point` ("" when it may).
func _wave_gate(rec: Squad, point: Vector2) -> String:
	if rec.id == _filler_id:
		return "filler"
	if assault.has(rec.id):
		return "assault"
	if str(rec.order.get("kind", "")) == OrderKinds.RETREAT:
		return "retreat"
	var ships := _ships_of(rec)
	if _centre_of(ships).distance_to(point) >= _reach_of(ships):
		return "reach"
	return ""


## Take the nearest free squadrons until half of those that could be held are held, at least one.
func _wave_take(point: Vector2, now: float) -> void:
	var near: Array = []
	for rec: Squad in _own_squads():
		if _wave.has(rec.id):
			continue
		var gate := _wave_gate(rec, point)
		if gate != "":
			_bump("wave_gate_" + gate)
			continue
		near.append([_centre_of(_ships_of(rec)).distance_to(point), rec.id, rec])
	near.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	var r := _wave.size() + near.size()
	@warning_ignore("integer_division")
	var most := maxi(1, r / 2)
	for row: Array in near:
		var rec: Squad = row[2]
		if _wave.size() >= most:
			_bump("wave_gate_cap")
			continue
		_wave_r = r
		_wave[rec.id] = {"point": point, "t": now}
		_wave_due[rec.id] = {"p": point, "take": true, "chose": "sends %s to meet the wave at the mothership" % _name_of(rec), "over": "leaving it where it is",
				"why": "%d enemy minions against %d of ours within %d of the mothership" % [_bell.e(), _bell.o(), roundi(_bell.radius())]}


## The bell has stopped: each held squadron goes back to its own rally point and is let go.
func _wave_release() -> void:
	var ids: Array = _wave.keys()
	ids.sort()
	for id: int in ids:
		var rec: Squad = world.squads.get(id) as Squad
		_wave.erase(id)
		_wave_due[id] = {"p": Vector2(rec.rally), "take": false, "chose": "sends %s back to its rally point" % _name_of(rec), "over": "leaving it at the base",
				"why": "the wave is held"}
		_wave_note("released squadron %d, the wave is held" % id)


## Let every held squadron go with no order, and say why ("alarm", "siege", "person" or "switch").
func _wave_empty(why: String) -> void:
	var ids: Array = _wave.keys()
	ids.sort()
	_wave.clear()
	_wave_due.clear()
	_wave_note("emptied its wave list (%s): squadron %s" % [why, ", ".join(PackedStringArray(ids.map(func(i: int) -> String: return str(i))))])


## The rule's own line in the decision log: what happened, then the bell's numbers, R and the number held.
func _wave_note(what: String) -> void:
	var e := 0 if _bell == null else _bell.e()
	var o := 0 if _bell == null else _bell.o()
	var radius := 0.0 if _bell == null else _bell.radius()
	AdmiralLog.of(world).note(team, "react.wave", "%s: E %d, O %d, radius %d, R %d, held %d" % [what, e, o, roundi(radius), _wave_r, _wave.size()])


## Send the rule's Moves of this think. A siege declared since (the match's own Admiral calls this after its siege step)
## empties the list instead, with no order.
func wave_send(ts: TeamState) -> void:
	if ts.siege_lane != "" and not (_wave.is_empty() and _wave_due.is_empty()):
		if _bell != null and _bell.ringing:
			_bump("wave_gate_siege")
		_wave_empty("siege")
		return
	if _wave_due.is_empty():
		return
	var ids: Array = _wave_due.keys()
	ids.sort()
	for id: int in ids:
		var due: Dictionary = _wave_due[id]
		var rec: Squad = world.squads.get(id) as Squad
		var sent := rec != null and _move(rec, due["p"] as Vector2, "react.wave", due["chose"], due["over"], due["why"])
		if not _wave.has(id):
			continue
		if due["take"]:
			if sent:
				_bump("wave_calls")
				_wave_note("took squadron %d against the wave" % id)
			else:
				_wave.erase(id)
				_bump("wave_gate_refused")
		elif sent:
			_wave[id]["point"] = due["p"]
	_wave_due.clear()


# --- a post or home turret under attack (the switch aiw_postcall) -----------------------------------------------------------------
#
# A computer Admiral only, with react_under_attack on and the word "on". While a lane's defense post or home turret is hit
# (PilotSenses.threatened_place), the nearest free bought squadron within the pilots' reach of the pilots' point gets one
# Move there and is held, at most one a team. It goes back to its rally point once that building has been calm (or dead) for
# POST_CALM_S. The base alarm, our own siege, a person in the Admiral's seat and the wave bell taking it empty the list with
# no order. Its Move waits for post_send(), so that a siege declared in the same think wins.

## Is squadron `id` held at a post or home turret, or about to get the Move that takes or releases it? The fleet layer,
## the fill-in and the push count leave such a squadron alone.
func post_holds(id: int) -> bool:
	return _post.has(id) or _post_due.has(id)


## The held squadron, if it has a ship alive (a list of one or none).
func post_held_squads() -> Array[Squad]:
	var out: Array[Squad] = []
	for rec: Squad in _own_squads():
		if _post.has(rec.id):
			out.append(rec)
	return out


## The fleet layer has sent the held squadron home: it is let go.
func post_let_go(id: int) -> void:
	_post_due.erase(id)
	if _post.has(id):
		var info: Dictionary = _post[id]
		_post.erase(id)
		_post_note("released", id, info, "it goes home")


## One think of the rule, after the wave call and before the fill-in.
func _post_act(ts: TeamState) -> void:
	var now := world.time
	var person := str(ts.admiral) == "human" or deputy_leads
	if Game.variant_for(team, "aiw_postcall") != "on" or person or not prof.on("react_under_attack"):
		_post_empty("a person has the Admiral's seat" if person else "the rule is off")
		return
	for id: int in _post.keys():
		var held: Squad = world.squads.get(id) as Squad
		var gone := ""
		if held == null or _ships_of(held).is_empty():
			gone = "it has no ship left"
		elif str(held.order.get("kind", "")) == OrderKinds.RETREAT:
			gone = "it is going home"
		if gone != "":
			var was: Dictionary = _post[id]
			_post.erase(id)
			_post_note("released", id, was, gone)
		elif wave_holds(id):
			_post_empty("the wave bell takes it")
	if ts.defending(now) or ts.siege_lane != "":
		_post_empty("the base alarm" if ts.defending(now) else "our siege")
		return
	for id: int in _post.keys():
		var info: Dictionary = _post[id]
		if PilotSenses.place_hit(info["place"], now):
			info["calm"] = -1.0
		elif float(info["calm"]) < 0.0:
			info["calm"] = now
		elif now - float(info["calm"]) >= POST_CALM_S - 0.01:
			var rec: Squad = world.squads.get(id) as Squad
			_post.erase(id)
			_post_due[id] = {"p": Vector2(rec.rally), "take": false, "info": info, "chose": "sends %s back to its rally point" % _name_of(rec),
					"over": "leaving it where it is", "why": "the %s of the %s lane is calm" % [info["what"], info["lane"]]}
	_post_take()


## The threatened places of our lanes, a post before a turret, then lane order: [{"lane", "place"}].
func _post_places() -> Array:
	var posts: Array = []
	var turrets: Array = []
	for lane: String in MapLayout.LANE_ORDER:
		var place := PilotSenses.threatened_place(world, team, lane)
		if place != null:
			(posts if place is DefensePost else turrets).append({"lane": lane, "place": place})
	return posts + turrets


## With none held: the nearest free squadron in reach of the first threatened place that has one (the lower id on a tie).
func _post_take() -> void:
	if not _post.is_empty() or not _post_due.is_empty():
		return
	var places := _post_places()
	if places.is_empty():
		return
	for row: Dictionary in places:
		var place: Unit = row["place"]
		var lane := str(row["lane"])
		var pts := MapLayout.lane_points(lane, team)
		var best: Squad = null
		var best_d := INF
		var best_p := Vector2.ZERO
		for rec: Squad in _own_squads():
			if rec.id == _filler_id or _called.has(rec.id) or wave_holds(rec.id) or assault.has(rec.id) \
					or str(rec.order.get("kind", "")) == OrderKinds.RETREAT:
				continue
			var ships := _ships_of(rec)
			var radius := 0.0
			for s: Ship in ships:
				radius = maxf(radius, s.radius)
			var point := PilotSenses.post_point(world, place, pts, radius)
			var d := _centre_of(ships).distance_to(point)
			if d < _reach_of(ships) and d < best_d:
				best = rec
				best_d = d
				best_p = point
		if best == null:
			continue
		var what := "post" if place is DefensePost else "turret"
		var info := {"place": place, "lane": lane, "what": what, "point": best_p, "calm": -1.0}
		_post[best.id] = info
		_post_due[best.id] = {"p": best_p, "take": true, "info": info, "chose": "sends %s to the %s of the %s lane" % [_name_of(best), what, lane],
				"over": "leaving it where it is", "why": "our %s lane's %s is under attack" % [lane, what]}
		return
	_bump("post_squad_none")


## Let the held squadron go with no order, and say why.
func _post_empty(why: String) -> void:
	for id: int in _post.keys():
		_post_note("emptied its list of", id, _post[id], why)
	_post.clear()
	_post_due.clear()


## The rule's own line in the decision log: the word, what happened, the squadron, the lane, the place, the distance and why.
func _post_note(what: String, id: int, info: Dictionary, why: String) -> void:
	var rec: Squad = world.squads.get(id) as Squad
	var place: Variant = info["place"]
	var d := -1
	if rec != null and not _ships_of(rec).is_empty() and place != null and is_instance_valid(place):
		d = roundi(_centre_of(_ships_of(rec)).distance_to((place as Node2D).global_position))
	AdmiralLog.of(world).note(team, "react.postcall", "on: %s squadron %d, %s lane, %s, distance %d: %s" % [what, id, info["lane"], info["what"], d, why])


## Send the rule's Move of this think. A siege declared since (the match's own Admiral calls this after its siege step)
## empties the list instead, with no order.
func post_send(ts: TeamState) -> void:
	if ts.siege_lane != "":
		_post_empty("our siege")
		return
	var ids: Array = _post_due.keys()
	ids.sort()
	for id: int in ids:
		var due: Dictionary = _post_due[id]
		var rec: Squad = world.squads.get(id) as Squad
		var sent := rec != null and _move(rec, due["p"] as Vector2, "react.postcall", due["chose"], due["over"], due["why"])
		if not due["take"]:
			_post_note("released", id, due["info"], due["why"])
		elif sent:
			_bump("post_squads")
			_post_note("took", id, due["info"], due["why"])
		else:
			_post.erase(id)
	_post_due.clear()


# --- pilots lost (note A4, a squadron fills in) --------------------------------------------------------------------------------

## After a pilot's ship was lost, while field_min_down (2) or more of our pilots are dead (on any lanes; the Admiral's own
## death does not count): our nearest bought squadron that is not called to defend gets a Move to the front of the first
## dead pilot's lane (the lowest seat's, AdmiralField.cover_lane; the point a lane rally uses). It goes back to its rally
## when fewer are dead. One squadron fills in at a time; it is sent again under the defence's re-send rule when the front
## moves.
## With the word help of aiw_arrive: only a squadron that can be there in time is sent; it keeps the lane it was sent for,
## its point follows that front only near the point first named; it is let go once it has been there (or after a minute on
## the way: AdmiralFleet.still_held) with no Move to its rally; after that minute, with two or more still dead on another
## lane first, the choice is made anew.
func _lost_act() -> void:
	var now := world.time
	if _filler_id != 0:
		var held: Squad = world.squads.get(_filler_id) as Squad
		if held == null or _ships_of(held).is_empty() or _called.has(_filler_id) or wave_holds(_filler_id) or post_holds(_filler_id):
			_filler_id = 0
	if not _lost_armed and _filler_id == 0:
		return
	var down := field.pilots_down()
	var word := AdmiralFleet.arrive_word(world, team)
	var arrive := word == "help" or word == "both"
	# (Is the squadron out still held? Its arrival is noted here.)
	var kept := arrive and _filler_id != 0 and _filler_held(now)
	if down < prof.i("field_min_down"):
		_lost_armed = false
		if not kept:
			# (In a base alarm the fleet layer orders nobody: then the squadron goes to its rally, as without the rule.)
			_release_filler(arrive and not world.teams[team].defending(now))
			return
		_bump("fill_kept")
		_differs(now)
	var lane := field.cover_lane()
	if arrive and _filler_id != 0:
		if down >= prof.i("field_min_down") and now - _filler_since >= AdmiralFleet.HELP_MAX_S and lane != _filler_lane:
			# Its minute is over and its lane may be fine: let go, and the choice is made anew.
			_filler_id = 0
			_differs(now)
		else:
			if lane != _filler_lane:
				_differs(now)
			lane = _filler_lane
	var point := Vector2(lanes.front_point(lane))
	if arrive:
		point = _out_of_reach(point)
	if _filler_id == 0:
		# aiw_lane: while the guard of the middle is open nobody is sent to fill in (_lost_armed stays: one may go later).
		if guard_mid:
			return
		var best: Squad = null
		var best_d := INF
		var nearest: Squad = null  # today's choice
		var nearest_d := INF
		for rec: Squad in _own_squads():
			# (aiw_finish: nor one that is attacking the mothership or waiting to: the next nearest goes. aiw_fleetwave: nor
			# one held at a wave, a post or a home turret.)
			if _called.has(rec.id) or assault.has(rec.id) or wave_holds(rec.id) or post_holds(rec.id):
				continue
			var centre := _centre_of(_ships_of(rec))
			var d := centre.distance_to(point)
			if d < nearest_d:
				nearest_d = d
				nearest = rec
			if d < best_d and (not arrive or AdmiralFleet.in_time(rec, centre, point)):
				best_d = d
				best = rec
		if arrive and best != nearest:
			_differs(now)
			if best == null:
				_bump("fill_too_far")
		if best != null and _move(best, point, "react.lost", "sends %s to the %s lane to fill in" % [_name_of(best), lane], "keeping it where it is",
				"%d of our pilots are down, so the nearest squadron holds the lane of the first of them" % down):
			_filler_id = best.id
			_filler_point = point
			_filler_t = now
			_filler_since = now
			_filler_there = -1.0
			_filler_first = point
			_filler_lane = lane
	else:
		# (The place is held only while the squadron is kept: after that it follows the front as without the rule.)
		if kept and point.distance_to(_filler_first) > AdmiralFleet.HELP_FOLLOW:
			if point.distance_to(_filler_point) > prof.f("react_resend_dist"):
				_differs(now)
			point = _filler_point
		if point.distance_to(_filler_point) > prof.f("react_resend_dist") and now - _filler_t >= prof.f("react_resend_gap_s"):
			var rec2: Squad = world.squads.get(_filler_id) as Squad
			_filler_t = now
			if _move(rec2, point, "react.lost", "sends %s to the front of the %s lane again" % [_name_of(rec2), lane], "keeping it where it is",
					"the front has moved more than %d since the last order" % roundi(prof.f("react_resend_dist"))):
				_filler_point = point


## The guard of the middle (aiw_lane) is open: a squadron that fills in, on any lane, is let go with no Move and joins
## the fleet. AdmiralFleet calls this at the start of its play, with or without a word of aiw_arrive.
func let_filler_go() -> void:
	_filler_id = 0


## The point `p` out of every uncovered enemy turret's reach, as the fleet puts the place of its helpers.
func _out_of_reach(p: Vector2) -> Vector2:
	var minions: Array = []
	for m in lanes.view.own_minions():
		minions.append((m as Node2D).global_position)
	return AdmiralPosture.clear_of_reach(p, lanes.view.enemy_turret_points(), minions, prof.f("fleet_turret_reach"), MapLayout.mothership_pos(team))


## The word help of aiw_arrive: note the arrival of the squadron that fills in and say whether it is still held.
func _filler_held(now: float) -> bool:
	var rec: Squad = world.squads.get(_filler_id) as Squad
	if _filler_there < 0.0 and _centre_of(_ships_of(rec)).distance_to(_filler_point) <= prof.f("react_resend_dist"):
		_filler_there = now
	return AdmiralFleet.still_held(_filler_since, _filler_there, now)


## A test of aiw_arrive has answered other than today's rule.
func _differs(now: float) -> void:
	if arrive_first_s < 0.0:
		arrive_first_s = now


## Fewer pilots are down: the squadron that filled in goes back to its rally point; with `quiet` (the word help of
## aiw_arrive) it is only let go, and the fleet layer gives the next order.
func _release_filler(quiet: bool = false) -> void:
	if _filler_id == 0:
		return
	var rec: Squad = world.squads.get(_filler_id) as Squad
	_filler_id = 0
	if quiet:
		_differs(world.time)
		return
	if rec != null and not _ships_of(rec).is_empty() and not _called.has(rec.id) and not wave_holds(rec.id) and not post_holds(rec.id):
		_move(rec, Vector2(rec.rally), "react.lost", "sends %s back to its rally point" % _name_of(rec), "leaving it on the lane", "fewer than %d of our pilots are down" % prof.i("field_min_down"))


## Is the lost ship with unit id `uid` the Admiral's own (its record is still known and holds the Admiral's seat)?
func _is_admiral_ship(uid: int) -> bool:
	var u: Variant = world.by_uid.get(uid)
	if u == null or not is_instance_valid(u) or not (u is Ship):
		return false
	var p: PilotProfile = (u as Ship).profile
	return p != null and p.role == "admiral"


## The ore that sits unspent while the fleet is full (it changes no spending).
func _count_float(ts: TeamState) -> void:
	if ts.production.capacity.room_for(1):
		return
	float_thinks += 1
	float_ore_sum += ts.treasury
	float_ore_max = maxf(float_ore_max, ts.treasury)


## Add `n` to counter `name`.
func _bump(name: String, n: int = 1) -> void:
	counters[name] = int(counters.get(name, 0)) + n


## Send an order of the Admiral's seat through the order queue's same-tick door and count it under `which` (the
## reaction's name). Returns "" or the refusal text.
func send(which: String, kind: String, settings: Dictionary, subjects: Array, target_kind: String, target: Variant) -> String:
	var why := world.orders.apply_now(Order.make(kind, team, Deputy.computer_seat(world, team), false, settings, subjects, target_kind, target))
	_bump("%s_%s_%s" % [which, kind, "ok" if why == "" else "fail"])
	return why


## Everything the audit prints, as one Dictionary of numbers.
func stats() -> Dictionary:
	var out := counters.duplicate()
	out["thinks"] = thinks
	out["arrive_first_s"] = arrive_first_s
	out["missed"] = missed
	out["float_thinks"] = float_thinks
	out["float_ore_sum"] = roundi(float_ore_sum)
	out["float_ore_max"] = roundi(float_ore_max)
	return out
