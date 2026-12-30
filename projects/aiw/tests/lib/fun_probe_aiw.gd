extends RefCounted
## WHAT THIS IS: the part of the fun probe that counts, FOR EACH TEAM, what the AI week's new rules are meant to
## change, so that two teams of one match under different rules can be told apart (most numbers of FUN_JSON are for
## both teams together). "Pilot's ship" below = the ship of a computer pilot (PilotProfile.is_ai_pilot(): no Admiral,
## no bought ship, no wingman). An escape craft and an abandoned wreck are not looked at.
##
## HOW IT WORKS: it only READS. It rolls no random number, gives no order, writes no field of a ship or a brain and
## asks no rule's class, so it works in a build with or without the new rules. fun_probe.gd hands it every death,
## destroyed turret and hit, and calls tick() each tick: every tick it looks for launches (a new ship's uid on a
## pilot's profile), every EVERY_TICKS ticks at the rest.
##   A MOMENT is the state of the world round one pilot's ship, never the pilot's choice. The ship is smaller than a
## frigate and its seat holds a lane (role top, mid or bot, whatever its brain does now), or it is the jungle pilot's
## while it helps a lane. Two kinds, counted apart:
##     hunt    an enemy ship smaller than a frigate that its team sees is within SEEK of it, AND at its own place or at
##             such an enemy's place the enemy's minions (seen ones) outweigh its own side's by WEIGHT_LIMIT or more;
##     danger  the enemies round it (seen ships within CLOSE_R, seen minions within WEIGH_R) are at least twice its own
##             side in the same two circles (itself counted), AND its shields are below full.
## A moment begins with the first look at which this is so after more than CALM_S without it (or since the launch),
## and ends with the last look at which it was so.
##   results(), one dictionary for each team (it changes nothing; open moments count as they stand):
##     launches, lost, lost_minion   launches; pilots' ships lost; of these with a minion's killing blow. An abandoned
##                                   wreck's end counts in "lost" only, an escape craft's death nowhere.
##     lost_first_20, lost_first_30  lost within 20 / 30 seconds of launch
##     lost_alone                    lost with no other ship of its side within CLOSE_R
##     lost_ms                       pilots' ships destroyed by the enemy mothership's guns
##     crew_lost, crew_lost_ms       bought ships and wingmen lost; of these to the enemy mothership
##     bought_lost                   bought ships lost (records of kind "squadron" or "ship"; no wingman)
##     hunt, danger                 {"n": moments, "s": seconds from first to last look, "lost": ships lost in their
##                                   own moment or up to LOST_S after it, "lost_after": more than that and up to
##                                   AFTER_S after it, "dmg30": the pilot's damage_done in the DMG_S seconds after
##                                   each moment began, summed, "more": moments that began with our ships within
##                                   CLOSE_R (itself counted) at least MORE_BY more than the seen enemy ships there,
##                                   "more_lost": the "lost" of those}
##     dmg_ships                     damage the pilots did to enemy ships (null without the per-hit event)
##     ms_dmg                        hull damage this side's ships (any of them) did to the ENEMY mothership (null
##                                   without the per-hit event)
##     ms_hit_s                     match second of the own mothership's first hull damage, -1 for none
##     ms_minion_5min, ms_minion     percent of its full hull the own mothership lost to minions in the MS_S seconds
##                                   after that, and in all (null without the per-hit event)
##     wave_home_s, wave_home_ships  seconds with WAVE_MIN or more enemy minions within HOME_R of the own mothership's
##                                   hull; the mean number of own pilots' ships within HOME_R then (-1 for none)
##     turrets_lost                  own turrets destroyed on lane sites, by lane
##     turret_falls                  one entry for each of those, in the order of their falls: {"s": the second of the
##                                   fall, "from": of the first enemy hit it ever took, "lane", "site": its node's kind
##                                   ("outer", "inner" or "inhibitor"), "twin": the turret's slot on its node (0 or 1; 1 is
##                                   the second turret of a pair), "by": the kind of the last enemy hit, "dmg": the enemy's damage since it stood, shields and hull together, by
##                                   kind (HITTERS)}; mending is not taken off; the killing hit counts whole, its
##                                   overkill in it. Never hit: from -1, by "". An ion hit on a turret without shields
##                                   does nothing and is not counted. A neutral's hits are announced like any hit and are
##                                   left out, its side being neutral. (The Elder Core's extra hit, which is not
##                                   announced, is on a mothership.) null without the per-hit event
##     turret_dmg                    what THIS team did to all enemy turrets on lane sites, standing or fallen, by kind
##                                   (HITTERS), counted as "dmg" above; null without the per-hit event
##     tower_s                       ship seconds of this team's bought ships (no wingman) within TOWER_R of a living
##                                   enemy turret on a lane site whose target is one of this team's minions at that look
##     tower_free_s                  the part of tower_s with no seen enemy ship or minion within TOWER_R of the ship
##     tower_free_t                  MATCH seconds in which at least one bought ship of the team counts in tower_free_s
##     tower_wide_s                  as tower_s, but within TOWER_WIDE_R of the turret
##     squad1_s, squad1_gone_s       first second with a living ship of a bought squadron; the second when that record
##                                   had no living ship, none aboard and no refit (-1 for never)
##     squad1_mid_s                  first second with a living ship of a bought squadron at the middle: its nearest lane
##                                   the middle, within SQUAD_MID_NEAR of its line and farther than HOME_R from the own
##                                   mothership's hull (-1 for never)
##   The leash_* numbers, of the bought squadrons only (the record's kind "squadron" or "ship") with a living ship, from one
## look to the next (a regular think lies between two looks); "the mark" is the arrived mark (engine["anchored"]):
##     leash_breaks                  how often the mark fell although there was an enemy: it stood at the look before and
##                                   is gone, with the same seen_order, seen_goal and mode; there was a target at the look
##                                   before; not blocked, now or then; no enemy turret has one of its ships as target, now
##                                   or then
##     leash_out_s                   squadron seconds with the mark and a target while the leading ship is more than
##                                   ANCHOR_FAR from its place
##     leash_first_s                 the match second of the first such look, -1 for never; also of a look at which the
##                                   mark stands that far with no target, when there was one at the look before (it died
##                                   between that look and the think)
##     leash_turret_falls            as leash_breaks, but an enemy turret has one of its ships as target, now or then
##     turret_on_bought_s            seconds in which a living enemy turret has a bought ship of this team (no wingman) as
##                                   its target, all turrets added
##     bought_dmg                    {"ship", "minion"}: what this team's bought ships (no wingman) did to enemy ships and
##                                   to enemy minions, in points; an ion hit on a unit without a shield is not counted.
##                                   null without the per-hit event
##   "At the middle" below: a pilot's ship whose nearest lane is the middle, within MID_NEAR of its line and farther
## than HOME_R from the own mothership's hull.
##     mid_look_s                    seconds of the match from MID_FROM to MID_TO that were looked at
##     mid_seat_s                    of these, the seconds with a ship of a pilot with the role "mid" at the middle
##     fifth_fly_s                   seconds from MID_FROM to MID_TO with a ship of the computer pilot of role "jungle"
##                                   (the switch aiw_fifth's measure; counted with every word)
##     fifth_lane_s                  of these, its brain in "lane", or in "jungle" while it helps a lane
##     fifth_hunt_s                  of these, its last think that hunted (JungleScaleFeature.ambush_t) under 0.5 s old
##     fifth_camps_10, _20           that pilot's monster kills (from its profile, with or without a ship) at the last
##                                   look up to MID_FROM and up to MID_TO; a match that ends before keeps its last value
##     turrets_lost_10, _20          own turrets destroyed on lane sites up to MID_FROM and up to MID_TO, by lane
##     fall_look_s                   seconds looked at within FALL_S after an own turret of the middle's lane sites was
##                                   destroyed (up to MID_TO) while another one still stood and the own mothership's
##                                   hull was at FALL_HULL or more; windows that overlap count once, and a later fall of
##                                   such a turret that opens none (none stands, the hull, after MID_TO) ends one
##     fall_pilot_s                  in those seconds, the ships of pilots with the role "mid" or "jungle" at the middle,
##                                   summed (ship seconds)
##   The stops at a repair bay and the way back to a fit ship, computer pilots only (the rule aiw_bay's measure; counted
## with every word). A STOP: the pilot's brain is in the state "retreat", its trip_bay is a bay and the ship is inside
## that bay's range. FIT: a hull at FIT of full or more.
##     bay_stops                     retreats with a stop that the word may hold (two stops in one retreat count once; the
##                                   last one decides what the next three and the bay_end_* say of it; one still open
##                                   counts as it stands)
##     bay_half                      of these, the ship left the range in the same retreat, in flight and not fit
##     bay_fit                       of these, the retreat ended in flight inside the range with a fit ship
##     bay_unfit                     of these, the retreat ended in flight inside the range with a ship that is not fit
##     bay_lost                      of these, the ship was lost inside the range
##     bay_hole_big_stops            retreats whose last stop the word may never hold (it began with a breach in its trip,
##                                   or is of a frigate or bigger; a hole got at the bay moves nothing): in none of the
##                                   counts above and in no bay_end_*
##     hurt_n, hurt_s                retreats that did not end with the ship's loss, and their seconds, summed: from the
##                                   first look in "retreat" to the first in flight in a state that is neither "retreat"
##                                   nor "home" (a new launch after docking included), fit or not; an unfinished one is
##                                   left out
##     hurt_lost                     retreats that ended with the ship's loss, while still in "retreat" or "home" (an
##                                   abandoned wreck is a loss)
##     bay_stay                      thinks at which the pilot flew to the bay only because the word "stay" kept the stop
##                                   (the brain's own count)
##     bay_end_calm, bay_end_drone,  of bay_stops, what ended the last stop, one a retreat at most: an enemy's hit; the
##     bay_end_time, bay_end_out     drone or the bay; the 20 seconds; out of its range (these four only of a stop that the
##                                   word has kept, so 0 without it)
##     bay_end_soft                  of bay_stops, a soft retreat (hull and shields together) ended in the stop, the hull
##                                   under FIT; with either word
##     bay_forced                    of bay_stops, the word had to end a stay of the retreat (calm, drone or out, at
##                                   its last stop or an earlier one), however the retreat went on
##     bay_forced_bad                of bay_half, bay_unfit and bay_lost, those whose last stop the word had to end
##     bay_forced_lost               of bay_forced_bad, those lost inside the range
##     bay_wait_s                   ship seconds in a stop at a bay that repairs while each of its living drones (at
##                                   least one) had another ship
##     shop_far_trips                trips home for gear that the word "far" of aiw_shop began (the brain's own counts,
##     shop_far_spent, shop_far_s    as the next three); the credits spent on gear at the docks that ended them; the
##                                   seconds from start to launch of those that reached it unbroken
##     shop_far_empty                of those trips, the ones that ended with nothing spent on gear
##     shop_far_missed               chances lost: a far trip held back between two camps (just launched, an enemy
##                                   near, a siege) until the next camp was chosen
##     wave_bells, wave_bell_s       times the bell of the rule aiw_fleetwave began to ring for this team and the seconds it
##                                   rang (the part's own WaveBell, one look a second, counted with every word)
##     wave_calls, wave_call_s       the Admiral's squadron takings at the wave and its squadron-seconds held (0 with the
##                                   word "off" and without an Admiral)
##     posts_fallen, post_first_fall_s   our defense posts destroyed, and the match second of the first (-1 for none)
##     post_hit_s                    seconds with a place of the rule aiw_postcall (a post or home turret just hit) on
##                                   any lane (the part's own look with PilotSenses.threatened_place, with every word)
##     post_calls, post_squads       the pilots' calls begun under that rule (the brain's own count) and the Admiral's
##                                   squadron takings (0 with the word "off")
##     post_squad_none               the Admiral's thinks with a threatened place, no squadron held and none in reach that
##                                   may be taken (0 with the word "off" and without an Admiral)
##     turret_ready_s                seconds with a turret the rule aiw_siegehelp's test names (AdmiralFleet.siege_turret on
##                                   the Admiral's goal lane) and 2 or more bought squadrons of ours within 4,000 of it (the
##                                   part's own look, read only, with every word; 0 without an Admiral)
##     turret_orders, turret_ends    the Admiral's squadron takings at a turret and its Moves back (0 with the word "off")
##     turret_squad_s                squadron-seconds under that rule's Attack (the part reads the standing orders)
##   The open-lane numbers, of this team (X) against the other side (E), by seconds (world.tick_count / 60). A second's state
## is taken at the first look in it; a lane of E is OPEN while no finished turret of E stands on its lane sites (one being
## built does not close it). A second without a look adds no seconds, and its hull goes by the state before.
##     open_lane_s                   seconds in which E has at least one open lane
##     open_building_s               of these: a turret of E is being built on an open lane
##     open_near_s                   of open_lane_s: OPEN_SHIPS or more of X's bought ships within OPEN_NEAR_R of E's
##                                   mothership (its middle)
##     open_quiet_s                  of open_near_s: E's mothership lost no hull (null without the per-hit event)
##     open_hull, closed_hull        hull E's mothership lost in the seconds of open_lane_s and in all other seconds, from
##                                   any announced hit, overkill included (null without the per-hit event)
##     rebuilt_all                   bought-back lane turrets of E
##     rebuilt_seen                  of these: while being built, at some look, a bought ship of X was within the turret's
##                                   own weapon reach (each turret once)
##
## WHO USES IT: tests/fun_probe.gd ("aiw" in FUN_JSON and the AIW_COST line) and tests/aiw_probe_check.gd.

