class_name Parts
extends RefCounted
## WHAT THIS IS: the table of ship parts, stage A of the parts rework: the eight
## ship modules of today written again as eight part rows, with the same ids,
## the same numbers, the same words and the same price and fit rules. Fit (fit.gd)
## reads this table for a ship's guns, stats, boost and price (Parts.price_for), and
## the tests read it; it stands beside the module list, which the shop and hangar
## screens still use, and a check proves the two agree.
##
## HOW IT WORKS: ROWS is a dictionary (a lookup table): part id -> its facts.
## Stats use the same keys as pilot gear (items.gd). The real price scales with
## the hull's size (PRICE_MUL by size class), and a part may need a minimum hull
## size, exactly as the module list does today.
##
## Each part's fields:
##   label         its name for players
##   price         the base price [credits]; the real price is
##                 price_for(): base x PRICE_MUL for the hull's size
##   blurb         what it does, in words for players
##   stats         stat name -> amount (the keys are explained in items.gd)
##   kind          which kind of slot it fits: "utility" (today's eight modules) or
##                 "engine" (the stock drive row, standard)
##   size          the slot size it needs, 1 small .. 4 capital (a slot takes a
##                 part of its size or smaller)
##   tonnage       how much of the hull's tonnage it uses [tonnage points]; 0 for
##                 every row for now
##   max           how many of this part one build may carry; 0 = no limit
## Extra fields some parts have:
##   grants_boost  marks the Boost Cell, which gives boost to hulls without
##                 a booster
##   adds_mount    the weapon id of an extra automatic gun it bolts on
##   min_size      the smallest size class it fits (1 = corvettes and up)
##
## WHO USES IT: tests/parts_table_check.gd, which compares every row, price and fit
## answer of the eight module rows with the module list; data/fit.gd, which
## checks and adds up a build, and through it Ship, ShipStats and PilotProfile (guns,
## stats, boost, value); and tests/fit_check.gd. The shop still uses the module list.
## The row "standard" is the stock drive of every hull; it is not in ORDER.

## Every part id, in the order the hangar lists them.
const ORDER := ["plating", "engines", "weapons", "shield_booster", "capacitor", "boost_cell", "pd_module", "sensor_suite"]
## The price multiplier by the hull's size class (small, medium, large,
## capital): a part costs 1.6x on a corvette and 4x on a capital ship.
const PRICE_MUL := [1.0, 1.6, 2.5, 4.0]

## Every part: part id -> its facts (the fields are explained above).
const ROWS := {
	"plating": {"label": "Plating", "price": 120.0, "blurb": "+25% hull, -8% acceleration.", "stats": {"hull_pct": 0.25, "accel_pct": -0.08}, "kind": "utility", "size": 1, "tonnage": 0, "max": 0},
	"engines": {"label": "Engines", "price": 130.0, "blurb": "+10% top speed, +8% acceleration.", "stats": {"speed_pct": 0.10, "accel_pct": 0.08}, "kind": "utility", "size": 1, "tonnage": 0, "max": 0},
	"weapons": {"label": "Weapons", "price": 150.0, "blurb": "+18% weapon damage.", "stats": {"damage_pct": 0.18}, "kind": "utility", "size": 1, "tonnage": 0, "max": 0},
	"shield_booster": {"label": "Shield Booster", "price": 140.0, "blurb": "+25% shields, +15% shield regeneration.", "stats": {"shield_pct": 0.25, "shield_regen_pct": 0.15}, "kind": "utility", "size": 1, "tonnage": 0, "max": 0},
	"capacitor": {"label": "Capacitor", "price": 110.0, "blurb": "+40% energy pool, +20% energy recharge.", "stats": {"energy_pct": 0.40, "energy_regen_pct": 0.20}, "kind": "utility", "size": 1, "tonnage": 0, "max": 0},
	"boost_cell": {"label": "Boost Cell", "price": 110.0, "blurb": "Adds boost (Shift) to ships without it; ships that have it boost harder and longer.", "stats": {"boost_pct": 0.25}, "kind": "utility", "size": 1, "tonnage": 0, "max": 0, "grants_boost": true},
	"pd_module": {"label": "PD Module", "price": 200.0, "blurb": "Adds an automatic point-defense gun. Corvettes and larger only.", "stats": {}, "kind": "utility", "size": 1, "tonnage": 0, "max": 0, "adds_mount": "pd_gun", "min_size": 1},
	"sensor_suite": {"label": "Sensor Suite", "price": 100.0, "blurb": "+25% vision range.", "stats": {"vision_pct": 0.25}, "kind": "utility", "size": 1, "tonnage": 0, "max": 0},
	"standard": {"label": "Standard", "price": 0.0, "blurb": "", "stats": {}, "kind": "engine", "size": 1, "tonnage": 0, "max": 0},
}


## What part `id` costs on hull `hull_id`, in credits: the base price
## times PRICE_MUL for the hull's size, rounded down to a whole number.
## For example Plating on a Destroyer: 120 x 4.0 = 480.
static func price_for(id: String, hull_id: String) -> float:
	var size := Ships.size_of(hull_id)
	return floorf(float(ROWS[id]["price"]) * float(PRICE_MUL[size]))


## "" when the part fits this hull, else the reason.
## (The only rule today: the hull must be at least the part's min_size.)
static func fit_blocker(id: String, hull_id: String) -> String:
	var def: Dictionary = ROWS[id]
	if Ships.size_of(hull_id) < int(def.get("min_size", 0)):
		return "Corvettes and larger only"
	return ""


## The seven old percent parts that are shown dimmed ("Being redesigned") and
## cannot be bought, by anyone, until the new parts replace them. A typed list on
## purpose, not a "has a percent" rule: later parts may carry percents. The
## PD Module is not in it. A part of these seven that a ship already carries
## is kept and can be sold; it cannot be bought back.
const RETURNING := ["plating", "engines", "weapons", "shield_booster", "capacitor", "boost_cell", "sensor_suite"]
## The note on a dimmed part's card in the hangar's Parts tab.
const RETURNING_NOTE := "Being redesigned"
## What the shop answers when a dimmed part is asked for (a toast): the same words.
const RETURNING_REFUSAL := "Being redesigned"


## True when part `id` can be bought: every part except the seven in RETURNING.
## The Parts tab, the shop (PilotProfileShop.module_blocker) and the computer
## pilots (PilotShopping.sale_order) all read only this.
static func for_sale(id: String) -> bool:
	return not RETURNING.has(id)
