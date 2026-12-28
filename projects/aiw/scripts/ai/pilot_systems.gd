class_name PilotSystems
extends RefCounted
## WHAT THIS IS: the AI pilot's hand on the ship's power switches (a part of
## PilotAI): energy routing (send extra power to weapons, shields or
## thrusters) and shield focus (move most of the shield to the side that is
## being shot at).
##
## HOW IT WORKS: after every think, set_energy_and_shields() picks:
##   - energy: when retreating or below the low-hull share of hull, shields if
##     we were just hit, else thrusters; otherwise weapons while we really
##     fight a target (not one we only fly past on the way home, nor a push
##     target that is still far away), thrusters when the goal is far, and
##     balanced the rest of the time;
##   - shield focus: the side facing the nearest threat (an enemy ship,
##     turret or minion within the threat range that our team sees, just after a
##     hit an unseen one too, or the jungle monster we are fighting)
##     when we were just hit, or always for large and capital ships;
##     otherwise balanced.
## A ship with energy pools (rule variant energy_pools) has no routing: the same
## tests give a mood (rest, travel, fight, flee, flee just hit), and the pools'
## priorities of that mood are asked for (PilotEnergyRules.POOLS), by every
## pilot whatever their skill. A mood as urgent or more is taken at once; a
## calmer one only after a hold, so a target that comes and goes does not make
## the priorities flicker.
## Such a ship's pilot also works the overcharge, by every pilot alike (the
## numbers are PilotEnergyRules.POOLS):
##   - off at once when the main pool is under "over_off" or we are fleeing;
##   - it starts only with "over_on" of the main pool; once on, "over_off" is
##     enough to stay;
##   - else the guns, while we fight a target within reach of a paying gun
##     (not knocked out, no double fire running) and "over_lead" more;
##   - else the shields, while they would refill, are under 80% and no enemy
##     is near (the Vent's own test);
##   - else off. Every switch but the one at once waits "over_hold" after the
##     last. Never the engines: overcharge gives them no more top speed.
## A pilot touches the switches by skill (both numbers are 0.0, so all do): energy routing needs a skill above
## the energy skill number, shield focus a skill above the focus skill number.
## (PilotEnergyRules holds those two numbers, the low-hull share, the far-goal
## distance and the threat range: one row, read once per think. Rules.ENERGY_*
## and Rules.FOCUS_* list the settings. The ship only switches when its switch
## cooldown is over, and each switch starts a new cooldown; a request made during
## the cooldown is dropped, but the brain asks again on its next think.)
##
## WHO USES IT: PilotAI._think() calls set_energy_and_shields() at the end
## of every think. It fills ShipControls.energy_request (or priority_request,
## with energy pools) and focus_request.

## The moods of a ship with energy pools, in rising order of urgency: the rows of PilotEnergyRules.POOLS "moods".
enum Mood { REST, TRAVEL, FIGHT, FLEE, FLEE_HIT }

## The pilot brain this part belongs to (we read its state, target, goal
## and skill). It is reached through a weak link: see `_ai_ref`.
## Speed: every use of `ai` goes through the weak link (a small lookup), so each function below looks it up once into a local, `brain`, and uses that.
var ai: PilotAI:
	get:
		return _ai_ref.get_ref() as PilotAI

## A "weak" link to the brain. The brain holds this part with a normal
## (strong) link. If the part held the brain strongly too, each would keep
## the other alive forever and Godot could never free them (a memory leak).
## A weak link points at the brain without keeping it alive.
var _ai_ref: WeakRef

## With energy pools: the held mood, the tick it was last taken, and the ship it was taken for.
var _mood := Mood.REST
var _mood_tick := 0
var _mood_uid := -1
## With energy pools: the tick this pilot last switched overcharge, and the ship it did it on.
var _over_tick := 0
var _over_uid := -1


## Remember which brain we belong to.
func _init(owner: PilotAI) -> void:
	_ai_ref = weakref(owner)


