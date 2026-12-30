class_name Rules
extends RefCounted
## WHAT THIS IS: the game's rule book, written as numbers. It holds the
## numbers that many different parts of the game share: the teams, how big
## things are ("size classes"), the damage table (which weapon hurts what,
## and how much) with the other fixed damage multipliers, the shield and
## battery settings a pilot can pick, money, respawn times, the admiral's
## rally point, vision, and a few "variant" switches for testing. Designers
## tune most other numbers in the other files of scripts/data/; this file
## keeps the ones that cross many systems.
##
## HOW IT WORKS: it is only a list of constants (fixed values that never
## change while the game runs) plus a few small helper functions. Nothing
## here does anything by itself: other files read these values. Everything
## is "static", so you write Rules.SOMETHING without making a Rules object.
## Feature modules (scripts/features/, see FeatureRegistry) may change
## some of the game's numbers for one match: those numbers are read through
## tune(), and TUNABLES (at the bottom) lists every one of them. With no
## feature on, tune() simply gives back the normal number.
## The damage table and the other fixed damage multipliers form one group,
## the "damage modifiers". One switch, DAMAGE_MODIFIERS_REMOVED (the first
## constant below this header), turns the whole group off.
## Units used below:
##   seconds; world units (1 world unit is about one pixel at normal zoom);
##   credits (the game's money); multipliers (x1.0 = normal, x0.5 = half,
##   x2.0 = double); fractions (0..1, so 0.25 means 25%).
## "Size class" lists with four entries are read in the order small,
## medium, large, capital (see size_index()).
##
## WHO USES IT: almost every file. The biggest readers: CombatScaling (the
## damage table and the special damage rules), Economy (the money numbers),
## Ship, ShipStats, ShipFlight, ShieldZones and EnergyPool (size classes,
## shields, energy routing, crashes), TeamState and its parts (treasury,
## respawn strain, waypoint), MatchRules (respawn times), Vision and
## WorldVisibility (vision), Game (the variant switches, DESIGN.md A2) and
## FeatureRegistry (the variant switches and TUNABLES). Many files call
## tune(); TUNABLES names them.
##
## To add a weapon kind: add a W_* id, a KIND_IDS entry and a row to DAMAGE,
## and handle it in WeaponMount / Projectiles if it needs new behaviour.

# --- the damage-modifiers switch ------------------------------------------------
# One switch for a whole group of rules. Every place that applies one of them
# asks damage_modifiers_removed() first.

## THE SWITCH for the damage modifiers (DESIGN.md A5). The modifiers are the
## damage table (DAMAGE: how much each weapon kind hurts each size of target),
## the Fighter cannon's bonus against small ships, the fixed multipliers for
## who hits what (MOTHERSHIP_ATTACKER and the minion multipliers, the turret
## "backdoor" cut, the paint bonus, the asteroid multiplier), the flat half
## damage of a flak burst on a mothership, and the damage parts of the
## minion_cap and bomber_role variants. true: they are all
## removed, and every hit does its raw damage to every kind of target; the
## build starts like this. false: the game plays with all of them. This one
## constant is the default for every match; the option
## --damage-modifiers-removed (or =0 / =false) overrides it for one run (Game
## reads it).
const DAMAGE_MODIFIERS_REMOVED := true


## Is this match played with the damage modifiers removed? The answer is
## DAMAGE_MODIFIERS_REMOVED, or the --damage-modifiers-removed option when
## it was given (Game keeps the answer). CombatScaling, Projectiles,
## CombatBeamArea, the feature modules and the texts that name a modifier
## ask it; a modifier is applied only when the answer is false.
static func damage_modifiers_removed() -> bool:
	return Game.damage_modifiers_removed


# --- the big-hull flight switch ---------------------------------------------------

## THE SWITCH for the ships-of-the-line flight (DESIGN.md A5). true: the four
## big classes (corvettes, frigates, destroyers and battlecruisers) fly as ships
## of the line: swivelling main engines at the stern, weak reverse and side
## thrusters, the nose turned by pushing the stern sideways (ShipLineFlight,
## with the numbers of each hull's "line" entry in Handling.TABLE). false: they
## fly like every other hull (ShipFlight). Strike craft, minions and the
## motherships fly the same either way. This one constant is the default for
## every match; the option --big-hull-flight (or =0 / =false) overrides it for
## one run (Game reads it).
const BIG_HULL_FLIGHT := true


## Is this match played with the ships-of-the-line flight for the big hulls?
## The answer is BIG_HULL_FLIGHT, or the --big-hull-flight option when it was
## given (Game keeps the answer). ShipStats asks it when it works out a ship.
static func big_hull_flight() -> bool:
	return Game.big_hull_flight


# --- the drone ore steal switch ---------------------------------------------------

## THE SWITCH for stealable drone ore. true: a mining drone shot down while it holds
## ore drops the ore to the killer's team (the whole hold, paid like delivered ore:
## Economy.steal_ore), and the computer pilots rate a fuller drone a better target
## (PilotTargeting.drone_ore_pull). false: the old rule, the ore is lost and every
## drone is rated the same. This one constant is the default for every match; the
## option --drone-ore-steal (or =0 / =false) overrides it for one run (Game reads it).
const DRONE_ORE_STEAL := true


## Is this match played with stealable drone ore? The answer is DRONE_ORE_STEAL, or
## the --drone-ore-steal option when it was given (Game keeps the answer). Economy
## asks it when a drone is shot down, and PilotTargeting when it rates a drone.
static func drone_ore_steal() -> bool:
	return Game.drone_ore_steal


# --- the ship parts switch ---------------------------------------------------------

## THE SWITCH for the ship parts (guns, engine pods and a sensor that can be knocked
## out on the four big hulls, see ShipParts and ShipSystems). false: no ship has parts and
## every hit, number and aim is as it was before parts existed. true: the frigates, the
## Destroyer and the Battlecruiser carry parts. This one constant is the default for every
## match; the option --parts=on or --parts=off overrides it for one run.
const SHIP_PARTS := true


## Is this match played with ship parts? The answer is SHIP_PARTS, or the --parts option
## ("on", "off", or "1", "0", "true", "false") when it was given. Ship.setup asks it once
## for each ship.
static func parts_on() -> bool:
	var asked = Game.opt("parts")
	if asked == null:
		return SHIP_PARTS
	var text := str(asked)
	return text != "off" and text != "0" and text != "false"


# --- teams -------------------------------------------------------------------
# Every unit belongs to a team, stored as a number.

## Team number 0: Aurelian, the amber team (internal label: Halcyon). Its mothership starts on the left
## (west) side of the map. A human player plays for Aurelian unless they pick Vhorr (Game.human_team).
const HALCYON := 0
## Team number 1: Vhorr, the red team (internal label: Cinder). Its mothership starts on the right
## (east) side of the map.
const CINDER := 1
## Team number 2: neutral. The Scum, the pirates of the jungle (their derelict ships and
## the snub fighters those launch), belong to no side.
const NEUTRAL := 2
## Internal team labels, by team number (team 2 is "Derelict"): logs, JSON, tools and node names use
## them, so team 0 stays "Halcyon" and team 1 stays "Cinder" here. The names the player sees are in
## TEAM_DISPLAY.
const TEAM_NAMES := ["Halcyon", "Cinder", "Derelict"]
## Player-facing team names, by team number (same order as TEAM_NAMES): what every screen says, so team 0
## is "Aurelian" and team 1 is "Vhorr". TEAM_NAMES stays the internal label for logs, JSON, tools and node
## names; text built from it (a place name) goes through display_label() on its way to the screen.
const TEAM_DISPLAY := ["Aurelian", "Vhorr", "Scum"]

## The enemy team of `team`: 0 gives 1, and 1 gives 0. The neutral team (2)
## has no enemy team, so it gives -1, which means "none".
static func enemy_of(team: int) -> int:
	return 1 - team if team < 2 else -1


## The team a human can play for that is called `text` by players: "aurelian" gives
## HALCYON and "vhorr" gives CINDER (any capitals, spaces around it are ignored).
## Any other word gives -1, which means "not a team". The launch option --team and the
## settings file use these two words.
static func team_from_name(text: String) -> int:
	var word := text.strip_edges().to_lower()
	for t: int in [HALCYON, CINDER]:
		if word == String(TEAM_DISPLAY[t]).to_lower():
			return t
	return -1


## `text` with every internal team label (TEAM_NAMES) swapped for the player-facing name
## (TEAM_DISPLAY). Use it on text that is about to be shown on screen and was built from an
## internal label, such as the place name "Halcyon Mid" or "Cinder Mid" or a match-over reason. Logs, JSON and
## tools never use it, so they keep the internal label. The names "Halcyon Drift" and "Halcyon Trace" are never swapped.
static func display_label(text: String) -> String:
	const KEEP := "Halcyon Drift"
	const KEEP_MAP := "Halcyon Trace"
	var out := text.replace(KEEP, "\u0001").replace(KEEP_MAP, "\u0002")
	for i in TEAM_NAMES.size():
		out = out.replace(TEAM_NAMES[i], TEAM_DISPLAY[i])
	return out.replace("\u0001", KEEP).replace("\u0002", KEEP_MAP)


# --- size / target classes (columns of the damage table) ----------------------
# Every unit has a "size class": a number for roughly how big it is. It
# picks the damage-table column when the unit is hit (not while the damage
# modifiers are removed: then a hit does the same damage to every size), and
# many lists below are read by size class.

## Size class 0: small things. Strike craft (Scout, Fighter, Lance Fighter,
## Bomber), the Snub-Fighter and Light Bomber minions, drones, wards and the
## jungle carriers' snub fighters.
const SIZE_SMALL := 0
## Size class 1: medium. Corvettes (Logistics, Support, the Patrol Leader
## minion) and the derelict monsters.
const SIZE_MEDIUM := 1
## Size class 2: large. Frigates (Flak Frigate, Ion Frigate).
const SIZE_LARGE := 2
## Size class 3: capital ships (Destroyer, Battlecruiser).
const SIZE_CAPITAL := 3
## Size class 4: structures (turrets and repair bays).
const SIZE_STRUCTURE := 4
## Size class 5: the motherships.
const SIZE_MOTHERSHIP := 5
## Size class 6: torpedoes. No unit has this size. It is only used as a
## damage-table column, for shooting down torpedoes (read only while the
## damage modifiers are kept).
const SIZE_TORPEDO := 6
## How much bigger than its body a small pilot ship (Scout, Fighter, Lance
## Fighter, Bomber) counts for rounds, beams and blasts: 1.1 = 10% bigger
## (Unit.hit_radius()). Its body (the physics circle, rocks, walls, pushing
## apart from other ships, docking, landing, vision) stays the size of its
## `radius`. Minions, drones, wards, turrets, repair bays, the motherships and
## the bigger pilot ships are not affected.
const SMALL_PILOT_HIT_MUL := 1.1
## The pace of the small craft (size class 0 that fly as ships): the share of
## their table top speed and engine pushes (main, reverse and side) they fly
## with. 0.8 = 20% lower. The strike craft (Scout, Fighter, Lance Fighter,
## Bomber), the Snub-Fighter minion and the jungle snub fighters fly at it; the
## top speed and the pushes drop by the same share, so the time to reach top
## speed stays the same. Turning and the boost multipliers are not touched, and
## gear, research (Fighter Drive) and buffs multiply on top of it. Mining and
## repair drones and wards do not ask for it, and a minion row with its own
## "pace" field (the Light Bomber, 1.0) uses that instead (Minions.pace()). Read
## it through craft_pace().
const SMALL_CRAFT_PACE := 0.8
# --- weapon kinds (rows of the damage table) -----------------------------------
# Every weapon has a "kind" (the "kind" field in weapons.gd). It picks the
# damage-table row (not while the damage modifiers are removed), and some
# kinds behave in their own way whatever the switch says: flak bursts,
# torpedoes can be shot down, and bolt, flak and PD rounds can shoot them.

