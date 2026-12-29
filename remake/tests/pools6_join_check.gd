extends "res://tests/pools1_check.gd"
## WHAT THIS IS: the check of the join of the energy pools (rule variant energy_pools) with the rest of the game: the gun
## loop of a ship with no parts, the Vent in a recording, the guard lines of a ship's tick, the computer pilots' drift and
## flight from a fight, the readout's watch list, the computer's boosts in a Vent (the break turn keeps its boost), the picked system in a replay, the
## Lance approach's boost (rule variant lance_role) and the pool keys on a ship the Deputy flies. Each case prints a
## REACHED count (how often its match got as far as the case needs; 0 is a fail) and one PASS or FAIL line per check, and
## the run ends with "pools6_join_check: N failures (M checks)".
##
## HOW IT WORKS: set up as pools1_check, whose helpers it uses: the match is frozen and real ships are worked by hand. The
## Deputy cases build matches of their own with the helpers of depback1_check (an Admiral's seat, the Deputy launching or
## taking over the ship). Cases named "(control)" hold without the fix they stand beside.
##
## HOW TO RUN IT ("godot" is the Godot console program, started from the folder that holds remake/):
##   godot --headless --path remake --fixed-fps 60 -- --auto --role=admiral --seed=1 --no-jungle
##     --variant=energy_pools:on,damage_model:off --test=pools6_join_check
##
## WHO USES IT: main.gd loads it for --test=pools6_join_check (it calls setup()).

## The check whose Admiral scenes the Deputy cases are built with.
const SCENES_PATH := "res://tests/depback1_check.gd"
## How many checks a run makes.
const EXPECTED := 39


## A controller that runs `step` each tick and counts as a computer's.
class Hand extends RefCounted:
	var step: Callable

	func flies_by_computer() -> bool:
		return true

	func update(ship: Ship, _dt: float) -> void:
		step.call(ship)


## The Deputy check, held for its scene builders (never set up as a test of its own).
var _dep: Node = null
## A place on the open lane between the motherships, and the lane's direction there (_find_lane()).
var _lane := Vector2.ZERO
var _dir := Vector2.RIGHT


## Run the cases, print the verdict and quit.
func _run() -> void:
	for _i in 30:
		await get_tree().process_frame
	world.asteroids.alive.fill(0)
	world.asteroids.queries.reset_clear()
	print("pools6_join_check: energy pools %s, damage model %s" % [Game.variant("energy_pools"), Game.variant("damage_model")])
	_case_k1()
	_case_k2()
	_case_k3()
	_case_k4()
	_case_k5()
	_case_k6()
	_case_k7()
	_case_k8()
	_find_lane()
	_case_k12()
	_case_k13()
	_case_k14()
	_dep =(load(SCENES_PATH) as GDScript).new() as Node
	add_child(_dep)
	_dep.set("world", world)
	_case_k9()
	_case_k10()
	_case_k11()
	if checks != EXPECTED:
		failures += 1
		print("FAIL count: %d checks ran, %d wanted" % [checks, EXPECTED])
	print("pools6_join_check: %d failures (%d checks)" % [failures, checks])
	get_tree().quit()


## Print how often case `id` got as far as it needs.
func _reach(id: String, n: int) -> void:
	print("pools6_join_check: REACHED %s %d" % [id, n])


## A launched ship of hull `hid` of team 1 under that team's own rules `rules`, with no controller.
func _launch_under(hid: String, rules: Dictionary) -> Ship:
	Game.team_variants[1] = rules
	var p := PilotProfile.new("J%d" % world.profiles.size(), 1, 20 + world.profiles.size(), false)
	p.hull_id = hid
	world.profiles.append(p)
	var s := world.launch(p)
	Game.team_variants[1] = {}
	s.controller = null
	_hold(s, _mid)
	world.registry.rebuild_hashes()
	return s


## A brain for ship `s` with an enemy Fighter `ahead` world units in front of it, seen and targeted. Returns [brain, foe].
func _brain_with_foe(s: Ship, ahead: float) -> Array:
	var foe := _launch("fighter", false, 0, _mid + Vector2(ahead, 0.0))
	foe.visible_mask |= 1 << s.team
	world.registry.rebuild_hashes()
	var brain := PilotAI.new(world, s.profile)
	brain.skill = 1.0
	brain.target = foe
	brain.state = "push"
	return [brain, foe]


