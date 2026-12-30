class_name AdmiralProduction
extends RefCounted
## WHAT THIS IS: how the computer Admiral buys fleet ships. It buys through the same build
## list and the same orders as a human Admiral, keeps the list funded, fills its fleet
## steadily, saves for a capital ship and never sits on money. Every buy and every hold goes
## into its log with the reason, as one plain line.
##
## HOW IT WORKS: run() is called once a second (step 8 of AdmiralAI's think) with the money
## to spare. It reads only what a player in its seat could see: its own list, its own
## treasury and its own unlocks, never the enemy's units. Its steps:
##   1. Income: the treasury's earnings of the last INCOME_WINDOW_S seconds, kept as a small
##      ring of whole numbers (one per think).
##   2. The fundable head: the item at the head of the list that only lacks ore holds the
##      ore turn. If its price is more than the treasury plus HEAD_WAIT_S seconds of income,
##      it is put on hold (HOLD_ITEM) so the item behind it can start; a held item goes on
##      again (HOLD_ITEM) when it has become fundable. An item a person held or resumed (a
##      deputy beside a human Admiral) is theirs: it is neither held nor let go here.
##   3. A capital ship (a Destroyer, or a Battlecruiser by _capital_hull's rule): once a Capital Ship Facility stands and a capital hull is unlocked,
##      the Admiral saves for one (no other ship is queued meanwhile). The ship is queued only
##      when its price is within the treasury plus HEAD_WAIT_S seconds of income, so it is
##      never an unfunded head. The goal is given up after SAVING_LAPSE_S seconds, so money
##      does not float. Never more than CAPITAL_MAX_PERCENT of the fleet limit are capital ships.
##   4. The fill schedule: while the fleet (living, building and waiting ships) is below the
##      target for the time (RtsHulls.fill_target), the next item is queued if the list has room
##      and what is already waiting, plus the new item, is within the money to spare plus
##      HEAD_WAIT_S seconds of income, less RESERVE. The mix follows what is unlocked: Fighter
##      squadrons until the Corvette Facility; then one corvette per three squadrons; after the
##      Frigate Facility one frigate per two squadrons; one squadron in three a Lance or Bomber
##      squadron when its research is done. New ships gather on the lane being pushed.
##   5. Repeat: Fighter squadrons are kept on repeat while the fleet, counted after the purchase of this think, is
##      below its target (with the cap-full reaction on, not while an item waits for room in the fleet). The computer's
##      own chair keeps them on repeat only while a Fighter squadron is what the mix is due and the money to spare holds
##      the reserve and one squadron (_repeat_due); a squadron the repeat queued counts for the mix like a bought one.
##      A deputy that buys for a human Admiral asks only for the fleet below its target. What the person set on the
##      repeat holds against it: a repeat they turned on stays on, and one they turned off beside it stays off (until
##      they turn it on, or switch the deputy off and on).
##   6. The floor (fleet_floor_pct of the target; 0: off, as every profile has it; the computer's own chair only): while the fleet is under that
##      share of its target, the repeat of step 5 no longer asks what the mix is due or what money there is
##      (_repeat_due is not asked), so the yard queues each finished Fighter squadron again. It still stops at the
##      target and while the Admiral saves for a capital ship. The research plan and the fill schedule stay as they are.
##   7. The owed squadron (the switch aiw_fleet, off by default; the computer's own chair only; until AIW_UNTIL). A
##      Fighter squadron is owed once the Research Module is built or ordered, and with the words "s3" and "s2" again
##      after every third (second) step of the plan, after every step while a turret of our middle lane is missing.
##      While it is owed (owes(), pay_owed()) AdmiralAI orders nothing that would take its money, run() buys nothing else
##      and the Fighter repeat is off (the deadline of an unpaid capital ship still runs); with "s3" and "s2" the repeat
##      stays off throughout. A listed squadron that waits for room or a busy yard line is not owed meanwhile. No Scout
##      squadron before the second combat squadron, with any word. An Admiral made in a running match counts the combat
##      squadrons its team owns.
##   8. The cover (the switch aiw_drone, words "c" and "pc"; the computer's own chair only). From cover_from_s our
##      middle front is sampled every half minute; under cover_front_pct twice in a row, with fewer bought ships than
##      cover_ships leaves room for, a Fighter squadron is owed (cover_owed(), pay_cover()), after step 7's. While it
##      is, AdmiralAI orders nothing that would take its money, no mining drone either; in the think in which the debt
##      begins, the unpaid items of the list are cancelled (cancel_unpaid() says which stay). Given up after
##      cover_lapse_s with nothing listed, or cover_total_s of debt in all, until the front has stood over the line.
##   9. Bombers for an open lane (the rule aiw_finish, part A; see _finish_wants_bombers()): while a lane is open and
##      too few Bombers can be had, a Bomber squadron is the mix's next, before everything else; price, reserve, target,
##      saving and Scouts stay as they are.
## Every number and switch is a key of the team's AdmiralProfile (AdmiralProfileData).
##
## WHO USES IT: AdmiralAI makes one per computer team (AdmiralAI.production) and calls run()
## in step 8. Its orders are PRODUCE, HOLD_ITEM and SET_REPEAT, sent through the order
## queue's same-tick door, so they are in the match log as the computer's ("a" lines).

## aiw_drone, the cover: seconds between two samples of our middle front.
const COVER_SAMPLE_S := 30.0
## The match second until which the rule of the switch aiw_fleet runs.
const AIW_UNTIL := 600.0
## aiw_rebuy: the seconds between two squadrons ordered in a turret's place (the site's lock of 60 and the half minute
## that such a turret stands).
const REBUY_SHIP_S := 90.0