## Kind 0: "bolt", ordinary gun rounds (fighter guns, light turrets, minion
## guns, monster guns).
const W_BOLT := 0
## Kind 1: "lance", the Lance Fighter's bolt.
const W_LANCE := 1
## Kind 2: "torp", torpedoes: slow, hard-hitting, and they can be shot down.
const W_TORP := 2
## Kind 3: "flak", rounds that burst and hurt everything in a small circle.
const W_FLAK := 3
## Kind 4: "pd", point defense: fast, weak rounds made to shoot down
## torpedoes and small craft.
const W_PD := 4
## Kind 5: "shell", heavy cannon shells (Destroyer, Battlecruiser and the
## mothership's cannons).
const W_SHELL := 5
## Kind 6: "ion", ion beams (Ion Frigate, the Battlecruiser's ion turrets,
## the mothership's Ion Lance).
const W_ION := 6
## Kind 7: "collision", the damage a ship takes when it crashes into
## something too fast (ShipFlight).
const W_COLLISION := 7
## Kind 8: "pure", damage whose row in the damage table is x1.0 against
## everything. Meant for scripted specials (the Barrage asset and some tests
## use it). With the damage modifiers removed every kind does its raw
## damage to everything, so "pure" then differs from the others only by its
## id.
const W_PURE := 8
## Do ion hits only load the shield? true: an ion hit drains the shield zone it
## lands on, and whatever that zone cannot hold is lost, so ion never reaches a
## hull (a unit with no shield takes nothing from it). false: ion hits that
## break through hurt the hull like any other hit. Unit.take_hit() reads it.
const ION_SHIELD_ONLY := true
## The kind names written in weapons.gd ("bolt", "torp", ...) turned into
## the numbers above. Weapons.kind_id() looks them up here.
const KIND_IDS := {"bolt": W_BOLT, "lance": W_LANCE, "torp": W_TORP, "flak": W_FLAK, "pd": W_PD,
	"shell": W_SHELL, "ion": W_ION, "collision": W_COLLISION, "pure": W_PURE}

## THE DAMAGE TABLE: DAMAGE[kind][target class]. DESIGN.md A5.
## How to read it: take the ROW of the weapon kind that hits (bolt, lance,
## torp, ... in the W_* order above) and the COLUMN of the size class of
## what gets hit (small, medium, large, capital, structure, mothership,
## torpedo, in the SIZE_* order above). The number where they meet is a
## multiplier on the weapon's raw damage:
##   1.0 = normal damage, 0.5 = half, 2.0 = double, 0.0 = no damage at all.
## Example: a torpedo (row "torp") hitting a capital ship (column
## "capital") does x1.8, but against a small fighter only x0.35. So every
## weapon has jobs it is good at and jobs it is bad at.
## The last column ("torp") is used when a round hits an enemy torpedo.
## Only bolt, flak and PD rounds can hit torpedoes at all (Projectiles);
## the column says how much of their damage the torpedo takes.
## CombatScaling.final_amount() applies this table first, before the
## special rules below. Rules.damage_mult() reads one cell.
## The table and the multipliers below it, down to MINION_VS_MINION_MULT,
## are damage modifiers: they are read only while
## damage_modifiers_removed() is false.
const DAMAGE := [
	#  small medium large capital struct  mship  torp
	[1.0, 0.85, 0.6, 0.45, 0.5, 0.4, 0.6],   # bolt
	[0.8, 1.4, 0.9, 0.7, 0.6, 0.5, 0.0],     # lance
	[0.35, 1.0, 1.6, 1.8, 2.2, 2.0, 0.0],    # torp
	[1.4, 0.9, 0.25, 0.2, 0.3, 0.3, 1.5],    # flak
	[1.0, 0.5, 0.1, 0.05, 0.2, 0.1, 1.0],    # pd
	[0.5, 1.0, 1.3, 1.4, 1.8, 1.5, 0.0],     # shell
	[0.4, 0.9, 1.5, 1.6, 1.6, 1.5, 0.0],     # ion
	[1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.0],     # collision
	[1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0],     # pure (specials, scripted)
]

## Damage to asteroids by weapon kind, as a multiplier. Only weapons marked
## "cuts" in weapons.gd (capital-class shells and ion beams) can hurt rocks
## at all; kinds missing here count as 0. DESIGN.md A5.
## Note: only cutting BEAMS read this table (CombatBeamArea.beam(): an ion
## beam does x0.6 to a rock). A cutting shell is a round, and a round that
## hits a rock deals its full raw damage to it (ProjectilesImpact.hit()),
## so the shell entry here is not read at the moment.
const ASTEROID_MULT := {W_SHELL: 1.0, W_ION: 0.6}

## The mothership is "weak to large ships": damage to a mothership is also
## multiplied by this, picked by the ATTACKER's size class (small, medium,
## large, capital, structure, mothership, torpedo). Strike craft do x0.3,
## corvettes x0.8, frigates and capital ships x2.0, anything else x1.0.
## (Minions use MOTHERSHIP_MINION_MULT instead; see CombatScaling.)
const MOTHERSHIP_ATTACKER := [0.3, 0.8, 2.0, 2.0, 1.0, 1.0, 1.0]
## Damage from minions (the small computer-flown lane ships) to a
## mothership is x0.5: half.
const MOTHERSHIP_MINION_MULT := 0.5
## Minions chip turrets slowly: their damage to turrets is x0.35.
const TURRET_MINION_MULT := 0.35
## Minions are low-skill bots: their damage to pilot ships is x0.6, less
## than a pilot does, so pilots die mostly to other pilots, not to minions.
const MINION_VS_SHIP_MULT := 0.6
## Minion-against-minion damage is x1.8, so two waves that meet finish
## their fight fast (about 20 s), before the next wave arrives. At x1 these
## fights take about 40 s and waves pile up in the middle.
const MINION_VS_MINION_MULT := 1.8

# --- shields -------------------------------------------------------------------
# A pilot ship's shield is split into four "zones", one for each side. A
# hit drains only the zone on the side it came from (ShieldZones).

## Zone 0: the front (the nose).
const ZONE_FRONT := 0
## Zone 1: the rear (the tail).
const ZONE_REAR := 1
## Zone 2: the left side.
const ZONE_LEFT := 2
## Zone 3: the right side.
const ZONE_RIGHT := 3
# "Shield focus" is a setting the pilot picks: it moves more of the shield
# to one side of the ship.

## Focus 0: Balanced, every zone gets the same share.
const FOCUS_BALANCED := 0
## Focus 1: most of the shield on the front.
const FOCUS_FRONT := 1
## Focus 2: most of the shield on the rear.
const FOCUS_REAR := 2
## Focus 3: most of the shield on the left side.
const FOCUS_LEFT := 3
## Focus 4: most of the shield on the right side.
const FOCUS_RIGHT := 4
## The focus names shown on screen, by focus number.
const FOCUS_NAMES := ["Balanced", "Front", "Rear", "Left", "Right"]
## FOCUS_WEIGHTS[focus] = [front, rear, left, right]
## How each focus setting shares out the shield: each number is the
## fraction (0..1) of the ship's total shield that the zone may hold, and
## every row adds up to 1.0. Example: Front focus gives the front zone 50%,
## the rear 10% and each side 20% (ShieldZones).
const FOCUS_WEIGHTS := [
	[0.25, 0.25, 0.25, 0.25],
	[0.50, 0.10, 0.20, 0.20],
	[0.10, 0.50, 0.20, 0.20],
	[0.20, 0.20, 0.50, 0.10],
	[0.20, 0.20, 0.10, 0.50],
]
## Seconds, indexed by size class (small, medium, large, capital).
## After the pilot changes shield focus, they must wait this long before
## they can change it again (Ship). Big ships are slower. "Redirect" gear
## shortens it.
const FOCUS_COOLDOWN := [1.0, 2.0, 3.5, 5.0]
## How long (seconds) a pilot ship's shield waits after its last hit before
## it starts to refill, by size class (small, medium, large, capital). Stim
## Implant gear shortens the wait.
const SHIELD_DELAY := [3.5, 5.0, 6.0, 8.0]

# --- energy routing --------------------------------------------------------------
# "Energy routing" is a setting the pilot picks: where the ship's spare
# power goes. Each setting makes some things better and others worse
# (EnergyPool stores it; ShipStats and Ship use it).

## Routing 0: Balanced, everything normal.
const ENERGY_BALANCED := 0
## Routing 1: Weapons. Guns fire faster; shields refill slower; the ship is
## a little slower.
const ENERGY_WEAPONS := 1
## Routing 2: Shields. Shields refill twice as fast and block more; guns
## fire slower; the ship is a little slower.
const ENERGY_SHIELDS := 2
## Routing 3: Thrusters. Faster, nimbler and cheaper boosting; guns fire
## slower and shields refill slower.
const ENERGY_THRUSTERS := 3
## The routing names shown on screen, by routing number.
const ENERGY_NAMES := ["Balanced", "Weapons", "Shields", "Thrusters"]
## What each routing setting does. One entry per routing number, holding
## these values (1.0 = normal):
##   fire        rate of fire multiplier (1.25 = 25% faster)
##   regen       shield refill speed multiplier
##   sresist     EXTRA shield resistance, a 0..1 fraction that is ADDED to
##               the shield's own resistance on every hit (0.15 = the
##               shield blocks 15% more of each hit)
##   thrust      engine push and top speed multiplier
##   turn        turning speed multiplier
##   boost_cost  boost energy cost multiplier (0.6 = 40% cheaper)
## EnergyPool.m() reads one of these values.
const ENERGY_MODES := [
	{"fire": 1.0, "regen": 1.0, "sresist": 0.0, "thrust": 1.0, "turn": 1.0, "boost_cost": 1.0},
	{"fire": 1.25, "regen": 0.6, "sresist": 0.0, "thrust": 0.92, "turn": 0.96, "boost_cost": 1.0},
	{"fire": 0.85, "regen": 2.0, "sresist": 0.15, "thrust": 0.92, "turn": 0.96, "boost_cost": 1.0},
	{"fire": 0.85, "regen": 0.6, "sresist": 0.0, "thrust": 1.12, "turn": 1.08, "boost_cost": 0.6},
]
## After the pilot changes energy routing, they must wait this long
## (seconds) before they can change it again, by size class (small,
## medium, large, capital). "Redirect" gear shortens it (Ship).
const ENERGY_COOLDOWN := [1.5, 3.0, 5.0, 7.0]