## The part looks at the match (but for launches) every this many ticks.
const EVERY_TICKS := 15
## The seconds one look stands for.
const STEP_S := EVERY_TICKS / 60.0
## How near an enemy ship makes a hunt moment, by our ship's size class (Snub or Fighter size, then Corvette size).
const SEEK := [2600.0, 2000.0]
## Minions are counted round a place within exactly this.
const WEIGH_R := 900.0
## The weight at which a place is heavy.
const WEIGHT_LIMIT := 3
## What each minion type weighs (a type not named here weighs nothing).
const POINTS := {"fighter": 1, "corvette": 2}
## The distance ships are counted within: for "alone", "danger" and "more of us".
const CLOSE_R := 1500.0
## A moment joins a flicker up to this long.
const CALM_S := 5.0
## "Lost": up to this long after a moment's last look.
const LOST_S := 10.0
## "Lost after": up to this long after it.
const AFTER_S := 40.0
## The damage window after a moment's beginning.
const DMG_S := 30.0
## "More of us": own ships less enemy ships, at least.
const MORE_BY := 2
## The first minutes of the mothership's hurt.
const MS_S := 300.0
## "At home": within this of the own mothership's hull.
const HOME_R := 7000.0
## So many enemy minions at home make a wave.
const WAVE_MIN := 8
## The middle's numbers are taken from this match second ...
const MID_FROM := 600.0
## ... to this one.
const MID_TO := 1200.0
## "At the middle": within this of the middle lane's line.
const MID_NEAR := 2500.0
## The same for squad1_mid_s.
const SQUAD_MID_NEAR := 3000.0
## The seconds looked at after a turret of the middle fell.
const FALL_S := 120.0
## The own mothership's hull (a fraction) such a fall needs to be counted.
const FALL_HULL := 0.99
## The two kinds of moments.
const KINDS := ["hunt", "danger"]
## Damage to turrets before the first hit: one number for each kind of hitter.
const HITTERS := {"minion": 0.0, "pilot": 0.0, "wingman": 0.0, "bought": 0.0, "admiral": 0.0, "other": 0.0}
## tower_s: how far a bought ship looks, to a turret from its centre and to an enemy it could choose (the reach of a
## squadron's target choice in the stance "manoeuvre").
const TOWER_R := SquadronRules.MANOEUVRE_SCAN
## tower_wide_s: the wider ring round the turret (never under TOWER_R).
const TOWER_WIDE_R := 2500.0
## trips: a Move to a point farther than this from the squadron begins a journey, and one to a point farther than this from
## the journey's first point ends it as turned ...
const TRIP_FAR := 8000.0
## ... within this of the current point the squadron has arrived (and farther than this it is on its way) ...
const TRIP_AT := 2000.0
## ... and a turn this many seconds or less after the first order is a quick one.
const TRIP_QUICK_S := 10.0
## lane_*: half of a team's bought ships within this of a turret that falls are "there"; else they may come within CAME_S.
## A second fall on the same lane within FALL_GAP of a counted one is not counted.
const THERE_R := 8000.0
const CAME_S := 60.0  # how long the ships may take to come
const FALL_GAP := 60.0  # the gap between two counted falls of one lane
## rebuys: a lane turret that goes up after the first minute. Its finished seconds are counted up to STOOD_MOST, and from
## STOOD_LEAST on it "stood".
const REBUY_FROM := 60.0
const STOOD_MOST := 120.0  # the most finished seconds counted for one turret
const STOOD_LEAST := 60.0  # finished seconds from which it stood
## The hull (a fraction) a ship is fit with.
const FIT := 0.85
## The brain's own counts (PilotAI.hurt_count) that the part adds up, and their names here.
const BRAIN_KEYS := {"bay stay": "bay_stay", "shop_far_trips": "shop_far_trips", "shop_far_spent": "shop_far_spent",
	"shop_far_s": "shop_far_s", "shop_far_empty": "shop_far_empty", "shop_far_missed": "shop_far_missed", "post_calls": "post_calls"}
## The brain's counts of what ended a stop, and their names here: the last one of a retreat's last stop is counted.
const END_KEYS := {"bay end calm": "bay_end_calm", "bay end drone": "bay_end_drone", "bay end time": "bay_end_time",
	"bay end out": "bay_end_out", "bay end soft": "bay_end_soft"}
## The ends by which the word HAD to end a stay (bay_forced, bay_forced_bad): not its own 20 seconds, not a soft retreat.
const FORCED_ENDS := ["bay_end_calm", "bay_end_drone", "bay_end_out"]
## open_*: the lanes of a side.
const LANES := ["top", "mid", "bot"]
## open_near_s: so many bought ships ...
const OPEN_SHIPS := 4
## ... within this of the middle of the enemy mothership.
const OPEN_NEAR_R := 12500.0
## The killing-blow test shared with the kill book.
const KillsPart := preload("res://tests/lib/fun_probe_kills.gd")

## True when the per-hit event is on (fun_probe sets it); without it the hit numbers are null.
var hooked := false
## Microseconds the part has used (the AIW_COST line; not in FUN_JSON).
var spent_us := 0
## The tick of the next look.
var _next_tick := 0
## The tick of the next look of the two bells of the rule aiw_fleetwave.
var _bell_tick := 0
## The two teams' bells (made at the first look).
var _bells: Array = [null, null]
## One record of numbers for each team.
var _teams: Array = []
## Pilot's ship uid -> {"ship", "hunt": {"last", "more"}, "danger": {"last", "more"}} for the living ones.
var _ships := {}
## PilotProfile -> the uid of the last ship counted as a launch.
var _launched := {}
## Ship uid -> true for the deaths counted.
var _dead := {}
## Turret uid -> {"from", "by", "dmg"}: the enemy's hits on each turret that has taken one.
var _hits := {}
## PilotProfile -> {"last": damage_done at the last look, "open": [[kind, end of window], ...]}.
var _pilots := {}
## The living minions of each team, taken anew at each look.
var _minions: Array = [[], []]
## Bought squadron's record id -> what the last look saw of it (_look_leash).
var _marks := {}
## Weights already worked out in this look: ship uid and team -> weight.
var _weights := {}
## Squad id -> what the trips count holds of that bought squadron: "tick" of the last Move seen, "ships" living at the last
## look, "open" (a journey is under way) with its "first" and "cur" point and its start "t0".
var _trips := {}
## The World of the last look (results() reads the Admirals' counters from it).
var _world: World
## Turret uid -> true for each lane turret seen so far (those of the first look were not bought back).
var _known := {}
var _listed := false  # true after the first look at the turrets
## Turret uid -> the finished seconds of one that went up after the first minute.
var _bought_back := {}
## "team lane" -> the match second of the last counted fall there.
var _fall_counted := {}
## Counted falls with the fleet elsewhere, waiting for it: {"team", "lane", "place", "t0"}.
var _waiting: Array = []
## PilotProfile -> the retreat it is in: {"team", "uid", "stop": it had one, "at": the middle of its last bay, "in": the
## ship was inside that range at the last look, "end": "", "half", "fit", "unfit" or "lost", "ended": "" or what ended its last
## stop (a name of END_KEYS), "forced": a stay of it had to be ended (FORCED_ENDS), also before its last stop, "own":
## that stop began with a breach in its trip or is of a frigate or bigger; "on": the trip of that stop stood at the last
## look, "bay" and "holed": its bay and trip_holed then}.
var _retreats := {}
## PilotProfile -> {"team", "t0"} of a retreat that is still on: its pilot has been in "retreat" or "home" since.
var _hurts := {}
## Brain instance id -> {key of BRAIN_KEYS or END_KEYS: the brain's count at the last look}.
var _counted := {}
## The running second of the open-lane numbers: "n" its number (world.tick_count / 60), "looked" whether a look has fallen
## in it, "state" each team's _open_state() of the last second looked at, "hull" what each team's mothership lost in it.
var _second := {"n": -1, "looked": false, "state": [{}, {}], "hull": [0.0, 0.0]}
## True once the first tick has looked whether to print the turret sites (_say_sites()).
var _sites_said := false
## Turret uid -> true for each bought-back turret an enemy bought ship was in reach of while it was built.
var _reached := {}


