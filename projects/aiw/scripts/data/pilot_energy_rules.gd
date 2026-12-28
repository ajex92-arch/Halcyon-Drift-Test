class_name PilotEnergyRules
extends RefCounted
## WHAT THIS IS: the computer pilots' energy and shield rules, as data: the
## numbers at which a pilot switches its energy routing and turns its shields
## toward a threat. They used to sit inside PilotSystems as plain numbers; here
## they are one row that a later difficulty setting can replace per pilot.
##
## HOW IT WORKS: DEFAULT is the one row. row() hands out the row for a pilot's
## profile (today every pilot gets DEFAULT, whatever the profile). Nothing here
## runs by itself. The fields of a row:
##   energy_skill   energy routing is asked for only by a pilot whose skill is
##                  above this [0..1]
##   focus_skill    the same for shield focus [0..1]
##   low_hull       a ship under this share of its hull asks for shields (when
##                  just hit) or thrusters (otherwise) [0..1]
##   far_goal       a goal farther away than this asks for thrusters [world
##                  units]
##   threat_range   an enemy ship, turret or minion within this distance, or the
##                  jungle monster being fought, is the threat the shields turn
##                  toward [world units]
##
## POOLS is the second table, for a ship with energy pools (rule variant
## energy_pools), the same for every pilot:
##   moods          the pools' priorities [guns, shields, engines] of each
##                  mood, in rising order of urgency: rest, travel, fight,
##                  flee, flee_hit (fleeing and just hit)
##   mood_hold      a lower mood is taken only this long after the held one was
##                  last wanted [ticks]
##   boost_main     a boost needs more than this share of the main pool [0..1]
##   close_main     the closing boost of a fight needs more than this share of
##                  the main pool [0..1]
##   over_on        overcharge is switched on only with at least this share of
##                  the main pool; once on, "over_off" is enough to stay [0..1]
##   over_off       under this share of the main pool it is switched off at once
##                  [0..1]
##   over_lead      guns are overcharged for a target within a paying gun's reach
##                  and this much more [world units]
##   over_hold      a switch of overcharge waits this long after the last one,
##                  the one at once aside [ticks]
##
## WHO USES IT: PilotSystems.set_energy_and_shields(), once per call;
## the computer pilots' boosts (PilotFlight, WingmanAI, SquadronBrain,
## PilotCombat); tests/pilot_energy_rules_check.gd and tests/pools3_check.gd.

## The row every pilot uses (the fields are explained at the top of this file). Both skill numbers are 0.0: every computer pilot switches.
const DEFAULT := {
	"energy_skill": 0.0,
	"focus_skill": 0.0,
	"low_hull": 0.4,
	"far_goal": 3000.0,
	"threat_range": 1600.0,
}

## The rules of a ship with energy pools (the fields are explained at the top of this file). All are first values to try.
const POOLS := {
	# [guns, shields, engines]; overcharge has rules of its own (the last four fields).
	"moods": [
		[0, 0, 0],  # rest
		[0, 0, 1],  # travel
		[3, 1, 0],  # fight
		[0, 1, 3],  # flee
		# Fleeing and just hit, the shields' pool comes first: it holds the locked energy, and a full one keeps the shields on.
		[0, 3, 1],  # flee_hit
	],
	"mood_hold": 120,
	"boost_main": 0.5,
	"close_main": 0.25,
	"over_on": 0.5,
	"over_off": 0.25,
	"over_lead": 1500.0,
	"over_hold": 120,
}


## The energy and shield rules for the pilot with profile `profile` (a
## PilotProfile; today every pilot gets the same row).
static func row(_profile: PilotProfile) -> Dictionary:
	return DEFAULT