# --- J1: the gun loop of a ship with no parts -----------------------------------------------------------------------

func _case_k1() -> void:
	var name := "k1 a Fighter with no parts holds fire for 20 s: it still shoots at the end and its guns' pool has been below full"
	var s := _launch("fighter", true)
	var usable: bool = s.parts == null and s.get("pools") != null
	var early := 0
	var late := 0
	var low := 1000000000
	if usable:
		var p: Object = s.get("pools")
		for t in 1200:
			_hold(s, _mid)
			s.controls.fire = true
			var before := world.projectiles.count()
			s.sim_update(DT)
			if world.projectiles.count() > before:
				if t < 120:
					early += 1
				elif t >= 1080:
					late += 1
			low = mini(low, _mp(p, "guns"))
		_reach("k1", early)
		_check(name, early > 0 and late > 0 and low < _cap(p, "guns"), "shots in the first 2 s %d, in the last 2 s %d, guns' pool lowest %d of %d, battery %.1f" % [early, late, low, _cap(p, "guns"), s.energy.value])
	else:
		_reach("k1", 0)
		_check(name, false, "setup: parts %s, pools %s" % [s.parts != null, s.get("pools") != null])
	_retire(s)


# --- J2: a recorded Vent of a battery ship --------------------------------------------------------------------------

func _case_k2() -> void:
	var name := "k2 pools off: a recorded line ending \" v\" goes through the replay branch and the ship vents"
	var s := _launch_under("fighter", {"energy_pools": "off"})
	s.controller = PlayerController.new(world)
	s.energy.value = s.energy.max_value * 0.5
	var line := "4000 3600 = 0 0 64 -1 -1 v"
	var player := ReplayPlayer.new()
	player.data = {"controls": [[world.tick_count, s.profile.slot, line]]}
	var was_replay := world.orders.replay
	var was_replaying := world.orders.replaying
	world.orders.replay = player
	world.orders.replaying = true
	s.controller.update(s, DT)
	var pressed := s.controls.vent
	var played := player.controls_played
	_reach("k2", played)
	s.sim_update(DT)
	world.orders.replay = was_replay
	world.orders.replaying = was_replaying
	_check(name, played > 0 and s.get("pools") == null and pressed and s.venting, "played %d, vent in the controls %s, venting %s" % [played, pressed, s.venting])
	_retire(s)


# --- J8: the writer of a Vent -----------------------------------------------------------------------------------------

func _case_k3() -> void:
	var name := "k3 a Vent without a priority request is written \" v\", with and without an overcharge request, and reads back"
	var got := PackedStringArray()
	var ok := true
	var made := 0
	for over: int in [-1, 2]:
		var c := ShipControls.new()
		c.aim_point = Vector2(100.0, 200.0)
		c.face_point = c.aim_point
		c.vent = true
		c.over_request = over
		var body := HumanLines.controls_body(c)
		var back := HumanLines.parse_controls(body)
		got.append(body)
		made += 1
		ok = ok and body.split(" ").has("v") and bool(back.get("vent", false)) and int(back.get("over", -9)) == over and int(back.get("priority", -9)) == -1
	_reach("k3", made)
	_check(name, ok, " | ".join(got))


# --- J6: a pool request on a quiet ship ------------------------------------------------------------------------------

func _case_k4() -> void:
	var s := _launch("fighter", true)
	var p: Object = s.get("pools")
	var c := s.controls
	var quiet: bool = s.run_mount == null and not c.vent and not c.special and not c.use_kit and not c.dock and not c.abandon and c.focus_request < 0 and c.energy_request < 0
	_reach("k4", 2 if quiet else 0)
	c.priority_request = 5
	_hold(s, _mid)
	s.sim_update(DT)
	var word := int(p.call("priority_word"))
	_check("k4 a priority request alone changes the priority word in one tick", quiet and word == 5, "word %d" % word)
	s.controls.over_request = 2
	_hold(s, _mid)
	s.sim_update(DT)
	var over := int(p.get("over"))
	_check("k4 an overcharge request alone changes the overcharged system in one tick", quiet and over == 1, "over %d" % over)
	_retire(s)


# --- J7: the lockout stays on while it counts down -------------------------------------------------------------------

