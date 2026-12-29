class_name PilotAI
extends RefCounted
## WHAT THIS IS: the brain of one computer-controlled pilot. Each team has 5
## pilot seats, and every seat without a human in it gets one of these (so
## 4 or 5 per team). The computer admiral's own seat gets one too: it flies
## the ship the admiral launches when it takes the field (AdmiralField). It
## flies the same ships under the same rules as a
## human: all it does is work the ship's "sticks and buttons" (ShipControls),
## the way a human's keyboard and mouse do. (DESIGN.md A14.)
##
## HOW IT WORKS:
##   - Docked at the mothership: update_docked() goes shopping about once a
##     second and then launches (with the Hyperspace Module it jumps to the
##     repair bay nearest the pilot's lane instead, when that saves a long
##     flight).
##   - Flying: update() runs every tick (the game moves forward in small
##     steps called ticks, 60 per second). About 3 to 4 times a second the
##     brain "thinks" (_think): it checks its hull, decides whether to fly
##     home, and chooses a `goal` (a point to fly to) and a `target` (a unit
##     to shoot). Every tick it then works the controls to reach that goal
##     and hit that target.
##   - What the brain is busy with is its `state`:
##       lane     hold a spot just behind our minion wave (minions are the
##                small robot ships the motherships send down each lane).
##                The spot is a fixed STATION (we park there; we don't
##                circle it). In the OPENING (the first minutes: see
##                PilotGoals.opening_active()) the station is different:
##                for the first Rules.AI_OPENING_HOLD seconds near our
##                mothership, then at our lane's anchor (our outer turret), until our
##                first wave gets there. Shoot enemy minions for money
##                (whoever lands the killing shot, the "last hit", gets
##                paid), and:
##                push - attack an enemy turret that our minions are
##                       "tanking" (standing in its range, so it shoots them
##                       and not us) near the front line (big ships lead the
##                       way into point-defense turrets, which barely hurt
##                       them while the damage modifiers are kept), or the
##                       enemy mothership once the wave reaches it;
##                prey - hunt a visible enemy pilot within SEEK of us and
##                       LEASH of our station when the local odds are fair
##                       and it isn't hiding under an enemy turret (big ships
##                       don't chase: they hold and shoot what comes close);
##                farm - with nothing else to do, fly out to the best enemy
##                       minion within PilotTargeting.FARM_RADIUS of our wave's
##                       front minion and shoot it (last hits first), instead
##                       of waiting at the station for a target to come.
##       jungle   clear derelict camps (neutral monster ships in the asteroid
##                "jungle" between the lanes). Junglers join the opening at
##                the mid lane's anchor first (where, like a lane pilot, one
##                that is hurt and outnumbered falls back), and go to their
##                camps after.
##       retreat  hull is low (or, for a ship smaller than a frigate, hull and
##                shields together are under SOFT_RETREAT_BELOW): use a
##                repair kit, then fly to a repair bay or home to dock.
##       home     fly home to dock and shop.
##   - Its `temperament` (picked from its seat number) decides what it likes
##     to buy: heavy hulls, strike craft (bombers/lances), support corvettes,
##     or dogfighters.
##
## THE PARTS: the brain is split into helper "parts", one job each. This file
## keeps the shared memory (state, target, goal, timers...), the per-tick
## loop and the order in which the brain thinks. The parts do the detail:
##   PilotShopping  (pilot_shopping.gd)  what to buy, and when to fly home
##   PilotGoals     (pilot_goals.gd)     where to fly in each state
##   PilotTargeting (pilot_targeting.gd) what to shoot
##   PilotSenses    (pilot_senses.gd)    "looking around" questions (odds,
##                                       turrets, nearby minions)
##   PilotCombat    (pilot_combat.gd)    every tick: fight the target or fly
##   PilotFlight    (pilot_flight.gd)    flying to a point without crashing
##   PilotSystems   (pilot_systems.gd)   energy routing and shield facing
##   PilotVent      (pilot_vent.gd)      when to press Vent
##   PilotRun       (pilot_run.gd)       a Bomber's torpedo runs
##
## WHO USES IT: World.setup() makes one per AI pilot and uses ROLE_PLAN to
## give each seat its role. World calls update_docked() every tick while the
## pilot is docked (not for the admiral's seat: AdmiralField launches that
## ship, and recalls it with `recalled`). World.launch() makes this brain the
## new ship's `controller`, so Ship.sim_update() calls update() every tick
## and Ship.homing_target() reads lock_target. Tests (tests/arena.gd,
## match_probe.gd, endgame.gd) read state, target, goal,
## intent, home_reason, path, path_i and the timers, set hold_point and
## launched_at, and call _reset_after_launch().

## The job of each pilot seat, by seat number 0-4 (PilotProfile.slot):
## "top", "mid" or "bot" (hold that lane) or "jungle" (roam the jungle
## between the lanes). The team has one top, two mid, one bottom and one
## jungle pilot. PilotGoals also knows a "flex" job (a pilot who moves from
## lane to lane), which tests and rule variants can hand out.
## World.setup() copies these into PilotProfile.role.
const ROLE_PLAN := ["top", "mid", "bot", "jungle", "mid"]
## A ship smaller than a frigate turns back (a "soft" retreat) when its hull
## plus shields together fall below this fraction of their maximum. The
## hull alone is the wrong gauge for them: it stays full until the shields
## are gone, so at 35% hull they have already lost most of their health.
## A tuning knob: a higher number makes small ships retreat earlier.
const SOFT_RETREAT_BELOW := 0.25
## A soft retreat ends when hull plus shields are back up to this fraction.
## A tuning knob.
const SOFT_RETREAT_END := 0.7
## The lowest skill a seat can have before the jitter and the level's step. A tuning knob.
const SEAT_LOW := 0.5965
## How far above SEAT_LOW a seat's skill can reach: the five pilots of a team differ by at most this much. A tuning
## knob (a little spread; the width itself is a draft).
const SEAT_SPAN := 0.20