## The game world.
var world: World
## What our team knows (our own ships exactly: TeamView).
var view: TeamView
## Our team: 0 = Aurelian, 1 = Vhorr.
var team := 0
## The lane helper (for the lane we are pushing); the rally "lane" of a bought squadron uses it
## through Production.
var lanes: AdmiralLanes
## This admiral's numbers and switches (AdmiralProfile).
var prof: AdmiralProfile
## The earnings of the last think by think: [match second, credits earned] pairs, whole numbers.
var _earn: Array = []
## The treasury and the credits spent at the last think (to tell earnings from spending).
var _last_treasury := -1.0
var _last_spent := 0.0  # the credits the team had spent as of the last think
## The ids of the items this part put on hold.
var _held := {}
## Squadrons bought since the last corvette, the last frigate and the last special squadron.
var _since_corvette := 0
var _since_frigate := 0  # squadrons bought since the last frigate
var _since_special := 0  # squadrons bought since the last special squadron
## Flips between the two corvettes, the two frigates and the two special squadrons.
var _flip_corvette := 0
var _flip_frigate := 0  # which of the two frigates comes next
var _flip_special := 0  # which of the two special squadrons comes next
## The match second the saving goal began, or -1 for none; and the second before which no new
## goal starts (after one was given up).
var _saving_since := -1.0
var _no_saving_until := 0.0  # no saving goal starts before this match second
## Capital ships this admiral has bought (the Battlecruiser turn), the hull of the running saving goal (kept until
## it is bought or given up), and whether the last Battlecruiser goal was given up (the next goal is then a Destroyer).
var _capitals_bought := 0
var _goal_hull := ""  # the hull of the running saving goal
var _bc_lapsed := false  # the last Battlecruiser goal was given up
## Combat squadrons bought so far (no Scout before the first), the Scouts alive at the last think, and the match second the last Scout squadron was seen gone.
var _squadrons_bought := 0
var _scouts_alive := 0  # the Scouts alive at the last think
var _scout_lost_at := -1000000.0  # the match second the last Scout squadron was seen gone
var _born := 0  # the world tick this admiral took the chair
var _ordered := ""  # the queued capital item not yet paid, or ""
var _displaced: Array = []  # the items taken out of a full list, to queue again
var _floored := false  # the fleet was under its floor at the last think
## aiw_fleet: the plan steps ordered since the last squadron (AdmiralAI counts them), the owed squadron that is in the
## list and not yet paid ("" for none), and whether this debt's "waits for" line is written.
var steps_since := 0
var _owed_id := ""  # the owed squadron in the list, until the yard has started it
var _aiw_waited := false  # the "waits for" line of this debt is written
var _in_place_at := -INF  # aiw_rebuy: the match second of the last squadron ordered in a turret's place
var _in_place: Dictionary = {}  # item id -> true for each squadron ordered in a turret's place
## aiw_drone, the cover: the match second of the next sample of our middle front, the samples in a row with it under
## the line, the listed squadron until the yard has started it ("" for none), the second the debt with nothing listed
## began (-1 for none), and whether it was given up and its "waits for" line written.
var _cover_next := 0.0
var _cover_low := 0
var _cover_id := ""
var _cover_since := -1.0
var _cover_lapsed := false
var _cover_waited := false
## The cover's second clock under one sign: the seconds it was owed, the second of the last think that owed it (INF for
## none) and the squadrons bought for it. A sample over the line clears the sum and the count.
var _cover_spent := 0.0
var _cover_at := INF  # the match second of the last think that owed the cover
var _cover_bought := 0  # the squadrons bought for the cover under this sign
var _counted := {}  # item id -> what _note_bought() added to _mix_counts() for it, to take back if it is cancelled
## aiw_finish: the Bomber squadrons bought because part A named them (the fun probe reads it).
var finish_yard_buys := 0
## aiw_finish: the thinks in which a step of the plan or a new saving for a big ship was held back for those Bombers
## (finish_first), and the match second of the last one.
var finish_first_held := 0
var _finish_held_at := -1.0  # the match second of the last think counted
## Every line this part has logged (the last 200), for tests.
var log: Array[String] = []
## The reading counter of --yard-why (tests and measuring only), or null.
var _why: RefCounted = load("res://scripts/ai/yard_why.gd").new() if Game.options.has("yard-why") else null


## Remember the world, our team and the lane helper. AdmiralAI makes this part once.
func _init(w: World, t: int, l: AdmiralLanes, p: AdmiralProfile = null) -> void:
	world = w
	team = t
	lanes = l
	prof = p if p != null else AdmiralProfile.for_team(t, Game.options)
	view = TeamView.of(w, t, prof)
	_born = w.tick_count
	_cover_next = prof.f("cover_from_s")  # aiw_drone: the cover's samples run from here, half a minute apart
	# aiw_fleet: an Admiral that takes the chair in a running match counts the combat squadrons its team already owns.
	_squadrons_bought = 0 if aiw_word() == "off" else world.squads.values().filter(func(s: Squad) -> bool: return s.team == team and s.kind == "squadron" and s.hull_id != Ships.FREE_HULL and RtsHulls.class_of(s.hull_id) == "squadron").size()
	Events.unit_killed.connect(_on_unit_killed)


## One think. `spare` is the credits the Admiral has to spare after its plan and its drones. `owed` (aiw_fleet): a
## Fighter squadron is owed this think, so nothing else is bought, saved for or let go on, and the repeat is off.
func run(ts: TeamState, spare: float, owed: bool = false) -> void:
	if not prof.on("buys"):
		return
	var prod := ts.production
	var listed := prod.items.map(func(it: Dictionary) -> String: return str(it["id"])) if _why != null else []
	_note_income(ts)
	_note_scouts()
	var income := _income_per_second()
	for r: Dictionary in prod.take_requeued():
		_note_bought(str(r["hull"]))
		_say("repeats %s x%d (%d): Fighter squadrons are on repeat while the fleet is below its target" % [str(Ships.HULLS[str(r["hull"])]["label"]), int(r["count"]), int(r["price"])], "yard.repeat")
	if prof.on("holds_head"):
		_head_rule(ts, prod, income, owed)
	# A repeat taken out of a full list comes back once no capital ship is listed or saved for and there is room.
	if not owed and not _displaced.is_empty() and _saving_since < 0.0 and prod.ship_items() < RtsHulls.DEPTH_SHIPS and prod.capacity.alive() + prod.ships_in_list() + int(_displaced[0]["count"]) <= prod.capacity.ship_limit() and not prod.items.any(func(it: Dictionary) -> bool: return it["kind"] == Production.SHIP and RtsHulls.is_capital(str(it["what"]))):
		if _send(OrderKinds.PRODUCE, {"hull": _displaced[0]["what"], "count": _displaced[0]["count"], "rally": "lane"}, "none", 0) == "":
			_say("queues again the %s it took out of the full list" % str(Ships.HULLS[str(_displaced.pop_front()["what"])]["label"]), "yard.room")
	var saving := false
	# aiw_fleet: while a squadron is owed only the deadline of a queued, unpaid capital ship still runs (it is given up).
	if prof.on("saves_capital") and (not owed or (_ordered != "" and not prod.find(_ordered).get("started", true) and world.time - _saving_since > prof.f("saving_lapse_s"))):
		saving = _capital_goal(ts, prod, income)
	var target := _target(prod)
	var total := prod.capacity.alive() + prod.ships_in_list()
	var floored := under_floor(ts)
	if floored != _floored:
		_floored = floored
		_say("finds its fleet %s its floor (%d of %d wanted, floor %d%%): %s" % ["under" if floored else "back at", total, target, roundi(prof.f("fleet_floor_pct")), "the Fighter repeat may run whatever ship the mix is due, with no money held back for it" if floored else "the Fighter repeat runs again only while a Fighter squadron is due and the money holds it"], "yard.fill")
	if not owed and not _scout_goal(ts, prod, total, saving) and not saving:
		_fill(ts, prod, income, spare, target, total)
	if prof.on("repeats"):
		var own: bool = world.teams[team].admiral != "human"  # a deputy keeps the plain rule
		var fleet := prod.capacity.alive() + prod.ships_in_list() if own else total  # own: with this think's purchase
		# aiw_fleet: with "s3" and "s2" no finished squadron queues itself again, so the money is there for the owed one.
		var held_off := owed or (aiw_word() in ["s3", "s2"] and world.time < AIW_UNTIL)
		_repeat(prod, not held_off and fleet < target and (not own or _saving_since < 0.0 or _ordered != "") and (not own or under_floor(ts) or _repeat_due(ts, prod, spare)))  # a computer Admiral: off while it saves
	if _why != null:
		_why.note(self, ts, spare, income, target, prod.items.any(func(it: Dictionary) -> bool: return it["kind"] == Production.SHIP and not listed.has(str(it["id"]))))