func _case_k5() -> void:
	var name := "k5 a hit larger than the shields' pool, then no hit: the shields stay dark until the lockout is counted down"
	var s := _launch("fighter", true)
	var p: Object = s.get("pools")
	_hit(s, 334.0)
	_hold(s, _mid)
	s.sim_update(DT)
	var began := _dark(p)
	_reach("k5", began)
	var lit := 0
	var n := 0
	while _dark(p) > 0 and n < 1800:
		n += 1
		_hold(s, _mid)
		s.sim_update(DT)
		if _dark(p) > 0 and not s.shields.dark:
			lit += 1
	_check(name, began > 0 and lit == 0 and _dark(p) == 0 and not s.shields.dark, "lockout %d ticks, lit inside it %d, left %d after %d ticks, dark at the end %s" % [began, lit, _dark(p), n, s.shields.dark])
	_retire(s)


## The ticks of lockout left in `p`.
func _dark(p: Object) -> int:
	return int(p.get("dark_left"))


# --- J3: the computer's drift asks the engines' pool -----------------------------------------------------------------

func _case_k6() -> void:
	var s := _launch("fighter", true)
	var p: Object = s.get("pools")
	var made := _brain_with_foe(s, 800.0)
	var brain: PilotAI = made[0]
	var foe: Ship = made[1]
	s.velocity = Vector2(s.f_max, 0.0)
	var seen: bool = foe.visible_to(s.team) and s.velocity.length() >= ShipFlight.drift_floor(s) and not Squads.is_crew(brain.profile) and s.energy.value >= s.energy.max_value
	var reached := 0
	var got: Array = []
	for held: int in [_cap(p, "engines"), 3000, 0]:
		_set_mp(p, "engines", held)
		brain.combat.reset_drift()
		var able: bool = brain.combat._drift_able(s)
		var wanted: bool = brain.combat._drift_wanted(s, 2.0, true)
		brain.combat.reset_drift()
		got.append([able, wanted])
		reached += 1 if seen else 0
	_reach("k6", reached)
	_check("k6 (control) engines' pool full: a drift can run and is wanted", seen and got[0] == [true, true], "able, wanted %s" % str(got[0]))
	_check("k6 3 points in the engines' pool: a drift could run but none is started", seen and got[1] == [true, false], "able, wanted %s" % str(got[1]))
	_check("k6 an empty engines' pool: a drift cannot run", seen and got[2] == [false, false], "able, wanted %s" % str(got[2]))
	_retire(s)
	_retire(foe)


# --- J4: a fall-back counts as leaving ---------------------------------------------------------------------------------

## The priority word a fresh brain asks for on a full, unhurt ship of hull `hid` that is falling back, `no_gun` as told.
## Returns [asked word or -1, reached].
func _asked(hid: String, no_gun: bool) -> Array:
	var s := _launch(hid, true)
	var made := _brain_with_foe(s, 600.0)
	var brain: PilotAI = made[0]
	var foe: Ship = made[1]
	brain.goal = s.global_position
	brain.fallback_t = 4.0
	brain.no_gun = no_gun
	s.last_damage_time = world.time - 100.0
	var reached: bool = brain.state != "retreat" and brain.fallback_t > 0.0 and s.hull_frac() >= 0.99 and not brain.combat.target_far(s)
	s.controls.priority_request = -1
	brain.systems.set_energy_and_shields(s)
	var word := s.controls.priority_request
	_retire(s)
	_retire(foe)
	return [word, reached]


## The priority word of the mood in row `i` of the pool rules.
func _mood_word(i: int) -> int:
	var row: Array = PilotEnergyRules.POOLS["moods"][i]
	return int(row[0]) + 4 * int(row[1]) + 16 * int(row[2])


func _case_k7() -> void:
	var fight := _mood_word(2)
	var flee := _mood_word(3)
	var small := _asked("fighter", false)
	var big := _asked("destroyer", false)
	var blind := _asked("destroyer", true)
	_reach("k7", int(small[1]) + int(big[1]) + int(blind[1]))
	_check("k7 a small computer ship falling back asks for the flee priorities", small[1] and small[0] == flee and flee != fight, "asked %d, flee %d, fight %d" % [small[0], flee, fight])
	_check("k7 (control) a big ship falling back with its guns working keeps the fight priorities", big[1] and big[0] == fight, "asked %d, fight %d" % [big[0], fight])
	_check("k7 a big ship falling back with every aimed gun out asks for the flee priorities", blind[1] and blind[0] == flee, "asked %d, flee %d" % [blind[0], flee])


