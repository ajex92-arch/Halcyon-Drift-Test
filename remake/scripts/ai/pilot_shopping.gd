class_name PilotShopping
extends RefCounted
## WHAT THIS IS: the "shopping brain" of an AI pilot (a part of PilotAI). It
## decides what to buy at the mothership (a hull, repair kits, modules and
## pilot gear), and whether something is worth flying home for in the
## middle of a match.
##
## HOW IT WORKS: every temperament has a wish list of hulls, best first
## (Ships.HULL_PREF). When docked, shop() buys the first hull on the list that is
## unlocked and affordable while keeping 120 credits spare, then repair kits
## (up to two), then the parts that suit the hull and are for sale (sale_order; the
## seven dimmed parts are never bought), then as much
## pilot gear as it can afford (GEAR_SMALL or GEAR_BIG). While flying,
## wants_shopping() says whether a better hull (or, with lots of credits, a
## piece of gear, or a part of its template with the cpu_templates switch on) is worth the trip home.
## A striker's Medium Bomber on the list is replaced by the bomber bomber_pick() chooses among the three (its numbers
## are in data/pilot_choice_rules.gd).
##
## WHO USES IT: PilotAI owns one (PilotAI.shopping). PilotAI.update_docked()
## calls shop(); PilotAI._think() calls wants_shopping(). Purchases go
## through PilotProfile (buy_hull, buy_kit, toggle_module, buy_gear). The static
## functions template_for, template_order, sale_order, buy_list and buy_modules are the one place
## a computer pilot's part buying is read. With the cpu_templates switch on (CS7, the cut form; the standard rule since 2026-12-24), shop() buys the
## for-sale parts of a template picked from Builds.CPU_TEMPLATES instead (cpu_order), and wants_shopping() may ask
## for a trip home for one it lacks (missing_part).
##
## With the wing_cpu rule on (wing_cpu_on(); off by default) a computer pilot also buys wingmen: at the dock after the
## hull and the kits (_buy_wing()), and by a call in flight for one it lost (wing_think()). Two running totals, the
## credits spent on the own ship (S) and on wingmen (W), hold W to a share f of S.
##
## Words used here:
##   hull    the ship type a pilot flies (scout, fighter, destroyer...).
##   module  an upgrade bolted onto a hull (at most 2 per ship); it is sold
##           back when the hull is traded in. Only parts that are for sale
##           (Parts.for_sale) are bought here.
##   gear    pilot equipment (helmet, suit, stick...) that the pilot keeps
##           through death; 6 inventory slots, at most one item per
##           category. Repair kits share those slots.

## Pilot gear for small ships (and for a pilot with no hull yet), in buying
## order: mostly agility and firepower (turning, fire rate, energy), with
## extra hull last. Item ids are from Items.ITEMS.
const GEAR_SMALL := ["stick_precision", "helm_target", "cockpit_capacitor", "impl_reflex", "chair_racing", "suit_pressure"]
## Pilot gear for bigger ships (corvettes and up), in buying order: mostly
## toughness (armor, shields, damage resistance), then quicker systems and
## faster firing.
const GEAR_BIG := ["suit_armored", "cockpit_shield", "chair_command", "helm_neural", "impl_stim", "stick_gunner"]
## The wing_cpu rule's numbers. f, the most W may be as a share of S, by role, before and from "later" (match seconds);
## "hold" is the match time from which the late choice may bind. For a call in flight: the ticks since the wing's last
## loss, the leader's least hull, the most distance from home (lane turrets stand 10,000 to 18,400 out) and the room at
## both ends that no enemy pilot may be in; and for the called ship to count as joined, how near its leader and in how
## many ticks.
const WING := {"lane": [0.6, 0.8], "jungle": [0.8, 1.0], "later": 480.0, "hold": 1080.0,
	"wait": 600, "hull": 0.7, "home": 16000.0, "clear": 2500.0, "join": 3000.0, "join_ticks": 2700}

## The pilot brain this part belongs to (we read its profile, temperament
## and the clock). It is reached through a weak link: see `_ai_ref`.
## Speed: every use of `ai` goes through the weak link (a small lookup), so each function below looks it up once into a local, `brain`, and uses that.
var ai: PilotAI:
	get:
		return _ai_ref.get_ref() as PilotAI

## A "weak" link to the brain. The brain holds this part with a normal
## (strong) link. If the part held the brain strongly too, each would keep
## the other alive forever and Godot could never free them (a memory leak).
## A weak link points at the brain without keeping it alive.
var _ai_ref: WeakRef
## The bomber a trip home was started for ("" = none): wish_list() keeps naming it while _call_holds(). Only the
## pilot's own decisions write it (shop() and wants_shopping()), so reading the wish list changes nothing.
var bomber_call := ""
## The life (PilotProfile.deaths) the call was made in: a death ends it.
var bomber_call_life := -1
## Match time of our last bomber purchase.
var bomber_bought_at := -999.0


## Remember which brain we belong to.
func _init(owner: PilotAI) -> void:
	_ai_ref = weakref(owner)