# --- income ------------------------------------------------------------------------------

## Write down what the treasury earned since the last think: its change plus what was spent.
func _note_income(ts: TeamState) -> void:
	if _last_treasury >= 0.0:
		var gained := (ts.treasury - _last_treasury) + (ts.spent - _last_spent)
		_earn.append([int(world.time), maxi(0, roundi(gained))])
	_last_treasury = ts.treasury
	_last_spent = ts.spent
	while not _earn.is_empty() and world.time - float((_earn[0] as Array)[0]) > prof.f("income_window_s"):
		_earn.pop_front()


## The earnings a second over the window (the match's age when it is younger than the window).
func _income_per_second() -> float:
	var sum := 0
	for e: Array in _earn:
		sum += int(e[1])
	return float(sum) / maxf(1.0, minf(prof.f("income_window_s"), world.time))


## Can an item of `price` be paid within HEAD_WAIT_S seconds, from the money `have` and the income?
func _fundable(price: float, have: float, income: float) -> bool:
	return price <= have + income * prof.f("head_wait_s")


# --- the fundable head -----------------------------------------------------------------------

## Let every item this Admiral put on hold itself go on again, and put the Fighter repeat back to what the person set
## (a deputy that hands the seat back to a person takes its habits with it). An item that is gone or no longer held (the
## person cancelled it, say) is passed over: an order for it would be refused. So is an item the person has since held
## or resumed: it is theirs.
func release_holds() -> void:
	var list := (world.teams[team] as TeamState).production
	for id: String in _held:
		var it := list.find(id)
		if bool(it.get("held", false)) and not it.has("person"):
			_send(OrderKinds.HOLD_ITEM, {"hold": 0}, "item", id)
	_held.clear()
	var wish := int(list.repeat_person.get(Ships.DEFAULT_HULL, 0))  # off until the person said otherwise
	if int(list.repeat.get(Ships.DEFAULT_HULL, 0)) != wish:
		_send(OrderKinds.SET_REPEAT, {"repeat": wish}, "id", Ships.DEFAULT_HULL)


## Put the head of the list on hold when it cannot be paid within HEAD_WAIT_S seconds and some
## other item waits behind it (so that one may start), and let a held item go on when the
## treasury can pay it now or nothing waits behind it any more. An item the person has held or
## resumed is left alone, and so is one with a first order while the team earns anything: this
## Admiral's own hold on such an item ends. With `holding_back` (a squadron is owed, aiw_fleet)
## no held item goes on but such a one with a first order.
func _head_rule(ts: TeamState, prod: Production, income: float, holding_back: bool = false) -> void:
	var waiting := 0
	for it: Dictionary in prod.items:
		if not it["started"] and not it["held"]:
			waiting += 1
	for id: String in _held.keys():
		var it := prod.find(id)
		if it.is_empty() or not it["held"] or it.has("person"):
			_held.erase(id)
		elif (it.has("first") and roundi(income) > 0) or (not holding_back and (float(it["price"]) <= ts.treasury or waiting == 0)):
			var reason := "it has a first order" if it.has("first") else "the treasury %d pays it now or nothing else waits" % int(ts.treasury)
			AdmiralLog.of(world).expect(team, "HOLD_ITEM", "yard.head", "goes on with %s (%d)" % [prod.label(it), int(it["price"])], "keeping it on hold", reason)
			if _send(OrderKinds.HOLD_ITEM, {"hold": 0}, "item", id) == "":
				_say("goes on with %s (%d): %s" % [prod.label(it), int(it["price"]), reason])
				_held.erase(id)
	for it: Dictionary in prod.items:
		if it["running"] or it["held"] or it["started"] or it["why"] != "ore" or str(it["id"]) == _ordered or str(it["id"]) == _owed_id or str(it["id"]) == _cover_id or _in_place.has(str(it["id"])):
			continue
		if waiting > 1 and not (it.has("person") or (it.has("first") and roundi(income) > 0)) and not _fundable(float(it["price"]), ts.treasury, income):
			AdmiralLog.of(world).expect(team, "HOLD_ITEM", "yard.head", "holds %s (%d)" % [prod.label(it), int(it["price"])], "letting the next item start", "the treasury %d and the income %d a second do not pay it within %d seconds" % [int(ts.treasury), roundi(income), int(prof.f("head_wait_s"))])
			if _send(OrderKinds.HOLD_ITEM, {"hold": 1}, "item", str(it["id"])) == "":
				_held[str(it["id"])] = true
				_say("holds %s (%d): the treasury %d and the income %d a second do not pay it within %d seconds, so the next item may start" % [prod.label(it), int(it["price"]), int(ts.treasury), roundi(income), int(prof.f("head_wait_s"))])
		break


# --- a capital ship ---------------------------------------------------------------------------

## The capital hull the Admiral wants now ("" for none): a Battlecruiser, once unlocked, for one capital in
## "bc_every" and whenever it knows more enemy Destroyers than it has (both sides counted with their pilots'
## own): that counter wins over the turn. After a lapsed Battlecruiser goal the next goal, the counter's too, is
## a Destroyer. A goal already being saved for keeps its hull (_capital_goal). Else the Destroyer.
func _capital_hull(ts: TeamState) -> String:
	if not ts.facilities.has("capital"):
		return ""
	var first: String = RtsHulls.CAPITAL_PAIR[0]
	var second: String = RtsHulls.CAPITAL_PAIR[1]
	if prof.on("battlecruisers") and not _bc_lapsed and ts.ship_unlocked(second):
		var every := prof.i("bc_every")
		if _capitals_bought % every == every - 1 or view.enemy_hull_count(first) > view.own_hull_count(first, true):
			return second
	for hull: String in RtsHulls.CAPITAL_PAIR:
		if ts.ship_unlocked(hull):
			return hull
	return ""