# --- J5: the readout's watch list ------------------------------------------------------------------------------------

func _case_k8() -> void:
	var s := _launch("fighter", true)
	var p: Object = s.get("pools")
	var pc := PlayerController.new(world)
	s.controller = pc
	var st := ShipStatus.new()
	st.ship = s
	var reached := 0
	for what: String in ["priority", "overcharged system", "picked system", "pool Vent"]:
		var before: Array = st._watch()
		var changed := false
		match what:
			"priority":
				p.call("set_priority", 0, 2)
				changed = int(p.call("priority_word")) == 2
			"overcharged system":
				p.call("set_over", 1)
				changed = int(p.get("over")) == 1
			"picked system":
				pc.energy_pick = 2
				changed = PoolPanel.pick_of(s) == 2
			"pool Vent":
				p.set("venting", true)
				changed = _venting_now(p)
		reached += 1 if changed else 0
		_check("k8 the readout's watch list changes with the %s" % what, changed and st._watch() != before, "changed %s" % changed)
	_reach("k8", reached)
	st.free()
	_retire(s)


## Is `p` in a Vent?
func _venting_now(p: Object) -> bool:
	return bool(p.get("venting"))


# --- a computer craft starts no boost while its Vent runs -------------------------------------------------------------

## A place on the open lane with room ahead.
func _find_lane() -> void:
	var a: Vector2 = world.map.mothership_pos[0]
	var b: Vector2 = world.map.mothership_pos[1]
	_dir = (b - a).normalized()
	for t: float in [0.3, 0.35, 0.4, 0.25, 0.2, 0.5, 0.15]:
		_lane = a.lerp(b, t)
		if world.map.in_open_lane(_lane) and world.map.in_open_lane(_lane + _dir * 3000.0) and world.map.in_open_lane(_lane - _dir * 800.0):
			break


## Make pool `which` of `s` hold `share` of its size.
func _share(s: Ship, which: String, share: float) -> void:
	_set_mp(s.pools, which, roundi(_cap(s.pools, which) * share))


## Put `s` back on the lane, facing along it.
func _on_lane(s: Ship) -> void:
	_hold(s, _lane)
	s.rotation = _dir.angle()


## A computer Fighter flying 8,000 along the lane with nobody near, by its pilot's own travel(), for 150 ticks. With
## `vent` its main pool starts at 24 percent in a Vent, as the pilot presses it there; without, full. Returns [ticks
## boosting in a Vent, ticks in a Vent with the main pool over half, ticks boosting, the engines' pool at its lowest].
func _flight_home(vent: bool) -> Array:
	var s := _launch("fighter", true, 1, _lane)
	_on_lane(s)
	s.velocity = _dir * s.f_max
	var brain := PilotAI.new(world, s.profile)
	brain.skill = 1.0
	var goal := _lane + _dir * 8000.0
	var hand := Hand.new()
	hand.step = func(ship: Ship) -> void: brain.flight.travel(ship, goal, 160.0)
	s.controller = hand
	_share(s, "main", 0.24 if vent else 1.0)
	if vent:
		s.pools.start_vent()
	var out: Array = [0, 0, 0, _mp(s.pools, "engines")]
	for i in 150:
		s.sim_update(DT)
		if s.pools.venting and s.boosting:
			out[0] += 1
		if s.pools.venting and s.pools.main.fraction() > 0.5:
			out[1] += 1
		if s.boosting:
			out[2] += 1
		out[3] = mini(out[3], _mp(s.pools, "engines"))
	_retire(s)
	return out


