class_name EnergyPoolRules
extends RefCounted
## WHAT THIS IS: the sizes of the energy pools (the rule variant energy_pools "on"): how big each pool is, how fast
## energy flows into the three system pools, how a short supply is shared, what a shield and full thrust cost, what a
## ship with a drained engine pool still does, what a Vent makes and what blocked shield damage locks. Every number is a
## DRAFT and stands only here.
##
## HOW IT WORKS: a ship's battery and recharge (its hull's row in Ships, with its gear and parts) give the sizes of the
## pools, the reactor and the pipes. What the shield and the thrust cost comes from the hull's OWN recharge alone, so a
## better reactor raises no price. Most numbers are per mille (thousandths of the whole).
##
## WHO USES IT: EnergyPools, ShipFlight (the boost that starts by itself, the drained push and top speed) and the checks.

## The three system pools, by their place in EnergyPools.cells.
const GUNS := 0
const SHIELDS := 1
const ENGINES := 2
## The highest priority a system can have (0 is the lowest, and every ship starts there).
const MAX_PRIORITY := 3
## The size of the main pool and of each system pool, per mille of the hull's battery.
const MAIN_PM := 1000
const SYSTEM_PM := 250
## How fast a system pool can take energy in, per mille of the reactor, by its priority.
const PIPE_PM := [1250, 1500, 1750, 2000]
## A system's share when the supply is short, by its priority.
const SHARE := [1, 2, 3, 4]
## What a standing shield costs a second, per mille of the hull's own recharge.
const UPKEEP_PM := 50
## What differs by hull, per mille of the hull's own recharge: [the shield's refill (on top of the upkeep), full thrust].
## A new hull needs its row here.
const HULLS := {
	"scout": [250, 250],  # a small craft with a booster: a light refill, and its long boost stays
	"fighter": [250, 250],  # the same: flying must not starve a dogfight
	"lance": [250, 250],  # the same: one bolt already takes most of its gun pool
	"bomber_light": [1000, 250],  # a Bomber's dear refill, and a booster, so the light thrust
	"bomber": [1000, 500],  # few guns, so the refill is where several systems at once bite; no booster
	"bomber_heavy": [1000, 500],  # the same as the Bomber
	"logistics": [1000, 500],  # a corvette: the same, no booster
	"support": [1000, 500],  # a corvette: the same, no booster
	"flak": [1000, 500],  # a frigate: the same, no booster
	"ion": [1000, 500],  # a frigate: the same, no booster
	"destroyer": [500, 500],  # its guns are dear already, so a lighter refill than a frigate's
	"battlecruiser": [350, 500],  # the dearest guns of all, so the lightest refill of the big ships
}
## With a drained engine pool: the forward push and the top speed never fall under these shares of the ship's own.
const PUSH_FLOOR_PM := 500
const SPEED_FLOOR_PM := 800
## Once the engines ran short, their last paid share stands until their pool is this full again.
const THRUST_BACK_PM := 100
## The boost that starts by itself runs only while the MAIN pool is above this share of its size.
const AUTO_BOOST_KEEP := 0.35
## What the reactor makes in a Vent, per mille of its own.
const VENT_PM := 1500
## A whole shield's worth of blocked damage locks this share of the shields' pool, per mille.
const LOCK_SHARE_PM := 600
## What clears of the locked energy a second, per mille of the present reactor, while the shield rests.
const LOCK_DRAIN_PM := 250
## That speed in a lockout and in a Vent, per mille of it.
const LOCK_DARK_PM := 500
const LOCK_VENT_PM := 2000
## Overcharge: what the overcharged system's work gains, per mille, by how far its pool stands above 100%, in 16 steps up
## to 200% (500 x log2 of the fill, written out so two PCs never differ).
const OVER_GAIN_PM := [0, 44, 85, 124, 161, 196, 230, 262, 292, 322, 350, 377, 404, 429, 453, 477, 500]
## What a pool at 200% leaks a second, per mille of the hull's own recharge; in proportion below it.
const OVER_LEAK_PM := 800