## Spend credits while docked: hull first, then repair kits (cheap
## survival), then modules, then gear. We try to keep `reserve` (120
## credits) unspent.
func shop() -> void:
	var brain := ai
	var profile := brain.profile
	var ts := brain.world.teams[profile.team]
	var reserve := PilotChoiceRules.SHOP_RESERVE
	_expire_call()
	# A saving pilot (the test option --pilot-save-for) only buys its capital hull.
	var saving := Game.pilot_save_target(profile.slot)
	if saving != "":
		_shop_saving(saving, profile, ts, reserve)
		return
	# (The wing_cpu rule: whether the late choice holds is judged from S and W before this dock's purchases.)
	var wing := _wing_rule()
	if wing:
		wing_gone(brain.world, profile, "docked")
	var held := wing and _wing_hold()
	if held:
		_wing_count(profile, "hold")
	# (A dead pilot's rebuy is measured against the hull that was lost.)
	var hull_was := profile.hull_id if profile.hull_id != "" else brain.hull_last
	var bank := profile.credits
	# Step 1: the hull. Take the first hull on our wish list that is
	# unlocked and that we can afford (counting the trade-in value of the
	# hull we own now) with the reserve left over.
	# Under the hold: a paid hull stays; with none a Fighter if we can, else the free scout.
	var want := ""
	if held:
		var paid := profile.hull_id != "" and profile.hull_id != Ships.FREE_HULL
		want = profile.hull_id if paid else (Ships.DEFAULT_HULL if _can_pay(Ships.DEFAULT_HULL) else Ships.FREE_HULL)
	for h: String in ([] if held else wish_list()):
		if h == profile.hull_id:
			# Our current hull is the best we'd want right now: keep it.
			want = h
			break
		if _can_pay(h):
			want = h
			break
	# Step 2: nothing on the list fits: keep our hull, or (with none) buy a
	# fighter if we have 150 credits plus the reserve, else a free scout.
	if want == "":
		want = profile.hull_id if profile.hull_id != "" else (Ships.DEFAULT_HULL if profile.credits >= 150.0 + reserve else Ships.FREE_HULL)
	if profile.hull_id != want:
		profile.buy_hull(want, ts)
		_note_bomber(want)
	if profile.hull_id == "":
		profile.buy_hull(Ships.FREE_HULL, ts)
	# Step 3: repair kits, until we carry 2 (only while we have more than
	# 200 credits and room for them).
	while profile.kit_count() < 2 and profile.kit_blocker() == "" and profile.credits > 200.0:
		profile.buy_kit()
	# Step 3b (the wing_cpu rule): wingmen, after the hull and the kits.
	if wing:
		_wing_spent(maxf(bank - profile.credits, 0.0), 0.0)
		var dearer_than := maxf(float(Ships.HULLS.get(hull_was, {}).get("price", 0.0)), float(Ships.HULLS[Ships.DEFAULT_HULL]["price"]))
		if brain.world.time >= WING["hold"] and _wing_paid() >= 2 and float(Ships.HULLS[profile.hull_id]["price"]) > dearer_than:
			_wing_count(profile, "hull_late")
		brain.hull_last = profile.hull_id
		_buy_wing()
		# (A dock ends the trip's mark, whatever it could pay: a third it could not buy may be asked for again.)
		brain.hold_trip = false
		bank = profile.credits
	# Step 4: the parts that suit our hull and are for sale, if they still
	# leave the reserve (see buy_modules).
	if cpu_templates_on(profile.team):
		# The cpu_templates switch (CS7c): the for-sale parts of our picked template (cpu_order).
		buy_list(profile, reserve, cpu_order(profile.hull_id))
	else:
		buy_modules(profile, reserve, brain.temperament)
	# Step 5: then as much gear as we can afford (one slot stays free for
	# the kit stack; see next_gear).
	var g := next_gear()
	while g != "" and profile.credits - float(Items.ITEMS[g]["price"]) > reserve:
		if profile.buy_gear(g) != "":
			break
		g = next_gear()
	# Step 6 (only with the gear_mk2 feature): once the gear list is bought,
	# upgrade items to Mk II in list order while the reserve stays.
	if g == "" and FeatureRegistry.active_for(brain.world, profile.team, "gear_mk2"):
		GearMk2Feature.ai_upgrade(profile, reserve, GEAR_SMALL if profile.hull_id == "" or Ships.size_of(profile.hull_id) == Rules.SIZE_SMALL else GEAR_BIG)
	if wing:
		_wing_spent(maxf(bank - profile.credits, 0.0), 0.0)


## The wing_cpu rule (Rules.VARIANT_DEFAULTS), for team `team`: only with the wing shop open. Read by team.
static func wing_cpu_on(team: int) -> bool:
	return Squads.shop_on(team) and Game.variant_for(team, "wing_cpu") == "on"


## A test option of the rule: the whole number 0 to `most` that `key` names for `team`, else `other`.
static func _wing_number(team: int, key: String, most: int, other: int) -> int:
	var word := Game.variant_for(team, key)
	return int(word) if word.is_valid_int() and int(word) >= 0 and int(word) <= most else other


## Count `n` for the rule under "wcpu_<what>" of the pilot's team and role (Game.usage).
static func _wing_count(p: PilotProfile, what: String, n: int = 1) -> void:
	Game.count_usage("wcpu_%s:team%d:%s" % [what, p.team, "jungle" if p.role == "jungle" else "lane"], n)