## Fly ship `s` for 150 ticks by the computer brain that is its controller, the match's tick count moving on with it. With
## `vent` the main pool starts at 24 percent and the brain itself presses the Vent; without, the pools are full. `plan`
## (none for a pilot) is run on the squadron's own think cycle. Returns [ticks boosting in a Vent, ticks in a Vent with
## the main pool over half, ticks boosting, was a Vent seen].
func _flown(s: Ship, vent: bool, plan := Callable()) -> Array:
	_share(s, "main", 0.24 if vent else 1.0)
	var out: Array = [0, 0, 0, false]
	for i in 150:
		if plan.is_valid() and i > 0 and i % SquadronRules.THINK_EVERY == 0:
			plan.call()
		s.sim_update(DT)
		world.tick_count += 1
		if s.pools.venting:
			out[3] = true
			if s.boosting:
				out[0] += 1
			if s.pools.main.fraction() > 0.5:
				out[1] += 1
		if s.boosting:
			out[2] += 1
	return out


## A computer Fighter on its way home by its own pilot brain (state "home": goal, steering, Vent and all).
func _pilot_home(vent: bool) -> Array:
	var was := world.tick_count
	var s := _launch("fighter", true, 1, _lane)
	_on_lane(s)
	var brain := PilotAI.new(world, s.profile)
	brain.skill = 1.0
	brain.state = "home"
	s.controller = brain
	s.velocity = _dir * s.f_max
	# Its first think on the first tick, while the main pool still holds what the case gives it.
	brain.think_t = 0.0
	var out := _flown(s, vent)
	out.append(brain.state == "home")
	_retire(s)
	world.tick_count = was
	return out


## A ship of a bought squadron whose standing order is Retreat, flown by its squadron's brain to the squadron's own plan.
## The order finds it flying away from home, so that it has to turn and pick up speed.
func _squad_retreat(vent: bool) -> Array:
	var was := world.tick_count
	var s := _launch("fighter", true, 1, _lane)
	_on_lane(s)
	s.rotation = _dir.angle() + PI
	s.velocity = -_dir * s.f_max
	var sq := Squad.new()
	sq.id = world.next_uid()
	sq.team = 1
	sq.kind = "squadron"
	sq.hull_id = "fighter"
	sq.member_uids.append(s.uid)
	sq.order = {"kind": OrderKinds.RETREAT, "target_kind": "none", "target": 0, "tick": world.tick_count, "settings": {}}
	world.squads[sq.id] = sq
	s.profile.squad_id = sq.id
	SquadronThink.think(world, sq)
	var brain := SquadronBrain.new(world, s.profile)
	brain.skill = 1.0
	brain.sq = sq
	s.controller = brain
	# The brain thinks (and may press Vent) on its own turn: start on one.
	while world.tick_count % SquadronRules.THINK_EVERY != s.uid % SquadronRules.THINK_EVERY:
		world.tick_count += 1
	var out := _flown(s, vent, func() -> void: SquadronThink.think(world, sq))
	out.append(str(sq.engine.get("mode", "")) == "retreat")
	_retire(s)
	world.squads.erase(sq.id)
	world.tick_count = was
	return out


## Does a computer wingman (`crew` false) or a bought squadron's ship ask for a boost to a slot 900 ahead on the lane?
func _follower_boost(s: Ship, crew: bool) -> bool:
	_on_lane(s)
	s.controls.boost = false
	if crew:
		var sb := SquadronBrain.new(world, s.profile)
		sb.sq = Squad.new()
		sb.sq.engine = {"mode": "stop"}
		sb.rock_between = false
		sb.call("_fly_to", s, _lane + _dir * 900.0)
	else:
		var wb := WingmanAI.new(world, s.profile)
		wb.mode = "hold"
		wb.rock_between = false
		wb.call("_fly_to", s, _lane + _dir * 900.0)
	return s.controls.boost


## What one tick of a fight asks of `s` against `foe`: the closing boost, or with `breaking` the break turn's.
func _fight_boost(s: Ship, foe: Ship, breaking: bool) -> bool:
	_on_lane(s)
	var brain := PilotAI.new(world, s.profile)
	brain.skill = 1.0
	brain.target = foe
	if breaking:
		brain.combat.set("_break_until", world.time + 1.0)
	s.controls.boost = false
	brain.combat.fight(s)
	return s.controls.boost


