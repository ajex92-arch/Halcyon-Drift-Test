class_name WaveRule
extends RefCounted
## WHAT THIS IS: the numbers of the computer pilots' rule of the waves (the switch aiw_hunt, Rules.VARIANT_DEFAULTS),
## and the weight of the minion waves at a place: a pilot does not fly at an enemy ship when a wave heavier than its
## own side's stands there or round itself.
## HOW IT WORKS: weight() counts the live minions within REACH of the place: the enemy's points (only those the team
## sees) less our own points. A Snub-Fighter is 1 point, a Patrol Leader 2, a Torpedo Skiff 0. The rule itself is
## PilotTargeting.wave_refuses(); the word b's hold is PilotGoals.think_lane() and PilotCombat.fight().
## WHO USES IT: PilotTargeting and PilotGoals; tests/aiw_hunt_check.gd.

## How far from a place (world units) a minion weighs there.
const REACH := 900.0
## The points of a minion type; a type not named weighs nothing.
const POINTS := {"fighter": 1, "corvette": 2}
## The weight from which a ship is refused (every word but a5).
const LIMIT := 3
## The same for the word a5.
const LIMIT_A5 := 5
## Seconds a refused ship stays refused without a new count, and a hold (word b) lasts.
const KEEP_S := 2.0
## A refusal is written to the decision log only when the ship was not refused this many seconds before.
const QUIET_S := 10.0
## Word b: how far nearer home than our own place (along the lane line) the goal of a hold is.
const GIVE := 500.0
## Word b: no hold this near (world units) our mothership's hull, or nearer.
const HOME_CLEAR := 4000.0
## A pilot under an order (PilotGoals.ordered) this near our mothership's hull, or nearer, is refused no ship. With the
## switch aiw_raider "home" no order is needed against a ship this near that hull, or nearer (PilotTargeting).
const ORDER_HOME := 4000.0
## aiw_raider "home": a raider found so stays open to that pilot until it is farther than this from our hull...
const RAID_KEEP := 5000.0
## ...and none is found so by a pilot farther than this from it.
const RAID_PILOT := 6000.0
## Word c: an enemy with at most this share of its hull is never refused...
const NEARLY_DEAD := 0.25
## ...while ours has at least this share.
const FIT := 0.6
## Word s: never refused when the odds at its place (PilotSenses.odds_at()) are this or better.
const ODDS_S := 2


## The weight at place `p` as team `team` sees it: the enemy's minion points less our own, within REACH. `scratch` is
## the caller's list for the spatial hash.
static func weight(world: World, p: Vector2, team: int, scratch: Array) -> int:
	var n := 0
	for u: Unit in world.unit_hash.query(p, REACH, scratch):
		if u.kind != Unit.K_MINION or not u.alive or u.global_position.distance_to(p) > REACH:
			continue
		var points := int(POINTS.get((u as Minion).mtype, 0))
		if u.team == team:
			n -= points
		elif u.team == Rules.enemy_of(team) and u.visible_to(team):
			n += points
	return n
