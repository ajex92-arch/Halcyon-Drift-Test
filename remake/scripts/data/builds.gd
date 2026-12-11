class_name Builds
extends RefCounted
## WHAT THIS IS: the build records of the parts rework (stage B): one "stock build"
## for each of the ten hulls (the ship as it is sold, nothing fitted) and 23
## "templates", the two-module fits the computer pilots buy today, written as data.
## Nothing in the game reads these records yet; Fit (data/fit.gd) and the check in
## tests/fit_check.gd do.
##
## HOW IT WORKS: a build record is a plain dictionary:
##   v       the record format version (1)
##   hull    the hull id (from ships.gd)
##   parts   slot id -> part id: what the pilot fitted. A slot that is not named
##           keeps its stock (the hull's own gun, its special, the standard drive).
##           An empty text "" empties a slot.
##   order   the part ids in the order they are bought. Empty = the slots' own
##           order. A template lists its two modules here in buying order.
##   name    the pilot's own name for the build ("" = none)
##   role    "stock" or "template"
##   tags    for a template, the temperament it belongs to (one entry)
## STOCK holds the ten stock builds, keyed by hull id. TEMPLATES holds the 23
## templates, in a list: one for each (temperament, hull) pair of the AI's hull wish
## list (Ships.HULL_PREF, 21 pairs) and for each late first pick (Ships.WISH_LATE_FIRST,
## 2 pairs). A template's two modules are the ones Ships.MOD_PREF names for its hull,
## in that order, in the hull's two utility slots, util1 and util2.
## This file is data only: it calls no other script.
##
## WHO USES IT: only tests/fit_check.gd for now, which proves every record valid
## and equal to what the game buys today.

## The ten stock builds: hull id -> record.
const STOCK := {
	"scout": {"v": 1, "hull": "scout", "parts": {}, "order": [], "name": "", "role": "stock", "tags": []},
	"fighter": {"v": 1, "hull": "fighter", "parts": {}, "order": [], "name": "", "role": "stock", "tags": []},
	"lance": {"v": 1, "hull": "lance", "parts": {}, "order": [], "name": "", "role": "stock", "tags": []},
	"bomber": {"v": 1, "hull": "bomber", "parts": {}, "order": [], "name": "", "role": "stock", "tags": []},
	"logistics": {"v": 1, "hull": "logistics", "parts": {}, "order": [], "name": "", "role": "stock", "tags": []},
	"support": {"v": 1, "hull": "support", "parts": {}, "order": [], "name": "", "role": "stock", "tags": []},
	"flak": {"v": 1, "hull": "flak", "parts": {}, "order": [], "name": "", "role": "stock", "tags": []},
	"ion": {"v": 1, "hull": "ion", "parts": {}, "order": [], "name": "", "role": "stock", "tags": []},
	"destroyer": {"v": 1, "hull": "destroyer", "parts": {}, "order": [], "name": "", "role": "stock", "tags": []},
	"battlecruiser": {"v": 1, "hull": "battlecruiser", "parts": {}, "order": [], "name": "", "role": "stock", "tags": []},
}