# --- the brain's memory ----------------------------------------------------------------

## The game world: units, map, teams and the clock (world.time, in seconds).
var world: World
## This pilot's own record: team, seat (slot), role, credits, hull and gear.
var profile: PilotProfile
## The unit our homing rounds (a bomber's torpedoes) should chase, or null.
## Ship.homing_target() reads it. The brain sets it whenever it picks a
## target (PilotTargeting.pick_target, and the push, prey and assault
## choices in PilotGoals).
var lock_target: Unit = null
## What this pilot likes to buy (see Ships.HULL_PREF): "heavy",
## "heavy_ion", "striker", "support", "lancer", "dog" (dogfighter) or
## "jungle". Set once in _init from the seat number.
var temperament := "dog"
## How good this pilot is, as a 0..1 number (about 0.60 to 0.80 by seat; a
## level's step moves it, and 0.30 to 0.98 bounds it with a step or the
## --skill-jitter test option, see Difficulty and SkillJitter).
## Better pilots think more often and aim straighter; every pilot uses energy
## routing and shield focus (PilotEnergyRules).
var skill := 0.7
## What the brain is busy with: "lane", "jungle", "retreat" or "home" (see
## the list at the top of this file).
var state := "lane"
## Seconds until the brain thinks again.
var think_t := 0.0
## The unit we are shooting at, or null for none.
var target: Unit = null
## The point we are flying to (world position; 1 world unit is about one
## pixel at normal zoom).
var goal := Vector2.ZERO
## The planned route to `goal`: a list of waypoints (stepping-stone points)
## from the map's route graph. Empty = no route, fly straight. PilotFlight
## fills it; tests read it.
var path := PackedVector2Array()
## Which waypoint of `path` we are flying toward (a position in the list).
var path_i := 0
## The goal that `path` was planned for (Vector2.INF = no plan yet). When
## the goal moves more than 600 world units away from it, we plan again.
var path_goal := Vector2.INF
## Which way we slide sideways while fighting or backing off: +1 or -1. It
## flips every 1.8 to 3.4 seconds so we're harder to hit.
var orbit := 1.0
## Seconds until `orbit` flips.
var orbit_t := 0.0
## Seconds until the next shopping-and-launch try while docked.
var shop_t := 0.0
## The derelict camp a jungler is clearing, or null.
var camp: Unit = null
## Seconds left backing out of an enemy turret's range (it targeted us).
var evade_t := 0.0
## Where the turret we're running from stands (world position).
var evade_from := Vector2.ZERO
## Seconds left falling back because we're outnumbered.
var fallback_t := 0.0
## Game time (seconds) of our last launch; -999 means "not launched yet".
## A pilot won't fly home to shop in the first 150 s after a launch.
var launched_at := -999.0
## Tests and orders: hold here instead of the lane station (Vector2.INF =
## off). tests/arena.gd sets it.
var hold_point := Vector2.INF
## Why `target` was chosen: "" (it was in range), "prey" (hunting a pilot),
## "push" (attacking a structure our minions are tanking) or "farm" (flying
## out to a minion near our wave's front minion). Big ships close to a
## standoff range for prey/push/farm targets; otherwise they hold station.
var intent := ""
## Why we're flying home to shop, e.g. "hull:destroyer" (to buy a
## destroyer) or "gear:helm_neural"; "" when not. tests/match_probe.gd
## reports it.
var home_reason := ""
## The id (get_instance_id) of a target we gave up on because it stayed
## hidden behind rocks (0 = none). PilotCombat sets it; the target pickers
## ignore that unit until `skip_until`.
var skip_id := 0
## Game time (seconds) until which the unit `skip_id` is ignored.
var skip_until := 0.0
## The word of the rule of the waves (the switch aiw_hunt, WaveRule) in the last lane think ("" = off).
var wave_word := ""
## True when no order set the goal in that think.
var wave_free := false
## The weight of the waves at our own place in that think (0 while the rule is off).
var wave_here := 0
## True while that think's pick_target() runs: the only time it asks the rule.
var wave_pick := false
## True while the word b holds us (PilotCombat reads it).
var wave_hold := false
## Ship uid -> game time (seconds) until which it stays ruled out without a new count.
var wave_skip := {}
## Ship uid -> game time (seconds) it was last ruled out (for the decision log).
var wave_seen := {}
## aiw_raider: the switch's word in the last lane think of a computer pilot under the wave rule, else "".
var raid_word := ""
## aiw_raider: ship uid -> true while that raider is near enough home to be fought (PilotTargeting._raid_lifts()).
var raid_taken := {}
## aiw_raider: ship uid -> game time (seconds) until which a lifted refusal of it is not counted again.
var raid_counted := {}
## Game time (seconds) until which the word b's hold lasts.
var wave_hold_until := 0.0
## aiw_holdlane: the match second the running stretch of holds outside our station's lane began (-1: none).
var cross_since := -1.0
## aiw_holdlane: true when the last think was such a hold.
var cross_held := false
## aiw_keep: the switch's word in the last lane think while this ship keeps out of the enemy mothership's guns
## (KeepRule.bound()), else "".
var keep_word := ""
## aiw_keep: True while that think's pick_target() runs: the only time it refuses a unit in the ring.
var keep_pick := false
## aiw_keep: True from the think that found us in the ring until we are out past it.
var keep_in := false
## aiw_keep: True while the hold is a brake, not a push toward the goal (PilotCombat reads it).
var keep_brake := false
## aiw_keep: When the decision log last wrote of it.
var keep_said := -INF
## aiw_ground: the game time (seconds) until which we give ground (PilotGoals._give_ground()).
var ground_until := 0.0
## When the decision log last wrote that we give ground.
var ground_said := -INF
## GroundRule.why()'s last answer that was not empty (its "middle" and "near" serve while the hold lasts).
var ground_seen := {}
## What one hold has chosen and keeps: "out" (away from the enemy, near our mothership) and "side" (GroundRule.away()).
var ground_keep := {}
## True while the word run takes us away nose first (PilotCombat.steer() reads it).
var ground_run := false
## aiw_post: true while our post is held short of the enemy's wave.
var post_held := false
## When the decision log last wrote that.
var post_said := -INF
## aiw_post: the end of the team's wait in the dock that this pilot has waited in (0: none in this docking).
var dock_until := 0.0
## True while the current retreat is a "soft" one: it began because hull
## plus shields fell under SOFT_RETREAT_BELOW while the hull was still over
## 35%, so it ends sooner (see _think()).
var soft_retreat := false
## Why the ship is on its way home broken ("leak", "crew", "engine", "guns" or "worn", see HurtRule.why()); "" for
## none. The retreat then lasts until the ship is fit to fight again. Cleared where a retreat ends.
var home_why := ""
## The repair bay of the retreat that runs, chosen once (PilotGoals._trip_bay() says when it is dropped); null for none.
var trip_bay: RepairBay = null
## True once that trip has had a breach: the bay is then dropped when the breach is sealed.
var trip_holed := false
## (aiw_bay "stay".) The match second of the first look at which only that word kept the stop at trip_bay, -1 before it
## and once the stop is over (PilotGoals._trip_bay() counts its BAY_STAY_S from it).
var bay_clock := -1.0
## (aiw_bay "stay".) True from that look until the end of the word's stop is counted, also while today's rule keeps the
## stop in between.
var bay_kept := false
## The tick of the last look that found the ship inside trip_bay's range with its drone away, -1 when the last look did
## not.
var bay_wait := -1
## The ticks waited that way so far in this trip: a drone that is free for a moment starts nothing anew.
var bay_waited := 0
## The bay this retreat gave up on after waiting: not chosen again until the retreat ends.
var bay_left: RepairBay = null
## (aiw_bay "stay".) The bay at which an enemy's hit ended the word's stop and left a part under half: not chosen again
## for a part until the retreat ends.
var bay_struck: RepairBay = null
## True while a holed ship has no way to a seal or a dock that it would live through: it fights on. Worked out at each
## think.
var doomed := false
## True while every aimed gun is out and the ship waits for one at a distance (it falls back). Worked out at each
## think.
var no_gun := false
## What this brain decided because of damage, counted by kind ("trip leak", "doomed", "fall gun", "fall tail", "kit
## breach" and so on), for the fun meter; no rule reads it. The far gear trips of aiw_shop are counted here too
## ("shop_far_trips", "shop_far_spent", "shop_far_s", "shop_far_empty", "shop_far_missed").
var hurt_count := {}
## (aiw_shop.) The open far gear trip: the match second it began (-1: none), the life it began in
## (PilotProfile.deaths) and what shop() has spent on gear since. Only a trip that the word "far" began has one.
var far_t0 := -1.0
var far_life := 0  # the life of that trip
var far_spent := 0.0  # shop()'s gear credits since that start
## (aiw_shop.) True when a chance for such a trip was refused between two camps and no next camp is chosen yet.
var far_lost := false
## (aiw_shop.) The instance ids of the camp we hold or last held, and of the one whose chance is used (a trip began)
## or lost (refused): one camp is never counted as both.
var far_camp := 0
var far_used := 0  # 0: none yet
## Only the computer admiral's ship: the lane it stands in while it fills in
## for pilots who are down ("top", "mid" or "bot"; "" = the mid lane, which
## is what it holds when it defends the mothership). AdmiralField sets it;
## PilotGoals.lane_id() reads it.
var cover_lane := ""
## Only the computer admiral's ship: true = AdmiralField has told it to fly
## home and dock (its field trip is over). It keeps the "home" state until
## it docks: a siege or a healed retreat does not send it back out.
## _reset_after_launch() clears it for a new ship.
var recalled := false
## True once this pilot's opening is over for good (PilotGoals
## .opening_active() sets it): our first minion wave reached the lane's
## anchor, or Rules.AI_OPENING_MAX seconds went by. The arrival is a
## fact about the team and the lane (TeamState.first_wave_at, noted once), so
## a pilot that was dead, docked, retreating or flying home when the wave got
## there is done at its first think after that, whether or not the wave is
## still alive. It never goes back to false, so a later wave that dies cannot
## start a second opening.
var opening_done := false