# --- flight / collisions ----------------------------------------------------------
# ShipFlight uses these when a pilot ship bumps into something solid.

## Impacts slower than this do no damage; above it, damage scales gently.
## The speed is in world units per second.
const COLLISION_SAFE_SPEED := 220.0
## Crash damage for each world unit per second of speed above the safe
## speed: damage = (impact speed - 220) x 0.07, then times the size
## multiplier below (and lowered by the collision_resist stat of a ship, which no item carries since the Crash Couch was removed).
const COLLISION_DAMAGE_PER_SPEED := 0.07
## Bigger hulls hit harder (and have more hull to lose).
## Crash damage multiplier by size class (small, medium, large, capital).
const COLLISION_SIZE_MULT := [1.0, 2.5, 6.0, 12.0]
## Fraction of impact speed returned as a bounce (0.35 = 35%).
const COLLISION_BOUNCE := 0.35

# --- economy (DESIGN.md A7) -------------------------------------------------------
# There are two kinds of money, both counted in credits: each pilot's own
# credits (to buy ships and gear) and each team's shared treasury (for the
# admiral). Economy (economy.gd) pays most of these out. A feature module
# may change most of them for one match (see TUNABLES at the bottom).

## Credits every pilot has at the start of the match (PilotProfile).
const START_CREDITS := 700.0
## Credits in each team's treasury at the start of the match (TeamState).
const START_TREASURY := 1500.0
## Credits per second that every pilot always earns, even while dead or
## docked.
const PASSIVE_INCOME := 1.5
## The share of delivered ore that goes to the team treasury (0.6 = 60%;
## 1 ore is worth 1 credit). The other 40% is split evenly among the
## team's pilots who are not dead.
const ORE_TREASURY_SHARE := 0.6
## Extra pay for pilots who escorted a mining drone home: 0.2 = 20% of the
## ore it delivers, split among its escorts.
const ESCORT_BONUS := 0.2
## How close (world units) a friendly pilot ship must fly to a mining drone
## to count as one of its escorts (MiningDrone).
const ESCORT_RANGE := 1100.0
## Credits per second that each mothership always adds to its team's
## treasury (TeamState).
const MOTHERSHIP_SKIM := 3.0
## The base bounty (credits) for destroying an enemy pilot's ship.
const KILL_BASE := 100.0
## The bounty also includes this share of what the destroyed ship was worth
## (its hull and module prices): 0.12 = 12%.
const KILL_VALUE_SHARE := 0.12
## Helpers ("assists") on a pilot's ship kill share this part of the
## bounty, in equal parts. It comes out of the killer's pay, not on top: the
## killer keeps the rest (two thirds), so a kill with helpers pays exactly its
## bounty. With no helpers the killer gets the whole bounty. When no pilot
## made the killing blow (a turret, minion or monster did), the helpers share
## the whole bounty. (User test fork, T-25. This replaces ASSIST_SHARE, 0.5,
## which paid the helpers half the bounty ON TOP of the killer's bounty, so a
## kill with helpers paid 1.5 times. The constant and its tuned number
## "assist_share" are gone; no preset or variant ever set it.)
const KILL_ASSIST_SHARE := 1.0 / 3.0
## Helpers on a minion's last hit share this part of the minion's bounty, by
## their share of the damage (0.25 = a quarter). The pilot who made the last
## hit keeps the rest; with no helpers they keep all of it. It comes out of
## the bounty, never on top. (User test fork, T-25.)
const MINION_ASSIST_SHARE := 0.25
## To count as a helper on a ship, minion or monster kill, a pilot must have
## done at least this share of the recent damage (0.1 = 10%).
const ASSIST_MIN_FRACTION := 0.1
## "Recent" damage for ship kills, minion last hits and turret kills means
## hits in the last this many seconds. (Monster kills use 30 seconds.)
const ASSIST_WINDOW := 15.0
## Extra bounty (credits) for ending a kill streak: this much for every
## kill in the victim's streak after the first. A kill counts only from
## BOUNTY_GROW_DELAY seconds after it was made.
const SHUTDOWN_PER_STREAK := 50.0
## Seconds after a kill before its step counts in the killer's bounty (the
## bounty on a streak holder grows 5 s after each kill). A kill that is
## younger than this when the holder dies adds nothing.
const BOUNTY_GROW_DELAY := 5.0
## How many kills of a streak add nothing to the bounty, however old they
## are: 1 means the first kill of a streak grows nothing, the same as the
## old rule (streak minus 1).
const BOUNTY_GROW_FREE_KILLS := 1
## Credits shared by the enemy pilots who hit a turret in the last
## ASSIST_WINDOW seconds, when it is destroyed.
const TURRET_BOUNTY := 350.0
## Credits added to the destroying team's treasury for a turret.
const TURRET_TREASURY := 400.0
## Credits for the pilot who makes the killing blow on a repair bay.
const BAY_BOUNTY := 200.0
## Credits added to the other team's treasury for a repair bay.
const BAY_TREASURY := 250.0
## Credits for the enemy pilot who makes the killing blow on a mining drone.
const MINING_DRONE_BOUNTY := 35.0
## Three switches, each off by default, and their numbers (all tuned: TUNABLES, --tune). The kill pay: what a bought
## ship's kill pays its Admiral's funds, times what a pilot would have got (0 = off).
const ADMIRAL_KILL_PAY := 0.0
## Above 0: no cap on mining drones, and each takes one fleet place (0 = the cap of 14, no place).
const DRONE_FLEET := 0.0
## The computer Admiral's own most drones, read only with DRONE_FLEET on.
const AI_DRONE_CAP := 14.0
## Above 0: two small "home" ore fields by each mothership, on a map that writes them (the new map).
const HOME_FIELDS := 0.0
## The most free drones at home field A and at home field B; a drone a person sends has no limit.
const HOME_A_ROOM := 3.0
## The same for field B.
const HOME_B_ROOM := 2.0
## Ore the whole of field A grows back each second.
const HOME_A_REFILL := 8.0
## The same for field B.
const HOME_B_REFILL := 6.0
## Ore in one whole home field when full.
const HOME_STOCK := 1200.0
## Times a drone's cutting speed at a home field.
const HOME_CUT := 0.066
## A drone flies straight between a home field and its drop-off point when it is within this far (world units) of
## the point.
const HOME_STRAIGHT := 3000.0
## The tuned numbers of each switch: a match output key of a switch is written only when one of them is not its default.
const KILL_PAY_NAMES := ["admiral_kill_pay"]
## The names of the drone switch.
const DRONE_NAMES := ["drone_price", "drone_fleet", "ai_drone_cap"]
## The names of the home fields.
const HOME_NAMES := ["home_fields", "home_a_room", "home_b_room", "home_a_refill", "home_b_refill", "home_stock", "home_cut"]
## Credits for the pilot who makes the killing blow on a ward.
const WARD_BOUNTY := 30.0
## Credits for the enemy pilot who makes the killing blow on a repair drone
## (gear does not raise this one).
const REPAIR_DRONE_BOUNTY := 10.0
## Minion last-hit pay grows this much per 5 minutes.
## (0.05 = +5% of the minion's bounty for every full 5 minutes of match
## time.)
const MINION_BOUNTY_GROWTH := 0.05
## Selling gear or repair kits gives back this share of the price (0.5 =
## half).
const SELL_BACK := 0.5
## When you buy a different hull while docked, the old one trades in at this.
## (A share of its price: 0.5 = half.)
const HULL_TRADE_IN := 0.5
## Selling a module, or trading in a hull that has modules on it, gives back
## this share of each module's price (0.4 = 40%).
const MODULE_TRADE_IN := 0.4

# --- ace streaks -------------------------------------------------------------------
# A pilot who keeps scoring kills without dying becomes an "ace" for a
# while: a little faster and harder-hitting (Economy starts it, ShipStats
# applies it).

## Kills in a row (without dying in between) needed to become an ace.
const ACE_KILLS := 3
## How long (seconds) the ace bonus lasts. Every further kill starts it
## again.
const ACE_TIME := 25.0
## The ace's damage multiplier (1.12 = +12% damage).
const ACE_DAMAGE := 1.12
## The ace's top-speed multiplier (1.08 = +8% top speed).
const ACE_SPEED := 1.08

# --- respawn and strain --------------------------------------------------------------

## The respawn wait (seconds) at the very start of the match (MatchRules).
const RESPAWN_BASE := 6.0
## The extra respawn wait, in seconds, for every minute of match time. Late
## deaths cost real time, so winning a fight opens a window to attack.
## (Playtest: at 0.3 s per minute with a 20 s cap, the defenders were back
## before any attack arrived.)
const RESPAWN_PER_MINUTE := 0.9
## The respawn wait never grows past this (seconds). Gear such as the
## Ejection Seat then shortens it.
const RESPAWN_MAX := 50.0
## Respawn strain (TeamStrain): when many pilots of a team respawn in a
## short time, their mothership is overworked for a while. This is that
## time window, in seconds.
const STRAIN_WINDOW := 30.0
## This many respawns inside STRAIN_WINDOW start the strain. (User test
## fork: 2, which is 2 of the 5 pilots. It was 4 of 12, a third of the team.
## Only pilots count: the admiral's own ship being shot down does not.)
const STRAIN_RESPAWNS := 2
## How long (seconds) the strain lasts.
const STRAIN_TIME := 20.0
## While strained, the mothership's guns fire at this speed (0.6 = 60%),
## and its shield does not refill (Mothership).
const STRAIN_WEAPON_MULT := 0.6

# --- waypoint (admiral) ---------------------------------------------------------------
# The admiral can place a rally marker called the "waypoint". Friendly
# pilot ships inside its circle get small bonuses (ShipStats), and AI
# pilots gather there.

## The radius (world units) of the waypoint circle.
const WAYPOINT_RADIUS := 1200.0
## How long (seconds) a waypoint lasts once placed.
const WAYPOINT_TIME := 75.0
## Top-speed multiplier inside the circle (1.08 = +8%).
const WAYPOINT_SPEED := 1.08
## Shield refill multiplier inside the circle (1.25 = +25%).
const WAYPOINT_SHIELD_REGEN := 1.25
## Vision multiplier inside the circle (1.15 = +15%).
const WAYPOINT_VISION := 1.15

# --- vision ---------------------------------------------------------------------------
# "Fog of war": each team only sees what its own units can see (Vision,
# WorldVisibility).

## To work out what each team can see, the map is cut into square cells
## this many world units wide.
const VISION_CELL := 200.0
## Units this close to any friendly unit are always visible.
## (In world units. Wards have their own, smaller distance: Structures.WARD
## "stealth_radius".)
const VISION_TOUCH := 350.0
## How many times per second each team's vision is worked out again.
const VISION_HZ := 5.0
## How long a unit that fires from inside a cover patch (a gas cloud or a hidden
## pocket) is seen by everyone, in game ticks (one tick is 1/60 s, so 120 ticks
## are 2 seconds). Every shot from inside a patch starts the count again.
const COVER_REVEAL_TICKS := 120