## Start both teams' numbers at nothing.
func _init() -> void:
	for t in 2:
		var row := {"launches": 0, "lost": 0, "lost_minion": 0, "lost_first_20": 0, "lost_first_30": 0, "lost_alone": 0,
			"lost_ms": 0, "crew_lost": 0, "crew_lost_ms": 0, "ms_dmg": 0.0, "dmg_ships": 0.0, "ms_hit_s": -1.0,
			"hull_max": 0.0, "ms_5min": 0.0, "ms_all": 0.0, "wave_n": 0, "wave_ships": 0,
			"turrets": {"top": 0, "mid": 0, "bot": 0}, "squad": -1, "squad1_s": -1.0, "squad1_gone_s": -1.0, "squad1_mid_s": -1.0,
			"mid_look": 0, "mid_seat": 0, "fifth_fly": 0, "fifth_lane": 0, "fifth_hunt": 0, "fifth_camps_10": 0, "fifth_camps_20": 0, "lost_10":{"top": 0, "mid": 0, "bot": 0}, "lost_20": {"top": 0, "mid": 0, "bot": 0},
			"fall_until": -1.0, "fall_look": 0, "fall_pilot": 0, "falls": [], "turret_dmg": HITTERS.duplicate(), "tower": 0, "tower_free": 0, "tower_free_t": 0, "tower_wide": 0,
			"bought_lost": 0, "leash_breaks": 0, "leash_turret_falls": 0,"leash_out": 0, "leash_first": -1.0, "on_bought": 0,
			"bought_dmg": {"ship": 0.0, "minion": 0.0},
			"trips": 0, "trips_there": 0, "trips_turned": 0, "trips_turned_s": 0.0, "trips_turned_10": 0, "squads": 0, "squads_way": 0,
			"lane_falls": {"top": 0, "mid": 0, "bot": 0}, "lane_there": {"top": 0, "mid": 0, "bot": 0},
			"lane_came": {"top": 0, "mid": 0, "bot": 0}, "lane_came_s": 0.0, "rebuys": {"top": 0, "mid": 0, "bot": 0},
			"rebuy_cost": {"top": 0, "mid": 0, "bot": 0}, "rebuy_fin_s": {"top": 0.0, "mid": 0.0, "bot": 0.0},
			"rebuys_stood": {"top": 0, "mid": 0, "bot": 0},
			"bay_stops": 0, "bay_half": 0, "bay_fit": 0, "bay_unfit": 0, "bay_lost": 0, "bay_hole_big_stops": 0, "hurt_n": 0, "hurt_s": 0.0,
			"hurt_lost": 0, "bay_stay": 0, "bay_end_calm": 0, "bay_end_drone": 0, "bay_end_time": 0, "bay_end_out": 0,
			"bay_end_soft": 0, "bay_forced": 0, "bay_forced_bad": 0, "bay_forced_lost": 0, "bay_wait": 0,
			"wave_bells": 0, "wave_bell_s": 0, "posts_fallen": 0, "post_first_fall_s": -1.0, "post_hit_s": 0,
			"turret_ready_s": 0, "turret_squad_s": 0,
			"open_lane_s": 0, "open_building_s": 0, "open_near_s": 0, "open_quiet_s": 0, "open_hull": 0.0, "closed_hull": 0.0,
			"rebuilt_seen": 0}
		for key: String in BRAIN_KEYS:
			row[BRAIN_KEYS[key]] = 0
		for kind: String in KINDS:
			row[kind] = {"n": 0, "s": 0.0, "lost": 0, "lost_after": 0, "dmg30": 0.0, "more": 0, "more_lost": 0}
		_teams.append(row)


## Called every tick: count the launches, and look at the match when it is time.
func tick(world: World) -> void:
	var from := Time.get_ticks_usec()
	if not _sites_said:
		_sites_said = true
		_say_sites(world)
	for p: PilotProfile in world.profiles:
		var held: Variant = p.ship
		if held != null and is_instance_valid(held) and p.is_ai_pilot() and p.team <= 1 and _sound(held as Ship):
			_record(held as Ship)
	if world.tick_count >= _next_tick:
		_next_tick = world.tick_count + EVERY_TICKS
		_look(world)
	if world.tick_count >= _bell_tick:
		_bell_tick = world.tick_count + 60
		_look_waves(world)
	spent_us += Time.get_ticks_usec() - from


## Once, at the start: with a --tune number for a turret's site or for one bought back, print each standing lane turret as
## "node:full hull xrate" in one line "AIW_SITES", so that a match says what it was played with.
func _say_sites(world: World) -> void:
	if not Game.tune_pairs.keys().any(func(k: String) -> bool: return k.begins_with("turret_rate_") or (k.begins_with("turret_hull_") and k != "turret_hull")):
		return
	var out: Array = []
	for t: Turret in world.turrets:
		if t.alive and t.node != null and MapLayout.is_lane_site_kind(t.node.node_kind):
			out.append("%s:%d x%.2f" % [t.node.node_id, roundi(t.hull_max), float(t.get("fire_mult"))])
	print("AIW_SITES %d %s" % [out.size(), ", ".join(out)])


## A unit died (`u`; `d` the killing blow): count a pilot's ship, once.
func on_unit_killed(world: World, u: Unit, d: DamageInfo) -> void:
	var from := Time.get_ticks_usec()
	if u.kind == Unit.K_SHIP and _is_pilots(u as Ship) and not (u as Ship).escape_craft and not _dead.has(u.uid):
		_count_loss(world, u as Ship, d)
	elif u.kind == Unit.K_SHIP and _is_crews(u as Ship) and not _dead.has(u.uid):
		_dead[u.uid] = true
		_teams[u.team]["crew_lost"] += 1
		_teams[u.team]["crew_lost_ms"] += int(_by_mothership(d))
		var rec := world.squads.get((u as Ship).profile.squad_id) as Squad
		_teams[u.team]["bought_lost"] += int(rec != null and (rec.kind == "squadron" or rec.kind == "ship"))
	elif u.kind == Unit.K_POST and u.team <= 1:
		_teams[u.team]["posts_fallen"] += 1
		if float(_teams[u.team]["post_first_fall_s"]) < 0.0:
			_teams[u.team]["post_first_fall_s"] = snappedf(world.time, 0.1)
	spent_us += Time.get_ticks_usec() - from


## A turret was destroyed: count it to its owner when it stood on a lane site.
func on_turret_destroyed(t: Node) -> void:
	var tu := t as Turret
	if tu == null or tu.team > 1 or tu.node == null or not MapLayout.is_lane_site_kind(tu.node.node_kind):
		return
	var row: Dictionary = _teams[tu.team]
	var by_lane: Dictionary = row["turrets"]
	if not by_lane.has(tu.node.lane):
		return
	by_lane[tu.node.lane] += 1
	# (The second of the destruction itself: the world's clock has moved past the part's last look.)
	var now: float = tu.world.time
	_count_fall(tu, now)
	var hit: Dictionary = _hits.get(tu.uid, {"from": -1.0, "by": "", "dmg": HITTERS.duplicate()})
	_hits.erase(tu.uid)
	row["falls"].append({"s": snappedf(now, 0.1), "from": snappedf(float(hit["from"]), 0.1), "lane": tu.node.lane, "site": tu.node.node_kind, "twin": tu.slot, "by": hit["by"], "dmg": _whole(hit["dmg"])})
	if now <= MID_FROM:
		row["lost_10"][tu.node.lane] += 1
	# (The window ends as the hold does: a finished turret of the middle that falls opens it anew when a new hold could
	# begin, and closes it when none could.)
	if tu.node.lane == "mid" and tu.is_built():
		row["fall_until"] = now + FALL_S if now <= MID_TO and _fall_counts(tu) else now
	if now > MID_TO:
		return
	row["lost_20"][tu.node.lane] += 1


## Does the fall of turret `gone` of the middle open a window: another finished turret of its team still stands on the
## middle's lane sites, and the team's mothership is whole enough?
func _fall_counts(gone: Turret) -> bool:
	var home := gone.world.mothership(gone.team)
	if home == null or not home.alive or home.hull_frac() < FALL_HULL:
		return false
	for t: Turret in gone.world.turrets:
		if t != gone and t.team == gone.team and t.alive and t.is_built() and t.node != null and t.node.lane == "mid" and MapLayout.is_lane_site_kind(t.node.node_kind):
			return true
	return false