# --- the parts (see THE PARTS at the top) ----------------------------------------------

## What to buy, and whether a trip home to shop is worth it.
var shopping: PilotShopping
## Where to fly in each state (lane station, jungle camp, home).
var goals: PilotGoals
## What to shoot (and where to stand to shoot it).
var targeting: PilotTargeting
## Questions about our surroundings (odds, turrets, minions).
var senses: PilotSenses
## Every tick: fight the target, or fly toward the goal.
var combat: PilotCombat
## How to fly to a point: routes, braking, unsticking, dodging rocks.
var flight: PilotFlight
## Energy routing and shield focus.
var systems: PilotSystems
## When to press Vent.
var vent: PilotVent
## A Bomber's torpedo runs: when to commit, when to let go, how to break off.
var run: PilotRun


## Make the brain for one pilot. The seat number decides the temperament
## and the skill, so the same seat plays the same way on both teams.
func _init(w: World, p: PilotProfile) -> void:
	world = w
	profile = p
	# Make the parts. Each one keeps a link back to this brain.
	shopping = PilotShopping.new(self)
	goals = PilotGoals.new(self)
	targeting = PilotTargeting.new(self)
	senses = PilotSenses.new(self)
	combat = PilotCombat.new(self)
	flight = PilotFlight.new(self)
	systems = PilotSystems.new(self)
	vent = PilotVent.new(self)
	run = PilotRun.new(self)
	# Step 1: temperament from the role and the seat number. Junglers get
	# the jungle temperament; the admiral's seat flies heavy ships (when it
	# takes the field it wants the biggest hull it can pay for); seats 1, 5
	# and 9 fly heavy ships (seat 5 prefers the ion frigate); seats 2, 6 and
	# 10 fly strike craft; the flex pilot flies support; seat 4 flies the
	# lance; the rest (seats 0 and 8) dogfight. With 5 pilot seats that makes
	# seat 0 a dogfighter, 1 heavy, 2 strike craft, 3 the jungler and 4 the
	# lancer; the other numbers are for tests that add pilots.
	var s := p.slot
	if p.role == "jungle":
		temperament = "jungle"
	elif p.role == "admiral":
		temperament = "heavy"
	elif s in [1, 5, 9]:
		temperament = "heavy_ion" if s == 5 else "heavy"
	elif s in [2, 6, 10]:
		temperament = "striker"
	elif p.role == "flex":
		temperament = "support"
	elif s == 4:
		temperament = "lancer"
	else:
		temperament = "dog"
	# (aiw_fifth "lane": the jungle seat buys and flies as the lancer does, the whole match.)
	if PilotGoals.fifth_word(p) == "lane":
		temperament = "lancer"
	# Step 2: skill, between SEAT_LOW and SEAT_LOW + SEAT_SPAN (about 0.60 to
	# 0.80), so the five pilots of a team are nearly equally good: they differ
	# only a little, by design. It varies
	# by seat but is the same for both teams (playtest: a team term here gave
	# the same role a different skill on each side, and identical 3v3 fighter
	# squads went 15-5 to Vhorr).
	skill = SEAT_LOW + SEAT_SPAN * fmod(float(s) * 0.618 + 0.15, 1.0)
	# Fun tests only (--skill-jitter): nudge the seat's skill by its own
	# random amount, the same for this seat on both teams (SkillJitter;
	# it never uses the shared random sequence).
	if Game.opt("skill-jitter") != null:
		skill = SkillJitter.jittered(skill, s)
	# The level's skill step, after the jitter, so the jitter draws the same with or without it.
	var seat_team := w.human_team if w.human_role == "pilot" or w.human_role == "admiral" else -1
	skill = Difficulty.seat_skill(skill, seat_team, p.team, p.role, p.is_crew)
	# Step 3: start the timers. A random first think (0 to 0.3 s) spreads
	# the pilots' thinking over different ticks. The first shopping waits
	# 1 second plus 0.25 s per seat number, so seats shop one after the
	# other.
	think_t = randf() * 0.3
	shop_t = 1.0 + float(s) * 0.25