# --- match ------------------------------------------------------------------------------

## Pilots on each team (WorldSetup makes this many for each side). The user
## test fork plays 6v6: 5 pilots in the field and the admiral's seat. Seats
## 0-4 are the pilots (PilotAI.ROLE_PLAN gives them their jobs); the
## admiral's seat comes right after them (ADMIRAL_SEAT).
const PILOTS_PER_TEAM := 5
## The seat number (PilotProfile.slot) of the admiral's own profile, the one
## the admiral launches a ship with: a human admiral's, or the computer
## admiral's (AdmiralField). It comes after the pilots' seats.
const ADMIRAL_SEAT := PILOTS_PER_TEAM
## Match time (seconds) from which a mothership may move: 1200 s = 20:00.
## Read it through move_unlock_time(), which lets a feature tune it.
const MOTHERSHIP_MOVE_UNLOCK := 1200.0

# --- AI pilots: the opening --------------------------------------------------------------
# How the computer pilots (both teams) play the first minutes (PilotGoals,
# PilotShopping). The numbers below are the rules; the spots they fly to
# are worked out in PilotGoals.

## The opening hold (seconds): for this long from the start of the match,
## every AI pilot stays near its own mothership, so a human player can get
## their bearings. After it, each pilot flies to its lane's anchor (its team's
## outer lane turret) and holds a spot behind it (see PilotGoals.opening_active()).
const AI_OPENING_HOLD := 10.0
## The latest the opening can last (seconds of match time). It normally ends
## earlier, when our first minion wave reaches the pilot's anchor;
## this limit is the safety net for a wave that never gets there (it was
## destroyed).
const AI_OPENING_MAX := 180.0

# --- a road to a point the nearest route dots do not see (the variant "move_dot") -----

## The most (world units) a road by a dot farther out may be longer than the road by the dot the planner would take; with no
## road by that dot, longer than the straight line. Beyond it the ship keeps the road it had: a squadron is not sent round
## the whole map (RouteGraph.path_level(), JungleBigFeature.plan_route()).
const MOVE_DOT_MAX_EXTRA := 15000.0

# --- variants (DESIGN.md A2: unclear conflicts are tested) ----------------------------
# Where the design left a choice open, the game can run either way. Each
# "variant" switch picks one of the options. The "C.." codes point at the
# matching entries in DESIGN.md.