## The saving goal for a capital ship. Returns true while the Admiral is saving (so it queues no
## other ship). Queues the ship when it is fundable within HEAD_WAIT_S seconds.
func _capital_goal(ts: TeamState, prod: Production, income: float) -> bool:
	# A queued capital ship counts when it is paid; the deadline stays until then.
	if _ordered != "":
		var queued := prod.find(_ordered)
		if not queued.is_empty() and not queued["started"]:
			if world.time - _saving_since <= prof.f("saving_lapse_s"):
				return true
			if queued.has("person") or queued.has("first"):  # held, resumed or given a first order: the person's now
				_saving_since = -1.0
			else:
				_send(OrderKinds.CANCEL, {}, "item", _ordered)  # not paid by the deadline: given up below
		else:
			_capitals_bought += 0 if queued.is_empty() else 1
			_bc_lapsed = _bc_lapsed and queued.is_empty()
			_saving_since = -1.0
		_ordered = ""
	var hull := _capital_hull(ts)
	if _saving_since >= 0.0 and _goal_hull != "" and hull != "":
		hull = _goal_hull
	if hull == "" or world.time < _no_saving_until:
		_saving_since = -1.0
		return false
	# One at a time, and not past the share of the fleet limit.
	var capitals := view.own_capitals()
	var listed := 0
	for it: Dictionary in prod.items:
		if it["kind"] == Production.SHIP and RtsHulls.is_capital(str(it["what"])):
			capitals += 1
			listed += 1
	var most := maxi(1, floori(float(prod.capacity.limit()) * prof.f("capital_max_pct") / 100.0))
	if capitals >= most or listed > 0:
		_saving_since = -1.0
		return false
	if not prod.capacity.room_for(1 + prod.ships_in_list() - _building_ships(prod)) or (prod.ship_items() >= RtsHulls.DEPTH_SHIPS and _spare_repeat(prod).is_empty()):
		_saving_since = -1.0
		return false
	var price := float(RtsHulls.price_of(hull, 1))
	if _saving_since < 0.0:
		# aiw_finish, the row finish_first: no NEW saving begins while the yard wants its Bombers; one that runs goes on.
		if finish_holds_plan(ts):
			count_finish_held()
			return false
		_saving_since = world.time
		_goal_hull = hull
		_say("saves for %s (%d): the treasury %d" % [PilotLog._with_article(str(Ships.HULLS[hull]["label"])), int(price), int(ts.treasury)], "yard.save")
		AdmiralLog.feed(world, team, "The %s Admiral is saving for %s." % [Rules.TEAM_DISPLAY[team], PilotLog._with_article(str(Ships.HULLS[hull]["label"]))])
		if prof.on("battlecruisers") and hull == RtsHulls.CAPITAL_PAIR[1]:
			_say("picks a Battlecruiser over a Destroyer: %d enemy Destroyers known against %d of its own, %d capital ships bought so far" % [view.enemy_hull_count(RtsHulls.CAPITAL_PAIR[0]), view.own_hull_count(RtsHulls.CAPITAL_PAIR[0], true), _capitals_bought], "yard.battlecruiser")
	if _fundable(price + _claims(prod), ts.treasury, income) and world.time - _saving_since <= prof.f("saving_lapse_s"):
		if not _make_room(prod):
			return true
		AdmiralLog.of(world).expect(team, "PRODUCE", "yard.capital", "buys %s (%d)" % [PilotLog._with_article(str(Ships.HULLS[hull]["label"])), int(price)], "more fleet filling", "the treasury %d and the income %d a second pay it within %d seconds" % [int(ts.treasury), roundi(income), int(prof.f("head_wait_s"))])
		if _send(OrderKinds.PRODUCE, {"hull": hull, "count": 1, "rally": "lane"}, "none", 0) == "":
			_say("buys %s (%d): the treasury %d and the income %d a second pay it within %d seconds" % [PilotLog._with_article(str(Ships.HULLS[hull]["label"])), int(price), int(ts.treasury), roundi(income), int(prof.f("head_wait_s"))])
			_ordered = str(prod.items.back()["id"])
			return true
	if world.time - _saving_since > prof.f("saving_lapse_s"):
		_say("gives up saving for %s after %d seconds: the money goes to the fleet" % [PilotLog._with_article(str(Ships.HULLS[hull]["label"])), int(prof.f("saving_lapse_s"))], "yard.save")
		_bc_lapsed = hull == RtsHulls.CAPITAL_PAIR[1]
		_saving_since = -1.0
		_no_saving_until = world.time + prof.f("saving_lapse_s")
		return false
	return true


## Our own ship item that may give its place up, with the least progress (a tie: the last), or {}: one on repeat, or a
## Fighter squadron. Only the computer's own chair takes one (never a deputy), only of items queued since it took the
## chair (never a human's).
func _spare_repeat(prod: Production) -> Dictionary:
	var best := {}
	for it: Dictionary in prod.items:
		var repeating := int(prod.repeat.get(str(it["what"]), 0)) == 1 or str(it["what"]) == Ships.DEFAULT_HULL
		if it["kind"] == Production.SHIP and not bool(it.get("refit", false)) and repeating and world.teams[team].admiral != "human" and int(it["seat"]) == Rules.ADMIRAL_SEAT and int(it["queued"]) >= _born:
			if best.is_empty() or float(it["done"]) / maxf(1.0, float(it["ticks"])) <= float(best["done"]) / maxf(1.0, float(best["ticks"])):
				best = it
	return best


## A place in the list for a capital ship or a Scout squadron: with a full list the item of _spare_repeat gives its
## place up (the CANCEL order; a started build gives back what it paid). It is queued again when there is room.
## False when the list is full and nothing in it may give way, or the order is refused.
func _make_room(prod: Production) -> bool:
	if prod.ship_items() < RtsHulls.DEPTH_SHIPS:
		return true
	var old := _spare_repeat(prod)
	if old.is_empty():
		return false
	var text := "takes %s out of the full list: it is queued again when there is room" % prod.label(old)
	AdmiralLog.of(world).expect(team, "CANCEL", "yard.room", text, "", "the list holds %d ship items and another ship is due" % RtsHulls.DEPTH_SHIPS)
	if _send(OrderKinds.CANCEL, {}, "item", str(old["id"])) != "":
		return false
	_say(text)
	_displaced.append(old)
	return true


## How many ships are being built (not waiting) in the list.
func _building_ships(prod: Production) -> int:
	var n := 0
	for it: Dictionary in prod.items:
		if it["kind"] == Production.SHIP and it["running"]:
			n += int(it["count"])
	return n


## The credits the items that wait for ore will take: the prices of the ones that have not started
## and are not on hold.
func _claims(prod: Production) -> float:
	var sum := 0.0
	for it: Dictionary in prod.items:
		if not it["started"] and not it["held"]:
			sum += float(it["price"])
	return sum


# --- the fill schedule ------------------------------------------------------------------------