func _case_k12() -> void:
	var free := _flight_home(false)
	var vent := _flight_home(true)
	_reach("k12", int(vent[1]))
	_check("k12a (control) a computer Fighter flying home with a full main pool boosts", free[2] > 0, "boosted %d of 150 ticks" % free[2])
	_check("k12b the same Fighter venting from 24 percent starts no boost while the Vent runs", vent[1] > 0 and vent[0] == 0, "boosted %d ticks in the Vent, %d ticks in the Vent over half, engines' pool lowest %d" % [vent[0], vent[1], vent[3]])
	var s := _launch("fighter", true, 1, _lane)
	var foe := _launch("fighter", false, 0, _lane + _dir * (PilotTargeting.main_reach(s) * 2.2))
	foe.visible_mask |= 1 << s.team
	world.registry.rebuild_hashes()
	var got: Array = []
	for venting: bool in [false, true]:
		_share(s, "main", 0.8)
		_share(s, "engines", 1.0)
		s.pools.venting = venting
		got.append([PilotFlight.boost_room(s, 5000.0, false), _follower_boost(s, false), _follower_boost(s, true),
			_fight_boost(s, foe, false), _fight_boost(s, foe, true)])
	_check("k12c at 80 percent, pilot, wingman and crew boost without a Vent and not in one", got[0].slice(0, 3) == [true, true, true] and got[1].slice(0, 3) == [false, false, false], "no Vent %s, Vent %s" % [got[0].slice(0, 3), got[1].slice(0, 3)])
	_check("k12d the closing boost of a fight: not in a Vent", got[0][3] and not got[1][3], "no Vent %s, Vent %s" % [got[0][3], got[1][3]])
	_check("k12e the break turn of a fight boosts with and without a Vent", got[0][4] and got[1][4], "no Vent %s, Vent %s" % [got[0][4], got[1][4]])
	_retire(s)
	_retire(foe)
	var home_free := _pilot_home(false)
	var home := _pilot_home(true)
	var back_free := _squad_retreat(false)
	var back := _squad_retreat(true)
	_reach("k12 flown", mini(int(home[1]), int(back[1])))
	_check("k12f (control) a pilot flying home with full pools boosts", home_free[2] > 0 and home_free[4] and not home_free[3], "boosted %d of 150 ticks" % home_free[2])
	_check("k12g the pilot presses Vent on the way home and starts no boost while it runs", home[3] and home[4] and home[1] > 0 and home[0] == 0, "Vent %s, boosted %d ticks in it, %d ticks in it over half" % [home[3], home[0], home[1]])
	_check("k12h (control) a squadron's ship on an ordered Retreat with full pools boosts", back_free[2] > 0 and back_free[4] and not back_free[3], "boosted %d of 150 ticks" % back_free[2])
	_check("k12i the ship on an ordered Retreat presses Vent and starts no boost while it runs", back[3] and back[4] and back[1] > 0 and back[0] == 0, "Vent %s, boosted %d ticks in it, %d ticks in it over half, boosted %d in all" % [back[3], back[0], back[1], back[2]])


# --- a replay shows the picked system ---------------------------------------------------------------------------------

## The person clicks `tap` on their ship, then a second ship replays the line that tick wrote. Returns
## [the pick live, the pick in the replay, the line].
func _replayed_pick(tap: String) -> Array:
	var s := _launch("fighter", true)
	var live := PlayerController.new(world)
	s.controller = live
	world.speed.set("_clicked_now", {tap: true})
	live.update(s, DT)
	world.speed.set("_clicked_now", {})
	var line := HumanLines.controls_body(s.controls)
	s.controls.clear_edges()
	var again := PlayerController.new(world)
	s.controller = again
	var player := ReplayPlayer.new()
	player.data = {"controls": [[world.tick_count, s.profile.slot, line]]}
	var was_replay := world.orders.replay
	var was_replaying := world.orders.replaying
	world.orders.replay = player
	world.orders.replaying = true
	again.update(s, DT)
	world.orders.replay = was_replay
	world.orders.replaying = was_replaying
	var out: Array = [live.energy_pick, PoolPanel.pick_of(s), line]
	_retire(s)
	return out