## The size level (RouteGraph LEVEL_*) this ship asks the road map at: on the new map its size class (strike craft 0,
## corvette 1, frigate 2, capital ship 3); on the standard map the old answer, 0 for a ship the jungle takes
## (JungleBigFeature.route_small) and 4 for every other ship. Pure.
static func level_of(ship: Ship) -> int:
	if JungleBigFeature.new_map_levels():
		return clampi(ship.size_class, RouteGraph.LEVEL_STRIKE, RouteGraph.LEVEL_CAPITAL)
	return RouteGraph.LEVEL_STRIKE if JungleBigFeature.route_small(ship) else RouteGraph.LEVEL_LANES


## The level this brain's ship asks the road map at (level_of). A brain keeps no ship of its own, so every caller passes
## the ship; WingmanAI will override it.
func route_level(ship: Ship) -> int:
	return level_of(ship)


## The room (world units) the last leg of this brain's road to `to` needs, when the road may end at a dot far from where it
## is going (RouteGraph.seeing_dot()); -1 when it may not. A pilot's, a wingman's: never. SquadronBrain answers for a
## person's squadron.
func sight_pad(_ship: Ship, _to: Vector2) -> float:
	return -1.0


## The ship was stopped on the last leg of its road to `to` (PilotFlight.stall()). A pilot and a wingman take no note.
func pinned_on_last_leg(_to: Vector2) -> void:
	pass


# --- docked: shopping ------------------------------------------------------------------

## While docked: every 0.6 to 1.0 seconds, shop and then try to launch (or
## to jump by hyperspace, see _hyperspace_bay()). World calls this every
## tick while profile.state is "docked".
func update_docked(dt: float) -> void:
	# Step 0: the computer admiral's seat never launches by itself. It flies
	# only when AdmiralField says so (it shops and launches there).
	if profile.role == "admiral":
		return
	# (aiw_shop: a death ended the far gear trip; nothing bought at this dock belongs to it.)
	if far_t0 >= 0.0 and profile.deaths != far_life:
		_end_far_trip(false)
	# (aiw_dock: a pilot that waits in the team's group keeps its timer; GroundRule.dock_tick() launches it.)
	if world.teams[profile.team].dock_group.has(profile):
		return
	# Step 1: wait for the shopping timer.
	shop_t -= dt
	if shop_t > 0.0:
		return
	shop_t = 0.6 + randf() * 0.4
	# Step 2: no shopping during a mothership outage (same rule as the human
	# hangar); a repair bay launch is still allowed, so a pilot with no hull
	# at all takes a free scout.
	var ms := world.mothership(profile.team)
	if ms != null and ms.available():
		shopping.shop()
	elif profile.hull_id == "":
		profile.buy_hull(Ships.FREE_HULL, world.teams[profile.team])
	# Step 3: with the Hyperspace Module, jump to the repair bay nearest our
	# destination when that saves more flying than the 6 s spool costs
	# (MatchRules finishes the launch; the brain starts its fresh plan now).
	# (Not for a middle or jungle pilot while a minion wave rings the call home: it launches at the bow.)
	if profile.hull_id != "" and not world.teams[profile.team].waves.holds_home(profile):
		var bay := _hyperspace_bay()
		if bay != null and world.hyperspace_launch(profile, bay) == "":
			_reset_after_launch()
			return
	# Step 4: launch. If it works, start a fresh plan for the new ship.
	# (aiw_dock: not alone out of a besieged bow. aiw_post, the word t: not alone into a wave there while a mate is due.)
	if profile.hull_id != "" and not _wait_for_mate() and world.launch(profile) != null:
		_reset_after_launch()