## Queue the next item of the mix when the fleet is below its target (see the top of the file).
func _fill(ts: TeamState, prod: Production, income: float, spare: float, target: int, total: int) -> void:
	if total >= target or prod.ship_items() >= RtsHulls.DEPTH_SHIPS:
		return
	var pick := _next_hull(ts)
	var hull: String = pick[0]
	var count: int = pick[1]
	if hull == "" or total + count > prod.capacity.ship_limit():
		return
	var price := float(RtsHulls.price_of(hull, count))
	var money := minf(spare, ts.treasury)
	if _claims(prod) + price > money + income * prof.f("head_wait_s") - prof.f("reserve"):
		return
	AdmiralLog.of(world).expect(team, "PRODUCE", "yard.fill", "buys %s x%d (%d)" % [str(Ships.HULLS[hull]["label"]), count, int(price)],
		"a Fighter squadron" if hull != Ships.DEFAULT_HULL else "a larger ship (none is due or unlocked)",
		"the fleet is %d of %d wanted by %s, the treasury %d, %d to spare, the income %d a second" % [total, target, Util.clock(world.time), int(ts.treasury), int(spare), roundi(income)])
	# (aiw_finish: did part A name this hull? Asked before the order lists it.)
	var for_finish := hull == TeamView.FINISH_BOMBER and _finish_wants_bombers(ts)
	if _send(OrderKinds.PRODUCE, {"hull": hull, "count": count, "rally": "lane"}, "none", 0) != "":
		return
	finish_yard_buys += 1 if for_finish else 0
	_note_bought(hull)
	_say("buys %s x%d (%d): the fleet is %d of %d wanted by %s, the treasury %d, %d to spare, the income %d a second" % [str(Ships.HULLS[hull]["label"]), count, int(price), total, target, Util.clock(world.time), int(ts.treasury), int(spare), roundi(income)])


## Note when our last Scout squadron is gone (its records hold no ship any more): no new one for "scout_again_secs".
func _note_scouts() -> void:
	if not prof.on("scouts"):
		return
	var alive := view.own_hull_count(Ships.FREE_HULL)
	if _scouts_alive > 0 and alive == 0 and world.time - _scout_lost_at > 1.0:  # gone with no death seen
		_scout_lost_at = world.time
	_scouts_alive = alive


## One of our Scouts died (between two thinks too): the pause before the next squadron starts at the last death.
func _on_unit_killed(unit: Node, _info: RefCounted) -> void:
	var s := unit as Ship
	if s != null and s.team == team and s.hull_id == Ships.FREE_HULL and s.profile != null and s.profile.is_crew:
		_scout_lost_at = world.time


## One Scout squadron when the team sees too little of the lanes and has no Scout alive or listed, never before the
## first combat squadron, nor within "scout_again_secs" of a loss. It is bought when the treasury holds what already
## waits, its price and the reserve once. While a capital ship is saved for (`saving`) it waits, unless the sight share
## is under half of "scout_sight_pct". True when it queued one (the fill waits for the next think).
func _scout_goal(ts: TeamState, prod: Production, total: int, saving: bool) -> bool:
	var first_squadrons := 2 if aiw_word() != "off" and world.time < AIW_UNTIL else 1  # aiw_fleet: the Scouts wait
	if not prof.on("scouts") or _squadrons_bought < first_squadrons or world.time - _scout_lost_at < prof.f("scout_again_secs"):
		return false
	var hull: String = Ships.FREE_HULL
	var count := RtsHulls.SQUADRON_SIZE
	if total + count > prod.capacity.ship_limit() or view.own_hull_count(hull) > 0:
		return false
	for it: Dictionary in prod.items:
		if it["kind"] == Production.SHIP and str(it["what"]) == hull:
			return false
	var sight := view.lane_sight_pct(prof.i("scout_lane_samples"))
	var bar := prof.f("scout_sight_pct") * (0.5 if saving else 1.0)
	if sight >= bar:
		return false
	var price := float(RtsHulls.price_of(hull, count))
	if _claims(prod) + price + prof.f("reserve") > ts.treasury or not _make_room(prod):
		return false
	var why := "its team sees %d%% of the lanes (under %d%%) and has no Scout" % [roundi(sight), int(bar)]
	AdmiralLog.of(world).expect(team, "PRODUCE", "yard.scout", "buys %s x%d (%d)" % [str(Ships.HULLS[hull]["label"]), count, int(price)], "more fleet filling", why)
	if _send(OrderKinds.PRODUCE, {"hull": hull, "count": count, "rally": "lane"}, "none", 0) != "":
		return false
	_say("buys %s x%d (%d): %s" % [str(Ships.HULLS[hull]["label"]), count, int(price), why])
	return true


## The rule aiw_finish, part A (the row finish_yard, 0 = off): does the yard want a Bomber squadron for a mothership whose
## lane is open? With THE DOOR open (TeamView.finish_door, nothing for a person's team) and the Bomber unlocked: while fewer
## than finish_yard Bombers are AVAILABLE and listed together, and fewer than twice as many in all (the docked too). It
## only asks: _fill() and _repeat_due() both do.
func _finish_wants_bombers(ts: TeamState) -> bool:
	var want := prof.f("finish_yard")
	var hull := TeamView.FINISH_BOMBER
	if want <= 0.0 or view.finish_door().is_empty() or not ts.ship_unlocked(hull):
		return false
	var listed := 0
	for it: Dictionary in ts.production.items:
		if it["kind"] == Production.SHIP and str(it["what"]) == hull:
			listed += int(it["count"])
	return view.own_available(hull) + listed < want and view.own_hull_count(hull) + listed < want * 2.0


## The rule aiw_finish, the row finish_first (0 = off, the default): does the money wait for the Bombers in this think?
## While the yard buys, wants Bombers for an open mothership (_finish_wants_bombers) and could really take a squadron of
## them next (_finish_can_take), the build plan takes no step (AdmiralAI) and no new saving for a big ship begins
## (_capital_goal). Else both go on as without the row. With the row at 0 nothing of the world is read.
func finish_holds_plan(ts: TeamState) -> bool:
	return prof.on("finish_first") and prof.on("buys") and _finish_wants_bombers(ts) and _finish_can_take(ts.production)


## Could the yard take a Bomber squadron next? The mothership, where every ship is made, lives and can launch; the list has
## a place; and the fleet with the ordered ships has room for three more under its target and under the limit. (A wait for
## a squadron the yard cannot take would have no end.)
func _finish_can_take(prod: Production) -> bool:
	var ms := view.own_ms()
	var with_three := prod.capacity.alive() + prod.ships_in_list() + 3
	return ms != null and ms.available() and prod.ship_items() < RtsHulls.DEPTH_SHIPS and with_three <= _target(prod) and with_three <= prod.capacity.ship_limit()


## Count this think once in finish_first_held: a plan step, a new saving or both were held back in it.
func count_finish_held() -> void:
	if _finish_held_at != world.time:
		_finish_held_at = world.time
		finish_first_held += 1