## One hit (Events.damage_applied): pilots' damage to enemy ships, and the motherships' hull.
func on_damage(world: World, target: Node, info: RefCounted, amount: float, hull_dmg: float) -> void:
	var from := Time.get_ticks_usec()
	var u := target as Unit
	var d := info as DamageInfo
	if u != null and d != null and (u.kind == Unit.K_SHIP or u.kind == Unit.K_MINION) and u.team <= 1 and d.source_team == 1 - u.team and not (d.kind == Rules.W_ION and (u.shields == null or u.shields.max_total <= 0.0)):
		var shot := d.source_profile as PilotProfile
		if shot != null and shot.is_crew and shot.slot < Crew.WING_SLOT_FIRST:
			_teams[d.source_team]["bought_dmg"]["ship" if u.kind == Unit.K_SHIP else "minion"] += amount
	if u != null and u.kind == Unit.K_MOTHERSHIP and u.team <= 1:
		_book_hull(world, u.team, hull_dmg)
	if u != null and d != null and u.kind == Unit.K_SHIP:
		var by := d.source_profile as PilotProfile
		if by != null and by.is_ai_pilot() and by.team <= 1 and by.team != u.team:
			_teams[by.team]["dmg_ships"] += amount
	elif u != null and u.kind == Unit.K_MOTHERSHIP and hull_dmg > 0.0 and u.team <= 1:
		if d != null and d.source_profile != null and d.source_team == 1 - u.team:
			_teams[1 - u.team]["ms_dmg"] += hull_dmg
		var row: Dictionary = _teams[u.team]
		if float(row["ms_hit_s"]) < 0.0:
			row["ms_hit_s"] = world.time
			row["hull_max"] = (u as Mothership).hull_max
		if d != null and d.source_profile == null and d.source_is_minion:
			row["ms_all"] += hull_dmg
			if world.time - float(row["ms_hit_s"]) <= MS_S:
				row["ms_5min"] += hull_dmg
	elif u != null and d != null and u.kind == Unit.K_TURRET and u.team <= 1 and d.source_team == 1 - u.team and not (d.kind == Rules.W_ION and u.shields == null):
		var hit: Dictionary = _hits.get_or_add(u.uid, {"from": world.time, "by": "", "dmg": HITTERS.duplicate()})
		hit["by"] = _hitter(d)
		hit["dmg"][hit["by"]] += amount
		var node := (u as Turret).node
		if node != null and MapLayout.is_lane_site_kind(node.node_kind) and _teams[d.source_team]["turrets"].has(node.lane):
			_teams[d.source_team]["turret_dmg"][hit["by"]] += amount
	spent_us += Time.get_ticks_usec() - from


## The kind of the one who dealt hit `d` (HITTERS): a crew's ship is a wingman's from its seat on, else a bought one.
func _hitter(d: DamageInfo) -> String:
	var p := d.source_profile as PilotProfile
	if p == null:
		return "minion" if d.source_is_minion else "other"
	if Squads.is_crew(p):
		return "wingman" if p.slot >= Crew.WING_SLOT_FIRST else "bought"
	return "admiral" if p.role == "admiral" else "pilot"


## `by_kind`'s numbers (HITTERS) as whole ones.
func _whole(by_kind: Dictionary) -> Dictionary:
	var out := {}
	for kind: String in HITTERS:
		out[kind] = roundi(by_kind[kind])
	return out


## The numbers, [team 0, team 1].
func results() -> Array:
	var out: Array = []
	for t in 2:
		var row: Dictionary = _teams[t]
		var full := maxf(1.0, float(row["hull_max"]))
		var wave := int(row["wave_n"])
		var r := {}
		for key: String in ["launches", "lost", "lost_minion", "lost_first_20", "lost_first_30", "lost_alone", "lost_ms", "crew_lost", "crew_lost_ms", "bought_lost"]:
			r[key] = int(row[key])
		for kind: String in KINDS:
			var k: Dictionary = (row[kind] as Dictionary).duplicate()
			k["s"] = snappedf(float(k["s"]), 0.1)
			k["dmg30"] = snappedf(float(k["dmg30"]), 0.1)
			r[kind] = k
		r["dmg_ships"] = snappedf(float(row["dmg_ships"]), 0.1) if hooked else null
		r["ms_dmg"] = snappedf(float(row["ms_dmg"]), 0.1) if hooked else null
		r["ms_hit_s"] = snappedf(float(row["ms_hit_s"]), 0.1)
		r["ms_minion_5min"] = snappedf(100.0 * float(row["ms_5min"]) / full, 0.1) if hooked else null
		r["ms_minion"] = snappedf(100.0 * float(row["ms_all"]) / full, 0.1) if hooked else null
		r["wave_home_s"] = snappedf(float(wave) * STEP_S, 0.1)
		r["wave_home_ships"] = snappedf(float(row["wave_ships"]) / float(wave), 0.01) if wave > 0 else -1.0
		r["turrets_lost"] = (row["turrets"] as Dictionary).duplicate()
		r["squad1_s"] = snappedf(float(row["squad1_s"]), 0.1)
		r["squad1_gone_s"] = snappedf(float(row["squad1_gone_s"]), 0.1)
		r["squad1_mid_s"] = snappedf(float(row["squad1_mid_s"]), 0.1)
		r["mid_look_s"] = snappedf(float(row["mid_look"]) * STEP_S, 0.1)
		r["mid_seat_s"] = snappedf(float(row["mid_seat"]) * STEP_S, 0.1)
		for key: String in ["fifth_fly", "fifth_lane", "fifth_hunt"]:
			r[key + "_s"] = snappedf(float(row[key]) * STEP_S, 0.1)
		r["fifth_camps_10"] = int(row["fifth_camps_10"])
		r["fifth_camps_20"] = int(row["fifth_camps_20"])
		r["turrets_lost_10"] = (row["lost_10"] as Dictionary).duplicate()
		r["turrets_lost_20"] = (row["lost_20"] as Dictionary).duplicate()
		r["fall_look_s"] = snappedf(float(row["fall_look"]) * STEP_S, 0.1)
		r["fall_pilot_s"] = snappedf(float(row["fall_pilot"]) * STEP_S, 0.1)
		r["turret_falls"] = (row["falls"] as Array).duplicate(true) if hooked else null
		r["turret_dmg"] = _whole(row["turret_dmg"]) if hooked else null
		r["tower_s"] = snappedf(float(row["tower"]) * STEP_S, 0.1)
		r["tower_free_s"] = snappedf(float(row["tower_free"]) * STEP_S, 0.1)
		r["tower_free_t"] = snappedf(float(row["tower_free_t"]) * STEP_S, 0.1)
		r["tower_wide_s"] = snappedf(float(row["tower_wide"]) * STEP_S, 0.1)
		r["leash_breaks"] = int(row["leash_breaks"])
		r["leash_out_s"] = snappedf(float(row["leash_out"]) * STEP_S, 0.1)
		r["leash_first_s"] = snappedf(float(row["leash_first"]), 0.1)
		r["turret_on_bought_s"] = snappedf(float(row["on_bought"]) * STEP_S, 0.1)
		var dmg: Dictionary = row["bought_dmg"]
		r["bought_dmg"] = {"ship": float(roundi(dmg["ship"])), "minion": float(roundi(dmg["minion"]))} if hooked else null
		r["leash_turret_falls"] = int(row["leash_turret_falls"])
		for key: String in ["trips", "trips_there", "trips_turned"]:
			r[key] = int(row[key])
		r["trips_turned_s"] = snappedf(float(row["trips_turned_s"]), 0.1)
		r["trips_turned_10"] = int(row["trips_turned_10"])
		r["squads_s"] = snappedf(float(row["squads"]) * STEP_S, 0.1)
		r["squads_way_s"] = snappedf(float(row["squads_way"]) * STEP_S, 0.1)
		r.merge(_fleet_counts(t))
		r.merge(_lane_counts(t))
		r.merge(_open_counts(t))
		r.merge(_bay_counts(t))
		for key: String in ["shop_far_trips", "shop_far_spent", "shop_far_s", "shop_far_empty", "shop_far_missed"]:
			r[key] = int(row[key])
		r.merge(_wave_counts(t))
		r.merge(_post_counts(t))
		r.merge(_turret_counts(t))
		out.append(r)
	return out


## The rule aiw_fleetwave: the bell's starts and seconds (the part's own look, with every word) and the Admiral's takings
## and squadron-seconds held (0 without an Admiral). With the word "home" the Admiral's own bell starts and the calls
## refused at each gate are printed beside them in one line "AIW_WAVE".
func _wave_counts(t: int) -> Dictionary:
	var row: Dictionary = _teams[t]
	var react: AdmiralReactions = null
	if _world != null and _world.admiral_ai[t] != null:
		react = (_world.admiral_ai[t] as AdmiralAI).react
	var counts: Dictionary = {} if react == null else react.counters
	if react != null and Game.variant_for(t, "aiw_fleetwave") == "home":
		var gates := PackedStringArray()
		for key: String in counts:
			if key.begins_with("wave_gate_"):
				gates.append("%s=%d" % [key.trim_prefix("wave_gate_"), counts[key]])
		gates.sort()
		print("AIW_WAVE team=%d admiral_bells=%d takings=%d held_s=%.1f gates=%s" % [t, int(counts.get("wave_bells_own", 0)), int(counts.get("wave_calls", 0)), float(counts.get("wave_call_s", 0.0)), ",".join(gates)])
	return {"wave_bells": int(row["wave_bells"]), "wave_bell_s": int(row["wave_bell_s"]),
		"wave_calls": int(counts.get("wave_calls", 0)), "wave_call_s": float(counts.get("wave_call_s", 0.0))}


## The posts lost, the seconds under the rule aiw_postcall's test (both with every word), the pilots' calls and the
## Admiral's takings and empty-handed thinks (0 without an Admiral).
func _post_counts(t: int) -> Dictionary:
	var row: Dictionary = _teams[t]
	var react: AdmiralReactions = null
	if _world != null and _world.admiral_ai[t] != null:
		react = (_world.admiral_ai[t] as AdmiralAI).react
	var counts: Dictionary = {} if react == null else react.counters
	return {"posts_fallen": int(row["posts_fallen"]), "post_first_fall_s": float(row["post_first_fall_s"]), "post_hit_s": int(row["post_hit_s"]),
		"post_calls": int(row["post_calls"]), "post_squads": int(counts.get("post_squads", 0)), "post_squad_none": int(counts.get("post_squad_none", 0))}


## The rule aiw_siegehelp: the seconds its test held and the squadron-seconds on its Attack (both the part's own looks),
## and the Admiral's squadron takings and Moves back (0 without an Admiral).
func _turret_counts(t: int) -> Dictionary:
	var row: Dictionary = _teams[t]
	var fleet: AdmiralFleet = null
	if _world != null and _world.admiral_ai[t] != null:
		fleet = (_world.admiral_ai[t] as AdmiralAI).fleet
	var counts: Dictionary = {} if fleet == null else fleet.counters
	return {"turret_ready_s": int(row["turret_ready_s"]), "turret_orders": int(counts.get("turret_orders", 0)),
		"turret_squad_s": int(row["turret_squad_s"]), "turret_ends": int(counts.get("turret_ends", 0))}