## aiw_post, the word t: true while we stay in the dock. The team waits (TeamState.dock_hold_until) once one of its
## pilots finds GroundRule.BOW_MINIONS or more seen enemy minions round the launch point, no flying ship of ours there,
## no other computer pilot docked with a hull, and a dead one due within GroundRule.DUE_S: until that one is back plus
## GroundRule.BOW_AFTER_S, GroundRule.BOW_MOST_S at most. The wait ends for all when the bow is clear of such a wave or
## the mothership is attacked (hit in the last 3 seconds, or the base alarm), and a pilot waits once in one docking at
## most. In an outage nobody is held. People and the Admiral are never waited for and never held. Nor is a pilot the
## call home names or holds at home (TeamWaveCall: aiw_home); the team's wait stays on for the others.
## With aiw_dock on, that rule stands in for all of this: true, we are in the team's waiting group, which launches
## once GroundRule.dock_tick() says so. With nobody waiting, no hold running and a free bow nobody joins. Neither does
## a person or a crew, nor anybody in the free time after a release, once the match is over, or while the mothership
## cannot launch or is nearly gone: they launch as ever.
func _wait_for_mate() -> bool:
	var group := Game.variant_for(profile.team, "aiw_dock") != "off"
	if profile.role == "admiral" or (not group and Game.variant_for(profile.team, "aiw_post") != "t"):
		return false
	var ms := world.mothership(profile.team)
	if ms == null or not ms.available():
		return false
	var ts := world.teams[profile.team]
	# (aiw_dock: join the team's waiting group, GroundRule.dock_tick() launches it. It goes before the call home's bell
	# and aiw_post's t.)
	if group:
		if profile.is_human or profile.is_crew or world.phase != "play" or ms.hull_frac() < GroundRule.DOCK_HULL or world.time < ts.dock_free_until:
			return false
		# (Nobody waits and the bow is free: launch now, in our own turn, so that the match stays the one without the
		# rule until the rule first acts.)
		if ts.dock_group.is_empty() and ts.dock_hold_until <= 0.0 and not GroundRule.bow(world, ms)[2]:
			return false
		ts.dock_group.append(profile)
		return true
	# (The call home goes before the wait.)
	if ts.waves.holds(profile) or ts.waves.holds_home(profile):
		return false
	var on := world.time < ts.dock_hold_until
	# (The one wait of this docking: a later one is not ours.)
	if dock_until > 0.0 and not (on and dock_until == ts.dock_hold_until):
		return false
	var at := ms.launch_point(2)  # (seat 2's place: the middle of the bow)
	var wave: Array = []
	GroundRule.around(world.unit_hash, Unit.K_MINION, at, GroundRule.BOW_R, profile.team, [], wave)
	if wave.size() < GroundRule.BOW_MINIONS or world.time - ms.last_damage_time < 3.0 or ts.defending(world.time):
		if on:
			ts.dock_hold_until = world.time
		return false
	if on:
		dock_until = ts.dock_hold_until
		return true
	var mate: PilotProfile = null
	for p: PilotProfile in world.profiles:
		if p == profile or p.team != profile.team or p.is_human or p.is_crew or p.role == "admiral":
			continue
		if p.state == "docked" and p.hull_id != "":
			return false
		if p.state == "dead" and p.respawn_t <= GroundRule.DUE_S and (mate == null or p.respawn_t < mate.respawn_t):
			mate = p
	# (A flying ship of ours at the bow already: we would not be alone.)
	if mate == null or GroundRule.around(world.ship_hash, Unit.K_SHIP, at, GroundRule.BOW_R, profile.team, [], []) > 0:
		return false
	ts.dock_hold_until = world.time + minf(mate.respawn_t + GroundRule.BOW_AFTER_S, GroundRule.BOW_MOST_S)
	dock_until = ts.dock_hold_until
	aiw_say("pilot.dock", "t", "waits in the dock over launching alone: %d enemy minions at the bow, %s is back in %d seconds" % [wave.size(), mate.callsign, ceili(mate.respawn_t)])
	return true


## One line of the computer pilots' decision log for the rules of the switches aiw_ground and aiw_post.
func aiw_say(rule: String, word: String, text: String) -> void:
	var lg := AdmiralLog.of(world)
	if lg != null and lg.enabled:
		lg.pilot(profile.team, PilotLog.who_of(self), text, "plan", {"rule": rule, "word": word, "seat": profile.slot})


## The anchored repair bay worth jumping to with the Hyperspace Module, or
## null (no module, no bay, or the jump saves too little). The destination
## is the front of our lane's minion wave (junglers and the flex pilot use
## the mid lane); the jump pays when the bay is closer to it than the
## launch point by more than the ship flies during the 6 s spool plus 1,500
## world units.
func _hyperspace_bay() -> Unit:
	# Feature hook (Forward Redeploy): it chooses a bay or a turret near the
	# pilot's destination itself (RedeployFeature.pick_site).
	if FeatureRegistry.active_for(world, profile.team, "redeploy"):
		return (world.features["redeploy"] as RedeployFeature).pick_site(self)
	# Step 1: we need our mothership and the module.
	var ts := world.teams[profile.team]
	var ms := world.mothership(profile.team)
	if ms == null or not ts.facilities.has("hyperspace"):
		return null
	# Step 2: the repair bay nearest the wave front.
	var dest := goals.lane_front(goals.lane_id(), profile.team)
	var bay := world.best_bay(profile.team, dest)
	if bay == null:
		return null
	# Step 3: jump only when it saves more than flying would cost.
	var speed := Handling.top_speed(profile.hull_id)
	var saved := ms.launch_point(profile.slot).distance_to(dest) - bay.global_position.distance_to(dest)
	if saved > speed * World.HYPERSPACE_SPOOL + 1500.0:
		return bay
	return null