## The default variant switches: switch name -> chosen option. Game copies
## them when it starts and answers Game.variant("name") from its copy. The
## command line can change them (for the game and the tests), for example
## --variant=retreat:none. (The options that lost their tests, C11 "jump",
## C12 "nodes_7", C13 "split" and C19 "siege" / "home", were taken out
## of the code; DESIGN.md keeps the results.) A switch that has a feature
## module (scripts/features/) installs it whenever its value is not the
## default here (FeatureRegistry); every default keeps the old rules (the
## launch name --preset=none) but damage_model's and order_hold's, "on" since 2026-12-23, and cpu_templates', move_free's,
## move_dot's and drone_stay's, "on" since 2026-12-24, deputy_hand's, "on" since 2026-12-25, and drone_hunt's, "on" since
## 2026-12-26. The standard rules are the pairs of CouncilPresets "pick" on top of these defaults.
const VARIANT_DEFAULTS := {
	## C11: what a mothership does the first time its hull drops to 35%
	## (see MothershipRetreat): "systems_failure" | "none" | "last_stand"
	## (LastStandFeature: shields refill and guns fire x1.5 for 45 s, then the
	## ship is "breached" and takes x1.25 damage for the rest of the match)
	"retreat": "systems_failure",
	## What the Escort Wing research does (docs/FUN_PLAN.md section 5;
	## EscortWingFeature): "extra" (today's game: one more Patrol Leader
	## per lane in every free wave) | "upgrade" (each wave keeps its size;
	## its first Patrol Leader gets +40% hull and +15% weapon range instead)
	"escort_wing": "extra",
	## endgame_closure fork (docs/FUN_PLAN.md section 5; every key is "off" by
	## default, so a match is today's game, except the ones the standard rules
	## turn on in CouncilPresets). Each value is listed in the header of its
	## feature module in scripts/features/.
	## Sieges that land (SiegeFixFeature): "off" | "gather3" | "full" | "stall"
	"siege_fix": "off",
	## Lane breach corvette (BreachFeature): "off" | "on" | "fulldmg"
	"breach": "off",
	## Mothership damage-rate cap (MsCapFeature): "off" | "on" | "full"
	"ms_cap": "off",
	## Fleet attrition after 40:00 (AttritionFeature): "off" | "on"
	"attrition": "off",
	## Surrender vote (SurrenderFeature): "off" | "vote" ("vote" is on in the
	## standard rules, CouncilPresets "pick"; the default here stays "off")
	"surrender": "off",
	## Extra super minion in a breached lane's waves (BreachExtraFeature):
	## "off" | "on"
	"breach_extra": "off",
	## Softer mothership (MsSoftFeature): "off" | "hull" | "shield" | "mult"
	"ms_soft": "off",
	## Fewer free minion waves late (WavesLateFeature): "off" | "slow" | "none"
	"waves_late": "off",
	## Late minions launch from the lane ends (LanespawnFeature): "off" | "on"
	"lanespawn": "off",
	## Weapon-aware target choice (EffFeature): "off" | "on"
	"eff": "off",
	## Mothership siege rule (MsNosmallFeature): "off" | "nosmall" (small
	## non-bomber ships stop sieging the mothership)
	"ms": "off",
	## combat_roles fork (FORK_MANIFEST.md in remake/). Every key below defaults to
	## "off", today's game.
	## E1, MinionCapFeature: "on" = a minion's hit on a pilot ship counts as
	## at most +15% strong (Reinforced Waves ignored for that hit); the cap
	## is a damage modifier, so "on" does nothing while the damage modifiers
	## are removed (the key still loads)
	"minion_cap": "off",
	## E2, EscortPdFeature: "on" = big ships' anti-strike-craft guns fire at
	## x(0.6 + 0.2 x support), shields x0.7 when alone; ESCORTED / ISOLATED
	"escort_pd": "off",
	## E4, RoutingPayoffFeature: "on" = holding Weapons / Shields / Thrusters
	## long enough charges a one-shot bonus
	"routing_payoff": "off",
	## E5, JungleBigFeature, REQ-CHANGE ("a jungle ... only small ships can
	## travel through"): "medium" = MEDIUM ships may use the jungle, "all" =
	## LARGE and CAPITAL too (wider gates and paths)
	"jungle_big": "off",
	## E6, ZoomMaxFeature, REQ-CHANGE (zoom lock close to the ship): "wide" =
	## the human camera may zoom out 1.5x further, "xwide" = 2x
	"zoom_max": "off",
	## Carry-overs, BomberRoleFeature: "seats" = seats 6 and 10 fly Fighters,
	## "torp" = Bomber pilots may also shoot a small enemy pilot ship, and
	## their torpedoes do x0.6 (not x0.35) to small craft (that number is a
	## damage modifier: not while the damage modifiers are removed), "both"
	"bomber_role": "off",
	## A1 Lane Slipstream (SlipstreamFeature, docs: FORK_MANIFEST.md): "off"
	## (today's game) | "on" (pilots behind their own team's front run up to
	## twice as fast on the lane, at most 1,000 u/s) | "flat" (every hull
	## runs at 1,100 u/s; REQ-CHANGE: heavier ships travel slower) | "probe"
	## (nobody slips; only the arrival times of big ships are measured)
	## The standard rules set "on" (council_presets.gd).
	"slipstream": "off",
	## A2 Forward Redeploy (RedeployFeature): "off" | "on" (hyperspace comes
	## right after the Frigate Facility in the admiral's plan, jumps may land
	## at a bay or a turret, 4 s spool, AI pilots jump to the front)
	"redeploy": "off",
	## A3 Recall (RecallFeature): "off" | "on" (the period key: a 8-12 s channel that
	## docks the ship from anywhere; AI pilots recall when far from home)
	"recall": "off",
	## A4 Size-scaled respawn (SizeRespawnFeature): "off" | "size" (the wait
	## is x0.6 / 0.85 / 1.1 / 1.3 for a small / medium / large / capital hull)
	"respawn": "off",
	## A5 Respawn at a forward site (RespawnSiteFeature): "off" | "bay" (the
	## new ship appears at a safe forward repair bay) | "waypoint" (at the
	## admiral's waypoint ring); REQ-CHANGE: kits are bought at the mothership
	"respawn_site": "off",
	## A6 Kits and gear sold at repair bays (BayShopFeature): "off" | "on";
	## REQ-CHANGE: kits are bought at the mothership
	"bay_shop": "off",
	## A7 Steeper late respawn curve (SteepRespawnFeature): "off" | "steep"
	## (6 s + 0.9 s per minute, at most 50 s  ->  8 s + 1.8 s per minute, at
	## most 90 s); DESIGN: the research rejected it
	"respawn_curve": "off",
	## Deep-dive option bayA (BayBackFeature): "off" | "on" (the AI admiral
	## places its repair bays 0.22 of the way down the lane, not 0.33)
	"bayA": "off",
	## Economy and comeback ideas (fork economy_comebacks; every one is off by
	## default and has its own feature module in scripts/features/).
	## C1 income from play (EconPlayFeature): "off" | "play" (slower passive
	## income, more pay for kills, turrets and minions, a bonus for pilots
	## near a destroyed turret)
	"econ": "off",
	## C2 accrued pilot bounties and comeback structure bounties
	## (ComebackBountiesFeature): "off" | "on" | "equal" (the same, but the
	## structure payout is split equally among all the team's pilots)
	## "on" is in the standard rules, CouncilPresets "pick"; the default here stays "off"
	"bounties": "off",
	## C3 Mk II gear tier (GearMk2Feature): "off" | "on"
	"gear_mk2": "off",
	## C4 buyback: pay to respawn at once (BuybackFeature): "off" | "on"
	"buyback": "off",
	## C5 Fleet Doctrine, a repeatable admiral research (DoctrineFeature):
	## "off" | "on"
	"doctrine": "off",
	## C6 catch-up income or shared team income (CatchupFeature): "off" |
	## "income" | "share"
	"catchup": "off",
	## C7 pilots mining (PilotMiningFeature): "off" | "hold" | "extractor"
	"pilot_mining": "off",
	## C8 the mothership weakens after big treasury spends
	## (MsSpendWeakFeature): "off" | "on"
	"ms_spend_weak": "off",
	## C9 push/morale meter that strengthens new minion waves
	## (MoraleFeature): "off" | "on"
	"morale": "off",
	## Fork teamfights_jungle (docs/FUN_PLAN.md section 5, fork D). Every key
	## defaults to "off" (today's game); "on" switches the idea on.
	## D1, GroupLateFeature: after 25:00 the third laners and the flex pilot
	## group on the push lane; junglers join sieges and defence. "off" | "on"
	"group_late": "off",
	## D2, SalvageCoreFeature: the carrier camp nearest the centre line in each
	## quarter becomes a Derelict Battleship; its last-hitter carries a
	## Salvage Core that strengthens friendly minions. "off" | "on"
	"salvage_core": "off",
	## D3, JungleScaleFeature: camps pay more and derelicts grow stronger in
	## 5-minute steps up to 30:00; AI junglers gank hurt pilots after 20:00. "off" | "on"
	"jungle_scale": "off",
	## D4, NodePersistFeature (owns the turret rebuild-lock lever): rebuild
	## lock 60 -> 150 s, rebuilt turrets start at 50% hull and repair a few
	## points a second (TurretData "mend"). "off" | "on"
	"node_persist": "off",
	## D5, EpicNeutralFeature (REQ-CHANGE: no timed events): a timed Derelict
	## Dreadnought at the middle of the map. "off" | "dreadnought" (a team boon) |
	## "elder" (as dreadnought, but the first kill after 30:00 grants the
	## Elder Core instead)
	"epic": "off",
	## D6, BeaconsFeature (REQ-CHANGE: no timed events / capture points):
	## two salvage beacons with a sensor-blackout reward. "off" | "on"
	"beacons": "off",
	## D7, Camp4Feature + MapBuilderJungle (DESIGN, map-generation change):
	## a fourth derelict camp per quarter. "off" | "on"
	"camp4": "off",
	## D8, FeatsFeature (DESIGN): early feats of strength and the 14:00
	## Vanguard reward. "off" | "on"
	"feats": "off",
	## Admiral command assets (fork admiral_command, F1, AdmiralAssetsFeature):
	## "off" | "on" (Sensor Sweep + Supply Drop) | "full" (also Mothership
	## Barrage) | "xray" (like "on", but the Sweep sees through asteroids:
	## REQ-CHANGE "players cannot see through asteroids")
	"assets": "off",
	## Bounty orders (F2, AdmiralOrdersFeature): "off" | "on" (the admiral pays
	## a bounty on an enemy turret or repair bay)
	"orders": "off",
	## Fortify (F3, FortifyFeature): "off" | "on" (a free admiral button that
	## makes our turrets and mothership take x0.2 damage for 4 s)
	"fortify": "off",
	## Reactive AI admiral and fleet-composition calls (F4, AdmiralSmartFeature):
	## "off" | "on" (AI-only: the build plan reacts to the enemy fleet and
	## the pilots' shopping lists follow a composition call)
	"admiral_smart": "off",
	## Mothership move rules (F5, MsMoveFeature): "off" | "early" (engines online
	## at 12:00 instead of 20:00) | "flying" (an admiral who flies their own
	## ship may order the move; REQ-CHANGE "moved by a docked admiral")
	"ms_move": "off",
	## Defenders' home-field vision (F6, HomeVisionFeature, DESIGN): "off" | "on"
	"home_vision": "off",
	## Mutiny / admiral swap (F7, MutinyFeature, REQ-CHANGE "locked into not
	## being the admiral"): "off" | "on"
	"mutiny": "off",
	## Extra treasury sinks for the AI admiral (deep-dive carry-over,
	## AdmiralSinksFeature): "off" | "fleet" (refresh wards; the value "fleet" is
	## kept so the presets load)
	"admiral_sinks": "off",
	## The old Fleet Command minion limit (FleetCapFeature), as a whole number written
	## as text. It loads and is ignored: nothing buys minions now, and the fleet limit
	## is RtsHulls.CAP_IN_FORCE.
	"fleet_cap": "30",
	## The AI lane's calibration switch, a test tool (AdmiralAI.tick()): "off" |
	## "on". "on" for a team makes that team's admiral draw ONE extra random
	## number at its first think, so the two runs of a seed with the switch on
	## for team 0 and then for team 1 become different matches (they measure how
	## big plain luck is). Nothing else changes; it has no feature module and is
	## never in a preset.
	"ai_calib": "off",
	## The AI lane's stuck-flak fix (PilotFlight.travel() step 1b, item C4): "off" |
	## "on". "on" for a team makes that team's big ships (a frigate or bigger) treat
	## a gap between two structures (a lane turret and its defense post, 300 apart)
	## that is narrower than the ship as a wall and fly round its end, instead of
	## flying into the gap and wedging there for the rest of the match. A per-team
	## AI switch: give it with --variant-team0 / --variant-team1; no feature module.
	"ail_c4_flak": "off",
	## The capital handling test switch (worked in ShipStats.recompute; the
	## module scripts/features/capital_handling.gd records its usage): "off" (today's game) | "on"
	## (the Destroyer and the Battlecruiser, both teams: main engine push x1.30,
	## side push, turn rate and kick cap x1.10; reverse push and top speed
	## unchanged). A test lever to measure handling, not a rule of play: for
	## offline test matches only (never an online match), set by the start
	## screen's "Capital handling (test)" button or --variant=capital_handling:on.
	## It may be on together with any other variant; stacking is reported, not barred.
	"capital_handling": "off",
	## The break turn test switch (PilotCombat.break_on()): "off" | "on". "on" makes every computer pilot of the
	## enemy team fly a break turn when a small craft sits on its tail, at every difficulty level; "off" leaves it
	## to the level table (Difficulty.BREAK_TURN: Hard, Very Hard and Extreme). No feature module. Set by the
	## start screen's "Break turn (test)" button or --variant=break_turn:on; the match header carries it.
	"break_turn": "off",
	## CS2, the ledger in the hangar (Ledger's door functions buy_part, part_sell_value and undo_newest): "off" (today's
	## game: the hangar buys and sells as before) | "on" (from CS2 S5: a part bought while docked sells back for all it
	## paid until the launch, for Rules.SELL_BACK of it after, and can be undone). Nothing reads it before CS2 S5; no feature module.
	"hangar_ledger": "off",
	## The wing shop (stage 4 part 2, slice 2): "off" (today's game: no Wing tab, and the commands buy_wing and sell_wing
	## refuse) | "on" (the hangar's Wing tab shows and a pilot buys and sells a wingman). Read by team (Squads.shop_on,
	## Game.variant_for). No feature module. Set by --variant=wing_shop:on; the match header carries it.
	"wing_shop": "off",
	## The camp fight (WingmanAI._camp_fight): "on" (the default: a wingman of a wing that follows or covers flies the wing's
	## own shape and shoots at the camp and its Scum Fighters, a torpedo ship only at the camp, only after the pilot's own hit
	## on them and only when it has no enemy to shoot) | "off" (the game before it: a wing waits in the jungle column while
	## its pilot fights a Scum camp). Read by team
	## (Game.variant_for). No feature module. Set by --variant=wing_camp:off; the match header carries it.
	"wing_camp": "on",
	## The computer Admiral's drone rule (AdmiralDroneRule, called from AdmiralAI.tick): "on" | "off". "on" (the
	## default) makes the computer Admiral send its free
	## mining drones to the ore nodes it may mine, each node up to its limit (the second number of the node's X/Y figure),
	## once per think, to the richest node below its limit that had no team loss in the last 150 seconds. It applies to every match
	## with a computer Admiral, online matches included. "off" plays the computer as it played before the rule.
	## Read by team (Game.variant_for), so a per-team option can switch one team's computer Admiral.
	"ai_drone_rule": "on",
	## The computer's passive templates (CS7, the cut form; PilotShopping.cpu_templates_on): "on" (the standard rule
	## since 2026-12-24: the computer pilots buy the for-sale parts of a
	## template picked from Builds.CPU_TEMPLATES by the match seed, the seat and the life, prefer the templates their
	## Admiral's composition call names, and may fly home for a missing template part) | "off" (the rules before it: they
	## buy by Builds.TEMPLATES). Today one part of those templates is on sale, Point defense (an extra gun, for corvettes
	## and larger), so the switch adds that one gun until more parts are on sale. Read by team (Game.variant_for). No
	## feature module. A recording plays the rule it was made with (Game._apply_recorded_model()); one whose header does
	## not name it plays "off".
	"cpu_templates": "on",
	## The damage model: "on" (the standard rule since 2026-12-23: every pilot
	## hull carries parts, ShipParts, and the ship function meter ShipMeter can read it) | "off" (the rules before it: only
	## the Flak Frigate, Ion Frigate, Destroyer and Battlecruiser carry parts). The one switch of the later stages too.
	## Read by team (Game.variant_for) at launch. No feature module. A recording plays the model it was made with
	## (Game._apply_recorded_model()).
	"damage_model": "on",
	## A person's order holds: "on" (the standard rule since 2026-12-23: a Move or an Attack a person gives ends the
	## squadron's goal, a squadron with nothing left stands where it is, their Attack ends when its target is lost, and
	## the changes that go with these) | "off" (the rules before it). It changes nothing for a computer's team. Read by
	## SquadronThink.person_rules(). No feature module. A recording plays the rule it was made with
	## (Game._apply_recorded_model()); one whose header does not name it plays "off".
	"order_hold": "on",
	## Mining drones stay:"on" (the standard rule since 2026-12-24: in the team of a human Admiral a mining drone without
	## an order keeps the first node it picks and waits there while it is dry, and a drone that was sent waits at its dry
	## node too) | "off" (a free drone picks anew each trip and a sent one does not wait, the rules of a recording that does
	## not name it). It changes nothing for a computer's team. Read by MiningDrone. No feature module. A recording
	## plays the rule it was made with (Game._apply_recorded_model()); one whose header does not name it plays "off".
	"drone_stay": "on",
	## A squadron on Defend or Hold shoots enemy mining drones: "on" (the standard rule since 2026-12-26: in the team of a
	## human Admiral a squadron at fire at will takes a seen enemy mining drone near its place when no ship or minion is in
	## reach) | "off" (the rules before it: ships and minions only). It changes nothing for a computer's team. Read by
	## SquadronThink.drone_rules(). No feature module. A recording plays the rule it was made with
	## (Game._apply_recorded_model()); one whose header does not name it plays "off".
	"drone_hunt": "on",
	## The same for a computer's team: "off" (the standard rule) | "on". Read by team (Game.variant_for), so one side can be
	## measured with --variant-team0. No feature module. A recording plays the rule it was made with
	## (Game._apply_recorded_model()); one whose header does not name it plays "off".
	"ai_hunt_drones": "off",
	## The safe way of a person's mining drones: "off" (the game before it) | "on" (the default: in the
	## team of a human Admiral a drone without an order works only a field whose road has no enemy the team knows of, waits
	## beside the mothership while there is none, and may turn once on the way out) | "all" (trials: a computer's team
	## too). Read by team (Game.variant_for) through DroneSafe. No feature module. A recording plays the rule it was made
	## with (Game._apply_recorded_model()); one whose header does not name it plays "off".
	"drone_safe": "on",
	## A ship the deputy launched comes back to the hand: "on" (the standard rule since 2026-12-25: a ship the deputy
	## launches for a human Admiral is theirs again on their first flying control, in flight; with the command view or board
	## open nothing their keys do reaches a ship the deputy flies; V with both closed is a flying control) | "off" (the game
	## before it: the launched ship has the computer's brain alone). Read by Deputy. No feature module. A recording plays
	## the rule it was made with (Game._apply_recorded_model()); one whose header does not name it plays "off".
	"deputy_hand": "on",
	## Roads through the drawn map's jungle: "on" (the map's "roads" are added to a second road map, World.map.route_ships,
	## that ships ask; a road over them is taken when it is flown sooner. Today they are two roads and their half-turn
	## partners, for strike craft and corvettes; the default) | "off" (the one road map, as before). Read by
	## team. Drones, wards, repair bays and the fields' labels keep the first road map either way. No feature module. A
	## recording plays the rule it was made with (Game._apply_recorded_model()); one whose header does not name it plays
	## "off".
	"jungle_roads": "on",
	## A person's order keeps out of rocks: "on" (since 2026-12-24: the point of a person's Move, Hold or Defend in a rock
	## goes to a free place near it) | "off" (the rules before it). Only with "order_hold" on, only for a person's team. Read by
	## SquadronThink.move_rules(). No feature module. A recording plays the rule it was made with
	## (Game._apply_recorded_model()); one whose header does not name it plays "off".
	"move_free": "on",
	## A person's squadron gets to a point the nearest route dots do not see: "on" (since 2026-12-24: under the person's own
	## Move or Hold of a point, not the Deputy's, a ship that was stopped on the last leg of its road, from a dot that does
	## not see the point at the ship's own width, takes a road that ends at the nearest dot within 8,000 that does, unless
	## that road is more than MOVE_DOT_MAX_EXTRA longer; a ship that is not stopped flies as before) | "off" (the rules before it). Only
	## with "order_hold" on, only for a person's team. Read by SquadronThink.dot_rules(). No feature module. A recording plays
	## the rule it was made with (Game._apply_recorded_model()); one whose header does not name it plays "off".
	"move_dot": "on",
	## The net under a person's Move: "off" (the default: built, not yet in the standard rules) | "on" (a Move that comes no
	## nearer on its way counts as blocked: the waiting order starts, else the squadron holds and tries again, and the alert
	## list says so). Only with "order_hold" on, only for a person's team. Read by SquadronThink.net_rules(). No feature
	## module. A recording plays the rule it was made with (Game._apply_recorded_model()); one whose header does not name it
	## plays "off".
	"move_net": "off",
	## Abandon ship (ShipWreck): "off" | "on" (with damage_model on, a Frigate, Destroyer or Battlecruiser carries one
	## escape Scout: J, and three seconds later the captain leaves in it; the empty ship is a wreck that explodes and pays).
	## Read by team (Game.variant_for) at launch. No feature module.
	"abandon_ship": "off",
	## The rule of the waves (WaveRule): a computer pilot does not fly at an enemy ship when a minion wave heavier than
	## its own side's stands there or round itself. "off" (the game before it) | "a" (from a weight of 3) | "a5" (from 5) |
	## "s" (a, but never where our ships outnumber theirs by 2 or more) | "c" (a, a ship in gun reach too, never a nearly
	## dead one) | "b" (the default: a, and it gives ground while it is pressed). Read by team (Game.variant_for) once a lane
	## think. No feature module. The words are checked (AIW_WORDS).
	"aiw_hunt": "b",
	## Giving ground in time (GroundRule): when a computer pilot gives ground, nose and guns on the enemy, engines away,
	## toward home. "off" (the default) | "d" (enemies two to one and shields below full) | "w" (a heavy enemy wave at
	## its place in the first 30 s after its launch) | "dw" (either) | "dwm" (dw, or at any time 5 enemy minions within
	## 900 and alone: no minion of ours there, no ship of ours within 1,500, no turret of ours in reach) | "run" (dw,
	## flown there nose first) | "n35", "n45" (no new rule: the soft retreat begins at that share of hull and shields). Read by team (Game.variant_for) once a
	## think. No feature module. The words are checked (AIW_WORDS).
	"aiw_ground": "off",
	## Where a computer pilot waits, and when it launches. "off" (the default) | "st" (its post stays on our side of an
	## enemy wave of weight 2 or more, or of any seen enemy minion while we have none out on the lane; a person's waypoint
	## still wins) | "t" (st, and it does not launch alone into a wave at the bow when a mate is due: 10 s at most, once a
	## docking). Read by team (Game.variant_for). No feature module. The words are checked (AIW_WORDS).
	"aiw_post": "off",
	## The computer Admiral's early ships (AdmiralProduction, step 7): "off" (the game before it) | "one" (the default: a
	## Fighter squadron right after the Research Module, and the Scouts wait for the second squadron) | "s3" (the same, then one after
	## every third step of the plan, after every step while a middle lane turret is missing, with the Fighter repeat
	## off) | "s2" (the same with every second step). Each runs until 10:00 and changes nothing for a person's team.
	## Read by team (Game.variant_for). No feature module.
	"aiw_fleet": "one",
	## Somebody comes home (TeamWaveCall): "off" (today's game) | "near" (when a wave of enemy minions that we do not hold
	## stands at our mothership, two to four computer pilots gather behind the hull and fight it together; a pilot far from
	## it is called when its flight home takes at most 30 seconds) | "far" (the same with 70 seconds). Read by team
	## (Game.variant_for), never FeatureRegistry.is_on_for(). No feature module.
	"aiw_home": "off",
	## A group out of a besieged bow (GroundRule.dock_tick()): "off" (today's game) | "g3" (while enemy minions or ships
	## stand before the launch point, the computer's docked pilots wait until three are ready and launch together, 20 s
	## at most) | "g4" (four) | "clear" (they wait until the bow is clear). It goes before the bell of aiw_home and the
	## wait of aiw_post's "t"; a jump to a bay or turret goes before it. Read by team (Game.variant_for). No feature
	## module. The words are checked (AIW_WORDS).
	"aiw_dock": "off",
	## Out of the mothership's guns (KeepRule): a computer pilot's strike craft that may not shoot the enemy mothership.
	## "off" (today's game) | "st" (its station stops short of the guns' ring, and it hunts and pushes nothing in there) |
	## "k" (st, and it takes no target there that it would have to fly to, stands off from one, and flies out when it is
	## inside) | "k2" (k with the smaller ring of the heavy battery). Never under a person's order. Read by team
	## (Game.variant_for). No feature module. The words are checked (AIW_WORDS).
	"aiw_keep": "off",
	## The computer Admiral and its mining drones: "off" (today's game) | "p" (the pause: once drone_pause_losses
	## drones are lost within drone_pause_window_s it orders no paid drone until drone_pause_quiet_s after that was
	## last true; the orders not paid yet are cancelled, the free drones still come) | "c" (the cover, AdmiralProduction)
	## | "pc" (both, each by its own sign). Nothing for a person's team. Read by team (Game.variant_for). No feature
	## module. The words are checked (AIW_WORDS).
	"aiw_drone": "off",
	## The middle keeps its pilots (TeamMidCall): "off" (today's game) | "front" (while our middle wave stands under 45
	## percent of its lane, the two middle pilots do not follow the computer Admiral's waypoint to another lane) | "save"
	## (for 120 s after a middle turret of ours has fallen, with one still left, before 20:00 and our hull whole, the
	## middle pilots and the jungle pilot hold at the next one, whatever the computer's waypoint says). A person's
	## waypoint and a person's order win. Read by team (Game.variant_for), never FeatureRegistry.is_on_for(). No
	## feature module. The words are checked (AIW_WORDS).
	"aiw_mid": "off",
	## How far from its place a bought squadron fights: "off" (today's game: the arrived mark falls when its leading ship
	## is more than 900 from the place) | "full" (a computer's squadron keeps the mark while it has an enemy, out to its
	## chase limit plus 900; not on an Attack, not in the move stance "hold", not while an enemy turret has one of its ships
	## as target). Never for a person's Admiral, with a Deputy too. Read by team (Game.variant_for). No feature module. The
	## words are checked (AIW_WORDS).
	"aiw_leash": "off",
	## A hurt wingman flies home by itself (WingmanAI), a person's own wing too: "off" (the game before it) | "home" (the
	## default: under WingmanAI.HURT_HOME of its hull it flies home until it is mended; "Cover me", "Attack my target", "Guard that ship"
	## and "Hold here" keep it out unless every engine is out). Read by the wingman's team (Game.variant_for) once a think,
	## and by the HUD and the Help for what a person sees. No feature module. The words are checked (AIW_WORDS).
	"aiw_wing": "home",
	## The computer Admiral's squadrons get to where they are sent: "off" (today's game) | "help" (help, and the
	## squadron that fills in for dead pilots, go only where they can be in time and stay until they have been there) |
	## "push" (a fleet that has gone past a lane's middle together does not turn back because a newcomer is still on its
	## way) | "both". Nothing for a person's team, with a Deputy too. Read by team (AdmiralFleet.arrive_word), never
	## FeatureRegistry.is_on_for(). No feature module. The words are checked (AIW_WORDS).
	"aiw_arrive": "off",
	## The computer Admiral's fleet guards the middle while that is being lost: "off" (today's game) | "mid" (after a
	## turret there falls or fell under half its hull, and while its road to the mothership lies open) | "turret" (after a
	## turret only). Nothing for a person's team, with a Deputy too. Read by team (TeamView.rule_word), once a think, never
	## FeatureRegistry.is_on_for(). No feature module. The words are checked (AIW_WORDS).
	"aiw_lane": "off",
	## The computer Admiral and a turret site of its middle that the enemy's waves have passed: "off" (today's game: the
	## turret is bought back) | "front" (not bought back while they have passed it) | "ship" (the same, and a Fighter
	## squadron is ordered in its place). The side lanes as today. "never" (a measuring word): no lane turret is bought back
	## at all, on any lane, wave or no wave, and no squadron is ordered for it. Nothing for a person's team, with a Deputy
	## too. Read by team (TeamView.rule_word), once a think, never FeatureRegistry.is_on_for(). No feature module. The
	## words are checked (AIW_WORDS).
	"aiw_rebuy": "off",
	## AI week: may a computer pilot's way home end at a repair bay before its ship is fit? "off" (today's: the stop
	## ends as soon as nothing is under half, and the ship flies on to the mothership) | "stay" (a stop that would end
	## only for that goes on while the ship still needs mending, is inside the bay's range with a drone for it, has
	## not been hit by an enemy for RepairData.BAY_CALM_S, and until PilotGoals.BAY_STAY_S after the word first kept
	## it; the way to a bay for a holed ship that will have been calm that long on arrival counts the seals at the calm bay's rate). Not for a
	## wingman, a bought ship's stand-in or a frigate. Read by team (Game.variant_for). No feature module.
	"aiw_bay": "off",
	## The computer Admiral's fleet finishes a mothership whose lane is open (no finished enemy lane turret on it that
	## the team knows of): "off" (today's game) | "hit" (the yard buys Bombers, the fleet goes to that lane and gathers
	## before the mothership, and once enough are together there it attacks). Nothing for a person's team, with a Deputy
	## too. Read by team (TeamView.rule_word), never FeatureRegistry.is_on_for(). No feature module. The words are
	## checked (AIW_WORDS). Its numbers are the finish_ rows of AdmiralProfileData.
	"aiw_finish": "off",
	## A computer's squadron whose road first leads away from its point is not "blocked": "off" (the old rule: a squadron
	## that is no SquadronRules.BLOCKED_GAIN nearer in a straight line after BLOCKED_TICKS is held for RETRY_TICKS) | "on"
	## (the default: held only if its leading ship has not moved BLOCKED_GAIN in that time either, as a person's squadron
	## already is under order_hold; SquadronRules.BLOCKED_EXCUSES times in a row at most, then held once as with "off").
	## Nothing while a person is Admiral, with a Deputy too. A recording that does not name it plays "off". Read by team
	## (SquadronThink.noblock_rules), never FeatureRegistry.is_on_for(). No feature module. The words are checked
	## (AIW_WORDS).
	"aiw_noblock": "on",
	## On an exact tie of the computer Admiral's goal lane: "off" (the first of top, middle, bottom) | "mid" (the default:
	## the first of middle, top, bottom, LaneInfluence.TIE_MID, as the profile row fleet_tie_mid does for one profile).
	## Never while a person is Admiral, whoever leads the fleet at the moment, a Deputy included. A recording that does not name it
	## plays "off". Read by team (Game.variant_for), never FeatureRegistry.is_on_for(). No feature module. The words are
	## checked (AIW_WORDS).
	"aiw_tie": "mid",
	## What the computer's jungle pilot does: "off" (today's: camps, and a corvette once it can) | "ship" (no corvette
	## first, the whole match) | "lane" (that, a lancer's ships, and from 10:00 the middle lane instead of the camps)
	## | "hunt" (no corvette, and from 10:00 it hunts enemy pilots between camps, JungleScaleFeature, with the jungle_scale
	## switch on). Never a person's pilot or a crew's. Read by team (PilotGoals.fifth_word), never FeatureRegistry.is_on_for(). No
	## feature module. The words are checked (AIW_WORDS).
	"aiw_fifth": "off",
	## May the computer's jungle pilot fly home for gear from far out? "off" (today's: a trip home for gear alone only
	## from within 9,000 of the mothership) | "far" (also from farther out, while it stands between two camps: its camp
	## fallen or none, no wave call or middle hold, not on a lane by aiw_fifth; the bank rule is today's). Never a
	## person's pilot, a wingman or a crew. Read by team (Game.variant_for). No feature module. The words are checked
	## (AIW_WORDS).
	"aiw_shop": "off",
	## Do a computer Admiral's bought squadrons answer a minion wave at its mothership? "off" (today's) | "home" (while
	## 8 or more enemy minions that the team sees, 6 more than its own, stand within the base alarm's radius, half of the
	## free squadrons in reach of the wave, at least one, meet it: AdmiralReactions._wave_act, WaveBell). Never a person's
	## Admiral, with a Deputy too; only while the profile's react_under_attack is on. A recording that does not name it
	## plays "off". Read by team (Game.variant_for). No feature module. The words are checked (AIW_WORDS).
	"aiw_fleetwave": "off",
	## Do a computer's ships answer a hit on a lane's defense post or home turret? "off" (today's) | "on" (while an enemy
	## hit it less than 3 s ago, the computer pilots of that lane within 9,000 and one bought squadron of a computer Admiral
	## go there: PilotSenses.threatened_place, PilotGoals._pick_station, AdmiralReactions._post_act). Never a person's ship,
	## order or squadron. A recording that does not name it plays "off". Read by team (Game.variant_for). No feature module.
	## The words are checked (AIW_WORDS).
	"aiw_postcall": "off",
	## Do a computer Admiral's squadrons that stand together shoot the enemy turret our minions are at? "off" (today's) |
	## "on" (the goal lane's first enemy turret, seen, with 3 or more of our minions in its range and 4,000 or more from the
	## enemy mothership's hull gets one Attack order from 2 or more squadrons within 4,000 of it; they go back when no
	## minion of ours is left in its range, or the hull is within 4,000 of it: AdmiralFleet.siege_turret). Never a
	## person's Admiral, with a Deputy too; only while the profile's fleet_play is on. A recording that does not name it
	## plays "off". Read by team (Game.variant_for). No feature module. The words are checked (AIW_WORDS).
	"aiw_siegehelp": "off",
}