## One look, a second apart and read only, at team `t`'s bought squadrons: those at work on a turret, and whether the rule
## aiw_siegehelp's test holds with 2 or more of them near its turret.
func _look_turret(world: World, t: int) -> void:
	var ai := world.admiral_ai[t] as AdmiralAI
	var tu: Turret = null
	if ai != null and ai.fleet != null:
		tu = AdmiralFleet.siege_turret(world, t, ai.view, ai.fleet.influence.goal)
	var near := 0
	for rec: Squad in world.squads.values():
		if rec.team != t or not SquadOrders.is_bought(rec):
			continue
		var sum := Vector2.ZERO
		var n := 0
		for uid: int in rec.member_uids:
			var s: Variant = world.by_uid.get(uid)
			if s != null and is_instance_valid(s) and s is Ship and (s as Ship).alive:
				sum += (s as Ship).global_position
				n += 1
		if n == 0:
			continue
		if AdmiralFleet.turret_job(world, rec) != null:
			_teams[t]["turret_squad_s"] += 1
		if tu != null and (sum / float(n)).distance_to(tu.global_position) <= ai.fleet.prof.f("fleet_together_dist"):
			near += 1
	if near >= 2:
		_teams[t]["turret_ready_s"] += 1


## One look of each team's own bell (read only), a second apart, and of its posts and home turrets.
func _look_waves(world: World) -> void:
	for t in 2:
		_look_turret(world, t)
		if MapLayout.LANE_ORDER.any(func(lane: String) -> bool: return PilotSenses.threatened_place(world, t, lane) != null):
			_teams[t]["post_hit_s"] += 1
		if _bells[t] == null:
			_bells[t] = WaveBell.new(world.teams[t])
		var bell: WaveBell = _bells[t]
		var rang := bell.ringing
		bell.look(world.teams[t])
		if bell.ringing:
			_teams[t]["wave_bell_s"] += 1
			if not rang:
				_teams[t]["wave_bells"] += 1


## True for the ship of a computer pilot.
func _is_pilots(s: Ship) -> bool:
	return s.profile != null and s.profile.is_ai_pilot() and s.team <= 1


## True for a bought ship or a wingman of one of the two teams.
func _is_crews(s: Ship) -> bool:
	return s.profile != null and s.profile.is_crew and s.team <= 1


## True when the blow `d` was a mothership's gun.
func _by_mothership(d: DamageInfo) -> bool:
	return d.source != null and is_instance_valid(d.source) and (d.source as Unit).kind == Unit.K_MOTHERSHIP


## True for a ship that is looked at: alive, not an abandoned wreck, not an escape craft, of one of the two teams.
func _sound(s: Ship) -> bool:
	return s.alive and s.wreck == null and not s.escape_craft and s.team <= 1


## The record of pilot's ship `s`, made (and its launch counted) when its uid is new on the profile.
func _record(s: Ship) -> Dictionary:
	if int(_launched.get(s.profile, -1)) != s.uid:
		_launched[s.profile] = s.uid
		_teams[s.team]["launches"] += 1
	if not _ships.has(s.uid):
		_ships[s.uid] = {"ship": s, "hunt": {"last": -1.0, "more": false}, "danger": {"last": -1.0, "more": false}}
	return _ships[s.uid]


## Count the death of pilot's ship `s`.
func _count_loss(world: World, s: Ship, d: DamageInfo) -> void:
	_dead[s.uid] = true
	var row: Dictionary = _teams[s.team]
	row["lost"] += 1
	# (An abandoned wreck was a loss to its pilot when they left it; it counts here once more only while its retreat is
	# still noted.)
	if s.wreck == null or int((_retreats.get(s.profile, {}) as Dictionary).get("uid", -1)) == s.uid:
		_ship_lost(world, s.profile, s.global_position)
	if s.wreck != null:
		_ships.erase(s.uid)
		return
	var rec := _record(s)
	var now := world.time
	if d.source_is_minion and d.kind != Rules.W_COLLISION and KillsPart.pilot_of(d) == null:
		row["lost_minion"] += 1
	row["lost_ms"] += int(_by_mothership(d))
	if now - s.launched_at <= 20.0:
		row["lost_first_20"] += 1
	if now - s.launched_at <= 30.0:
		row["lost_first_30"] += 1
	var alone := true
	for o: Ship in world.ships:
		if o != s and o != null and is_instance_valid(o) and _sound(o) and o.team == s.team \
				and s.global_position.distance_squared_to(o.global_position) <= CLOSE_R * CLOSE_R:
			alone = false
			break
	if alone:
		row["lost_alone"] += 1
	for kind: String in KINDS:
		var m: Dictionary = rec[kind]
		if float(m["last"]) < 0.0:
			continue
		var since := now - float(m["last"])
		if since <= LOST_S:
			row[kind]["lost"] += 1
			if m["more"]:
				row[kind]["more_lost"] += 1
		elif since <= AFTER_S:
			row[kind]["lost_after"] += 1
	_ships.erase(s.uid)


## One look at the match.
func _look(world: World) -> void:
	var now := world.time
	var ships: Array[Ship] = []
	var crews := {}
	for s: Ship in world.ships:
		if s == null or not is_instance_valid(s) or not _sound(s):
			continue
		ships.append(s)
		if s.profile != null and s.profile.is_crew:
			crews[s.profile.squad_id] = int(crews.get(s.profile.squad_id, 0)) + 1
	_minions = [[], []]
	for m: Minion in world.minions:
		if m != null and is_instance_valid(m) and m.alive and m.kind == Unit.K_MINION and m.team <= 1:
			_minions[m.team].append(m)
	_look_damage(world, now)
	for uid: int in _ships.keys():
		var held: Variant = _ships[uid]["ship"]
		if not is_instance_valid(held) or not _sound(held as Ship):
			_ships.erase(uid)
	_weights.clear()
	for s: Ship in ships:
		if _is_pilots(s):
			_look_ship(world, s, ships, now)
	_look_home(world, ships)
	_look_middle(world, ships, now)
	_look_fifth(world, ships, now)
	_look_squads(world, crews, now)
	_look_squad_mid(world, ships, now)
	_look_towers(world, ships)
	_look_leash(world, now)
	_look_trips(world, ships, now)
	_look_lanes(world, now)
	_look_bays(world, now)
	_look_open(world)


## Each computer pilot: the brain's counts, the retreat it is in with its stop at a bay, and the fit ship after it.
func _look_bays(world: World, now: float) -> void:
	for p: PilotProfile in world.profiles:
		if not p.is_ai_pilot() or p.team > 1:
			continue
		var brain := world.pilot_ai.get(p) as PilotAI
		if brain == null:
			continue
		_add_brain_counts(brain, p.team)
		var r: Dictionary = _retreats.get(p, {})
		_read_end(brain, r)
		var s: Ship = null
		var held: Variant = p.ship
		if held != null and is_instance_valid(held):
			s = held
		if s != null and (s.escape_craft or s.wreck != null):
			_ship_lost(world, p, s.global_position)
			continue
		if s != null and not s.alive:
			s = null
		var retreating := s != null and brain.state == "retreat"
		if not r.is_empty() and (not retreating or s.uid != int(r["uid"])):
			# The retreat is over (or its ship is in a hangar).
			if s != null and s.uid == int(r["uid"]) and _in_bay(s.global_position, r):
				r["end"] = "fit" if s.hull_frac() >= FIT else "unfit"
			_close_retreat(p)
			r = {}
		if retreating:
			if r.is_empty():
				r = {"team": p.team, "uid": s.uid, "stop": false, "at": Vector2.ZERO, "in": false, "end": "", "ended": "",
					"forced": false, "own": false, "on": false, "bay": null, "holed": false}
				_retreats[p] = r
				if not _hurts.has(p):
					_hurts[p] = {"team": p.team, "t0": now}
			_look_stop(brain, s, r)
		elif s != null and brain.state != "home" and _hurts.has(p):
			_end_hurt(p, now)


## The retreat of pilot `p` is over and its ship not lost: what comes later is no part of it.
func _end_hurt(p: PilotProfile, now: float) -> void:
	var row: Dictionary = _teams[_hurts[p]["team"]]
	row["hurt_n"] += 1
	row["hurt_s"] += now - float(_hurts[p]["t0"])
	_hurts.erase(p)


## Note in retreat `r` (empty: none) what `brain` has counted since the last look as the end of a stop (END_KEYS).
func _read_end(brain: PilotAI, r: Dictionary) -> void:
	var seen: Dictionary = _counted.get_or_add(brain.get_instance_id(), {})
	for key: String in END_KEYS:
		var n := int(brain.hurt_count.get(key, 0))
		if n > int(seen.get(key, 0)) and not r.is_empty():
			r["ended"] = END_KEYS[key]
			if END_KEYS[key] in FORCED_ENDS:
				r["forced"] = true
		seen[key] = n


## Add what the brain's counts (BRAIN_KEYS) grew by since the last look to team `team`.
func _add_brain_counts(brain: PilotAI, team: int) -> void:
	var seen: Dictionary = _counted.get_or_add(brain.get_instance_id(), {})
	for key: String in BRAIN_KEYS:
		var n := int(brain.hurt_count.get(key, 0))
		if n > int(seen.get(key, 0)):
			_teams[team][BRAIN_KEYS[key]] += n - int(seen.get(key, 0))
			seen[key] = n