## A fresh ship starts a fresh plan (otherwise "home" or "retreat" would fly
## it straight back to dock). Also called by tests/arena.gd.
func _reset_after_launch() -> void:
	goals.set_helping(false)
	state = "jungle" if profile.role == "jungle" else "lane"
	target = null
	lock_target = null
	intent = ""
	camp = null
	evade_t = 0.0
	fallback_t = 0.0
	soft_retreat = false
	recalled = false
	wave_skip.clear()
	wave_seen.clear()
	raid_taken.clear()
	raid_counted.clear()
	cross_held = false
	wave_hold_until = 0.0
	keep_in = false
	ground_until = 0.0
	post_held = false
	dock_until = 0.0
	_forget_trip()
	doomed = false
	no_gun = false
	run.reset()
	combat.reset_drift()
	path = PackedVector2Array()
	path_goal = Vector2.INF
	launched_at = world.time
	# (aiw_shop: this launch ends the far gear trip.)
	if far_t0 >= 0.0:
		_end_far_trip(profile.deaths == far_life)
	far_lost = false


# --- flying ------------------------------------------------------------------------------

## A computer flies this ship: a boost starts by itself only where its own limits allow (ShipControls.auto_ok).
func flies_by_computer() -> bool:
	return true


## Every tick while flying (Ship.sim_update() calls it through
## Ship.controller): run the timers, think every 0.23 to 0.35 seconds, and
## work the controls every tick.
func update(ship: Ship, dt: float) -> void:
	# Step 1: flip which way we slide sideways every 1.8 to 3.4 seconds.
	orbit_t -= dt
	if orbit_t <= 0.0:
		orbit_t = 1.8 + randf() * 1.6
		orbit = -orbit
	# Step 2: count down the evade and fall-back timers (never below 0).
	evade_t = maxf(0.0, evade_t - dt)
	fallback_t = maxf(0.0, fallback_t - dt)
	# Step 3: think when the timer runs out. Better pilots think sooner
	# (0.23 s at skill 0.95, 0.35 s at skill 0.5).
	think_t -= dt
	if think_t <= 0.0:
		think_t = 0.22 + (1.0 - skill) * 0.25
		_think(ship)
		PilotLog.watch(self, ship)
	# Step 4: every tick, fight or fly (PilotCombat).
	combat.steer(ship)