## The words a rule of the computer's takes (a row of VARIANT_DEFAULTS): Game refuses any other word, so a misspelt
## one never plays as "off". Each such rule adds its row here: there is one AIW_WORDS and one word test in Game.
const AIW_WORDS := {"aiw_hunt": ["off", "a", "a5", "s", "c", "b"], "aiw_ground": ["off", "d", "w", "dw", "dwm", "run", "n35", "n45"],
	"aiw_post": ["off", "st", "t"], "aiw_fleet": ["off", "one", "s3", "s2"], "aiw_home": ["off", "near", "far"],
	"aiw_dock": ["off", "g3", "g4", "clear"], "aiw_keep": ["off", "st", "k", "k2"], "aiw_drone": ["off", "p", "c", "pc"],
	"aiw_mid": ["off", "front", "save"], "aiw_leash": ["off", "full"], "aiw_wing": ["off", "home"],
	"aiw_arrive": ["off", "help", "push", "both"], "aiw_lane": ["off", "mid", "turret"],
	"aiw_rebuy": ["off", "front", "ship", "never"], "aiw_bay": ["off", "stay"], "aiw_finish": ["off", "hit"], "aiw_noblock": ["off", "on"], "aiw_tie": ["off", "mid"],
	"aiw_fifth": ["off", "ship", "lane", "hunt"], "aiw_shop": ["off", "far"], "aiw_fleetwave": ["off", "home"], "aiw_postcall": ["off", "on"],
	"aiw_siegehelp": ["off", "on"]}