## One look at the retreat `r` of ship `s`: its stop at a bay, the wait for a drone, and leaving the range unfit.
func _look_stop(brain: PilotAI, s: Ship, r: Dictionary) -> void:
	var reach := float(Structures.REPAIR_BAY["range"])
	if not is_instance_valid(brain.trip_bay):
		r["on"] = false
	if is_instance_valid(brain.trip_bay) and s.global_position.distance_to(brain.trip_bay.global_position) <= reach:
		var bay := brain.trip_bay
		# A stop begins at the first look in range of a trip (a sealed trip can end and the next begin between two looks).
		if not r["on"] or not is_same(r["bay"], bay) or (r["holed"] and not brain.trip_holed):
			r["own"] = brain.trip_holed or s.size_class >= Rules.SIZE_LARGE
			r["ended"] = ""
			r["on"] = true
			r["bay"] = bay
		r["holed"] = brain.trip_holed
		r["stop"] = true
		r["at"] = bay.global_position
		r["in"] = true
		r["end"] = ""
		if bay.can_repair() and _drones_taken(bay, s):
			_teams[s.team]["bay_wait"] += 1
	elif r["stop"]:
		var inside := _in_bay(s.global_position, r)
		if r["in"] and not inside and s.hull_frac() < FIT:
			r["end"] = "half"
		r["in"] = inside


## Has each living drone of `bay` (at least one) another ship than `s`?
func _drones_taken(bay: RepairBay, s: Ship) -> bool:
	var living := 0
	for d: Variant in bay.drones:
		if not is_instance_valid(d) or not d.alive:
			continue
		living += 1
		var patient: Variant = d.target
		if patient == null or not is_instance_valid(patient) or patient == s or not patient.alive:
			return false
	return living > 0


## Is `at` inside the range of the last bay of retreat `r`?
func _in_bay(at: Vector2, r: Dictionary) -> bool:
	return r["stop"] and at.distance_to(r["at"]) <= float(Structures.REPAIR_BAY["range"])


## Count the retreat of pilot `p` to the stops and forget it.
func _close_retreat(p: PilotProfile) -> void:
	var r: Dictionary = _retreats[p]
	if r["stop"]:
		_count_stop(_teams[r["team"]], r)
	_retreats.erase(p)


## Add the stop of retreat `r` to the numbers `row`. A stop the word may never hold (a sealed hole, a frigate or bigger)
## counts by itself and nowhere else.
func _count_stop(row: Dictionary, r: Dictionary) -> void:
	if r["own"]:
		row["bay_hole_big_stops"] += 1
		return
	row["bay_stops"] += 1
	if r["end"] != "":
		row["bay_" + str(r["end"])] += 1
	if r["ended"] != "":
		row[r["ended"]] += 1
	if r["forced"]:
		row["bay_forced"] += 1
	# (Bad: not fit, whether it left or the retreat ended there, or lost there, after a stop the word had to end.)
	if r["end"] in ["half", "lost", "unfit"] and r["ended"] in FORCED_ENDS:
		row["bay_forced_bad"] += 1
		if r["end"] == "lost":
			row["bay_forced_lost"] += 1


## The ship of pilot `p` is lost at `at`. It is a loss of the retreat only while the pilot is still in "retreat" or "home".
func _ship_lost(world: World, p: PilotProfile, at: Vector2) -> void:
	var brain := world.pilot_ai.get(p) as PilotAI
	var still := brain == null or brain.state == "retreat" or brain.state == "home"
	if _retreats.has(p):
		if brain != null:
			_read_end(brain, _retreats[p])
		if still and _in_bay(at, _retreats[p]):
			_retreats[p]["end"] = "lost"
		_close_retreat(p)
	if _hurts.has(p):
		if still:
			_teams[_hurts[p]["team"]]["hurt_lost"] += 1
			_hurts.erase(p)
		else:
			_end_hurt(p, world.time)


## The numbers of the stops at a bay of team `t`; a retreat still open counts its stop as it stands.
func _bay_counts(t: int) -> Dictionary:
	var row: Dictionary = _teams[t]
	var out := {}
	for key: String in ["bay_stops", "bay_half", "bay_fit", "bay_lost", "bay_hole_big_stops", "hurt_n", "hurt_s",
			"hurt_lost", "bay_stay", "bay_end_calm", "bay_end_drone", "bay_end_time", "bay_end_out", "bay_end_soft",
			"bay_forced", "bay_forced_bad", "bay_forced_lost", "bay_unfit"]:
		out[key] = row[key]
	out["hurt_s"] = snappedf(float(row["hurt_s"]), 0.1)
	for r: Dictionary in _retreats.values():
		if int(r["team"]) == t and r["stop"]:
			_count_stop(out, r)
	out["bay_wait_s"] = snappedf(float(row["bay_wait"]) * STEP_S, 0.1)
	return out


## Begin the second `world` stands in, when it is not the running one: the running one is booked first.
func _roll(world: World) -> void:
	var n := world.tick_count / 60
	if n == int(_second["n"]):
		return
	for t in 2:
		_book(_teams[t], t)
	_second["n"] = n
	_second["looked"] = false
	_second["hull"] = [0.0, 0.0]


## Add the running second to team `t`'s open-lane numbers in `row`: its hull by the state, its seconds when a look fell
## in it.
func _book(row: Dictionary, t: int) -> void:
	var state: Dictionary = _second["state"][t]
	var open: bool = state.get("open", false)
	var lost: float = _second["hull"][1 - t]
	row["open_hull" if open else "closed_hull"] += lost
	if not open or not _second["looked"]:
		return
	row["open_lane_s"] += 1
	row["open_building_s"] += int(state["building"])
	row["open_near_s"] += int(state["near"])
	row["open_quiet_s"] += int(state["near"] and lost <= 0.0)


## One announced hit took `hull` hull points from the mothership of `team`.
func _book_hull(world: World, team: int, hull: float) -> void:
	if hull > 0.0:
		_roll(world)
		_second["hull"][team] += hull


## The first look of a second takes each team's state for it.
func _look_open(world: World) -> void:
	_roll(world)
	if not _second["looked"]:
		_second["state"] = _open_state(world)
		_second["looked"] = true


## For each team against the other side: {"open": a lane of theirs has no finished turret, "building": one of theirs is
## being built on such a lane, "near": open, and OPEN_SHIPS or more of our bought ships stand at their mothership}.
func _open_state(world: World) -> Array:
	var built := [{}, {}]
	var building := [{}, {}]
	for t: Turret in world.turrets:
		if t == null or not is_instance_valid(t) or not t.alive or t.team > 1 or t.node == null or not MapLayout.is_lane_site_kind(t.node.node_kind):
			continue
		if t.is_built():
			built[t.team][t.node.lane] = true
		else:
			building[t.team][t.node.lane] = true
	var out: Array = []
	for x in 2:
		var e := 1 - x
		var open := false
		var rising := false
		for lane: String in LANES:
			if not built[e].has(lane):
				open = true
				rising = rising or building[e].has(lane)
		var near := 0
		var home := world.mothership(e)
		if open and home != null:
			for s: Ship in _bought_ships(world, x):
				near += int(s.global_position.distance_to(home.global_position) <= OPEN_NEAR_R)
		out.append({"open": open, "building": rising, "near": near >= OPEN_SHIPS})
	return out


## The open-lane numbers of team `t`; the running second is added to the answer only.
func _open_counts(t: int) -> Dictionary:
	var row: Dictionary = (_teams[t] as Dictionary).duplicate()
	_book(row, t)
	var out := {}
	for key: String in ["open_lane_s", "open_building_s", "open_near_s"]:
		out[key] = int(row[key])
	out["open_quiet_s"] = int(row["open_quiet_s"]) if hooked else null
	for key: String in ["open_hull", "closed_hull"]:
		out[key] = snappedf(float(row[key]), 0.1) if hooked else null
	var all := 0
	for n: int in (_teams[1 - t]["rebuys"] as Dictionary).values():
		all += n
	out["rebuilt_all"] = all
	out["rebuilt_seen"] = int(row["rebuilt_seen"])
	return out


## Team `team`'s living bought ships.
func _bought_ships(world: World, team: int) -> Array[Ship]:
	var out: Array[Ship] = []
	for s: Ship in world.ships:
		if s == null or not is_instance_valid(s) or not _sound(s) or s.team != team or not _is_crews(s):
			continue
		var rec := world.squads.get(s.profile.squad_id) as Squad
		if rec != null and (rec.kind == "squadron" or rec.kind == "ship"):
			out.append(s)
	return out


## Do at least half of `ships` (one or more) stand within THERE_R of `place`?
func _half_there(ships: Array[Ship], place: Vector2) -> bool:
	var near := 0
	for s: Ship in ships:
		near += int(s.global_position.distance_to(place) <= THERE_R)
	return not ships.is_empty() and near * 2 >= ships.size()


## "lane_falls" and "lane_there" for a lane turret `tu` destroyed at `now`; one with the fleet elsewhere waits for it.
func _count_fall(tu: Turret, now: float) -> void:
	_bought_back.erase(tu.uid)
	if not tu.is_built():
		return
	var ships := _bought_ships(tu.world, tu.team)
	var lane: String = tu.node.lane
	var key := "%d %s" % [tu.team, lane]
	if ships.is_empty() or now - float(_fall_counted.get(key, -INF)) < FALL_GAP:
		return
	_fall_counted[key] = now
	_teams[tu.team]["lane_falls"][lane] += 1
	if _half_there(ships, tu.global_position):
		_teams[tu.team]["lane_there"][lane] += 1
	else:
		_waiting.append({"team": tu.team, "lane": lane, "place": tu.global_position, "t0": now})


## The lane turrets that went up after the first minute and how long they stand finished, and the falls the fleet may
## still come to.
func _look_lanes(world: World, now: float) -> void:
	for t: Turret in world.turrets:
		if t == null or not is_instance_valid(t) or not t.alive or t.team > 1 or t.node == null or not MapLayout.is_lane_site_kind(t.node.node_kind):
			continue
		var row: Dictionary = _teams[t.team]
		var lane: String = t.node.lane
		if not row["rebuys"].has(lane):
			continue
		if not _known.has(t.uid):
			_known[t.uid] = true
			if _listed and now > REBUY_FROM:
				_bought_back[t.uid] = 0.0
				row["rebuys"][lane] += 1
				row["rebuy_cost"][lane] += roundi(float(TurretData.TURRETS[t.ttype]["cost"]))
		if _bought_back.has(t.uid) and not t.is_built() and not _reached.has(t.uid):
			for s: Ship in _bought_ships(world, 1 - t.team):
				if t.global_position.distance_to(s.global_position) < t.reach() + s.hit_radius():
					_reached[t.uid] = true
					_teams[1 - t.team]["rebuilt_seen"] += 1
					break
		if _bought_back.has(t.uid) and t.is_built() and float(_bought_back[t.uid]) < STOOD_MOST:
			_bought_back[t.uid] += STEP_S
			row["rebuy_fin_s"][lane] += STEP_S
			if is_equal_approx(float(_bought_back[t.uid]), STOOD_LEAST):
				row["rebuys_stood"][lane] += 1
	_listed = true
	var still: Array = []
	for w: Dictionary in _waiting:
		var since := now - float(w["t0"])
		if since > CAME_S:
			continue
		if _half_there(_bought_ships(world, w["team"]), w["place"]):
			_teams[w["team"]]["lane_came"][w["lane"]] += 1
			_teams[w["team"]]["lane_came_s"] += since
		else:
			still.append(w)
	_waiting = still