## One think: decide the state, the goal and the target. The order matters:
## staying alive first, then shopping trips, then running from turrets and
## from lost fights, and only then the normal job for the state.
func _think(ship: Ship) -> void:
	var c := ship.controls
	var hp := ship.hull_frac()
	var ms := world.mothership(ship.team)
	# (For Emergency Repair, which the fight asks about at every tick.)
	combat.look_mates(ship)
	# Step 1: survival first. Below 35% hull we retreat, and keep retreating
	# until the hull is back to 85%. A repair kit (a consumable that sends a
	# repair drone to fix our hull) is used below 50% while retreating, or
	# below 60% between fights (no hull damage for 2 seconds), never while
	# one is already working.
	var want_retreat := hp < 0.35 or (state == "retreat" and hp < 0.85)
	# A ship smaller than a frigate also turns back when hull plus shields
	# together fall under SOFT_RETREAT_BELOW (a "soft" retreat), and goes
	# back out once they are over SOFT_RETREAT_END again. (The hull is what
	# is left after the shields are gone, so at 35% hull such a ship has
	# already lost most of its health.) A hull under 35% is a normal
	# retreat, with its normal end.
	if hp < 0.35:
		soft_retreat = false
	# (aiw_ground's words n35 and n45 move only this number, never for a crew.)
	elif state != "retreat" and ship.size_class < Rules.SIZE_LARGE and ship.total_frac() < float(GroundRule.SOFT.get("" if profile.is_crew else Game.variant_for(ship.team, "aiw_ground"), SOFT_RETREAT_BELOW)):
		want_retreat = true
		soft_retreat = true
	elif state == "retreat" and soft_retreat and ship.total_frac() >= SOFT_RETREAT_END:
		want_retreat = false
	# A broken ship (damage_model on): HurtRule has its own reasons to go home, and may say there is no way home.
	var was_doomed := doomed
	doomed = false
	no_gun = false
	if ms != null and HurtRule.minds(ship):
		want_retreat = _mind_damage(ship, ms, want_retreat)
		if doomed and not was_doomed:
			_count("doomed")
	# (A ship with an engine pod out stands and fights for the recovery instead of starting a retreat:
	# ShipSystems.captain_holds(); a retreat that is already running is not touched. Not with HurtRule on: a pod out
	# alone is no reason to go home there, and a hold would keep a ship whose crew dies.)
	if want_retreat and (state == "retreat" or ship.parts == null or HurtRule.minds(ship) or not ship.parts.captain_holds()):
		state = "retreat"
		if hp < 0.5 and profile.kit_count() > 0 and not ship.has_active_kit() and _kit_worth(ship):
			c.use_kit = true
	elif state == "retreat":
		# (A soft retreat that ends in a stop at a bay, the hull not yet at 85: counted by its own name.)
		if soft_retreat and hp < 0.85 and is_instance_valid(trip_bay) \
				and ship.global_position.distance_to(trip_bay.global_position) <= float(Structures.REPAIR_BAY["range"]):
			_count("bay end soft")
		soft_retreat = false
		_forget_trip()
		# (A recalled admiral's ship goes home, not back to the lane.)
		state = "home" if recalled else ("jungle" if profile.role == "jungle" else "lane")
	elif hp < 0.6 and profile.kit_count() > 0 and not ship.has_active_kit() and world.time - ship.last_hull_damage_time > 2.0 and _kit_worth(ship):
		# Top up between fights.
		c.use_kit = true
	# Step 1b: a doomed big ship is abandoned (ShipWreck), once: never taken back.
	if ship.can_abandon and ShipWreck.cpu_wants(ship):
		c.abandon = true
	# A broken ship also spends a kit at any hull share, on a breach, an engine or a gun.
	if HurtRule.minds(ship):
		if _kit_due(ship):
			c.use_kit = true
		if c.use_kit and ship.repair != null:
			var work := ship.repair.next_work(ship)
			# (The cockpit is mended as an engine is: counted by its own name.)
			if work[0] == ShipRepair.ENGINE and work[1] == ship.parts.cockpit:
				_count("kit cockpit")
			else:
				_count("kit " + ["nothing", "breach", "engine", "gun", "armour", "rest"][work[0]])
	# (aiw_shop: a chance lost is counted once the next camp is chosen; an open far gear trip is broken off when we
	# are no longer flying home, before a new one can begin.)
	if camp != null and is_instance_valid(camp):
		far_camp = camp.get_instance_id()
		if far_lost and camp.alive:
			_count("shop_far_missed")
			far_lost = false
	if far_t0 >= 0.0 and (state != "home" or profile.deaths != far_life):
		_end_far_trip(false)
	# Step 2: is a shopping trip home worth it (PilotShopping)? The admiral's
	# ship never shops in flight (it shops when AdmiralField launches it), and
	# a recalled one is already on its way home: nothing sends it back out.
	if recalled:
		if state != "retreat":
			state = "home"
	elif state != "retreat" and state != "home":
		if profile.role != "admiral" and not doomed:
			home_reason = shopping.wants_shopping(ship)
			# (No trip starts while an engine pod is out: ShipSystems.captain_holds().)
			if home_reason != "" and (ship.parts == null or not ship.parts.captain_holds()):
				state = "home"
				if shopping.far_trip:
					far_t0 = world.time
					far_life = profile.deaths
					far_spent = 0.0
					far_lost = false
					far_used = far_camp
					_count("shop_far_trips")
			# (A chance is a fallen camp we still hold; is_same: a freed camp is not null either.)
			elif home_reason == "" and not is_same(camp, null) and (far_used == 0 or far_used != far_camp) and shopping.far_chance(ship):
				far_lost = true
				far_used = far_camp
	elif state == "home" and world.teams[ship.team].siege_lane != "" and (not ship.is_small() or Ships.has_role(ship.hull_id, "siege")):
		# A siege started while we were flying home to shop (big ships and
		# bombers only): join it instead.
		state = "jungle" if profile.role == "jungle" else "lane"
		home_reason = ""
	# Step 3: a turret has picked us as its target (the "aggro" rule:
	# turrets go after a pilot who hurts their side's ships nearby). Small
	# and medium ships get out of its range for 2.5 seconds, unless they're
	# already flying home or are a bought ship held by a Move or a Hold order
	# (SquadronBrain.holds_position(), which answers for the stand-in and the squadron brain).
	# (The size and the way home first: then only do we look for the turret.)
	if ship.size_class < Rules.SIZE_LARGE and state != "home":
		var hunter := senses.turret_targeting(ship)
		if hunter != null and not SquadronBrain.holds_position(world, profile):
			evade_t = 2.5
			evade_from = hunter.global_position
	# Step 4: outnumbered (odds of -2 or worse) and hurt (below 75% hull) on
	# the lane, or as a jungler in the opening (it then does everything a lane
	# pilot does, see PilotGoals.think_jungle()): fall back toward our side for
	# 4 seconds. (The opening check comes after the cheap ones. Asking is
	# harmless: Step 2 asks it every think anyway.) A jungler helping a lane
	# asks it when that job is chosen (PilotGoals._help_lane()).
	if state == "lane" or (state == "jungle" and goals.opening_active()):
		consider_fallback(ship)
	intent = ""
	# (Only the lane think below may hold again: aiw_hunt's word b, and aiw_ground.)
	wave_hold = false
	# (A think that was no hold outside our lane ends that stretch.)
	if not cross_held:
		cross_since = -1.0
	cross_held = false
	ground_run = false
	keep_word = ""
	keep_brake = false
	# Step 5: evading a turret (unless retreating anyway): aim for a point
	# 2,600 from the turret, on our side of it, and shoot nothing.
	if evade_t > 0.0 and state != "retreat":
		var away := (ship.global_position - evade_from).normalized()
		goal = evade_goal(ship, evade_from + away * 2600.0)
		target = null
		lock_target = null
		systems.set_energy_and_shields(ship)
		vent.think(ship)
		return
	# Step 6: the normal job for our state (PilotGoals), unless a feature
	# module with a pilot_think() takes over this think (see
	# _feature_takes_over(); no feature is on by default).
	if world.features.is_empty() or not _feature_takes_over(ship):
		match state:
			"retreat", "home":
				goals.think_home(ship, ms)
			"jungle":
				goals.think_jungle(ship)
			_:
				goals.think_lane(ship)
	# Feature hooks (World.pilot_think_hooks; none unless a feature is on):
	# they may change the goal and the target chosen above. A goal set here ends a hold and a run: it is an order's.
	var held_goal := goal
	for f: Callable in world.pilot_think_hooks:
		f.call(ship, self)
	if goal != held_goal:
		wave_hold = false
		ground_run = false
	# Step 7: set the energy routing and shield focus (PilotSystems), then Vent (PilotVent).
	systems.set_energy_and_shields(ship)
	vent.think(ship)


## Where to step away to from the turret at evade_from: `straight` (2,600 away from it), unless it is a turret of a
## pair (the switch TurretData.PAIR): straight away would end beside its partner, so then it is a point of the lane
## line, 2,600 or more from it and from a standing partner, on the ship's own side of the pair (never between the two):
## back toward our end, or, for a ship already beyond the pair, on toward the enemy's end.
func evade_goal(ship: Ship, straight: Vector2) -> Vector2:
	if not TurretData.pair_on():
		return straight
	for n: ResourceNode in world.nodes:
		if not n.is_pair() or evade_from not in n.slot_pos:
			continue
		var both: Array = [evade_from]
		for t in n.slots:
			if t != null and is_instance_valid(t) and t.alive:
				both.append((t as Node2D).global_position)
		var pts := PackedVector2Array(MapLayout.LANES[n.lane]["points"])
		var home := MapLayout.mothership_pos(ship.team)
		# Is our end of this lane its first point, and does the ship stand past the pair seen from that end?
		var ours_first := home.distance_to(pts[0]) <= home.distance_to(pts[pts.size() - 1])
		var past := float(Util.project_on_polyline(ship.global_position, pts)["s"]) - float(Util.project_on_polyline(n.slot_pos[0], pts)["s"])
		var beyond := past > 0.0 if ours_first else past < 0.0
		var theirs := pts[pts.size() - 1] if ours_first else pts[0]
		return AdmiralPosture.back_along_lane(ship.global_position, both, 2600.0, theirs if beyond else home)
	return straight