## One replay of two lines a tick apart: the click's line `line` as a recording made before the word "k" holds it, then
## `line` itself. Returns [the pick after the old line, the pick after the new one, the old line].
func _old_then_new(line: String) -> Array:
	var s := _launch("fighter", true)
	var pc := PlayerController.new(world)
	s.controller = pc
	var old := line.replace(" k2", "")
	var was := world.tick_count
	var player := ReplayPlayer.new()
	player.data = {"controls": [[was, s.profile.slot, old], [was + 1, s.profile.slot, line]]}
	var was_replay := world.orders.replay
	var was_replaying := world.orders.replaying
	world.orders.replay = player
	world.orders.replaying = true
	pc.update(s, DT)
	var first := PoolPanel.pick_of(s)
	s.controls.clear_edges()
	world.tick_count = was + 1
	pc.update(s, DT)
	var second := PoolPanel.pick_of(s)
	world.tick_count = was
	world.orders.replay = was_replay
	world.orders.replaying = was_replaying
	_retire(s)
	return [first, second, old]


func _case_k13() -> void:
	var clicked := _replayed_pick("pool_raise_2")
	var keyed := _replayed_pick("energy_thrusters")
	_reach("k13", int(clicked[0] == 2) + int(keyed[0] == 2))
	_check("k13a a click that raises the engines: the replay shows the engines picked", clicked[0] == 2 and clicked[1] == 2, "live %d, replay %d, line [%s]" % clicked)
	_check("k13b the engines' pick key alone: the replay shows the engines picked", keyed[0] == 2 and keyed[1] == 2, "live %d, replay %d, line [%s]" % keyed)
	var mixed := _old_then_new(str(clicked[2]))
	_check("k13c an old line without \"k\" leaves Guns picked, and a following line with it shows the engines", not str(mixed[2]).contains(" k") and mixed[0] == 0 and mixed[1] == 2, "after the old line %d, after the next %d, old line [%s]" % mixed)


# --- the Lance approach's boost ----------------------------------------------------------------------------------------

func _case_k14() -> void:
	var had: Variant = world.features.get(LanceRoleFeature.KEY)
	var feat := LanceRoleFeature.new()
	feat.world = world
	world.features[LanceRoleFeature.KEY] = feat
	var reached := 0
	var got: Array = []
	# [pools on, the main pool's share (the battery's with the pools off), venting]
	for row: Array in [[true, 0.24, false], [true, 0.8, true], [true, 0.8, false], [false, 0.31, false], [false, 0.29, false], [true, 0.4, false]]:
		var s := _launch("lance", true) if bool(row[0]) else _launch_under("lance", {"energy_pools": "off"})
		reached += 0 if (s.pools != null) == bool(row[0]) else -10
		var prey := _launch("destroyer", false, 0, _mid + Vector2(1500.0, 0.0))
		prey.rotation = PI
		prey.visible_mask |= 1 << s.team
		world.registry.rebuild_hashes()
		var brain := PilotAI.new(world, s.profile)
		brain.target = prey
		brain.intent = "prey"
		if bool(row[0]):
			_share(s, "main", row[1])
			_share(s, "engines", 1.0)
			s.pools.venting = row[2]
		else:
			s.energy.value = s.energy.max_value * float(row[1])
		s.controls.forward = 0.0
		s.controls.boost = false
		LanceRoleFeature.steer_behind(brain, s)
		reached += 1 if s.controls.forward == 1.0 else 0
		got.append(s.controls.boost)
		_retire(s)
		_retire(prey)
	if had == null:
		world.features.erase(LanceRoleFeature.KEY)
	else:
		world.features[LanceRoleFeature.KEY] = had
	_reach("k14", reached)
	_check("k14a the Lance approach with a main pool of 24 percent does not boost", reached == 6 and not got[0], "boost %s" % got[0])
	_check("k14b the Lance approach in a Vent does not boost", reached == 6 and not got[1], "boost %s" % got[1])
	_check("k14c (control) the Lance approach with a main pool of 80 percent boosts", reached == 6 and got[2], "boost %s" % got[2])
	_check("k14d (control) pools off: the approach boosts at 31 percent of the battery and not at 29", reached == 6 and got[3] and not got[4], "at 31 %s, at 29 %s" % [got[3], got[4]])
	_check("k14e the Lance approach with a main pool of 40 percent boosts: its own share is 0.3", reached == 6 and got[5], "boost %s" % got[5])


# --- N1, N2, N3: the Deputy --------------------------------------------------------------------------------------------

## Free the match `w` of a Deputy scene and put the frozen one back.
func _drop(w: World) -> void:
	Input.action_release("thrust_forward")
	w.board_open = false
	_dep.remove_child(w)
	w.free()
	Game.world = world