## Energy routing and shield focus for this think (see HOW IT WORKS).
func set_energy_and_shields(ship: Ship) -> void:
	var brain := ai
	var world := brain.world
	var c := ship.controls
	var rules := PilotEnergyRules.row(brain.profile)
	var low_hull := float(rules["low_hull"])
	var far_goal := float(rules["far_goal"])
	var threat_range := float(rules["threat_range"])
	# "Just hit" = any damage in the last 1.5 seconds.
	var hit_recently := world.time - ship.last_damage_time < 1.5
	var fighting := brain.target != null and is_instance_valid(brain.target)
	# Only a target we really fight counts: not one we fly home past, nor a
	# push target still far away (PilotCombat travels to that one instead).
	if fighting:
		fighting = brain.state != "home" and not brain.combat.target_far(ship)
	# Step 1: energy. Retreating or below the low-hull share: shields while
	# under fire, else thrusters to get away. Fighting: weapons. Farther from the
	# goal than the far-goal distance: thrusters.
	# With energy pools the same tests give a mood, and a squadron on its order Retreat counts as leaving. So does a
	# fall-back that PilotCombat flies away on: a small ship's, or one with every aimed gun out (it includes the fall-back
	# of a hurt ship that is badly outnumbered).
	var away := brain.state == "retreat"
	if ship.pools != null:
		away = brain.leaving() or (brain.fallback_t > 0.0 and (ship.is_small() or brain.no_gun))
	var want_energy := Rules.ENERGY_BALANCED
	var mood := Mood.REST
	if away or ship.hull_frac() < low_hull:
		want_energy = Rules.ENERGY_SHIELDS if hit_recently else Rules.ENERGY_THRUSTERS
		mood = Mood.FLEE_HIT if hit_recently else Mood.FLEE
	elif fighting:
		want_energy = Rules.ENERGY_WEAPONS
		mood = Mood.FIGHT
	elif ship.global_position.distance_to(brain.goal) > far_goal:
		want_energy = Rules.ENERGY_THRUSTERS
		mood = Mood.TRAVEL
	if ship.pools != null:
		_ask_priorities(ship, mood)
		_ask_overcharge(ship)
	elif brain.skill > float(rules["energy_skill"]):
		c.energy_request = want_energy
	# Step 2: face the shields toward whoever is shooting at us. We turn the
	# threat's position into the ship's own frame (as if the ship always
	# pointed east) to find which side it is on: front, rear, left or right.
	# (A pilot without the skill asks for nothing, so nothing is looked for.)
	if brain.skill <= float(rules["focus_skill"]):
		return
	var want_focus := Rules.FOCUS_BALANCED
	# Only a ship just hit, or a large one, turns its shields to a threat: for every other one the answer is Balanced
	# whoever is near, so the search for a threat is made only when it counts.
	if hit_recently or ship.size_class >= Rules.SIZE_LARGE:
		# Only enemies our team sees; but a hit is felt, so just after one the unseen count too.
		var threat := world.nearest_enemy(ship.global_position, threat_range, ship.team, func(u: Unit) -> bool: return (hit_recently or u.visible_to(ship.team)) and (u.kind == Unit.K_SHIP or u.kind == Unit.K_TURRET or u.kind == Unit.K_MINION))
		# nearest_enemy() skips neutral units, so a jungler hit by a derelict or a
		# snub fighter found no threat: use the monster we are fighting when it is
		# close.
		if threat == null and brain.target != null and is_instance_valid(brain.target) and brain.target.team == Rules.NEUTRAL and brain.target.global_position.distance_to(ship.global_position) < threat_range:
			threat = brain.target
		if threat != null:
			var local := ArmourSections.from_spine((threat.global_position - ship.global_position).rotated(-ship.rotation), ship.spine_len, ship.spine_off)
			var zone := ShieldZones.zone_for_local(local)
			want_focus = [Rules.FOCUS_FRONT, Rules.FOCUS_REAR, Rules.FOCUS_LEFT, Rules.FOCUS_RIGHT][zone]
	# Ask only when it differs from the current focus.
	if want_focus != ship.shields.focus:
		c.focus_request = want_focus


## With energy pools: hold `mood` (see HOW IT WORKS) and ask for the held mood's priorities when the ship's differ.
func _ask_priorities(ship: Ship, mood: Mood) -> void:
	var rules: Dictionary = PilotEnergyRules.POOLS
	var now := ai.world.tick_count
	if ship.uid != _mood_uid or mood >= _mood or now - _mood_tick >= int(rules["mood_hold"]):
		_mood = mood
		_mood_tick = now
		_mood_uid = ship.uid
	var row: Array = rules["moods"][_mood]
	var word := int(row[0]) + 4 * int(row[1]) + 16 * int(row[2])
	if word != ship.pools.priority_word():
		ship.controls.priority_request = word


## With energy pools: ask for the overcharge the held mood and the ship's state want, when it differs from what stands
## (see HOW IT WORKS). Called after _ask_priorities(), which holds the mood.
func _ask_overcharge(ship: Ship) -> void:
	var rules: Dictionary = PilotEnergyRules.POOLS
	var brain := ai
	var pools := ship.pools
	var now := brain.world.tick_count
	var main := float(pools.main.mp) / float(maxi(1, pools.main.cap_mp))
	var want := -1
	var at_once := main < float(rules["over_off"]) or _mood == Mood.FLEE or _mood == Mood.FLEE_HIT
	# Starting takes more of the main pool than staying on.
	if not at_once and main >= float(rules["over_off"] if pools.over >= 0 else rules["over_on"]):
		if _mood == Mood.FIGHT and _guns_near(ship, float(rules["over_lead"])):
			want = EnergyPoolRules.GUNS
		elif ship.shields.fraction() < 0.8 and ship.shields.wants_refill(1.0 / 60.0, ship.shield_delay_bonus) \
				and PilotVent._nobody_near(ship, brain.world, float(PilotVentRules.row(brain.profile)["safe_range"])):
			want = EnergyPoolRules.SHIELDS
	if want == pools.over:
		return
	if not at_once and ship.uid == _over_uid and now - _over_tick < int(rules["over_hold"]):
		return
	ship.controls.over_request = want + 1
	_over_tick = now
	_over_uid = ship.uid


## Is the pilot's target within the reach of one of the ship's guns that pay energy and are not knocked out, and `lead`
## world units more? Never while a Destroyer's double fire runs: its guns get no bonus then (Ship._weapons()).
func _guns_near(ship: Ship, lead: float) -> bool:
	var target := ai.target
	if target == null or not is_instance_valid(target) or not target.alive:
		return false
	if ship.special_t > 0.0 and String(ship.def.get("special", "")) == "overcharge":
		return false
	var d: float
	if target is Mothership:
		d = (target as Mothership).hull_dist(ship.global_position)
	else:
		d = ship.global_position.distance_to(target.global_position) - target.radius
	for m: WeaponMount in ship.mounts:
		if float(m.def.get("energy", 0.0)) > 0.0 and not ship.gun_is_out(m) and d <= m.reach * ship.range_mult + lead:
			return true
	return false