## The damage reasons of one think (HurtRule): may turn `want_retreat` on (a reason to go home, kept until the ship
## is fit again) or off (no way home: it fights on). `ms` is our mothership.
func _mind_damage(ship: Ship, ms: Mothership, want_retreat: bool) -> bool:
	var way_ms := HurtRule.way_home(ship, ms)
	var way_bay := HurtRule.way_bay(ship, goals.home_bay(ship, ms))
	doomed = HurtRule.doomed(ship, way_ms, way_bay)
	# A retreat or a trip home that already runs goes on; none starts for a ship that cannot get there.
	if doomed and state != "retreat":
		_forget_trip()
		return false
	if home_why == "":
		var why := HurtRule.why(ship, way_ms, way_bay, PilotGoals.in_jungle(self))
		# Worn parts wait while a kit works on them, and in the think that spends one.
		if why == "worn" and (ShipAbilities.has_active_kit(ship) or _kit_due(ship)):
			why = ""
		home_why = why
		if why != "":
			_count("trip " + why)
	if home_why == "" or (HurtRule.mended(ship) and ship.hull_frac() >= 0.85):
		return want_retreat
	soft_retreat = false
	return true


## Forget why the ship was on its way home, and the bay of that trip.
func _forget_trip() -> void:
	home_why = ""
	trip_bay = null
	trip_holed = false
	bay_wait = -1
	bay_waited = 0
	bay_left = null
	bay_struck = null
	bay_clock = -1.0
	bay_kept = false


## (aiw_shop.) End the open far gear trip and count it: what it spent on gear, or an empty one, and, when it
## `launched` again in the same life, its whole seconds from start to launch.
func _end_far_trip(launched: bool) -> void:
	_count("shop_far_spent", roundi(far_spent))
	_count("shop_far_empty", int(far_spent <= 0.0))
	_count("shop_far_s", int(world.time - far_t0) if launched else 0)
	far_t0 = -1.0


## Count `n` (one, unless told otherwise) of kind `key` in hurt_count.
func _count(key: String, n: int = 1) -> void:
	hurt_count[key] = int(hurt_count.get(key, 0)) + n


## (aiw_holdlane, for the fun meter.) Count a think that holds while we are outside our station's lane, and keep the
## longest single stretch of such thinks in whole seconds (a longest time, not a sum).
func _count_cross_hold() -> void:
	_count("holdlane_cross_thinks")
	cross_held = true
	if cross_since < 0.0:
		cross_since = world.time
	hurt_count["holdlane_cross_s"] = maxi(int(hurt_count.get("holdlane_cross_s", 0)), int(world.time - cross_since))


## Fall back for 4 seconds because of damage (`cause`, "gun" or "tail"); a new fall-back is counted.
func _fall_back(cause: String) -> void:
	# (While aiw_ground holds us its think clears the timer each time: that is no new fall-back.)
	if fallback_t <= 0.0 and world.time >= ground_until:
		_count("fall " + cause)
	fallback_t = 4.0


## With HurtRule on, a kit is spent only when its work would finish something (HurtRule.kit_helps()).
func _kit_worth(ship: Ship) -> bool:
	return not HurtRule.minds(ship) or HurtRule.kit_helps(ship, profile.kit_count())


## A kit to spend on a broken ship now: a breach, an engine or a gun is next, the kits can finish it, none is at work,
## and the ship is retreating or was not hit for 2 seconds.
func _kit_due(ship: Ship) -> bool:
	if ship.repair == null or profile.kit_count() == 0 or ShipAbilities.has_active_kit(ship):
		return false
	if state != "retreat" and world.time - ship.last_hull_damage_time <= 2.0:
		return false
	var step := ship.repair.next_work(ship)[0]
	return (step == ShipRepair.BREACH or step == ShipRepair.ENGINE or step == ShipRepair.GUN) and _kit_worth(ship)


## Outnumbered (odds of -2 or worse) and hurt (below 75% hull): fall back toward our side for 4 seconds.
func consider_fallback(ship: Ship) -> void:
	if HurtRule.minds(ship):
		# Every aimed gun out and no reason to go home: wait at a distance for one to come back.
		if HurtRule.waits_for_gun(ship, home_why):
			no_gun = true
			_fall_back("gun")
			return
		# A small craft with a hurt engine or a dead booster, hit just now with an enemy minion close, gets out while it
		# still can: a fleeing craft shows its tail.
		if ship.is_small() and HurtRule.tail_hurt(ship) and world.time - ship.last_damage_time <= float(LifeData.TAIL_S) \
				and senses.minions_near(ship.global_position, Rules.enemy_of(ship.team), LifeData.TAIL_R):
			_fall_back("tail")
			return
	if fallback_t <= 0.0 and ship.hull_frac() < 0.75 and senses.odds(ship) <= -2:
		fallback_t = 4.0


## Feature hook: does a feature module take over this think? Asks every
## feature in World.features that has a function
## pilot_think(brain: PilotAI, ship: Ship) -> bool, in install order, until
## one answers true (it then has set the goal, target and intent itself, as
## the normal job for our state would). Only called while at least one
## feature is on, and only in the "lane" and "jungle" states (a retreating or
## shopping pilot is left alone). Used by the fork teamfights_jungle's
## modules (GroupLateFeature, SalvageCoreFeature, JungleScaleFeature,
## EpicNeutralFeature, BeaconsFeature).
func _feature_takes_over(ship: Ship) -> bool:
	if state != "lane" and state != "jungle":
		return false
	for f: Object in world.features.values():
		if f.has_method("pilot_think") and f.call("pilot_think", self, ship):
			return true
	return false


# --- forwarding ----------------------------------------------------------------------------