## The lane counts of team `t` and the game's own counters of the rules aiw_lane and aiw_rebuy (null without them).
func _lane_counts(t: int) -> Dictionary:
	var row: Dictionary = _teams[t]
	var out := {}
	for key: String in ["lane_falls", "lane_there", "lane_came"]:
		out[key] = (row[key] as Dictionary).duplicate()
	out["lane_came_s"] = snappedf(float(row["lane_came_s"]), 0.1)
	for key: String in ["rebuys", "rebuy_cost", "rebuy_fin_s", "rebuys_stood"]:
		out[key] = (row[key] as Dictionary).duplicate()
	var ai: AdmiralAI = null
	if _world != null:
		ai = _world.admiral_ai[t] as AdmiralAI
	var fleet := {}
	if ai != null and ai.fleet != null:
		fleet = ai.fleet.stats()
	for key: String in ["guard_thinks", "guards", "guard_refused"]:
		out[key] = null
		if fleet.has(key):
			out[key] = int(fleet[key])
	out["guard_first_s"] = snappedf(float(fleet.get("guard_first_s", -1.0)), 0.1)
	for key: String in ["rebuy_passed", "rebuy_ships"]:
		out[key] = null
		if ai != null:
			out[key] = ai.builder.get(key)
	out["rebuy_first_s"] = -1.0
	if ai != null and ai.builder.get("rebuy_first_s") != null:
		out["rebuy_first_s"] = snappedf(float(ai.builder.get("rebuy_first_s")), 0.1)
	# The pauses of the guard's wave, and its thinks in three: with our wave, in a pause, holding without either.
	for key: String in ["wave_pauses", "guard_wave_thinks", "guard_pause_thinks", "guard_hold_thinks"]:
		out[key] = null
		if fleet.has(key):
			out[key] = int(fleet[key])
	out["retreat_thinks"] = fleet.get("retreat_thinks", 0) if fleet.has("thinks") else null
	return out


## The arrived mark of each bought squadron (leash_*) and the enemy turrets aimed at bought ships (turret_on_bought_s).
func _look_leash(world: World, now: float) -> void:
	var aimed := {}
	for t: Turret in world.turrets:
		if t == null or not is_instance_valid(t) or not t.alive or t.target == null or not is_instance_valid(t.target):
			continue
		var s := t.target as Ship
		if s == null or not s.alive or s.team > 1 or t.team == s.team or not _is_crews(s):
			continue
		aimed[s.uid] = true
		if s.profile.slot < Crew.WING_SLOT_FIRST:
			_teams[s.team]["on_bought"] += 1
	for id: int in world.squads:
		var rec := world.squads[id] as Squad
		if rec == null or rec.team > 1 or (rec.kind != "squadron" and rec.kind != "ship"):
			continue
		var ships := SquadronThink.live_ships(world, rec)
		if ships.is_empty():
			_marks.erase(id)
			continue
		var e := rec.engine
		var saw := {"mark": bool(e.get("anchored", false)), "target": int(e.get("target", 0)) != 0,
			"blocked": bool(e.get("blocked", false)), "same": [e.get("seen_order"), e.get("seen_goal"), e.get("mode")],
			"aimed": ships.any(func(s: Ship) -> bool: return aimed.has(s.uid))}
		var row: Dictionary = _teams[rec.team]
		var was: Variant = _marks.get(id)
		if was != null and was["mark"] and not saw["mark"] and was["same"] == saw["same"] and was["target"] \
				and not was["blocked"] and not saw["blocked"]:
			row["leash_turret_falls" if was["aimed"] or saw["aimed"] else "leash_breaks"] += 1
		var lead := ships[0].global_position
		if saw["mark"] and lead.distance_to(e.get("anchor", lead)) > SquadronRules.ANCHOR_FAR:
			row["leash_out"] += int(saw["target"])
			# (A target that died between the look and the think: the rule read the note that the look before saw.)
			if float(row["leash_first"]) < 0.0 and (saw["target"] or (was != null and was["target"])):
				row["leash_first"] = now
		_marks[id] = saw


## The journeys of the bought squadrons and their seconds under way (the rule aiw_arrive's measure; counted with every word).
func _look_trips(world: World, ships: Array[Ship], now: float) -> void:
	_world = world
	var at := {}  # squad id -> [sum of its living ships' places, their number]
	for s: Ship in ships:
		if s.profile != null and s.profile.is_crew:
			var e: Array = at.get_or_add(s.profile.squad_id, [Vector2.ZERO, 0])
			e[0] += s.global_position
			e[1] += 1
	# (A squadron lost or docked ends its journey with no arrival.)
	for id: int in _trips.keys():
		if not at.has(id):
			_trips.erase(id)
	for id: int in at:
		var rec := world.squads.get(id) as Squad
		if rec == null or rec.team > 1 or not (rec.kind == "squadron" or rec.kind == "ship"):
			continue
		var row: Dictionary = _teams[rec.team]
		var n := int(at[id][1])
		var centre: Vector2 = (at[id][0] as Vector2) / float(n)
		var j: Dictionary = _trips.get_or_add(id, {"tick": -1, "ships": n, "open": false})
		row["squads"] += 1
		# (More living ships, a merge or a relaunch, move the middle at once: no arrival, and the standing order counts as new.)
		if n > int(j["ships"]):
			j["open"] = false
			j["tick"] = -1
		j["ships"] = n
		if str(rec.order.get("kind", "")) != OrderKinds.MOVE or not rec.order.get("target") is Vector2i:
			j["open"] = false
			continue
		var point := Vector2(rec.order["target"] as Vector2i)
		if centre.distance_to(point) > TRIP_AT:
			row["squads_way"] += 1
		if j["open"] and centre.distance_to(j["cur"]) <= TRIP_AT:
			row["trips_there"] += 1
			j["open"] = false
		var tick := int(rec.order.get("tick", 0))
		if tick == int(j["tick"]):
			continue
		j["tick"] = tick
		if j["open"]:
			if point.distance_to(j["first"]) <= TRIP_FAR:
				j["cur"] = point
				continue
			var took := now - float(j["t0"])
			row["trips_turned"] += 1
			row["trips_turned_s"] += took
			if took <= TRIP_QUICK_S:
				row["trips_turned_10"] += 1
			j["open"] = false
		if centre.distance_to(point) > TRIP_FAR:
			row["trips"] += 1
			j["open"] = true
			j["first"] = point
			j["cur"] = point
			j["t0"] = now


## The Admirals' counters of team `t` at the end of the match, as admiral_audit reads them: null without a fleet layer.
func _fleet_counts(t: int) -> Dictionary:
	var ai: AdmiralAI = null
	if _world != null:
		ai = _world.admiral_ai[t] as AdmiralAI
	var fleet_keys := ["help_groups", "posture_switches", "goal_changes", "help_kept", "help_too_far", "push_kept"]
	var react_keys := ["fill_too_far", "fill_kept"]
	# aiw_finish: whole numbers and floats by their names; finish_yard_buys and finish_first_held are the yard's own counts.
	var finish_keys := ["finish_door", "finish_alarm", "finish_retreat", "finish_parked", "finish_thinks", "finish_away",
		"finish_weak", "finish_none", "finish_starts", "finish_patient", "finish_start_bombers", "finish_ready",
		"finish_most_bombers", "finish_joins", "finish_stalls", "finish_attacks", "finish_moves", "finish_lane_turns"]
	var finish_floats := ["finish_start_power", "finish_most_power", "finish_hull"]
	var finish_times := ["finish_first_s", "finish_door_first_s"]
	var out := {}
	if ai == null or ai.fleet == null:
		for key: String in fleet_keys + react_keys:
			out[key] = null
		out["arrive_first_s"] = -1.0
		for key: String in finish_keys + ["finish_yard_buys", "finish_first_held"] + finish_floats:
			out[key] = null
		for key: String in finish_times:
			out[key] = -1.0
		return out
	var fleet := ai.fleet.stats()
	var react: Dictionary = ai.react.stats() if ai.react != null else {}
	for key: String in fleet_keys:
		out[key] = int(fleet.get(key, 0))
	for key: String in react_keys:
		out[key] = int(react.get(key, 0))
	var first := -1.0
	for s: float in [float(fleet.get("arrive_first_s", -1.0)), float(react.get("arrive_first_s", -1.0))]:
		if s >= 0.0 and (first < 0.0 or s < first):
			first = s
	out["arrive_first_s"] = snappedf(first, 0.1)
	for key: String in finish_keys:
		out[key] = int(fleet.get(key, 0))
	out["finish_yard_buys"] = ai.production.finish_yard_buys
	out["finish_first_held"] = ai.production.finish_first_held
	for key: String in finish_floats:
		out[key] = snappedf(float(fleet.get(key, 0.0)), 0.001)
	for key: String in finish_times:
		out[key] = snappedf(float(fleet.get(key, -1.0)), 0.1)
	return out