## The 23 templates, in the order of the hull wish lists: heavy, heavy_ion, striker,
## support, dog, lancer, jungle, then the two late picks (dog on a flak frigate,
## lancer on an ion frigate).
const TEMPLATES := [
	# heavy: battlecruiser, destroyer, flak, ion, fighter
	{"v": 1, "hull": "battlecruiser", "parts": {"util1": "plating", "util2": "shield_booster"}, "order": ["plating", "shield_booster"], "name": "", "role": "template", "tags": ["heavy"]},
	{"v": 1, "hull": "destroyer", "parts": {"util1": "plating", "util2": "weapons"}, "order": ["plating", "weapons"], "name": "", "role": "template", "tags": ["heavy"]},
	{"v": 1, "hull": "flak", "parts": {"util1": "plating", "util2": "shield_booster"}, "order": ["plating", "shield_booster"], "name": "", "role": "template", "tags": ["heavy"]},
	{"v": 1, "hull": "ion", "parts": {"util1": "capacitor", "util2": "plating"}, "order": ["capacitor", "plating"], "name": "", "role": "template", "tags": ["heavy"]},
	{"v": 1, "hull": "fighter", "parts": {"util1": "weapons", "util2": "engines"}, "order": ["weapons", "engines"], "name": "", "role": "template", "tags": ["heavy"]},
	# heavy_ion: battlecruiser, destroyer, ion, flak, fighter
	{"v": 1, "hull": "battlecruiser", "parts": {"util1": "plating", "util2": "shield_booster"}, "order": ["plating", "shield_booster"], "name": "", "role": "template", "tags": ["heavy_ion"]},
	{"v": 1, "hull": "destroyer", "parts": {"util1": "plating", "util2": "weapons"}, "order": ["plating", "weapons"], "name": "", "role": "template", "tags": ["heavy_ion"]},
	{"v": 1, "hull": "ion", "parts": {"util1": "capacitor", "util2": "plating"}, "order": ["capacitor", "plating"], "name": "", "role": "template", "tags": ["heavy_ion"]},
	{"v": 1, "hull": "flak", "parts": {"util1": "plating", "util2": "shield_booster"}, "order": ["plating", "shield_booster"], "name": "", "role": "template", "tags": ["heavy_ion"]},
	{"v": 1, "hull": "fighter", "parts": {"util1": "weapons", "util2": "engines"}, "order": ["weapons", "engines"], "name": "", "role": "template", "tags": ["heavy_ion"]},
	# striker: bomber, lance, fighter
	{"v": 1, "hull": "bomber", "parts": {"util1": "weapons", "util2": "shield_booster"}, "order": ["weapons", "shield_booster"], "name": "", "role": "template", "tags": ["striker"]},
	{"v": 1, "hull": "lance", "parts": {"util1": "capacitor", "util2": "weapons"}, "order": ["capacitor", "weapons"], "name": "", "role": "template", "tags": ["striker"]},
	{"v": 1, "hull": "fighter", "parts": {"util1": "weapons", "util2": "engines"}, "order": ["weapons", "engines"], "name": "", "role": "template", "tags": ["striker"]},
	# support: support, logistics, fighter
	{"v": 1, "hull": "support", "parts": {"util1": "sensor_suite", "util2": "shield_booster"}, "order": ["sensor_suite", "shield_booster"], "name": "", "role": "template", "tags": ["support"]},
	{"v": 1, "hull": "logistics", "parts": {"util1": "shield_booster", "util2": "plating"}, "order": ["shield_booster", "plating"], "name": "", "role": "template", "tags": ["support"]},
	{"v": 1, "hull": "fighter", "parts": {"util1": "weapons", "util2": "engines"}, "order": ["weapons", "engines"], "name": "", "role": "template", "tags": ["support"]},
	# dog: fighter
	{"v": 1, "hull": "fighter", "parts": {"util1": "weapons", "util2": "engines"}, "order": ["weapons", "engines"], "name": "", "role": "template", "tags": ["dog"]},
	# lancer: lance, fighter
	{"v": 1, "hull": "lance", "parts": {"util1": "capacitor", "util2": "weapons"}, "order": ["capacitor", "weapons"], "name": "", "role": "template", "tags": ["lancer"]},
	{"v": 1, "hull": "fighter", "parts": {"util1": "weapons", "util2": "engines"}, "order": ["weapons", "engines"], "name": "", "role": "template", "tags": ["lancer"]},
	# jungle: lance, fighter
	{"v": 1, "hull": "lance", "parts": {"util1": "capacitor", "util2": "weapons"}, "order": ["capacitor", "weapons"], "name": "", "role": "template", "tags": ["jungle"]},
	{"v": 1, "hull": "fighter", "parts": {"util1": "weapons", "util2": "engines"}, "order": ["weapons", "engines"], "name": "", "role": "template", "tags": ["jungle"]},
	# the two late first picks: dog on a flak frigate, lancer on an ion frigate
	{"v": 1, "hull": "flak", "parts": {"util1": "plating", "util2": "shield_booster"}, "order": ["plating", "shield_booster"], "name": "", "role": "template", "tags": ["dog"]},
	{"v": 1, "hull": "ion", "parts": {"util1": "capacitor", "util2": "plating"}, "order": ["capacitor", "plating"], "name": "", "role": "template", "tags": ["lancer"]},
]