## Turn any size class into a list position 0..3 (small, medium, large,
## capital), for the lists that have only four entries. Structures,
## motherships and torpedoes (4..6) count as capital (3).
static func size_index(size_class: int) -> int:
	return clampi(size_class, 0, 3)


## The pace factor of a craft of size class `size_class`: SMALL_CRAFT_PACE for
## a small craft (size class 0), 1.0 for everything bigger. ShipStats (pilot
## ships), Minions.pace() (for a minion row without its own "pace") and
## SnubFighter multiply their top speed and pushes by it.
static func craft_pace(size_class: int) -> float:
	return SMALL_CRAFT_PACE if size_class == SIZE_SMALL else 1.0


## One cell of the damage table: the multiplier for weapon kind `kind` (a
## W_* number) hitting something of size class `target_class` (a SIZE_*
## number). CombatScaling, Projectiles, EffFeature and BomberRoleFeature call
## it, and only while the damage modifiers are kept: with them removed the
## table is never read.
static func damage_mult(kind: int, target_class: int) -> float:
	return float(DAMAGE[kind][target_class])


# --- tuned numbers that feature modules may change ---------------------------------------
# A feature module (scripts/features/, see FeatureRegistry) changes a number
# for its match by setting Game.tunables["name"] = value in its install().
# The code that uses the number asks tune("name", normal value). With no
# feature on, Game.tunables is empty and every number keeps its normal
# value, so the game plays exactly as before.