## Does the Deputy (not the person) fly `s`?
func _driven(s: Ship) -> bool:
	return _dep.call("_driven", s)


## Does the person fly `s`?
func _mine(s: Ship) -> bool:
	return _dep.call("_mine", s)


## Step the scene's match `w` by `n` ticks.
func _ticks(w: World, n: int) -> void:
	_dep.call("_step", w, n)


func _case_k9() -> void:
	var reached := 0
	for tap: String in ["pool_raise_2", "overcharge"]:
		var r: Dictionary = _dep.call("_launched")
		var w: World = r["w"]
		var s: Ship = r["ship"]
		var name := "k9 a ship the Deputy launched: one tap of \"%s\" gives it back, and the computer's ship does not obey the tap first" % tap
		var ok: bool = r["ok"]
		if ok:
			_ticks(w, 30)
			ok = _driven(s) and s.get("pools") != null
		if not ok:
			_check(name, false, "setup: no launched ship with pools")
			_drop(w)
			continue
		reached += 1
		s.pools.set_priority_word(0)
		s.pools.set_over(-1)
		w.speed.tap(tap)
		_ticks(w, 1)
		var obeyed: bool = s.pools.priority_word() == EnergyPools.word_step(0, 2, 1) if tap == "pool_raise_2" else s.pools.over == 0
		_check(name, _mine(s) and not obeyed, "the person's %s, word %d, over %d" % [_mine(s), s.pools.priority_word(), s.pools.over])
		_drop(w)
	_reach("k9", reached)


func _case_k10() -> void:
	var name := "k10 a launched ship taken back by thrust comes back with the start values: priorities 0, no overcharge"
	var r: Dictionary = _dep.call("_launched")
	var w: World = r["w"]
	var s: Ship = r["ship"]
	var ok: bool = r["ok"]
	if ok:
		_ticks(w, 300)
		ok = _driven(s) and s.get("pools") != null
	if not ok:
		_reach("k10", 0)
		_check(name, false, "setup: no launched ship with pools")
		_drop(w)
		return
	_reach("k10", 1)
	var had := s.pools.priority_word()
	Input.action_press("thrust_forward")
	_ticks(w, 1)
	_check(name, _mine(s) and s.pools.priority_word() == 0 and s.pools.over == -1, "the person's %s, the computer's word was %d, now %d, over %d" % [_mine(s), had, s.pools.priority_word(), s.pools.over])
	_drop(w)


## One Z on a ship the Deputy flies, taken over (`launched` false) or launched, the board open or closed. Returns
## [the case is reached, the Deputy still flies it, the ship vents, the person flies it].
func _z(launched: bool, board: bool) -> Array:
	var r: Dictionary = _dep.call("_launched" if launched else "_taken")
	var w: World = r["w"]
	var s: Ship = r["ship"]
	var ok: bool = r["ok"]
	var out: Array = [false, false, false, false]
	if ok:
		_ticks(w, 30)
		w.board_open = board
		_ticks(w, 5)
		ok = _driven(s) and s.get("pools") != null and not s.pools.venting and CoastController.holding(w) == board
	if ok:
		var main: Object = s.pools.main
		_set_mp(s.pools, "main", int(main.get("cap_mp")) - 3000)
		ok = s.pools.can_vent()
		w.speed.tap("vent")
		_ticks(w, 1)
		out = [ok, _driven(s), s.pools.venting, _mine(s)]
	_drop(w)
	return out


func _case_k11() -> void:
	var taken := _z(false, true)
	var launched := _z(true, true)
	var closed := _z(false, false)
	_reach("k11", int(taken[0]) + int(launched[0]) + int(closed[0]))
	_check("k11a board open, one Z on a taken-over ship: it stays the Deputy's and does not vent", taken[0] and taken[1] and not taken[2], "the Deputy's %s, venting %s" % [taken[1], taken[2]])
	_check("k11b board open, one Z on a launched ship: it stays the Deputy's and does not vent", launched[0] and launched[1] and not launched[2], "the Deputy's %s, venting %s" % [launched[1], launched[2]])
	_check("k11c (control) board closed, one Z gives the ship back", closed[0] and closed[3], "the person's %s, venting %s" % [closed[3], closed[2]])
