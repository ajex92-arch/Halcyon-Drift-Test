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
## piece of gear) is worth the trip home.
##
## WHO USES IT: PilotAI owns one (PilotAI.shopping). PilotAI.update_docked()
## calls shop(); PilotAI._think() calls wants_shopping(). Purchases go
## through PilotProfile (buy_hull, buy_kit, toggle_module, buy_gear). The static
## functions template_order, sale_order, buy_list and buy_modules are the one place
## a computer pilot's part buying is read.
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
	var reserve := 120.0
	# A saving pilot (the test option --pilot-save-for) only buys its capital hull.
	var saving := Game.pilot_save_target(profile.slot)
	if saving != "":
		_shop_saving(saving, profile, ts, reserve)
		return
	# Step 1: the hull. Take the first hull on our wish list that is
	# unlocked and that we can afford (counting the trade-in value of the
	# hull we own now) with the reserve left over.
	var want := ""
	for h: String in wish_list():
		if h == profile.hull_id:
			# Our current hull is the best we'd want right now: keep it.
			want = h
			break
		if not ts.ship_unlocked(h):
			continue
		var price: float = float(Ships.HULLS[h]["price"])
		var trade := profile.hull_value() * Rules.HULL_TRADE_IN if profile.hull_id != "" else 0.0
		if profile.credits + trade >= price + reserve:
			want = h
			break
	# Step 2: nothing on the list fits: keep our hull, or (with none) buy a
	# fighter if we have 150 credits plus the reserve, else a free scout.
	if want == "":
		want = profile.hull_id if profile.hull_id != "" else (Ships.DEFAULT_HULL if profile.credits >= 150.0 + reserve else Ships.FREE_HULL)
	if profile.hull_id != want:
		profile.buy_hull(want, ts)
	if profile.hull_id == "":
		profile.buy_hull(Ships.FREE_HULL, ts)
	# Step 3: repair kits, until we carry 2 (only while we have more than
	# 200 credits and room for them).
	while profile.kit_count() < 2 and profile.kit_blocker() == "" and profile.credits > 200.0:
		profile.buy_kit()
	# Step 4: the parts that suit our hull and are for sale, if they still
	# leave the reserve (see buy_modules).
	buy_modules(profile, reserve)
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


## The part ids this hull's computer pilot would buy, in buying order, before the
## for-sale filter: the "order" of the first Builds.TEMPLATES record with this
## hull; with none, Ships.MOD_PREF for it (empty when it has no entry).
static func template_order(hull_id: String) -> Array:
	for t: Dictionary in Builds.TEMPLATES:
		if String(t["hull"]) == hull_id:
			return t["order"]
	return Ships.MOD_PREF.get(hull_id, [])


## template_order(hull_id) with every part that is not for sale (Parts.for_sale)
## removed, order kept. This is the one list a computer pilot's part buying reads.
static func sale_order(hull_id: String) -> Array:
	var out: Array = []
	for m: String in template_order(hull_id):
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
## (sale_order), keeping `reserve` credits. Today only the PD Module is for sale
## and no hull's order holds it, so this buys nothing yet.
static func buy_modules(profile: PilotProfile, reserve: float) -> void:
	buy_list(profile, reserve, sale_order(profile.hull_id))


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


## Hulls we want, best first. After 20:00 (1,200 seconds of game time) the
## dogfighters move up to flak frigates and the lancer to an ion frigate,
## so late fleets field about 5 big ships per side (a major engagement, and
## enough weight to siege).
func wish_list() -> Array:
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
	return base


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
	# Step 3: not with an enemy ship or minion within 2,500.
	if world.any_enemy_ship_near(ship.global_position, 2500.0, ship.team):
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
	for h: String in wish_list():
		if h == ship.hull_id:
			break
		if save_hull != "" and h != save_hull:
			continue
		if ts.ship_unlocked(h) and profile.credits + ship.bounty_value() * Rules.HULL_TRADE_IN >= float(Ships.HULLS[h]["price"]) + 200.0:
			return "hull:" + h
	# A saving pilot buys no gear, so it never flies home for it.
	if save_hull != "":
		return ""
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