## Every tuned number a feature may change, by name: name -> what it is,
## its normal value and who reads it. FeatureRegistry warns about a name in
## Game.tunables that is not listed here (usually a typo). One more kind of
## entry is text, not a number: "tech_blurb:<research id>" replaces that
## research's description on the admiral board (Tech.blurb()).
const TUNABLES := {
	# The ore numbers (ResourceNode; the launch option --tune sets them for one match, see Game.read_tune_pairs).
	"ore_per_rock": "ore in one full rock, before the node's value (MapLayout.ORE_PER_ROCK, 1200; ResourceNode.rock_ore)",
	"ore_regen": "ore each rock regrows per second, times the node's value (MapLayout.ORE_REGEN, 6; ResourceNode.regen_per_second)",
	"node_value_scale": "multiplier on every ore node's value, which is the map file's value_milli over 1000 (1.0; ResourceNode.scaled_value)",
	# Economy: pay for pilots (Economy) and the treasury (Economy, TeamState).
	"passive_income": "credits per second every pilot always earns (PASSIVE_INCOME, 1.5; Economy.passive_income)",
	"mothership_skim": "credits per second a living mothership adds to its treasury (MOTHERSHIP_SKIM, 3; TeamState.tick)",
	"ore_treasury_share": "share of delivered ore that goes to the treasury; living pilots split the rest (ORE_TREASURY_SHARE, 0.6; Economy.deliver_ore)",
	"escort_bonus": "extra share of delivered ore that a drone's escorts split (ESCORT_BONUS, 0.2; Economy.deliver_ore)",
	"kill_base": "base bounty in credits for destroying a pilot ship (KILL_BASE, 100; Economy)",
	"kill_value_share": "share of the destroyed ship's value added to its bounty (KILL_VALUE_SHARE, 0.12; Economy)",
	"shutdown_per_streak": "extra bounty in credits per kill of the victim's streak after the first, whose delay is up (SHUTDOWN_PER_STREAK, 50; Economy)",
	"bounty_grow_delay": "seconds after a kill before its step counts in the killer's bounty; 0 pays every kill at once, the old rule (BOUNTY_GROW_DELAY, 5; Economy.grown_kills)",
	"kill_assist_share": "share of a ship bounty that the helpers split in equal parts, out of the killer's pay (KILL_ASSIST_SHARE, 1/3; Economy). It replaces \"assist_share\" (0.5 on top of the killer's pay), which is gone",
	"minion_assist_share": "share of a minion's bounty that the helpers split by their damage, out of the last hitter's pay (MINION_ASSIST_SHARE, 0.25; Economy)",
	"assist_min_fraction": "share of the recent damage a helper must have done, for ship, minion and derelict kills (ASSIST_MIN_FRACTION, 0.1; Economy)",
	"assist_window": "seconds of recent damage that count for ship, minion and turret kills (ASSIST_WINDOW, 15; Economy)",
	"minion_bounty_growth": "growth of the minion bounty per full 5 minutes of match time (MINION_BOUNTY_GROWTH, 0.05; Economy)",
	"turret_bounty": "credits that the attacking pilots split for a destroyed turret (TURRET_BOUNTY, 350; Economy)",
	"turret_treasury": "credits to the attacking team's treasury for a destroyed turret (TURRET_TREASURY, 400; Economy)",
	"bay_bounty": "credits to the pilot who destroys a repair bay (BAY_BOUNTY, 200; Economy)",
	"bay_treasury": "credits to the other team's treasury for a destroyed repair bay (BAY_TREASURY, 250; Economy)",
	"mining_drone_bounty": "credits to the enemy pilot who destroys a mining drone (MINING_DRONE_BOUNTY, 35; Economy)",
	"ward_bounty": "credits to the pilot who destroys a ward (WARD_BOUNTY, 30; Economy)",
	"repair_drone_bounty": "credits to the enemy pilot who destroys a repair drone (REPAIR_DRONE_BOUNTY, 10; Economy)",
	"derelict_reward_mult": "multiplier on every derelict camp's reward (1.0; Economy)",
	"derelict_assist_window": "seconds of recent damage that count for a derelict kill (30; Economy)",
	"derelict_last_hit_bonus": "extra share of a derelict's reward for the pilot who made the last hit (Jungle.LAST_HIT_BONUS, 0.25; Economy)",
	"insurance_base": "share of a destroyed ship's value paid back to its pilot, on top of insurance gear (0.0; Economy)",
	# Kill pay for the funds, drones in the fleet and the home fields (the constants above).
	"admiral_kill_pay": "times what a pilot would get that a bought ship's kill pays its Admiral's funds; 0 = nothing (ADMIRAL_KILL_PAY; Economy)",
	"drone_price": "credits for one mining drone (Structures.MINING_DRONE \"cost\", 200; Production)",
	"drone_fleet": "above 0: no cap on drones, each takes one fleet place (DRONE_FLEET, 0; Capacity)",
	"ai_drone_cap": "the computer Admiral's most drones, read only with drone_fleet on (AI_DRONE_CAP, 14; AdmiralAI)",
	"home_fields": "above 0: two small ore fields by each mothership (HOME_FIELDS, 0; MapBuilderNodes)",
	"home_a_room": "most free drones at home field A (HOME_A_ROOM, 3; WorldMining)",
	"home_b_room": "most free drones at home field B (HOME_B_ROOM, 2; WorldMining)",
	"home_a_refill": "ore home field A grows back a second (HOME_A_REFILL, 8; ResourceNode)",
	"home_b_refill": "ore home field B grows back a second (HOME_B_REFILL, 6; ResourceNode)",
	"home_stock": "ore in a full home field (HOME_STOCK, 1200; ResourceNode)",
	"home_cut": "times a drone's cutting speed at a home field (HOME_CUT, 0.066; ResourceNode)",
	# Respawn wait (MatchRules.respawn_time).
	"respawn_base": "respawn wait in seconds at the start of the match (RESPAWN_BASE, 6; MatchRules)",
	"respawn_per_minute": "extra respawn wait in seconds per minute of match time (RESPAWN_PER_MINUTE, 0.9; MatchRules)",
	"respawn_max": "the longest respawn wait in seconds, before gear (RESPAWN_MAX, 50; MatchRules)",
	# Turrets.
	"turret_hull": "multiplier on the full hull of both turret types; a rebuilt turret's mend in points stays (1.0; Turret.full_hull())",
	"turret_hull_outer": "multiplier on the full hull of a turret at an outer lane site, the designer's first (TurretData.SITE_HULL; Turret.hull_factor())",
	"turret_hull_inner": "the same at an inner lane site, the designer's middle one (TurretData.SITE_HULL)",
	"turret_hull_inhibitor": "the same at an inhibitor lane site, the designer's third one (TurretData.SITE_HULL)",
	"turret_hull_back": "multiplier on the full hull of a turret bought back, on every node, instead of its site's; above 0 only (TurretData.BACK_HULL)",
	"turret_hull_twin": "multiplier on the full hull of each turret of a pair, on top of its site's or the back number; above 0 only (TurretData.TWIN_HULL)",
	"turret_pair": "above 0, the inhibitor lane sites have a pair of turrets, one on each side of the lane line; 0 = off (TurretData.PAIR)",
	"turret_face": "above 0, a turret on a lane site faces along its lane toward the enemy's end; 0 = off (TurretData.FACE)",
	"turret_rate_outer": "multiplier on the rate of fire of a turret at an outer lane site (TurretData.SITE_RATE; Turret.rate_factor())",
	"turret_rate_inner": "the same at an inner lane site, the designer's middle one (TurretData.SITE_RATE)",
	"turret_rate_inhibitor": "the same at an inhibitor lane site, the designer's third one (TurretData.SITE_RATE)",
	"turret_rate_back": "multiplier on the rate of fire of a turret bought back, instead of its site's; above 0 only (TurretData.BACK_RATE)",
	"turret_kit": "strength of a lane turret's batteries at the inner and inhibitor sites: 0 = none, above 0 (at most 1) they are built and it is their damage factor (TurretData.KIT, SITE_KIT)",
	"turret_size_inner": "radius factor of a turret at an inner lane site, the designer's middle one; above 0 only (TurretData.SITE_SIZE; Turret.site_size())",
	"turret_size_inhibitor": "the same at an inhibitor lane site, the designer's third one (TurretData.SITE_SIZE)",
	"rebuild_lock": "seconds an ore node stays locked for building after a turret there is destroyed (TurretData.REBUILD_LOCK, 60; Turret.on_killed)",
	# The AI admiral's sieges (AdmiralSiege) and their meeting points (TeamSiege).
	"siege_start": "match time in seconds before which the AI declares no siege (AdmiralSiege.START_TIME, 1200)",
	"siege_min_healthy": "big ships over half hull the AI needs to declare a siege (AdmiralSiege.MIN_HEALTHY, 2)",
	"siege_power_edge": "our fleet strength must be at least this many times theirs to declare a siege (AdmiralSiege.POWER_EDGE, 1.2)",
	"siege_ms_hurt": "...unless the enemy mothership's hull fraction is at or below this (AdmiralSiege.MS_HURT, 0.6)",
	"siege_gather_count": "big ships massed at the staging point that start the assault (AdmiralSiege.GATHER_COUNT, 2)",
	"siege_gather_time": "seconds of gathering after which whoever is there attacks (AdmiralSiege.GATHER_TIME, 45)",
	"siege_gather_radius": "world units from the staging point that count as massed (AdmiralSiege.GATHER_RADIUS, 3000)",
	"siege_contact_dist": "world units from the enemy mothership's hull that count as contact (AdmiralSiege.CONTACT_DIST, 3000)",
	"siege_stall_time": "seconds after contact at which the stall check is made (AdmiralSiege.STALL_TIME, 120)",
	"siege_stall_frac": "hull fraction the enemy mothership must have lost by then, or the assault is called off (AdmiralSiege.STALL_FRAC, 0.15)",
	"siege_no_contact_time": "seconds of assault without contact after which it is called off (AdmiralSiege.NO_CONTACT_TIME, 300)",
	"siege_cooldown": "seconds after a call-off before the AI may declare another siege (AdmiralSiege.COOLDOWN, 60)",
	"siege_follow_dist": "world units the enemy mothership may be off the siege lane before the siege follows it (AdmiralSiege.FOLLOW_DIST, 4000)",
	"siege_stage_frac": "how far along the lane the staging point is, as a fraction (TeamSiege.SIEGE_STAGE, 0.6)",
	"siege_stage_gap": "world units the staging point stays short of the enemy mothership at least (TeamSiege.SIEGE_STAGE_GAP, 7000)",
	"siege_assault_gap": "world units the assault point is short of the enemy mothership (TeamSiege.ASSAULT_GAP, 4500)",
	# Defending the base (TeamDefense).
	"defend_radius": "world units from our mothership's hull at which enemy big ships set off the defend call (TeamDefense.DEFEND_RADIUS, 7000; at most TeamDefense.FORWARD_DEFEND_RADIUS, 4000, while the mothership is parked away from home)",
	# Moving the mothership.
	"mothership_move_unlock": "match time in seconds from which motherships may move (MOTHERSHIP_MOVE_UNLOCK, 1200; move_unlock_time())",
	"mothership_move_gap": "seconds between the AI admiral's advance moves of the mothership (AdmiralMothershipMover.MOVE_GAP, 120)",
	"mothership_advance_frac": "how far up the mid lane the AI moves the mothership, as a fraction (AdmiralMothershipMover.ADVANCE_FRAC, 0.35)",
	"mothership_move_needs_dock": "true = an admiral must be docked (not flying a ship) to order a mothership move (AdmiralCommand.move_blocker; default true)",
	# Minion waves (MinionDirector).
	"wave_interval": "seconds between free minion waves (Minions.WAVE_INTERVAL, 35; MinionDirector)",
	# Damage to a mothership from large and capital pilot ships (CombatScaling).
	# Read only while the damage modifiers are kept (DAMAGE_MODIFIERS_REMOVED).
	"mothership_attacker_large": "damage multiplier against a mothership for hits from large and capital pilot ships (MOTHERSHIP_ATTACKER, 2.0; CombatScaling)",
	# Pilot torpedoes (BomberRoleFeature, the bomber_role variant). Read only
	# while the damage modifiers are kept.
	"torp_small_mult": "damage multiplier of a PILOT's torpedo against small craft (the torp row of DAMAGE, 0.35; BomberRoleFeature)",
	# The old Fleet Command minion limit (FleetCapFeature, the fleet_cap variant); nothing reads it now.
	"fleet_cap": "old limit on bought minions, ignored (Minions.CONTROL_CAP, 30; Minions.control_cap())",
	# The hyperspace spool-up as the Hyperspace Module's card shows it (RedeployFeature).
	"hyperspace_spool": "seconds a hyperspace launch spools up, for the Hyperspace Module's card text only (World.HYPERSPACE_SPOOL, 6; Tech.facility_blurb(); RedeployFeature sets its own SPOOL, 4)",
}


## Feature hook: the value of tuned number `name` for this match. Returns
## Game.tunables[name] when a feature module set it, otherwise
## `default_value`: the normal number, which the caller passes in, as in
## Rules.tune("kill_base", Rules.KILL_BASE). With no feature on, the list
## is empty and the normal number comes straight back. Callers wrap it in
## float() or int(). Read a number once before a loop rather than for every
## unit inside it. TUNABLES lists every name.
static func tune(name: String, default_value: Variant) -> Variant:
	var t: Dictionary = Game.tunables
	if t.is_empty():
		return default_value
	return t.get(name, default_value)


## Is the kill pay on, and how much of a pilot's pay does it give (0 = off)?
static func kill_pay() -> float:
	return float(tune("admiral_kill_pay", ADMIRAL_KILL_PAY))


## Is the drone switch on (no cap, a fleet place for each drone)?
static func drone_fleet() -> bool:
	return float(tune("drone_fleet", DRONE_FLEET)) > 0.0


## The price of one mining drone in credits.
static func drone_price() -> float:
	return float(tune("drone_price", Structures.MINING_DRONE["cost"]))


## Is one of the tuned numbers `names` (each in Game.TUNE_NAMES) not at its default in this match?
static func part_changed(names: Array) -> bool:
	for n: String in names:
		var d := float(Game.TUNE_DEFAULTS[n])
		if float(tune(n, d)) != d:
			return true
	return false


## Match time (seconds) from which the motherships may move:
## MOTHERSHIP_MOVE_UNLOCK (1200 s = 20:00), unless a feature tuned
## "mothership_move_unlock". AdmiralCommand, MothershipDrive and AdmiralAI
## ask this, so they always agree.
static func move_unlock_time() -> float:
	return float(tune("mothership_move_unlock", MOTHERSHIP_MOVE_UNLOCK))