## MatchRules: the wingman of record `rec` was shot down. For a computer pilot under the rule: the tick is noted (the
## wait before a call) and a paid wingman counted.
static func note_wing_lost(w: World, rec: Squad) -> void:
	if not wing_cpu_on(rec.team):
		return
	var boss := Squads.leader_profile(w, rec)
	if boss == null or not boss.is_ai_pilot():
		return
	(w.squads[rec.wing_id] as Squad).engine["lost_tick"] = w.tick_count
	if rec.paid > 0:
		_wing_count(boss, "lost")
		# (The first paid loss of a sortie opens its count of what holds a call: wing_think() or wing_gone() closes it.)
		var brain := w.pilot_ai.get(boss) as PilotAI
		if brain != null and boss.state == "flying" and brain.after_flight != brain.launched_at:
			brain.after_flight = brain.launched_at
			brain.after_open = true
			_wing_count(boss, "after_n")


## Counters only: the sortie of pilot `p` ended before the first think after the wait, counted by how it ended ("dead",
## "docked" or "retreat").
static func wing_gone(w: World, p: PilotProfile, how: String) -> void:
	if not wing_cpu_on(p.team):
		return
	var brain := w.pilot_ai.get(p) as PilotAI
	if brain != null and brain.after_open:
		brain.after_open = false
		_wing_count(p, "after_gone_" + how)


## Does the rule act for this pilot? Never for a person's record, the Admiral or a crew. The first time for a team it
## also writes the two options, so that a mistyped one shows.
func _wing_rule() -> bool:
	var p := ai.profile
	if not (p.is_ai_pilot() and wing_cpu_on(p.team)):
		return false
	if not Game.usage.has("wcpu_f:team%d" % p.team):
		Game.count_usage("wcpu_f:team%d" % p.team, _wing_number(p.team, "wing_cpu_f", 200, 0))
		Game.count_usage("wcpu_places:team%d" % p.team, _wing_number(p.team, "wing_cpu_places", 3, 3))
	return true


## Add the credits that left for the own ship (`own`) and for wingmen (`wing`) to S and W.
func _wing_spent(own: float, wing: float) -> void:
	var brain := ai
	brain.spent_own += own
	brain.spent_wing += wing
	_wing_count(brain.profile, "s", roundi(own))
	_wing_count(brain.profile, "w", roundi(wing))


## The places this pilot fills: what the wing has, at most the test option wing_cpu_places.
func _wing_places() -> int:
	var p := ai.profile
	return mini(Squads.wing_slots(ai.world, p), _wing_number(p.team, "wing_cpu_places", 3, 3))


## How many of the live wingmen were paid for.
func _wing_paid() -> int:
	return Squads.wingmen_of(ai.world, ai.profile).filter(func(r: Squad) -> bool: return r.paid > 0).size()


## May `cost` more credits go on wingmen: is W after it at most f x S? With the option wing_cpu_f the number holds once
## W is above 0; before that (the opening Fighter) the table does.
func _wing_fits(cost: float) -> bool:
	var brain := ai
	var p := brain.profile
	var percent := _wing_number(p.team, "wing_cpu_f", 200, -1)
	var f := percent / 100.0
	if percent < 0 or brain.spent_wing <= 0.0:
		f = WING["jungle" if p.role == "jungle" else "lane"][0 if brain.world.time < WING["later"] else 1]
	return brain.spent_wing + cost <= f * brain.spent_own + 0.001


## The late choice (the hold): from 18:00, three places, exactly two paid wingmen with the third place empty or its free
## Scout docked, W under half of S, and a Fighter within the limit.
func _wing_hold() -> bool:
	var brain := ai
	var w := brain.world
	var p := brain.profile
	if w.time < WING["hold"] or _wing_places() != 3 or brain.spent_wing >= brain.spent_own * 0.5 or not _wing_fits(Squads.wing_price(p, "fighter")):
		return false
	var rest := Squads.wingmen_of(w, p).filter(func(r: Squad) -> bool: return r.paid <= 0)
	return _wing_paid() == 2 and rest.all(func(r: Squad) -> bool: return r.paid == 0 and Squads.crew_of(w, r).state == "docked")


## Which wingman the dock buys next, or "" when not even a Fighter can be.
func _wing_kind() -> String:
	var brain := ai
	var p := brain.profile
	var want := "fighter"
	if _wing_paid() > 0:
		if p.hull_id == "destroyer" or p.hull_id == "battlecruiser":
			if not Squads.wingmen_of(brain.world, p).any(func(r: Squad) -> bool: return r.hull_id == "bomber"):
				want = "bomber"
		elif p.role == "jungle" or p.hull_id == "fighter" or p.hull_id == "flak":
			want = "lance"
	for kind: String in [want, "fighter"]:
		var price := Squads.wing_price(p, kind)
		if p.hull_unlocked(kind, brain.world.teams[p.team]) and _wing_fits(price) and p.credits - price >= PilotChoiceRules.SHOP_RESERVE:
			return kind
	return ""


## The wing step of shop(): fill the places, then put a paid wingman in the place of each docked free Scout.
func _buy_wing() -> void:
	var brain := ai
	var w := brain.world
	var p := brain.profile
	var places := _wing_places()
	while true:
		var full := Squads.wingmen_of(w, p).size() >= places
		var scouts := Squads.wingmen_of(w, p).filter(func(r: Squad) -> bool: return r.paid == 0 and r.hull_id == Ships.FREE_HULL and Squads.crew_of(w, r).state == "docked")
		if full and scouts.is_empty():
			# (A free Scout still out holds its place: the rebuy it blocks is counted.)
			if _wing_kind() != "" and Squads.wingmen_of(w, p).any(func(r: Squad) -> bool: return r.paid == 0 and r.hull_id == Ships.FREE_HULL):
				_wing_count(p, "nodock_scout")
			return
		# (Unlock, limit and money are asked before a Scout is sold.)
		var kind := _wing_kind()
		if kind == "":
			break
		var before := p.credits
		if full:
			Squads.sell_wingman(w, p, scouts[0].slot_index)
		if Squads.buy_wingman(w, p, kind) != "":
			return
		_wing_spent(0.0, before - p.credits)
		_wing_count(p, "bought")
		if w.time >= WING["hold"] and _wing_paid() == 3:
			_wing_count(p, "third")
	# A place stayed empty: for the limit, or for the credits?
	if Squads.wingmen_of(w, p).size() < places:
		_wing_count(p, "nodock_money" if _wing_fits(Squads.wing_price(p, "fighter")) else "nodock_limit")