## The next hull of the mix and how many ships it has: ["", 0] when nothing can be bought. A Bomber squadron wanted by
## the rule aiw_finish goes before everything else of the mix (and the Fighter repeat is then off, _repeat_due).
func _next_hull(ts: TeamState) -> Array:
	if _finish_wants_bombers(ts):
		return [TeamView.FINISH_BOMBER, 3]
	if ts.facilities.has("frigate") and _since_frigate >= prof.i("per_frigate"):
		var frigate: String = RtsHulls.FRIGATE_PAIR[0] if (_flip_frigate % 2 == 0 and ts.ship_unlocked(RtsHulls.FRIGATE_PAIR[0])) else RtsHulls.FRIGATE_PAIR[1]
		if ts.ship_unlocked(frigate):
			return [frigate, 1]
	if ts.facilities.has("corvette") and _since_corvette >= prof.i("per_corvette"):
		var corvette: String = RtsHulls.CORVETTE_PAIR[0] if (_flip_corvette % 2 == 1 and ts.ship_unlocked(RtsHulls.CORVETTE_PAIR[0])) else RtsHulls.CORVETTE_PAIR[1]
		if ts.ship_unlocked(corvette):
			return [corvette, 1]
	if _since_special >= prof.i("special_one_in") - 1:
		var special: String = RtsHulls.SPECIAL_PAIR[0] if _flip_special % 2 == 0 else RtsHulls.SPECIAL_PAIR[1]
		if not ts.ship_unlocked(special):
			special = RtsHulls.SPECIAL_PAIR[1] if special == RtsHulls.SPECIAL_PAIR[0] else RtsHulls.SPECIAL_PAIR[0]
		if ts.ship_unlocked(special):
			return [special, 3]
	return [Ships.DEFAULT_HULL, 3]


## The counters _note_bought() writes: squadrons since a corvette, a frigate and a special one, squadrons bought and
## plan steps since the last.
func _mix_counts() -> Array:
	return [_since_corvette, _since_frigate, _since_special, _squadrons_bought, steps_since]


## Remember that a ship of `hull` was bought, for the mix; what it changes is kept with the item just listed.
func _note_bought(hull: String) -> void:
	var before := _mix_counts()
	match RtsHulls.class_of(hull):
		"squadron":
			steps_since = 0
			_squadrons_bought += 1
			_since_corvette += 1
			_since_frigate += 1
			if hull == Ships.DEFAULT_HULL:
				_since_special += 1
			else:
				_since_special = 0
				_flip_special += 1
		"corvette":
			_since_corvette = 0
			_flip_corvette += 1
		"frigate":
			_since_frigate = 0
			_flip_frigate += 1
	var listed: Array = world.teams[team].production.items.filter(func(it: Dictionary) -> bool: return it["kind"] == Production.SHIP and str(it["what"]) == hull and not it["started"] and not it.has("refit") and not _counted.has(str(it["id"])))
	if not listed.is_empty():
		var after := _mix_counts()
		_counted[str(listed.back()["id"])] = range(after.size()).map(func(i: int) -> int: return after[i] - before[i])


# --- repeat ------------------------------------------------------------------------------------

## Is a Fighter squadron from the repeat the computer Admiral's own next buy? Yes while the mix is due a Fighter
## squadron and the money to spare (never the research's money, never more than the treasury), less what already waits
## for ore, holds the reserve and one squadron. The yard pays a repeat as a squadron finishes, not at a think, so two
## squadrons that finish between two thinks may both be queued again, and the money may go under the reserve by one price.
func _repeat_due(ts: TeamState, prod: Production, spare: float) -> bool:
	if _next_hull(ts)[0] != Ships.DEFAULT_HULL:
		return false
	var price := float(RtsHulls.price_of(Ships.DEFAULT_HULL, RtsHulls.SQUADRON_SIZE))
	return minf(spare, ts.treasury) - _claims(prod) >= prof.f("reserve") + price


# --- the floor ---------------------------------------------------------------------------------

## The ships the fill schedule wants by now.
func _target(prod: Production) -> int:
	return RtsHulls.fill_target(world.time, prod.capacity.ship_limit(), [prof.f("fill_t1_s"), prof.f("fill_t2_s"), prof.f("fill_t3_s")], [prof.f("fill_p1_pct"), prof.f("fill_p2_pct"), prof.f("fill_p3_pct")])


## Is the fleet (living, building and waiting) under fleet_floor_pct of its target? Never with the number at 0, and
## never for a human Admiral (a deputy's buying stays as it is).
func under_floor(ts: TeamState) -> bool:
	var share := prof.f("fleet_floor_pct")
	if share <= 0.0 or not prof.on("buys") or world.teams[team].admiral == "human":
		return false
	var prod := ts.production
	return float(prod.capacity.alive() + prod.ships_in_list()) < float(_target(prod)) * share / 100.0


## Keep Fighter squadrons on repeat while `below`, off otherwise.
func _repeat(prod: Production, below: bool) -> void:
	# The cap-full reaction (RT5 build 4a, react_cap_full): while an item waits for room the repeat is not turned back on.
	if below and prof.on("react_cap_full") and AdmiralReactions.waits_for_room(prod):
		below = false
	# A repeat the person turned off beside the deputy stays off; only a human Admiral's list is ever marked.
	if below and world.teams[team].admiral == "human" and prod.repeat_barred.has(Ships.DEFAULT_HULL):
		below = false
	# A repeat the person turned on is theirs too: the deputy keeps it on, at the fleet's target as well. Not under the
	# old rules, so an old recording plays as before.
	var theirs: bool = world.teams[team].admiral == "human" and Game.variant("order_hold") != "off" and int(prod.repeat_person.get(Ships.DEFAULT_HULL, 0)) == 1
	if theirs:
		below = true
	if (int(prod.repeat.get(Ships.DEFAULT_HULL, 0)) == 1) == below:
		return
	var why := "the person turned it on" if theirs else "the fleet is %s its target" % ("below" if below else "at")
	AdmiralLog.of(world).expect(team, "SET_REPEAT", "yard.repeat", "turns the Fighter repeat %s" % ("on" if below else "off"), "", why)
	_send(OrderKinds.SET_REPEAT, {"repeat": 1 if below else 0}, "id", Ships.DEFAULT_HULL)


# --- the owed squadron (aiw_fleet) -------------------------------------------------------------

## The team's word of the switch aiw_fleet ("off" | "one" | "s3" | "s2", Rules.VARIANT_DEFAULTS), always "off" for a
## person's chair. With the word off nothing of the world is read.
func aiw_word() -> String:
	var word := Game.variant_for(team, "aiw_fleet")
	return "off" if word == "off" or word == "" or world.teams[team].admiral == "human" else word


