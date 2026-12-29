class_name TurretData
extends RefCounted
## WHAT THIS IS: the numbers for the defence turrets. Admiral-built turrets
## at resource node slots. DESIGN.md A9.
##
## HOW IT WORKS: the admiral pays from the team treasury to build a turret
## in a free slot next to a resource node (ResourceNode decides where
## building is allowed). TURRETS holds the two turret types; the constants
## below are the special turret rules: pilots must bring minions to hurt a
## turret properly ("backdoor protection", a damage modifier that is not
## applied while the damage modifiers are removed), turrets punish whoever
## attacks a friendly ship nearby.
##
## WHO USES IT: Turret reads its type and the turret rules; AdmiralCommand
## and the AI admiral (AdmiralBuilder) build turrets; the admiral board
## (AdmiralBoardBuild) shows prices and the blurb() texts; ResourceNode uses
## BUILD_CLEAR_RADIUS and REBUILD_LOCK; CombatScaling applies the backdoor
## rule (while the damage modifiers are kept); the AI pilots (PilotTargeting)
## know about BACKDOOR_RADIUS.

## The turret types: type id -> its facts. Fields:
##   label    the name players see
##   cost     price [credits, from the team treasury]
##   build    how long it takes to build [seconds]; it can't shoot until
##            it is finished
##   hull     hit points (more with Platform Armor research), for a new and
##            a rebuilt turret alike. A turret cannot be repaired (Unit.heal
##            refuses turrets). The tuned number "turret_hull" multiplies it,
##            and so does the site's SITE_HULL (Turret.full_hull())
##   mend     hit points a second a rebuilt turret repairs (NodePersistFeature;
##            more with Platform Armor, in the same share as the hull). It
##            does not follow the hull: "turret_hull" leaves it as it is
##   shield  shield points: 0 for both types, a turret has no shield (a
##            number above 0 would give it one shared pool, no zones)
##   radius   size, a circle [world units], times the site's SITE_SIZE
##   weapons  its main guns (weapon ids from weapons.gd); a lane turret's batteries come on top (SITE_KIT)
##   range    how far away it picks targets [world units] (more with Fire
##            Control research)
##   vision   how far it sees [world units]
##   where    "any" node or only the "inner" and "inhibitor" lane sites (the
##            ones nearer our own mothership, TORP_SITE_KINDS). The rule
##            itself is written in ResourceNode.build_blocker(); no script
##            reads this field at the moment.
##   blurb    what it does, in words for players (read it through blurb())
##   blurb_removed  the same in words that name no damage modifier, shown
##            instead while the damage modifiers are removed (blurb())
## (Torpedo turrets also need Platform Missiles research.)
const TURRETS := {
	"pd": {"label": "PD Turret", "cost": 450.0, "build": 25.0, "hull": 3750.0, "mend": 25.0, "shield": 0.0, "radius": 60.0,
		"weapons": ["turret_pd_gun"], "range": 1500.0, "vision": 1800.0, "where": "any",
		"blurb": "Rapid point-defense fire. Shreds strike craft and shoots down torpedoes; weak against big hulls.",
		"blurb_removed": "Rapid point-defense fire. Shoots down torpedoes."},
	"torp": {"label": "Torpedo Turret", "cost": 750.0, "build": 35.0, "hull": 4500.0, "mend": 30.0, "shield": 0.0, "radius": 70.0,
		"weapons": ["turret_torp"], "range": 2300.0, "vision": 2000.0, "where": "home",
		"blurb": "Homing torpedoes that punish frigates and capital ships. Only at the inner and inhibitor turret sites near our mothership.",
		"blurb_removed": "Homing torpedoes. Only at the inner and inhibitor turret sites near our mothership."},
}
## The kinds of node (MapLayout.NODES) where a torpedo turret may stand: the
## lane turret sites nearer the team's own mothership. A PD turret may stand at
## any node the team can hold.
const TORP_SITE_KINDS := MapLayout.HOME_SITE_KINDS
## A turret's full hull by its site, times what the data and research give: the site is the node's kind, "outer" (the
## lane turret site farthest from its team's own mothership: the designer's first), "inner" (the designer's middle) or
## "inhibitor" (the designer's third, the nearest). A turret on an ore node has none (1.0). Tuned "turret_hull_<site>".
const SITE_HULL := {"outer": 1.0, "inner": 1.0, "inhibitor": 1.0}
## The same for the rate of fire, times each gun's own ("inner" is the designer's middle turret, "inhibitor" the
## designer's third). Tuned "turret_rate_<site>".
const SITE_RATE := {"outer": 1.0, "inner": 1.0, "inhibitor": 1.0}
## The hull factor of a turret bought back (lost and built again, NodePersistFeature) on every node, instead of its
## site's, when above 0; 0 = like a first one on its site. Tuned "turret_hull_back".
const BACK_HULL := 0.0
## The same for its rate of fire. Tuned "turret_rate_back".
const BACK_RATE := 0.0
## The strength of a lane turret's batteries (the extra guns of SITE_KIT, after the main gun): 0 = it has none; above 0,
## up to 1, they are built and each does this share of its damage (the ion cannon's beam too). Their pace and reach do
## not change with it. Tuned "turret_kit".
const KIT := 0.0
## A turret's radius factor by its site. Only "inner" (the designer's middle turret) and "inhibitor" (the designer's
## third) have a tuned number, "turret_size_<site>"; every other node is 1.0. Its range and place stay.
const SITE_SIZE := {"outer": 1.0, "inner": 1.0, "inhibitor": 1.0}
## The batteries of each site kind (weapon ids), in the order they are mounted. Every other node has none.
const SITE_KIT := {
	"inner": ["turret_bat_pd", "turret_bat_missile"],
	"inhibitor": ["turret_bat_pd", "turret_bat_flak", "turret_bat_missile", "turret_bat_ion"],
}
## Where on its turret each battery sits: degrees round from the way the turret faces, at SEAT_AT x the radius. A gun
## with nothing to shoot at points outward from its seat. None sits dead ahead or astern: a shot or a beam forward
## passes between the main gun and the front batteries.
const SEAT_DEG := {"turret_bat_missile": 60.0, "turret_bat_pd": -60.0, "turret_bat_flak": -150.0, "turret_bat_ion": 150.0}
## A seat's distance from the middle, in turret radii, by turret type: [a seat less than 90 degrees from the facing,
## one further round]. The torpedo tower is a wide, shallow bar, so its seats are closer in.
const SEAT_AT := {"pd": [0.95, 0.95], "torp": [0.72, 0.56]}
## Above 0, every "inhibitor" lane site (the designer's third) has a pair of turrets, one on each side of the lane line,
## in place of its one. 0 = off. Tuned "turret_pair" (pair_on()).
const PAIR := 0.0
## Above 0, a turret on a lane site faces along its lane toward the enemy's end (MapLayout.lane_dir()), so its guns rest
## that way and its batteries sit by that heading. 0 = off: it faces away from its node's centre. Tuned "turret_face".
const FACE := 0.0
## How far (world units) off the lane line each turret of a pair stands, where the lane is wide enough.
const PAIR_OFFSET := 900.0
## The least room (world units) between a turret of a pair's spot and the lane wall; in a narrower lane the pair stands
## this far inside the wall.
const PAIR_WALL_ROOM := 115.0
## The full hull of each turret of a pair, times its site's (two that must both fall count for much more than one).
## Tuned "turret_hull_twin".
const TWIN_HULL := 1.0
## Player damage to a turret is multiplied by this when no minion of the
## attacker's team is within BACKDOOR_RADIUS of the turret.
## (x0.3, so a pilot alone does less than a third of the damage. This is
## "backdoor protection": turrets must be attacked together with a minion
## wave.) Used only while the damage modifiers are kept.
const BACKDOOR_MULT := 0.3
## The distance (world units) around a turret in which a friendly minion
## lifts the backdoor protection (while the damage modifiers are kept). The
## AI pilots read it whatever the switch says: they push a turret when their
## minions are within 0.8 of it (PilotTargeting.push_target).
const BACKDOOR_RADIUS := 1800.0
## An enemy ship that damages one of our ships inside turret range becomes
## the turret's priority target for this long.
## (In seconds.)
const AGGRO_WINDOW := 3.0
## No enemy ships within this of a lane node to start building there; a jungle
## node uses TurretSite.JUNGLE_BUILD_RADIUS. (In world units.)
const BUILD_CLEAR_RADIUS := 1500.0
## After a turret dies, nothing can be built at that node for this long, so
## a successful push has a window (playtest: rich late-game admirals rebuilt
## every lost turret at once and no base ever fell).
## (In seconds. In plain words: a team that breaks a turret gets 60 seconds
## to push on before the admiral can put a new one there.)
const REBUILD_LOCK := 60.0


## Is the pair switched on for this match (PAIR, or the tuned number "turret_pair")?
static func pair_on() -> bool:
	return float(Rules.tune("turret_pair", PAIR)) > 0.0


## The text players read for turret type `type` ("pd" or "torp"): its
## "blurb_removed" while the damage modifiers are removed, else its "blurb".
static func blurb(type: String) -> String:
	var t: Dictionary = TURRETS[type]
	if Rules.damage_modifiers_removed() and t.has("blurb_removed"):
		return String(t["blurb_removed"])
	return String(t["blurb"])