## PilotAI._think() calls this at every think, in every state: it keeps the hold's mark and seconds, watches a called
## ship, and calls a Fighter out for a paid wingman lost in this sortie.
func wing_think(ship: Ship) -> void:
	if not _wing_rule():
		return
	var brain := ai
	var w := brain.world
	var p := brain.profile
	# (A new sortie: one still being counted ended at a dock.)
	if brain.after_flight != brain.launched_at:
		wing_gone(w, p, "docked")
	# Step 1: the hold. Each think under it adds the time since the last such think of this sortie.
	if not _wing_hold():
		brain.hold_trip = false
	else:
		if brain.hold_flight == brain.launched_at:
			var was := brain.hold_s
			brain.hold_s += w.time - brain.hold_think_t
			_wing_count(p, "hold_s", int(brain.hold_s) - int(was))
		brain.hold_flight = brain.launched_at
		brain.hold_think_t = w.time
	# Step 2: has the called ship reached us in time? (A leader that dies first: never.)
	if brain.join_rec != null:
		var crew := Squads.crew_of(w, brain.join_rec)
		if brain.call_flight != brain.launched_at or w.tick_count > brain.join_by:
			brain.join_rec = null
		elif crew != null and crew.state == "flying" and crew.ship.global_position.distance_to(ship.global_position) < WING["join"]:
			_wing_count(p, "joined")
			brain.join_rec = null
	# Step 3: a call, while a paid wingman is missing (a launch turns older losses into free Scouts).
	var lead := Squads.lead_record(w, p.team, p.slot)
	if lead == null or not Squads.wing_records(w, lead.wing_id).any(func(r: Squad) -> bool: return r.paid > 0 and Squads.crew_of(w, r) == null):
		return
	var used := Squads.wingmen_of(w, p).map(func(r: Squad) -> int: return r.slot_index)
	var place := 0
	while used.has(place):
		place += 1
	var whys := _wing_refusals(ship, lead, place)
	# (Counters only: what holds the call at the first think after the wait, once for the sortie.)
	if brain.after_open and w.tick_count - int(lead.engine.get("lost_tick", 0)) >= WING["wait"]:
		if brain.state == "retreat":
			wing_gone(w, p, "retreat")
		else:
			brain.after_open = false
			for why: String in (["clear"] if whys.is_empty() else whys):
				_wing_count(p, "after_" + why)
	if not whys.is_empty():
		# (The first refusal of a sortie counts every condition that fails; later ones count nothing.)
		if brain.why_sortie != brain.launched_at:
			brain.why_sortie = brain.launched_at
			for why: String in whys:
				_wing_count(p, "no_" + why)
		return
	var before := p.credits
	if Squads.call_wing(w, p, "fighter") != "":
		return
	_wing_spent(0.0, before - p.credits)
	_wing_count(p, "called")
	brain.call_flight = brain.launched_at
	brain.join_by = w.tick_count + WING["join_ticks"]
	for rec: Squad in Squads.wing_records(w, lead.wing_id):
		if rec.slot_index == place:
			brain.join_rec = rec


## Why the call is not sent now: every condition that fails, by its wcpu_no_ name; empty when the call may go. `place`
## is the lowest free place: the launch point is that called crew's own, not the pilot's seat's.
func _wing_refusals(ship: Ship, lead: Squad, place: int) -> Array:
	var brain := ai
	var w := brain.world
	var p := brain.profile
	var ms := w.mothership(p.team)
	if ms == null:
		return ["shop"]
	var price := Squads.call_price(p, "fighter")
	var spot := ms.launch_point(Squads.CREW_SLOT_BASE + p.slot * 10 + place, float(Ships.get_def("fighter")["radius"]))
	var out: Array = []
	for row: Array in [
			["state", (brain.state != "lane" and brain.state != "jungle") or brain.recalled or brain.doomed],
			["once", brain.call_flight == brain.launched_at],
			["wait30", w.tick_count - int(lead.engine.get("lost_tick", -WING["wait"])) < WING["wait"]],
			["hurt", ship.hull_frac() < WING["hull"]],
			["far", ms.hull_dist(ship.global_position) > WING["home"]],
			["near", _wing_foes(ship.global_position)],
			["homenear", _wing_foes(spot)],
			["shop", Squads.wingmen_of(w, p).size() >= _wing_places()],
			["limit", not _wing_fits(price)],
			["money", p.credits - price < Squads.wing_price(p, "fighter") + PilotChoiceRules.SHOP_RESERVE],
			["shop", Squads.call_blocker(w, p, "fighter") != ""]]:
		if row[1] and not out.has(row[0]):
			out.append(row[0])
	return out