## Is a Fighter squadron owed (step 7 at the top)? One that is in the list stays owed until the yard has started it.
## False while the yard cannot take one, so that nothing is held back then: no room in the list or the fleet, and a
## listed one that waits for room or for a busy yard line (when the line frees and the ore is short, it is owed again).
func owes(ts: TeamState) -> bool:
	var word := aiw_word()
	if word == "off" or world.time >= AIW_UNTIL or not prof.on("buys"):
		return false
	var prod := ts.production
	if _owed_id != "":
		var it := prod.find(_owed_id)
		if not it.is_empty() and not it["started"]:
			return not str(it["why"]) in ["room", "line"]
		_owed_id = ""
	var due := false
	if prod.ship_items() < RtsHulls.DEPTH_SHIPS and prod.capacity.alive() + prod.ships_in_list() + RtsHulls.SQUADRON_SIZE <= prod.capacity.ship_limit():
		if _squadrons_bought < 1:
			due = ts.facilities.has("research") or ts.is_building("research")
		elif word != "one":
			due = steps_since >= _steps_limit(word)
	_aiw_waited = _aiw_waited and due
	return due


## Order the owed squadron when the money holds it: the treasury, less the prices of the items that could take ore now
## (not started, not held, not waiting for a busy line or anything else), has its price. The reserve and the income are
## not asked. `step` is the plan's next step ({} for none), for the log lines.
func pay_owed(ts: TeamState, step: Dictionary) -> void:
	if _owed_id != "":
		return
	var prod := ts.production
	var price := float(RtsHulls.price_of(Ships.DEFAULT_HULL, RtsHulls.SQUADRON_SIZE))
	var money := ts.treasury
	for it: Dictionary in prod.items:
		if not it["started"] and not it["held"] and str(it["why"]) in ["", "ore", "turn"]:
			money -= float(it["price"])
	var label := str(Ships.HULLS[Ships.DEFAULT_HULL]["label"])
	var over := "the plan" if step.is_empty() else "%s (%d)" % [str(step["id"]), int(step["cost"])]
	if money < price:
		if not _aiw_waited:
			_aiw_waited = true
			_say("waits for a %s squadron over %s: %d more credits are needed" % [label, over, ceili(price - money)], "yard.owed")
		return
	var why := "the first squadron comes before the second step, treasury %d" % int(ts.treasury)
	if _squadrons_bought >= 1:
		why = "%d steps since the last squadron, limit %d, middle turrets %s, treasury %d" % [steps_since, _steps_limit(aiw_word()), "one missing" if _middle_open() else "whole", int(ts.treasury)]
	var chose := "buys %s x%d (%d)" % [label, RtsHulls.SQUADRON_SIZE, int(price)]
	AdmiralLog.of(world).expect(team, "PRODUCE", "yard.owed", chose, over, why)
	if _send(OrderKinds.PRODUCE, {"hull": Ships.DEFAULT_HULL, "count": RtsHulls.SQUADRON_SIZE, "rally": "lane"}, "none", 0) != "":
		return
	_owed_id = str(prod.items.back()["id"])
	_aiw_waited = false
	_note_bought(Ships.DEFAULT_HULL)
	_say("%s over %s: %s" % [chose, over, why])


## The word ship of aiw_rebuy: in the think in which the builder skipped a site that today's rule would have bought
## (`skipped`, AdmiralBuilder.skipped_buy), one Fighter squadron is ordered in the turret's place; true when it was.
## pay_owed()'s money test, order and rally, on its own: pay_owed() sets _owed_id, which only owes() clears, so it would
## give one squadron a match. Not while the admiral buys nothing, not when the list has no place or the fleet no room for
## it, at most once in REBUY_SHIP_S.
func buy_in_place(ts: TeamState, skipped: bool) -> bool:
	if not skipped or view.rule_word("aiw_rebuy") != "ship" or not prof.on("buys") or world.time - _in_place_at < REBUY_SHIP_S:
		return false
	var prod := ts.production
	if prod.ship_items() >= RtsHulls.DEPTH_SHIPS or prod.capacity.alive() + prod.ships_in_list() + RtsHulls.SQUADRON_SIZE > prod.capacity.ship_limit():
		return false
	var price := float(RtsHulls.price_of(Ships.DEFAULT_HULL, RtsHulls.SQUADRON_SIZE))
	var money := ts.treasury
	for it: Dictionary in prod.items:
		if not it["started"] and not it["held"] and str(it["why"]) in ["", "ore", "turn"]:
			money -= float(it["price"])
	if money < price:
		return false
	var label := str(Ships.HULLS[Ships.DEFAULT_HULL]["label"])
	var chose := "buys %s x%d (%d)" % [label, RtsHulls.SQUADRON_SIZE, int(price)]
	AdmiralLog.of(world).expect(team, "PRODUCE", "yard.in_place", chose, "the lane turret", "the enemy's wave has passed its site, treasury %d" % int(ts.treasury))
	if _send(OrderKinds.PRODUCE, {"hull": Ships.DEFAULT_HULL, "count": RtsHulls.SQUADRON_SIZE, "rally": "lane"}, "none", 0) != "":
		return false
	_in_place_at = world.time
	# (Kept out of the head rule's hold and of cancel_unpaid(), as the owed squadron is: cancelled, its seconds would run.)
	_in_place[str(ts.production.items.back()["id"])] = true
	_note_bought(Ships.DEFAULT_HULL)
	_say("%s in the place of a turret the enemy's wave has passed" % chose, "yard.in_place")
	return true


## How many plan steps may be ordered between two squadrons with the word `word`: 3 ("s3") or 2 ("s2"), and 1 while a
## turret of our middle lane is missing.
func _steps_limit(word: String) -> int:
	return 1 if _middle_open() else (3 if word == "s3" else 2)


## Is a turret missing at a turret site of our middle lane (a slot without a turret of ours)?
func _middle_open() -> bool:
	return view.own_nodes().any(func(n: ResourceNode) -> bool: return n.lane == "mid" and MapLayout.is_lane_site_kind(n.node_kind) and n.turret_count(team) < n.slots.size())


# --- the switch aiw_drone ----------------------------------------------------------------------

## The team's word of the switch aiw_drone ("off" | "p" | "c" | "pc", Rules.VARIANT_DEFAULTS), always "off" for a
## person's chair.
func drone_word() -> String:
	return "off" if world.teams[team].admiral == "human" else Game.variant_for(team, "aiw_drone")


## A line of a rule of aiw_drone: on the match's output, as _say() writes it, and in the decision log.
func drone_say(text: String, rule: String, extra: Dictionary = {}) -> void:
	_say(text)
	AdmiralLog.of(world).note(team, rule, text, extra)


