class_name KeepRule
extends RefCounted
## WHAT THIS IS: the numbers and the sums of the computer pilots' rule of the mothership's guns (the switch aiw_keep,
## Rules.VARIANT_DEFAULTS): a strike craft that may not shoot the enemy mothership keeps out of their reach.
## HOW IT WORKS: ring() is how far from the hull the guns are to be feared, bound() says which pilot's ship keeps out,
## and s_keep() how far up its lane such a ship's station may go. Everything is measured from the hull WHERE THE TEAM
## KNOWS IT (TeamState.known_ems_hull_dist()). The rest is in PilotGoals (the station and the last step of the lane
## think), PilotTargeting.keep_refuses() (what is not hunted, pushed or flown at), PilotCombat (the brake) and
## ComebackBountiesFeature (no diversion in there).
## WHO USES IT: PilotGoals and PilotTargeting; tests/aiw_keep_check.gd reads the rule only through the game.

## How far past the ring a ship that was inside counts as out.
const OUT := 150.0
## A station stands this much further still: PilotFlight.travel() rests up to 160 short of its goal, and the ship is to
## come to rest 100 or more past OUT.
const CLEAR := 260.0
## The step of the search along the lane.
const STEP := 100.0


## The ring of word `word`: the reach of the mothership's farthest gun, the Ion lance, or for "k2" of its farthest gun
## that hurts a hull, the heavy battery; each with the margin farming keeps.
static func ring(word: String) -> float:
	return Weapons.reach(Weapons.get_def("ms_heavy" if word == "k2" else "ms_ion")) + PilotTargeting.MOTHERSHIP_MARGIN


## Does ship `ship` of a computer pilot keep out? A small ship without the role "siege", while the enemy mothership
## lives; never a crew's (`is_crew`), never under a person's order (`person_order`: a hold point or a person's waypoint;
## a live ping to this pilot is asked of the book here, so it counts from the tick it is given). Where the variant ms
## is not nosmall, not while three of our minions stand at the hull we see (`senses`): then it may shoot it.
static func bound(world: World, ship: Ship, is_crew: bool, person_order: bool, senses: PilotSenses) -> bool:
	var ems := world.mothership(1 - ship.team)
	if is_crew or person_order or not ship.is_small() or Ships.has_role(ship.hull_id, "siege") or ems == null or not ems.alive:
		return false
	var book := world.pings[ship.team] as PingBook
	var ping: Ping = null if book == null else book.newest_order_to(ship.profile.slot, world.tick_count)
	if ping != null and (ping.state == PingData.STATE_ACCEPTED or ship.global_position.distance_to(ping.point) <= PingData.reach(true)):
		return false
	# (Not MsNosmallFeature.skips(): it counts a skip for the usage numbers, and nothing is skipped here.)
	var nosmall := FeatureRegistry.active_for(world, ship.team, "ms") and Game.variant(MsNosmallFeature.KEY) == "nosmall"
	return nosmall or not ems.visible_to(ship.team) or senses.minions_at_hull(ems, ship.team, 2500.0) < 3


## The farthest place along our lane line `pts` (from our end), at or homeward of `s`, whose point, `off` beside the
## line, lies `r` + OUT + CLEAR or more from the enemy mothership's hull. With no `s` the search starts at the hull's
## own place on the line, and the answer is INF when the line is clear there.
static func s_keep(ts: TeamState, pts: PackedVector2Array, r: float, s := -1.0, off := Vector2.ZERO) -> float:
	var far := r + OUT + CLEAR
	if s < 0.0:
		s = float(Util.project_on_polyline(ts.known_ems()["pos"], pts)["s"])
		if ts.known_ems_hull_dist(Util.polyline_at(pts, s)) >= far:
			return INF
	while s > 0.0 and ts.known_ems_hull_dist(Util.polyline_at(pts, s) + off) < far:
		s -= STEP
	return maxf(0.0, s)