## Does our team see an enemy pilot's ship within the clear room of `at`? (Minions do not stop a call.)
func _wing_foes(at: Vector2) -> bool:
	return int(ai.world.queries.enemy_ships_summary(at, WING["clear"], ai.profile.team, true)["pilots"]) > 0


## The build record a computer pilot of the given temperament buys on the given hull: the first
## Builds.TEMPLATES record that has this hull and carries the temperament's tag; with no such
## record, the first record with this hull (an empty temperament asks for exactly that, the
## rule before temperaments); with none, an empty dictionary. The context may hold "templates",
## a list of records to read in place of Builds.TEMPLATES (a test key, as Fit.validate has).
static func template_for(hull_id: String, temperament: String = "", context: Dictionary = {}) -> Dictionary:
	var rows: Array = context.get("templates", Builds.TEMPLATES)
	var first: Dictionary = {}
	for t: Dictionary in rows:
		if String(t["hull"]) != hull_id:
			continue
		if first.is_empty():
			first = t
		if temperament != "" and (t["tags"] as Array).has(temperament):
			return t
	return first


## The part ids this hull's computer pilot would buy, in buying order, before the
## for-sale filter: the "order" of the record template_for gives for this hull and
## temperament; with none, Ships.MOD_PREF for the hull (empty when it has no entry).
static func template_order(hull_id: String, temperament: String = "", context: Dictionary = {}) -> Array:
	var t: Dictionary = template_for(hull_id, temperament, context)
	if not t.is_empty():
		return t["order"]
	return Ships.MOD_PREF.get(hull_id, [])


## template_order(hull_id, temperament) with every part that is not for sale (Parts.for_sale)
## removed, order kept. This is the one list a computer pilot's part buying reads.
static func sale_order(hull_id: String, temperament: String = "", context: Dictionary = {}) -> Array:
	var out: Array = []
	for m: String in template_order(hull_id, temperament, context):
		if Parts.for_sale(m):
			out.append(m)
	return out


## Buy the parts of `order` for `profile`, in order: a part is bought when the
## profile lacks it, the shop would allow it (module_blocker is "") and its price
## leaves more than `reserve` credits.
static func buy_list(profile: PilotProfile, reserve: float, order: Array) -> void:
	for m: String in order:
		if not profile.modules.has(m) and profile.module_blocker(m) == "" and profile.credits - Parts.price_for(m, profile.hull_id) > reserve:
			profile.toggle_module(m)


## Step 4 of shop(): buy the for-sale parts that suit the profile's hull
## (sale_order, for the pilot's temperament), keeping `reserve` credits. Today only the PD Module is for sale
## and no hull's order holds it, so this buys nothing yet.
static func buy_modules(profile: PilotProfile, reserve: float, temperament: String = "", context: Dictionary = {}) -> void:
	buy_list(profile, reserve, sale_order(profile.hull_id, temperament, context))


## The variant switch of the computer's passive templates (CS7, the cut form): "off" (today's game) | "on" (shop()
## buys by cpu_order(), wants_shopping() may ask a trip home for a template part).
const CPU_SWITCH := "cpu_templates"
## The two multipliers of the seeded pick (pick_index): the match seed's and the seat's.
const PICK_SEED_MUL := 1103
const PICK_SEAT_MUL := 101
## The least bank a trip home for a template part needs (the gear trip's own floor, wants_shopping() step 6).
const PART_TRIP_BANK := 2500.0


## True when the cpu_templates switch is on for team `team` (Game.variant_for: a per-team option wins).
static func cpu_templates_on(team: int) -> bool:
	return Game.variant_for(team, CPU_SWITCH) == "on"


## The Builds.CPU_TEMPLATES records with hull `hull_id` whose tags hold `temperament`, in table order; when `comp` (the
## Admiral's composition call, TeamState.comp_call) is not "" and some of them also carry it as a tag, only those. The
## context may hold "templates", a list read in place of Builds.CPU_TEMPLATES (a test key, as template_for has). Pure.
static func cpu_templates_for(hull_id: String, temperament: String, comp: String = "", context: Dictionary = {}) -> Array:
	var rows: Array = context.get("templates", Builds.CPU_TEMPLATES)
	var out: Array = []
	var called: Array = []
	for t: Dictionary in rows:
		var tags: Array = t["tags"]
		if String(t["hull"]) != hull_id or not tags.has(temperament):
			continue
		out.append(t)
		if comp != "" and tags.has(comp):
			called.append(t)
	return called if not called.is_empty() else out


## Which of `n` equal-rank templates a pilot takes (0 to n - 1; -1 when `n` is 0): a hash of the match seed
## `match_seed`, the seat `seat` and the life `life` (PilotProfile.deaths). The same seed always gives the same pick,
## and consecutive lives take consecutive templates, so a pilot flies another template after each death. Pure.
static func pick_index(n: int, match_seed: int, seat: int, life: int) -> int:
	if n <= 0:
		return -1
	return absi(match_seed * PICK_SEED_MUL + seat * PICK_SEAT_MUL + life) % n


## The template a computer pilot of `temperament` flies on hull `hull_id`: one of cpu_templates_for(hull_id,
## temperament, comp), picked by pick_index(); {} when there is none. Pure.
static func cpu_template(hull_id: String, temperament: String, comp: String, match_seed: int, seat: int, life: int, context: Dictionary = {}) -> Dictionary:
	var rows := cpu_templates_for(hull_id, temperament, comp, context)
	var i := pick_index(rows.size(), match_seed, seat, life)
	if i < 0:
		return {}
	return rows[i]