## Cancel every item of the build list that has not started, was listed since this Admiral took the chair and was not
## touched by a person, one CANCEL each (nothing was paid for them); with `kind` only the items of that kind. A refit
## stays, and so do aiw_fleet's listed squadron while that switch runs (it goes first) and the squadrons of aiw_rebuy.
## A cancelled ship the mix had counted is taken out of its counters. How many left.
func cancel_unpaid(ts: TeamState, kind: String = "") -> int:
	var ids: Array = ts.production.items.filter(func(it: Dictionary) -> bool: return (kind == "" or it["kind"] == kind) and not it["started"] and not it.has("person") and int(it["queued"]) >= _born and not it.get("refit", false) and (str(it["id"]) != _owed_id or world.time >= AIW_UNTIL) and not _in_place.has(str(it["id"]))).map(func(it: Dictionary) -> String: return str(it["id"]))
	var gone := ids.filter(func(id: String) -> bool: return _send(OrderKinds.CANCEL, {}, "item", id) == "")
	for id: String in gone:
		var added: Array = _counted.get(id, [0, 0, 0, 0, 0])
		_since_corvette -= int(added[0])
		_since_frigate -= int(added[1])
		_since_special -= int(added[2])
		_squadrons_bought -= int(added[3])
		steps_since -= int(added[4])
		_counted.erase(id)
	return gone.size()


## The cover (words "c" and "pc"): is a Fighter squadron owed? AdmiralAI asks once a think, before any money is spent.
## The sign is our middle front under cover_front_pct at this sample and at the one before: two, because one can fall
## into the seconds after our wave was destroyed at the middle and before the next has come up. The squadron is owed
## while the sign holds, a squadron more keeps the bought ships, alive or started, within cover_ships, and the fleet
## limit has room for it beside every listed ship; a listed one stays owed until the yard has started it. A debt with
## nothing listed for cover_lapse_s, or cover_total_s of debt in all, is given up until a sample is over the line again.
func cover_owed(ts: TeamState) -> bool:
	if not drone_word() in ["c", "pc"] or not prof.on("buys"):
		return false
	_cover_spent += maxf(0.0, world.time - _cover_at)
	_cover_at = INF
	if world.time >= _cover_next:
		# (The next half minute of the match: an Admiral made in a running one has none to catch up.)
		_cover_next = (floorf(world.time / COVER_SAMPLE_S) + 1.0) * COVER_SAMPLE_S
		_cover_low = _cover_low + 1 if lanes.front_frac("mid") * 100.0 < prof.f("cover_front_pct") else 0
		_cover_lapsed = _cover_lapsed and _cover_low > 0
		if _cover_low == 0:
			_cover_spent = 0.0
			_cover_bought = 0
	var prod := ts.production
	if _cover_id != "":
		var it := prod.find(_cover_id)
		if not it.is_empty() and not it["started"]:
			var waits := str(it["why"]) in ["room", "line"]
			_cover_at = INF if waits else world.time
			return not waits
		_cover_id = ""
	var out: int = prod.items.reduce(func(n: int, it: Dictionary) -> int: return n + int(it["count"]) if it["kind"] == Production.SHIP and it["started"] else n, prod.capacity.alive())
	var ends := _cover_low < 2 or prod.ship_items() >= RtsHulls.DEPTH_SHIPS or out + RtsHulls.SQUADRON_SIZE > prof.i("cover_ships") or prod.capacity.alive() + prod.ships_in_list() + RtsHulls.SQUADRON_SIZE > prod.capacity.ship_limit()
	var spent := _cover_spent >= prof.f("cover_total_s")
	if not ends and not _cover_lapsed and (spent or _cover_since >= 0.0 and world.time - _cover_since >= prof.f("cover_lapse_s")):
		_cover_lapsed = true
		drone_say("gives up the cover after %d seconds: %d squadrons bought" % [int(prof.f("cover_total_s")), _cover_bought] if spent else "gives up the cover squadron after %d seconds" % int(prof.f("cover_lapse_s")), "yard.cover")
	if ends or _cover_lapsed:
		cover_waits()
		_cover_waited = false
		return false
	if _cover_since < 0.0:
		_cover_since = world.time
		cancel_unpaid(ts)  # the debt begins: what is not paid yet would be counted before the squadron's price
	_cover_at = world.time
	return true


## Stop the lapse's clock: it starts anew at the next think that owes the cover (also while aiw_fleet's squadron goes
## first).
func cover_waits() -> void:
	_cover_since = -1.0


## Order the owed cover squadron when the money holds it: pay_owed()'s money test, squadron and rally.
func pay_cover(ts: TeamState) -> void:
	if _cover_id != "":
		return
	var prod := ts.production
	var price := float(RtsHulls.price_of(Ships.DEFAULT_HULL, RtsHulls.SQUADRON_SIZE))
	var money: float = prod.items.reduce(func(left: float, it: Dictionary) -> float: return left - float(it["price"]) if not it["started"] and not it["held"] and str(it["why"]) in ["", "ore", "turn"] else left, ts.treasury)
	if money < price:
		if not _cover_waited:
			_cover_waited = true
			drone_say("waits for a cover squadron over a mining drone: %d more credits are needed" % ceili(price - money), "yard.cover")
		return
	var chose := "buys %s x%d (%d) for cover" % [str(Ships.HULLS[Ships.DEFAULT_HULL]["label"]), RtsHulls.SQUADRON_SIZE, int(price)]
	var why := "our middle wave stands at %d percent of its lane (under %d) and %d bought ships are out, treasury %d" % [int(lanes.front_frac("mid") * 100.0), int(prof.f("cover_front_pct")), prod.capacity.alive() + prod.ships_in_list(), int(ts.treasury)]
	AdmiralLog.of(world).expect(team, "PRODUCE", "yard.cover", chose, "a mining drone", why)
	if _send(OrderKinds.PRODUCE, {"hull": Ships.DEFAULT_HULL, "count": RtsHulls.SQUADRON_SIZE, "rally": "lane"}, "none", 0) != "":
		return
	_cover_id = str(prod.items.back()["id"])
	cover_waits()
	_cover_waited = false
	_cover_bought += 1
	_note_bought(Ships.DEFAULT_HULL)
	_say("%s over a mining drone: %s" % [chose, why])


# --- sending and logging -------------------------------------------------------------------------

## Send an order of the Admiral's seat through the queue's same-tick door. Returns "" or the
## refusal text.
func _send(kind: String, settings: Dictionary, target_kind: String, target) -> String:
	return world.orders.apply_now(Order.make(kind, team, Deputy.computer_seat(world, team), false, settings, [], target_kind, target))


## Write one plain line about a decision: into the log and onto the match's output.
func _say(text: String, rule: String = "") -> void:
	var line := "YARD t=%d team=%d %s" % [int(world.time), team, text]
	log.append(line)
	if log.size() > 200:
		log.pop_front()
	print(line)
	if rule != "":
		AdmiralLog.of(world).note(team, rule, text)