## Each team's bought ships at an enemy lane turret that is shooting one of the team's minions.
func _look_towers(world: World, ships: Array[Ship]) -> void:
	# (Per team: where the enemy's lane turrets stand that are busy with its minions.)
	var busy: Array = [[], []]
	for t: Turret in world.turrets:
		if t == null or not is_instance_valid(t) or not t.alive or t.team > 1 or t.node == null or not MapLayout.is_lane_site_kind(t.node.node_kind):
			continue
		var at := t.target
		if at != null and is_instance_valid(at) and at.alive and at.kind == Unit.K_MINION and at.team == 1 - t.team and _teams[t.team]["turrets"].has(t.node.lane):
			busy[1 - t.team].append(t.global_position)
	var free := [false, false]
	for s: Ship in ships:
		if busy[s.team].is_empty() or not _is_crews(s) or s.profile.slot >= Crew.WING_SLOT_FIRST:
			continue
		var near := INF
		for spot: Vector2 in busy[s.team]:
			near = minf(near, s.global_position.distance_to(spot))
		_teams[s.team]["tower_wide"] += 1 if near <= TOWER_WIDE_R else 0
		if near <= TOWER_R:
			_teams[s.team]["tower"] += 1
			if not _foe_near(s, ships):
				_teams[s.team]["tower_free"] += 1
				free[s.team] = true
	for t in 2:
		_teams[t]["tower_free_t"] += 1 if free[t] else 0


## Is a seen enemy ship or minion within TOWER_R of ship `s`?
func _foe_near(s: Ship, ships: Array[Ship]) -> bool:
	for list: Array in [ships, _minions[1 - s.team]]:
		for u: Unit in list:
			if u.team != s.team and u.visible_to(s.team) and s.global_position.distance_to(u.global_position) <= TOWER_R:
				return true
	return false


## Add what each pilot's damage grew by to every moment window of theirs that is still open.
func _look_damage(world: World, now: float) -> void:
	for p: PilotProfile in world.profiles:
		if not p.is_ai_pilot() or p.team > 1:
			continue
		var held: Variant = _pilots.get(p)
		if held == null:
			_pilots[p] = {"last": p.damage_done, "open": []}
			continue
		var grew := p.damage_done - float(held["last"])
		held["last"] = p.damage_done
		var still: Array = []
		for w: Array in held["open"]:
			if now <= float(w[1]):
				_teams[p.team][w[0]]["dmg30"] += grew
				still.append(w)
		held["open"] = still


## One pilot's ship: is each kind of moment so now.
func _look_ship(world: World, s: Ship, ships: Array[Ship], now: float) -> void:
	var rec := _record(s)
	if s.size_class >= Rules.SIZE_LARGE or not _holds_lane(world, s):
		return
	for kind: String in KINDS:
		if not (_hunt(s, ships) if kind == "hunt" else _danger(s, ships)):
			continue
		var m: Dictionary = rec[kind]
		var count: Dictionary = _teams[s.team][kind]
		if float(m["last"]) < 0.0 or now - float(m["last"]) > CALM_S + STEP_S * 0.5:
			count["n"] += 1
			m["more"] = _more_of_us(s, ships)
			if m["more"]:
				count["more"] += 1
			var held: Variant = _pilots.get(s.profile)
			if held != null:
				held["open"].append([kind, now + DMG_S])
		else:
			count["s"] += now - float(m["last"])
		m["last"] = now


## True when the seat of `s` holds a lane, or it is the jungle pilot's while it helps one.
func _holds_lane(world: World, s: Ship) -> bool:
	var role := s.profile.role
	if role == "top" or role == "mid" or role == "bot":
		return true
	if role != "jungle":
		return false
	var b := world.pilot_ai.get(s.profile) as PilotAI
	return b != null and b.goals != null and b.goals.helping_lane


## True when the world round `s` is that of a hunt moment.
func _hunt(s: Ship, ships: Array[Ship]) -> bool:
	var reach: float = SEEK[s.size_class]
	var here := false
	var here_known := false
	for e: Ship in ships:
		if e.team == s.team or e.size_class >= Rules.SIZE_LARGE \
				or s.global_position.distance_squared_to(e.global_position) > reach * reach or not e.visible_to(s.team):
			continue
		if not here_known:
			here = _weight(s, s.team) >= WEIGHT_LIMIT
			here_known = true
		if here or _weight(e, s.team) >= WEIGHT_LIMIT:
			return true
	return false


## True when the world round `s` is that of a danger moment.
func _danger(s: Ship, ships: Array[Ship]) -> bool:
	if s.shields == null or s.shields.total() >= s.shields.max_total - 0.01:
		return false
	var p := s.global_position
	var own := 0
	var foes := 0
	for o: Ship in ships:
		if p.distance_squared_to(o.global_position) > CLOSE_R * CLOSE_R:
			continue
		if o.team == s.team:
			own += 1
		elif o.visible_to(s.team):
			foes += 1
	for t in 2:
		for m: Minion in _minions[t]:
			if p.distance_squared_to(m.global_position) > WEIGH_R * WEIGH_R:
				continue
			if t == s.team:
				own += 1
			elif m.visible_to(s.team):
				foes += 1
	return foes >= 2 * own


## The weight at the place of ship `at` for `team`: the enemy's seen minion points less its own.
func _weight(at: Ship, team: int) -> int:
	var key := at.uid * 2 + team
	if _weights.has(key):
		return _weights[key]
	var p := at.global_position
	var w := 0
	for t in 2:
		for m: Minion in _minions[t]:
			if p.distance_squared_to(m.global_position) > WEIGH_R * WEIGH_R:
				continue
			if t == team:
				w -= int(POINTS.get(m.mtype, 0))
			elif m.visible_to(team):
				w += int(POINTS.get(m.mtype, 0))
	_weights[key] = w
	return w


## True when our ships within CLOSE_R of `s` (itself counted) are at least MORE_BY more than the seen enemy ships.
func _more_of_us(s: Ship, ships: Array[Ship]) -> bool:
	var n := 0
	for o: Ship in ships:
		if s.global_position.distance_squared_to(o.global_position) > CLOSE_R * CLOSE_R:
			continue
		if o.team == s.team:
			n += 1
		elif o.visible_to(s.team):
			n -= 1
	return n >= MORE_BY


## Each mothership: is an enemy wave at home, and how many own pilots' ships are there with it.
func _look_home(world: World, ships: Array[Ship]) -> void:
	for t in 2:
		var home := world.mothership(t)
		if home == null or not home.alive:
			continue
		var n := 0
		for m: Minion in _minions[1 - t]:
			if home.hull_dist(m.global_position) <= HOME_R:
				n += 1
		if n < WAVE_MIN:
			continue
		_teams[t]["wave_n"] += 1
		for s: Ship in ships:
			if s.team == t and _is_pilots(s) and home.hull_dist(s.global_position) <= HOME_R:
				_teams[t]["wave_ships"] += 1


## Each team: who of its middle pilots and its jungle pilot is at the middle, in the minutes and windows counted.
func _look_middle(world: World, ships: Array[Ship], now: float) -> void:
	for t in 2:
		var row: Dictionary = _teams[t]
		var minutes := now > MID_FROM and now <= MID_TO
		var fall := now <= float(row["fall_until"])
		if not minutes and not fall:
			continue
		var home := world.mothership(t)
		var line := MapLayout.lane_points("mid", t)
		var seats := 0
		var three := 0
		for s: Ship in ships:
			if s.team != t or not _is_pilots(s) or (s.profile.role != "mid" and s.profile.role != "jungle"):
				continue
			var at := s.global_position
			if world.map.lane_for(at) != "mid" or Util.dist_to_polyline(at, line) > MID_NEAR or (home != null and home.hull_dist(at) <= HOME_R):
				continue
			three += 1
			if s.profile.role == "mid":
				seats += 1
		if minutes:
			row["mid_look"] += 1
			row["mid_seat"] += 1 if seats > 0 else 0
		if fall:
			row["fall_look"] += 1
			row["fall_pilot"] += three


## Each team's computer pilot of role "jungle": its camps' kills, and in the minutes counted its seconds in the air, of
## them on a lane and on a hunt.
func _look_fifth(world: World, ships: Array[Ship], now: float) -> void:
	var jungle: Variant = world.features.get("jungle_scale")
	for p: PilotProfile in world.profiles:
		if p.role != "jungle" or not p.is_ai_pilot() or p.team > 1:
			continue
		var row: Dictionary = _teams[p.team]
		if now <= MID_FROM:
			row["fifth_camps_10"] = p.monster_kills
		if now <= MID_TO:
			row["fifth_camps_20"] = p.monster_kills
		var s: Variant = p.ship
		if now <= MID_FROM or now > MID_TO or s == null or not is_instance_valid(s) or not ships.has(s):
			continue
		row["fifth_fly"] += 1
		var brain := world.pilot_ai.get(p) as PilotAI
		if brain != null and (brain.state == "lane" or (brain.state == "jungle" and brain.goals.helping_lane)):
			row["fifth_lane"] += 1
		if jungle != null and now - float((jungle as JungleScaleFeature).ambush_t.get(p.team * 100 + p.slot, -1.0)) < 0.5:
			row["fifth_hunt"] += 1


## Each team: when a ship of a bought squadron first is at the middle.
func _look_squad_mid(world: World, ships: Array[Ship], now: float) -> void:
	for s: Ship in ships:
		var row: Dictionary = _teams[s.team]
		if float(row["squad1_mid_s"]) >= 0.0 or not _is_crews(s):
			continue
		var q := world.squads.get(s.profile.squad_id) as Squad
		if q == null or q.kind != "squadron":
			continue
		var at := s.global_position
		var home := world.mothership(s.team)
		if world.map.lane_for(at) != "mid" or Util.dist_to_polyline(at, MapLayout.lane_points("mid", s.team)) > SQUAD_MID_NEAR or (home != null and home.hull_dist(at) <= HOME_R):
			continue
		row["squad1_mid_s"] = now


## Each team's first bought squadron: when it first had a ship, and when it had none left anywhere.
func _look_squads(world: World, crews: Dictionary, now: float) -> void:
	for t in 2:
		var row: Dictionary = _teams[t]
		if int(row["squad"]) < 0:
			var first: Squad = null
			for id: int in world.squads:
				var q := world.squads[id] as Squad
				if q == null or q.team != t or q.kind != "squadron" or int(crews.get(q.id, 0)) == 0:
					continue
				if first == null or q.created_tick < first.created_tick or (q.created_tick == first.created_tick and q.id < first.id):
					first = q
			if first == null:
				continue
			row["squad"] = first.id
			row["squad1_s"] = now
			continue
		if float(row["squad1_gone_s"]) >= 0.0:
			continue
		var rec := world.squads.get(int(row["squad"])) as Squad
		if rec == null or (int(crews.get(rec.id, 0)) == 0 and rec.aboard == 0 and rec.refit_item == ""):
			row["squad1_gone_s"] = now