## The first part of `order` that `profile` does not hold and that the shop would sell it now (module_blocker is
## ""), or "". Pure: it buys nothing.
static func missing_part(profile: PilotProfile, order: Array) -> String:
	for m: String in order:
		if not profile.modules.has(m) and profile.module_blocker(m) == "":
			return m
	return ""


## The cpu_templates switch's buying order: the parts of this pilot's template (cpu_template: its temperament, its
## team's composition call, the match seed, its seat and its deaths) on hull `hull_id` that are for sale
## (Parts.for_sale), in buying order; [] when there is no template.
func cpu_order(hull_id: String) -> Array:
	var brain := ai
	var profile := brain.profile
	var comp := brain.world.teams[profile.team].comp_call
	var t := cpu_template(hull_id, brain.temperament, comp, Game.match_seed, profile.slot, profile.deaths)
	var out: Array = []
	for m: String in t.get("order", []):
		if Parts.for_sale(m):
			out.append(m)
	return out


## The shop of a saving pilot (see shop()): it buys its target hull `target` when the
## team has unlocked it and the credits plus the trade-in of its hull cover the price and
## the `reserve`; otherwise it keeps its hull. With no hull at all it takes only the free
## scout. No repair kits, modules or gear while it saves.
func _shop_saving(target: String, profile: PilotProfile, ts: TeamState, reserve: float) -> void:
	if profile.hull_id != target and ts.ship_unlocked(target):
		var price: float = float(Ships.HULLS[target]["price"])
		var trade := profile.hull_value() * Rules.HULL_TRADE_IN if profile.hull_id != "" else 0.0
		if profile.credits + trade >= price + reserve:
			profile.buy_hull(target, ts)
	if profile.hull_id == "":
		profile.buy_hull(Ships.FREE_HULL, ts)


## The list the shop reads: the temper's list, the striker's Medium Bomber replaced by the bomber_pick().
func wish_list() -> Array:
	var list := _wish_by_temper()
	if ai.temperament != "striker" or Game.pilot_save_target(ai.profile.slot) != "":
		return list
	var at := list.find(PilotChoiceRules.STRIKER["medium"])
	if at < 0:
		return list
	var out := list.duplicate()
	out[at] = bomber_pick()
	return out


## Which bomber the striker wants now. In this order: the one we hold, for hold_seconds after we bought it; the one a
## trip home was started for, while we can still buy it; then the Heavy one when we can pay it and a capital ship is
## seen within capital_reach; the Light one when we can pay no other or the enemy's outer turret of our lane still
## stands; the Heavy one when we can pay it and the enemy shows capital ships or shielded structures; else the Medium
## one. A bomber we hold is never traded for a cheaper one, nor for one we cannot pay.
func bomber_pick() -> String:
	var row := PilotChoiceRules.STRIKER
	var brain := ai
	var p := brain.profile
	var light: String = row["light"]
	var medium: String = row["medium"]
	var heavy: String = row["heavy"]
	var holds := p.hull_id in [light, medium, heavy]
	if holds and brain.world.time - bomber_bought_at < float(row["hold_seconds"]):
		return p.hull_id
	if bomber_call != "" and _call_holds():
		return bomber_call
	var pick := medium
	if _can_pay(heavy) and _capital_within_reach():
		pick = heavy
	elif _can_pay(light) and ((not _can_pay(medium) and not _can_pay(heavy)) or _enemy_outer_stands()):
		pick = light
	elif _can_pay(heavy) and _enemy_is_heavy():
		pick = heavy
	if holds and (float(Ships.HULLS[p.hull_id]["price"]) >= float(Ships.HULLS[pick]["price"]) or not _can_pay(pick)):
		return p.hull_id
	return pick


## Is the kept bomber call still good: made in this life, not flown yet and still payable?
func _call_holds() -> bool:
	var p := ai.profile
	return p.deaths == bomber_call_life and p.hull_id != bomber_call and _can_pay(bomber_call)


## Drop a kept call that no longer holds. Called by the pilot's decisions, never by a read of the list.
func _expire_call() -> void:
	if bomber_call != "" and not _call_holds():
		bomber_call = ""


## True when `id` is one of the striker's three bombers.
static func _is_bomber(id: String) -> bool:
	var row := PilotChoiceRules.STRIKER
	return id == row["light"] or id == row["medium"] or id == row["heavy"]


## A bomber just bought: start its hold, end the kept call and count it (a match report reads Game.usage).
func _note_bomber(id: String) -> void:
	var brain := ai
	var p := brain.profile
	if p.hull_id != id or not _is_bomber(id):
		return
	bomber_bought_at = brain.world.time
	bomber_call = ""
	Game.count_usage("bomber_bought:%s:team%d:seat%d" % [id, p.team, p.slot])


## Unlocked, and paid for with the trade-in of the hull we hold and the reserve left: the bombers' one sum (shop(), the
## trip home for a bomber, bomber_pick()). shop() asks it for every hull, as it reckoned before; the other hulls'
## trip home and saving keep their own sums.
func _can_pay(id: String) -> bool:
	var p := ai.profile
	var trade := p.hull_value() * Rules.HULL_TRADE_IN if p.hull_id != "" else 0.0
	var need := float(Ships.HULLS[id]["price"]) + PilotChoiceRules.SHOP_RESERVE
	return ai.world.teams[p.team].ship_unlocked(id) and p.credits + trade >= need


## Does the enemy's outer turret of our lane still stand, as far as our team knows? It stands until a turret there has
## fallen (falls are public: the kill feed prints every one); after that only while one we have seen is alive there.
func _enemy_outer_stands() -> bool:
	var team := ai.profile.team
	var node := ai.goals.anchor_node(ai.goals.lane_id(), 1 - team)
	if node == null:
		return false
	if node.rebuild_lock_until <= 0.0:
		return true
	var n := 0
	for t in node.slots:
		if t != null and is_instance_valid(t) and t.alive and t.team == node.side and (t.seen_mask & (1 << team)) != 0:
			n += 1
	return n >= int(PilotChoiceRules.STRIKER["outer_turrets"])


## Enemy capital ships we see now within `reach` of `from`.
func _capitals_seen(from: Vector2, reach: float) -> int:
	var team := ai.profile.team
	var n := 0
	for s: Ship in ai.world.ships:
		if s.alive and s.team != team and s.size_class == Rules.SIZE_CAPITAL and s.visible_to(team) and s.global_position.distance_to(from) <= reach:
			n += 1
	return n


## A seen capital near our ship, or near our mothership while we have none flying.
func _capital_within_reach() -> bool:
	var row := PilotChoiceRules.STRIKER
	var p := ai.profile
	var ms := ai.world.mothership(p.team)
	var from := ms.global_position if ms != null else Vector2.ZERO
	if p.ship != null and is_instance_valid(p.ship) and p.ship.alive:
		from = p.ship.global_position
	return _capitals_seen(from, float(row["capital_reach"])) >= int(row["heavy_capitals"])


## Is the enemy's strength in heavy targets: capital ships we see now, or structures whose shield we have seen?
func _enemy_is_heavy() -> bool:
	var row := PilotChoiceRules.STRIKER
	var team := ai.profile.team
	if _capitals_seen(Vector2.ZERO, INF) >= int(row["heavy_capitals"]):
		return true
	var shielded := 0
	for b: RepairBay in ai.world.bays:
		if b.alive and b.team != team and (b.shield_seen_mask & (1 << team)) != 0:
			shielded += 1
	for t: Unit in ai.world.turrets:
		if t.alive and t.team != team and t.shields != null and t.shields.max_total > 0.0 and (t.seen_mask & (1 << team)) != 0:
			shielded += 1
	return shielded >= int(row["heavy_shielded"])


## Hulls we want, best first. After 20:00 (1,200 seconds of game time) the
## dogfighters move up to flak frigates and the lancer to an ion frigate,
## so late fleets field about 5 big ships per side (a major engagement, and
## enough weight to siege). On the new map a jungle pilot may put its corvette first (_corvette_first).
func _wish_by_temper() -> Array:
	var brain := ai
	var base: Array = Ships.HULL_PREF[brain.temperament]
	# Feature hook: a fleet-composition call from the AI admiral
	# (TeamState.comp_call, AdmiralSmartFeature) may change this pilot's list.
	# With no call, today's list below.
	var call := brain.world.teams[brain.profile.team].comp_call
	if call != "":
		var changed: Array = AdmiralSmartFeature.wish_list(brain, call, base)
		if not changed.is_empty():
			return changed
	if brain.world.time > 1200.0:
		var first: String = Ships.WISH_LATE_FIRST.get(brain.temperament, "")
		if first != "":
			return [first] + base
	return _corvette_first(base)


## The corvette a jungle pilot of the team whose state is ts buys on the new map: the Logistics
## Corvette when the team has unlocked it, else the Support Corvette when unlocked (the order is Ships.JUNGLE_CORVETTES), else "" (none). Pure.
static func jungle_corvette(ts: TeamState) -> String:
	for id: String in Ships.JUNGLE_CORVETTES:
		if not ts.ship_unlocked(id):
			continue
		return id
	return ""


## The wish list `list` with the jungle pilot's corvette put first (slice 3a part 3). Only on the new map and only for a pilot whose role is
## "jungle": the corvette (jungle_corvette) goes first when the pilot flies it already (so the next dock keeps it), or when the pilot has killed at
## least one jungle monster and shop()'s own rule can pay for it (credits plus the trade-in of the hull it owns, with the 120 reserve left over).
## Otherwise, and on the standard map, `list` as it is. wish_list returns the Admiral's fleet-call list before it gets here.
func _corvette_first(list: Array) -> Array:
	var brain := ai
	var profile := brain.profile
	if not JungleBigFeature.new_map_levels() or profile.role != "jungle":
		return list
	var hull := jungle_corvette(brain.world.teams[profile.team])
	if hull == "":
		return list
	if profile.hull_id != hull:
		if profile.monster_kills < 1:
			return list
		var trade := profile.hull_value() * Rules.HULL_TRADE_IN if profile.hull_id != "" else 0.0
		if profile.credits + trade < float(Ships.HULLS[hull]["price"]) + 120.0:
			return list
	var out: Array = [hull]
	for h: String in list:
		if h != hull:
			out.append(h)
	return out


## The next pilot gear item on our wish list (one we don't own, in a
## category we haven't filled), or "" for none. With no repair kits, one
## free slot is kept for them, so "" also means "no room".
func next_gear() -> String:
	var brain := ai
	var profile := brain.profile
	if profile.free_slots() <= (1 if profile.kit_count() == 0 else 0):
		return ""
	# Small ships (or no hull yet) use the small-ship list.
	var gear: Array = GEAR_SMALL if profile.hull_id == "" or Ships.size_of(profile.hull_id) == Rules.SIZE_SMALL else GEAR_BIG
	for g: String in gear:
		if not profile.has_item(g) and not profile.has_category(Items.ITEMS[g]["category"]):
			return g
	return ""


## Worth a trip home? Returns why ("hull:destroyer" = to buy a destroyer,
## "gear:suit_armored" = to buy that gear), or "" for "no, keep fighting".
## Only when something specific is affordable, not in the opening, not right
## after launching, and not with enemies close.
func wants_shopping(ship: Ship) -> String:
	var brain := ai
	var world := brain.world
	var profile := brain.profile
	# Step 1: never in the opening (the first minutes, until our first
	# wave reaches its lane's anchor: PilotGoals.opening_active()). A pilot has
	# shopped at the mothership before it launched, so the opening needs no
	# trip home.
	if brain.goals.opening_active():
		return ""
	# Step 2: not in the first 150 seconds after a launch. (Playtest: with
	# 60 s, 4-6 pilots per team were always flying home.)
	if world.time - brain.launched_at < 150.0:
		return ""
	# Step 3: not with an enemy ship or minion our team sees within 2,500.
	var close := world.queries.enemy_ships_summary(ship.global_position, 2500.0, ship.team, true)
	if int(close["pilots"]) + int(close["minions"]) > 0:
		return ""
	var ts := world.teams[ship.team]
	# Step 4: big ships and bombers never leave in the middle of our siege
	# (playtest: three destroyers at full hull left an assault together to
	# buy battlecruisers the moment they unlocked).
	if ts.siege_lane != "" and (not ship.is_small() or Ships.has_role(ship.hull_id, "siege")):
		return ""
	# "Far" = more than 9,000 from our mothership's hull (or no mothership).
	var ms := world.mothership(ship.team)
	var far := ms == null or ms.hull_dist(ship.global_position) > 9000.0
	# Step 5: a better hull from our wish list that we can afford (credits
	# plus half our ship's value as trade-in, with 200 to spare).
	var save_hull := Game.pilot_save_target(profile.slot)
	_expire_call()
	var ask := ""
	for h: String in wish_list():
		if h == ship.hull_id:
			break
		if save_hull != "" and h != save_hull:
			continue
		if brain.temperament == "striker" and _is_bomber(h):
			# A bomber is asked for with shop()'s own sum.
			if _can_pay(h):
				ask = h
				break
			continue
		if ts.ship_unlocked(h) and profile.credits + ship.bounty_value() * Rules.HULL_TRADE_IN >= float(Ships.HULLS[h]["price"]) + 200.0:
			ask = h
			break
	if ask != "":
		if not (_wing_rule() and _wing_hold()):
			# A bomber's choice is kept for the dock.
			if brain.temperament == "striker" and _is_bomber(ask):
				bomber_call = ask
				bomber_call_life = profile.deaths
			return "hull:" + ask
		# (The wing_cpu rule's hold: no hull trip. Instead one trip for the third wingman, when its place is empty (a
		# free Scout relaunches by itself near home, and the hold would be gone) and it can be paid now, after the kits
		# that are short.)
		var left := profile.credits - float(Squads.wing_price(profile, "fighter"))
		var empty := Squads.wingmen_of(world, profile).size() < Squads.WING_MAX
		if empty and not brain.hold_trip and left >=PilotChoiceRules.SHOP_RESERVE + float(Items.KIT["price"]) * maxi(2 - profile.kit_count(), 0):
			return "wing:third"
	# A saving pilot buys no gear, so it never flies home for it.
	if save_hull != "":
		return ""
	# Step 5b (the cpu_templates switch, CS7c): a part of our picked template that is for sale, that we do not hold
	# and that the shop would sell us now (missing_part), when we are not far and hold the gear trip's bank
	# (PART_TRIP_BANK, or twice the part's price plus 400 when that is more).
	if cpu_templates_on(profile.team) and not far:
		var part := missing_part(profile, cpu_order(ship.hull_id))
		if part != "" and profile.credits >= maxf(PART_TRIP_BANK, Parts.price_for(part, ship.hull_id) * 2.0 + 400.0):
			return "part:" + part
	# Step 6: gear alone is worth the flight only with a good pile of
	# credits (or when we'd want the repair anyway).
	var g := next_gear()
	# With the gear_mk2 feature, an upgrade can be worth a trip home too
	# (same rules as for new gear: a big bank, not far from home).
	if g == "" and not far and FeatureRegistry.active_for(world, profile.team, "gear_mk2"):
		return GearMk2Feature.ai_trip_reason(profile, ship, GEAR_SMALL if ship.is_small() else GEAR_BIG)
	# Gear isn't worth a trip across the map (playtest: two frigates spent a
	# whole siege flying home for gear, 25,000 away).
	if g == "" or far:
		return ""
	# Pilots shop every time they respawn anyway, so a gear-only trip needs
	# a big bank: at least 2,500 credits and twice the price plus 400, or
	# (below half hull) the price plus 100. (Playtest: 3-4 per team were
	# always flying home for gear.)
	var price := float(Items.ITEMS[g]["price"])
	if profile.credits >= maxf(2500.0, price * 2.0 + 400.0) or (ship.hull_frac() < 0.5 and profile.credits >= price + 100.0):
		return "gear:" + g
	return ""
