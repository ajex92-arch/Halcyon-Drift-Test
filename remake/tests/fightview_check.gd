extends Node
## WHAT THIS IS: the check of five changes to the fight and its display: an enemy counts on the top bar with the ship's price
## alone (v); the Bomber warning asks the hit test of the ship and the arming distance (a); Hold fire silences a person's
## automatic guns, point defense still shoots torpedoes (g, the variant "hold_quiet"); a click in a rock goes to the free
## place with the shortest way (w, "move_free" "way"); and, with "ion_share" on, an ion hit earns by what the shield took (i).
##
## HOW IT WORKS: every case runs in one small match. All pilots' ships are taken out and held out, no waves come, and team 0
## is made a person's team by hand. Each case sets its own ships down (their brains taken off, so nothing moves or fires a
## trigger) on open ground far from every structure, some with rocks of the check's own. What is new is asked through
## get() and the constant map, so that the file parses on a game without it. Each case prints "fightview_check: REACHED
## <case> <n>" (a number read from the match) and one "PASS <case>" or "FAIL <case>: <what>" line; the last lines are
## "fightview_check: <n> checks, <k> failures" and, only when k is 0 and n is EXPECTED_CHECKS, "fightview_check: 0 failures".
## With --fv-times it runs no case and prints how long an order takes with move_free "on" and "way", one sample of each
## in turn, so that the PC's load hits both alike.
##
## With --order-log or --replay it is a match of MATCH_END ticks instead: a person's Admiral on team 0 holds a Bomber
## squadron's fire with an enemy at its back, sends a squadron into a rock and an Ion Frigate at a lane turret (no
## shield), and a computer pilot of the team gets a Bomber wingman held on Hold fire. Both runs set the same ships down at
## the same ticks; the person's orders are in the recording alone, and the playback must keep every fingerprint. A
## recording made on an older game is played here under the rules it was made with.
##
## HOW TO RUN IT ("godot" is the Godot console program, started from the folder that holds remake/):
##   godot --headless --path remake --fixed-fps 60 -- --auto --role=pilot --bot=input --force-hud --no-admiral-ai --seed=7 --test=fightview_check
##   and the recording pair with --role=admiral --bot=input --no-admiral-ai --seed=7, once with --order-log=<file> and
##   once with --replay=<file>
##
## WHO USES IT: main.gd loads it for --test=fightview_check; the lead's check list runs it.

## How many checks a whole run makes.
const EXPECTED_CHECKS := 42
## Real seconds after which a run that hangs is stopped.
const WATCHDOG_S := 300
## The radius of the check's own big rock.
const ROCK_R := 260.0
## The last tick of the match of the recording pair.
const MATCH_END := 5400
## The top bar's scene.
const BAR_SCENE := "res://scenes/ui/hud_top_bar.tscn"
## The script of the orders of a squadron (its counter of route searches is read from it).
const ORDERS_PATH := "res://scripts/rts/squad_orders.gd"
## The script of the squadron numbers (WAY_SEARCHES is read from it).
const RULES_PATH := "res://scripts/rts/squadron_rules.gd"

## The running match (set by setup()).
var world: World
## How many checks were made.
var checks := 0
## How many checks failed.
var fails := 0
## When the run began (real milliseconds).
var _t0 := 0
## The HUD.
var _hud: Hud = null
## The map tools of the command view.
var _ov: CommandOverlay = null
## Open ground far from every structure: the middle of every scene.
var _arena := Vector2.INF
## The enemies of the running case, kept seen.
var _foes: Array = []
## The check's own rocks of the running case.
var _rocks: Array = []
## True in the two runs of the recording pair.
var _match := false
## The match's ships and records: the held Bombers, the squadron sent into the rock, the Ion Frigate, its turret, the
## pilot who gets a wingman, the wingman's record.
var _bombers: Squad = null
var _mover: Squad = null
var _ion_ship: Ship = null
var _turret: Unit = null
var _wing_lead: PilotProfile = null
var _wing: Squad = null
## The point clicked into the rock, the point the order took for it, in how many ticks the wingman had an enemy at gun
## range, and in how many a held Bomber with an enemy at its back was silent.
var _click := Vector2i.ZERO
var _taken := Vector2.INF
var _met := 0
var _quiet := 0
var _ion_booked := 0.0


## main.gd calls this once, right after the World is built.
func setup(w: World) -> void:
	world = w
	_match = Game.options.has("order-log") or Game.options.has("replay")
	if _match:
		return
	world.minion_director.next_wave = INF
	process_mode = Node.PROCESS_MODE_ALWAYS
	_t0 = Time.get_ticks_msec()
	_run.call_deferred()


## The match of the recording pair is stepped every tick.
func _physics_process(_dt: float) -> void:
	if _match and world != null:
		_step_match()


## Stop a run that hangs.
func _process(_dt: float) -> void:
	if world != null and not _match and Time.get_ticks_msec() - _t0 > WATCHDOG_S * 1000:
		print("fightview_check: FAIL timeout")
		get_tree().quit()


## Wait for the HUD, run the cases, print the total and quit.
func _run() -> void:
	for i in 1200:
		_hud = get_tree().root.find_child("Hud", true, false) as Hud
		if _hud != null and _hud.command_view != null:
			break
		await get_tree().process_frame
	if _hud == null or _hud.command_view == null:
		print("fightview_check: FAIL no HUD (run with --force-hud)")
		get_tree().quit()
		return
	_ov = _hud.command_view.overlay
	await _frames(10)
	await _clear()
	_arena = _find_arena()
	print("fightview_check: INFO map %s, the arena %s" % [str(Game.opt("map", "trace")), str(_arena)])
	if Game.options.has("fv-times"):
		await _times()
		get_tree().quit()
		return
	await _v_cases()
	await _a_cases()
	await _g_cases()
	await _w_cases()
	await _i_cases()
	print("fightview_check: %d checks, %d failures" % [checks, fails])
	if checks != EXPECTED_CHECKS:
		print("fightview_check: FAIL count: %d checks, expected %d" % [checks, EXPECTED_CHECKS])
	elif fails == 0:
		print("fightview_check: 0 failures")
	get_tree().quit()


# --- helpers ----------------------------------------------------------------------

## Count one check and print its line.
func _check(case_name: String, ok: bool, detail: String = "") -> void:
	checks += 1
	if ok:
		print("fightview_check: PASS %s | %s" % [case_name, detail])
	else:
		fails += 1
		print("fightview_check: FAIL %s: %s" % [case_name, detail])


## Print what a case reached in the match.
func _reached(case_name: String, n: int) -> void:
	print("fightview_check: REACHED %s %d" % [case_name, n])


## Let `n` ticks of the match pass, the enemies of the case kept seen.
func _frames(n: int) -> void:
	for i in n:
		_show()
		await get_tree().physics_frame


## Mark every enemy of the case as seen by team 0, and make it whole again (a gun must not run out of a target; a
## recount of its stats would undo a hull made huge once).
func _show() -> void:
	for e: Variant in _foes:
		if is_instance_valid(e):
			(e as Unit).visible_mask |= 1
			(e as Unit).hull = (e as Unit).hull_max


## Take every ship, squadron, order, round in flight and rock of the check out; no pilot comes back; team 0 is a person's
## team.
func _clear() -> void:
	get_tree().paused = false
	_foes.clear()
	for i in world.projectiles.cap:
		if world.projectiles.live[i] == 1:
			world.projectiles._kill(i)
	for s: Ship in world.ships.duplicate():
		if is_instance_valid(s) and s.alive:
			world.combat.kill_silently(s)
	for p: PilotProfile in world.profiles:
		p.state = "dead"
		p.respawn_t = 1.0e9
	for t in 2:
		var prod: Production = world.teams[t].production
		prod.items.clear()
		prod.repeat.clear()
		prod.fx.clear()
		prod.standins.clear()
		prod.capacity.reserved = 0
		prod._cap_blocked = false
	for id: int in world.squads.keys():
		world.squads.erase(id)
	world.squad_changes += 1
	world.orders.queue.clear()
	world.teams[0].admiral = "human"
	world.teams[1].admiral = "ai"
	for i: int in _rocks:
		world.asteroids.destroy(i)
	if not _rocks.is_empty():
		world.asteroids.queries.reset_clear()
	_rocks.clear()
	for i in 3:
		await get_tree().physics_frame


## With the check's big rock at `p`, is there a road for a Fighter from 1,500 west of `p` round it to just east of it, no
## longer than 8,000?
func _has_road(p: Vector2) -> bool:
	_rock(p, ROCK_R)
	var route := world.map.route
	var was := route.no_entry
	var road := route.path_level(p + Vector2(-1500.0, 0.0), p + Vector2(565.0, 0.0), 0, 20.0)
	route.no_entry = was
	world.asteroids.destroy(int(_rocks.pop_back()))
	world.asteroids.queries.reset_clear()
	return not road.is_empty() and RouteGraph.road_length(road) < 8000.0


## The first place of a grid with no rock within 1,900, no unit within 2,800 and a road across it.
func _find_arena() -> Vector2:
	for room: float in [2800.0, 2000.0]:
		for ix in range(4, int(MapLayout.W / 800.0) - 4):
			for iy in range(4, int(MapLayout.H / 800.0) - 4):
				var p := Vector2(ix, iy) * 800.0
				if world.asteroids.blocked(p, 1900.0) or not _has_road(p):
					continue
				var free := true
				for u: Unit in world.units:
					if u.alive and u.global_position.distance_to(p) < room:
						free = false
						break
				if free:
					return p
	print("fightview_check: INFO no open arena found")
	return Vector2(MapLayout.W, MapLayout.H) * 0.5


## The pilots of team `t`, not the person and not the Admiral.
func _pilots(t: int) -> Array:
	return world.profiles.filter(func(p: PilotProfile) -> bool: return p.team == t and not Squads.is_crew(p) and p != world.human and p.role != "admiral" and p.slot < Rules.PILOTS_PER_TEAM)


## Set `s` down at `at`, heading `rot`, at rest, with no brain and no trigger, so that it only stands.
func _place(s: Ship, at: Vector2, rot: float = 0.0) -> void:
	s.global_position = at
	s.rotation = rot
	s.velocity = Vector2.ZERO
	s.controller = null
	s.controls.fire = false
	s.controls.forward = 0.0
	s.controls.strafe = 0.0
	s.controls.boost = false
	s.controls.aim_point = at + Vector2.from_angle(rot) * 2000.0
	s.controls.face_point = s.controls.aim_point


## Launch pilot `p` in a `hull` and set the ship down at `at`.
func _launch(p: PilotProfile, at: Vector2, hull: String = "fighter") -> Ship:
	p.state = "docked"
	p.respawn_t = 0.0
	p.hull_id = hull
	var s := world.launch(p)
	if s != null:
		_place(s, at)
	return s


## A bought ship of hull `hull` of team `t` at `at`. It cannot be killed by the case's own guns.
func _crew(t: int, hull: String, at: Vector2, rot: float = 0.0) -> Ship:
	var it: Dictionary = world.teams[t].production.spawn_now(hull, 1)
	var sq: Squad = world.squads.get(int(it["squad"])) as Squad
	var s := SquadronThink.live_ships(world, sq)[0]
	_place(s, at, rot)
	sq.rally = Vector2i(at)
	s.hull_max = 1.0e9
	s.hull = 1.0e9
	s.by_function = false
	if t == 1:
		_foes.append(s)
	return s


## The squadron record of a bought ship or a wingman.
func _rec(s: Ship) -> Squad:
	return world.squads.get(s.profile.squad_id) as Squad


## One order of team 0 with human = true, carried out at once.
func _order(kind: String, ids: Array, target_kind: String, target: Variant, settings: Dictionary = {}) -> void:
	_show()
	var why := world.orders.apply_now(Order.make(kind, 0, Rules.ADMIRAL_SEAT, true, settings, ids, target_kind, target))
	if why != "":
		print("fightview_check: note: %s refused: %s" % [kind, why])


# --- v: the value of an enemy -----------------------------------------------------

## Give the flying ship `s` of pilot `p` one part and one piece of gear, and nothing else.
func _outfit(p: PilotProfile, s: Ship) -> void:
	s.modules.clear()
	for i in p.inventory.size():
		p.inventory[i] = {}
	for id: String in Parts.ROWS:
		if Parts.price_for(id, p.hull_id) > 0.0:
			s.modules.append(id)
			break
	if p.inventory.is_empty():
		p.inventory.append({"id": "suit_pressure"})
	else:
		p.inventory[0] = {"id": "suit_pressure"}


## The whole of a team value row.
func _sum(row: Array) -> float:
	return float(row[0]) + float(row[1]) + float(row[2])


## v1 to v3: what an enemy counts with, and the marker's two numbers.
func _v_cases() -> void:
	await _clear()
	var mine: PilotProfile = _pilots(0)[0]
	var theirs: PilotProfile = _pilots(1)[0]
	var a := _launch(mine, _arena)
	var b := _launch(theirs, _arena + Vector2(600.0, 0.0))
	_outfit(mine, a)
	_outfit(theirs, b)
	_foes.append(b)
	await _frames(2)
	_show()
	var seen: Array = MatchSeries.team_value(world, 1, 0)
	var price := float(Ships.HULLS["fighter"]["price"])
	# What each of the two holds, worked out here from the price tables, not asked of the value under test.
	var suit := float(Items.ITEMS["suit_pressure"]["price"])
	var whole0: Array = [price, Parts.price_for(a.modules[0], "fighter"), suit]
	var whole1: Array = [price, Parts.price_for(b.modules[0], "fighter"), suit]
	_reached("v1", roundi(_sum(whole1) - float(whole1[0])))
	_check("v1", seen == [price, 0.0, 0.0] and float(whole1[1]) > 0.0 and float(whole1[2]) > 0.0, "seen %s, whole %s" % [str(seen), str(whole1)])
	var bar: Variant = (load(BAR_SCENE) as PackedScene).instantiate()
	add_child(bar as Node)
	var fog := Game.fog_off
	Game.fog_off = false
	_show()
	bar.call("refresh", world)
	var nums: Array = bar.get("_nums")
	var own_text := str((bar as Node).get_node("Row/Halcyon/HullRow/Value").text)
	var n0 := float(nums[0]["value"])
	var n1 := float(nums[1]["value"])
	_reached("v2", roundi(_sum(whole0) - float(whole0[0])))
	_check("v2", own_text == "Value " + HudTopBar.value_text(_sum(whole0)) and n0 == float(whole0[0]) and n1 == float(whole1[0]) and _sum(whole0) > float(whole0[0]),
		"text %s, marker %.0f and %.0f, whole %s and %s" % [own_text, n0, n1, str(whole0), str(whole1)])
	Game.fog_off = true
	_show()
	bar.call("refresh", world)
	nums = bar.get("_nums")
	own_text = str((bar as Node).get_node("Row/Halcyon/HullRow/Value").text)
	var foe_text := str((bar as Node).get_node("Row/Cinder/HullRow/Value").text)
	n0 = float(nums[0]["value"])
	n1 = float(nums[1]["value"])
	Game.fog_off = fog
	_reached("v3", roundi(_sum(whole1)))
	_check("v3", own_text == "Value " + HudTopBar.value_text(_sum(whole0)) and foe_text == "Value " + HudTopBar.value_text(_sum(whole1)) and n0 == _sum(whole0) and n1 == _sum(whole1),
		"texts %s and %s, marker %.0f and %.0f" % [own_text, foe_text, n0, n1])
	(bar as Node).queue_free()


# --- a: the Bomber warning --------------------------------------------------------

## The warning's own question for Bomber `b` and ship `t`.
func _warns(alarm: HudAlarm, b: Ship, t: Ship) -> bool:
	return alarm._lane_crosses(b, t)


## a1 to a3: the hull's own shape, and the arming distance.
func _a_cases() -> void:
	await _clear()
	var alarm: HudAlarm = null
	for c: Node in _hud.get_children():
		if c is HudAlarm:
			alarm = c as HudAlarm
	var big := _crew(0, "battlecruiser", _arena)
	var bomber := _crew(1, "bomber", _arena + Vector2(-500.0, 232.0))
	bomber.fan_points = 360
	await _frames(2)
	_place(big, _arena)
	_place(bomber, _arena + Vector2(-500.0, 232.0))
	bomber.fan_points = 360
	var lanes := RunFan.lanes(bomber.run_mount, bomber.fan_points)
	# The nearest each lane comes to the ship's middle, inside its circle.
	var inside := 0
	for l: Array in lanes:
		var from: Vector2 = l[0]
		var end: Vector2 = from + (l[1] as Vector2) * float(bomber.run_mount.def["life"]) * bomber.range_mult
		if Util.seg_hits_circle(from, end, big.global_position, big.hit_radius() + float(bomber.run_mount.def["radius"])):
			inside += 1
	_reached("a1", inside)
	_check("a1", inside > 0 and not _warns(alarm, bomber, big), "%d of %d lanes in the circle, warning %s" % [inside, lanes.size(), str(_warns(alarm, bomber, big))])
	var ahead := big.spine_len * 0.5 + big.hit_r * 0.5 + big.spine_off
	_place(bomber, _arena + Vector2(ahead, -600.0), PI * 0.5)
	bomber.fan_points = 360
	_reached("a2", roundi(ahead))
	_check("a2", ahead > big.hit_radius() + 50.0 and _warns(alarm, bomber, big), "the lanes %.0f ahead of the middle, circle %.0f, warning %s" % [ahead, big.hit_radius(), str(_warns(alarm, bomber, big))])
	var small := _crew(0, "fighter", _arena + Vector2(0.0, 900.0))
	_place(bomber, small.global_position + Vector2(-150.0, 0.0))
	bomber.fan_points = 360
	var near := _warns(alarm, bomber, small)
	_place(bomber, small.global_position + Vector2(-600.0, 0.0))
	bomber.fan_points = 360
	var far := _warns(alarm, bomber, small)
	_reached("a3", roundi(float(bomber.run_mount.def.get("arm", 0.0))))
	_check("a3", not near and far, "at 150 %s, at 600 %s" % [str(near), str(far)])


# --- g: hold fire -----------------------------------------------------------------

## How often the guns `guns` fire in `n` ticks (a shot raises the gun's cooldown).
func _shots(guns: Array, n: int) -> int:
	var last: Array = guns.map(func(m: WeaponMount) -> float: return m.cd)
	var got := 0
	for i in n:
		await _frames(1)
		for k in guns.size():
			var m: WeaponMount = guns[k]
			if m.cd > float(last[k]) + 0.001:
				got += 1
			last[k] = m.cd
	return got


## The guns of `s` with weapon `wid`.
func _guns(s: Ship, wid: String) -> Array:
	return s.mounts.filter(func(m: WeaponMount) -> bool: return m.weapon_id == wid)


## A Bomber wingman of a team-0 pilot with an enemy astern, with `attack` under an Attack order on it: [its shots of
## 3 s, whether it flies, the order it stands under].
func _tail_scene(fire: int, attack: bool = false) -> Array:
	await _clear()
	var lead: PilotProfile = _pilots(0)[0]
	Squads.make_wing(world, lead, PackedStringArray(["bomber"]))
	var leader := _launch(lead, _arena + Vector2(0.0, -1200.0))
	var rec := Squads.lead_record(world, 0, lead.slot)
	var mates := SquadronThink.live_ships(world, rec)
	if leader == null or mates.is_empty():
		return [-1, false, ""]
	var mate := mates[0]
	_place(mate, _arena)
	rec.fire_stance = fire
	var foe := _crew(1, "fighter", _arena + Vector2(-300.0, 0.0))
	if attack:
		rec.order = {"kind": OrderKinds.ATTACK, "target_kind": "unit", "target": foe.uid, "tick": world.tick_count, "settings": {}}
	await _frames(2)
	_place(mate, _arena)
	_place(foe, _arena + Vector2(-300.0, 0.0))
	return [await _shots(_guns(mate, "tail_gun"), 180), true, str(rec.order.get("kind", ""))]


## A Destroyer with an enemy off its port side, on Hold fire, `attack` with a direct Attack on it: [flak shots, battery shots].
func _destroyer_scene(attack: bool) -> Array:
	await _clear()
	var ship := _crew(0, "destroyer", _arena)
	var foe := _crew(1, "fighter", _arena + Vector2(0.0, -450.0))
	await _frames(2)
	_place(ship, _arena)
	_order(OrderKinds.SET_STANCE, [_rec(ship).id], "none", 0, {"fire": 2})
	if attack:
		_order(OrderKinds.ATTACK, [_rec(ship).id], "unit", foe.uid)
	var flak := _guns(ship, "flak_auto")
	var battery: Array = ship.mounts.filter(func(m: WeaponMount) -> bool: return m.battery and m.offset.y < 0.0)
	var all := flak + battery
	var last: Array = all.map(func(m: WeaponMount) -> float: return m.cd)
	var a := 0
	var b := 0
	for i in 420:
		await _frames(1)
		for k in all.size():
			var m: WeaponMount = all[k]
			if m.cd > float(last[k]) + 0.001:
				if k < flak.size():
					a += 1
				else:
					b += 1
			last[k] = m.cd
	return [a, b]


## A torpedo of team 1 at `at` moving at `vel`, its shooter far off.
func _torpedo(at: Vector2, vel: Vector2) -> int:
	var shooter := _crew(1, "bomber", _arena + Vector2(2500.0, 0.0))
	var def := Weapons.get_def("torpedo")
	return world.projectiles.spawn(at, vel, 30.0, 1.0, Rules.W_TORP, def, shooter, null)


## g1 to g9: which guns a person's Hold fire silences.
func _g_cases() -> void:
	var r: Array = await _tail_scene(2)
	_reached("g1", int(r[0]))
	_check("g1", r[1] and r[0] == 0, "%d tail rounds on Hold fire" % r[0])
	r = await _tail_scene(0)
	_reached("g2", int(r[0]))
	_check("g2", r[1] and r[0] > 0, "%d tail rounds at will" % r[0])
	r = await _destroyer_scene(false)
	_reached("g3", int(r[0]) + int(r[1]))
	_check("g3", r[0] == 0 and r[1] == 0, "on Hold fire %d flak and %d battery rounds" % [r[0], r[1]])
	r = await _destroyer_scene(true)
	_reached("g4", int(r[0]) + int(r[1]))
	_check("g4", r[0] > 0 and r[1] > 0, "with a direct Attack %d flak and %d battery rounds" % [r[0], r[1]])

	# g5: point defense on Hold fire against an incoming torpedo.
	await _clear()
	var ship := _crew(0, "flak", _arena)
	_order(OrderKinds.SET_STANCE, [_rec(ship).id], "none", 0, {"fire": 2})
	await _frames(2)
	_place(ship, _arena)
	var pd := _guns(ship, "pd_gun")
	var m0: WeaponMount = pd[0]
	var side := Vector2(0.0, signf(m0.offset.y) if m0.offset.y != 0.0 else 1.0)
	_torpedo(m0.world_pos() + side * m0.reach * 0.6, -side * 30.0)
	var shots: int = await _shots(pd, 60)
	_reached("g5", shots)
	_check("g5", shots > 0, "%d rounds at the torpedo" % shots)

	# g6: a Fighter in reach is left alone; a torpedo far out beside it is shot at.
	await _clear()
	ship = _crew(0, "flak", _arena)
	_order(OrderKinds.SET_STANCE, [_rec(ship).id], "none", 0, {"fire": 2})
	pd = _guns(ship, "pd_gun")
	m0 = pd[0]
	side = Vector2(0.0, signf(m0.offset.y) if m0.offset.y != 0.0 else 1.0)
	var foe := _crew(1, "fighter", m0.world_pos() + side * m0.reach * 0.8)
	await _frames(2)
	_place(ship, _arena)
	_place(foe, m0.world_pos() + side * m0.reach * 0.8)
	var at_fighter: int = await _shots(pd, 180)
	var slot := _torpedo(m0.world_pos() + side * m0.reach * 0.9, Vector2.ZERO)
	var at_torp := 0
	var marked := false
	for i in 60:
		at_torp += await _shots(pd, 1)
		marked = marked or pd.any(func(m: WeaponMount) -> bool: return m.target_torp == slot)
	_reached("g6", at_torp)
	_check("g6", at_fighter == 0 and at_torp > 0 and marked, "%d rounds at the Fighter, then %d with a torpedo marked %s" % [at_fighter, at_torp, str(marked)])

	# g7: the switch off.
	var was := str(Game.variants.get("hold_quiet", "on"))
	Game.variants["hold_quiet"] = "off"
	r = await _tail_scene(2)
	Game.variants["hold_quiet"] = was
	_reached("g7", int(r[0]))
	_check("g7", r[1] and r[0] > 0, "%d tail rounds with hold_quiet off" % r[0])

	# g8: an ion burst that has begun runs to its end, no other one starts.
	await _clear()
	ship = _crew(0, "battlecruiser", _arena)
	var ion: WeaponMount = _guns(ship, "ion_turret").filter(func(m: WeaponMount) -> bool: return m.offset.y < 0.0)[0]
	foe = _crew(1, "fighter", _arena + ion.offset + Vector2(0.0, -700.0))
	await _frames(2)
	_place(ship, _arena)
	var burst := 0
	for i in 600:
		await _frames(1)
		if ion.beam_on > 0.0:
			burst = 1
			break
	await _frames(30)
	burst += 30
	_order(OrderKinds.SET_STANCE, [_rec(ship).id], "none", 0, {"fire": 2})
	while ion.beam_on > 0.0 and burst < 600:
		await _frames(1)
		burst += 1
	var rest := ion.beam_off
	var later := 0
	for i in 330:
		await _frames(1)
		later += 1 if ion.beam_on > 0.0 else 0
	var full := roundi(float(ion.def["on"]) * 60.0)
	_reached("g8", burst)
	var lives := is_instance_valid(foe) and foe.alive
	_check("g8", lives and burst >= full - 3 and burst <= full + 3 and later == 0, "the burst ran %d ticks of %d, then %d ticks of another; rest %.2f s then %.2f, enemy alive %s" % [burst, full, later, rest, ion.beam_off, str(lives)])

	# g9: the automatic gun of a turret and of a post fires as before.
	await _clear()
	var made: Array = []
	for u: Unit in [_structure(world.turrets), _structure(world.posts)]:
		var n := -1
		if u != null:
			var spot := u.global_position
			for k in 8:
				spot = u.global_position + Vector2.from_angle(TAU * float(k) / 8.0) * 250.0
				if not world.asteroids.segment_blocked(u.global_position, spot):
					break
			foe = _crew(1, "fighter", spot)
			var gun := WeaponMount.new(u, "pd_gun", "auto", Vector2.ZERO, 180.0)
			await _frames(2)
			_place(foe, spot)
			n = 0
			var last := gun.cd
			for i in 90:
				gun.update(1.0 / 60.0, spot, false, 1.0, 1.0, 1.0, null)
				n += 1 if gun.cd > last + 0.001 else 0
				last = gun.cd
			world.combat.kill_silently(foe)
			_foes.clear()
		made.append(n)
	_reached("g9", maxi(0, int(made[0])) + maxi(0, int(made[1])))
	_check("g9", made[0] > 0 and made[1] > 0, "the turret's gun %d rounds, the post's %d" % [made[0], made[1]])

	# g10: a person's own ship is no crew: it is never held, whatever their wing is told.
	await _clear()
	var me := world.human
	Squads.make_wing(world, me, PackedStringArray(["fighter"]))
	var own := _launch(me, _arena, "bomber")
	var wing := Squads.lead_record(world, 0, me.slot)
	wing.fire_stance = 2
	for mate: Ship in SquadronThink.live_ships(world, wing):
		_place(mate, _arena + Vector2(0.0, 1500.0))
	foe = _crew(1, "fighter", _arena + Vector2(-300.0, 0.0))
	await _frames(2)
	_place(own, _arena)
	_place(foe, _arena + Vector2(-300.0, 0.0))
	var mine: int = await _shots(_guns(own, "tail_gun"), 180)
	_reached("g10", mine)
	_check("g10", mine > 0 and own.get("hold_quiet") != true, "%d tail rounds of the person's own ship, their wing on Hold fire" % mine)

	# g11: a deputy's direct Attack beats Hold fire too.
	await _clear()
	ship = _crew(0, "destroyer", _arena)
	foe = _crew(1, "fighter", _arena + Vector2(0.0, -450.0))
	await _frames(2)
	_place(ship, _arena)
	_order(OrderKinds.SET_STANCE, [_rec(ship).id], "none", 0, {"fire": 2})
	var deputy: Variant = world.orders.deputy
	var away: bool = deputy.away if deputy != null else false
	if deputy != null:
		deputy.away = true
	_show()
	var why := world.orders.apply_now(Order.make(OrderKinds.ATTACK, 0, OrderKinds.DEPUTY_SEAT, false, {}, [_rec(ship).id], "unit", foe.uid))
	if deputy != null:
		deputy.away = away
	var under := str(_rec(ship).order.get("kind", ""))
	var all := _guns(ship, "flak_auto") + ship.mounts.filter(func(m: WeaponMount) -> bool: return m.battery and m.offset.y < 0.0)
	var fired: int = await _shots(all, 420)
	_reached("g11", fired)
	_check("g11", why == "" and under == OrderKinds.ATTACK and fired > 0, "the deputy's order '%s' %s, %d flak and battery rounds" % [under, why, fired])

	# g12: a wing under an Attack order stays on Hold fire.
	r = await _tail_scene(2, true)
	_reached("g12", int(r[0]))
	_check("g12", r[1] and r[0] == 0 and r[2] == OrderKinds.ATTACK, "%d tail rounds of a wing on Hold fire under '%s'" % [r[0], r[2]])


## A live structure of team 0 in `list` (null when there is none).
func _structure(list: Array) -> Unit:
	for u: Unit in list:
		if u.team == 0 and u.alive:
			return u
	return null


# --- w: the free place with the shortest way ---------------------------------------

## A rock of the check's own.
func _rock(at: Vector2, r: float) -> void:
	var a := world.asteroids
	a._add(at, r, false, Mulberry.new(a.pos.size() + 11))
	a.queries.make_room(a.pos.size())
	a.queries.reset_clear()
	_rocks.append(a.pos.size() - 1)


## A wall of rocks across the west of the arena, with `side` 1 across its east.
func _wall(side: float = -1.0) -> void:
	for k in 13:
		_rock(_arena + Vector2(900.0 * side, -1080.0 + 180.0 * float(k)), 100.0)


## The script of the squadron orders when it holds the function `fn` (null in a game without it).
func _orders_with(fn: String) -> Variant:
	var s: Variant = load(ORDERS_PATH)
	return s if (s as Script).get_script_method_list().any(func(m: Dictionary) -> bool: return str(m["name"]) == fn) else null


## free_point() as it was before the rocks round the click were fetched once, word for word but for the helpers'
## names: what p1 holds the game's own answer to.
func _old_free_point(t: Variant, hull: String, count: int, formation: int) -> Variant:
	var w := world
	var p := SquadronThink.point_of(t)
	var def := Ships.get_def(hull)
	var need := float(def["radius"]) + SquadronRules.ROCK_PAD
	if not w.asteroids.blocked(p, need):
		return t
	var shape := SquadEngine.effective_formation(formation, SquadEngine.in_jungle(w, p))
	var reach := 0.0
	for k in count:
		reach = maxf(reach, SquadEngine.slot_offset(shape, k, SquadEngine.spacing(float(def["radius"]))).length())
	var lanes := int(def["size"]) > Rules.SIZE_SMALL and not JungleBigFeature.new_map_levels()
	var inside := Rect2(Vector2.ZERO, Vector2(MapLayout.W, MapLayout.H)).grow(-need)
	var found: Variant = null
	var anywhere: Variant = null
	var last := SquadronRules.FREE_RINGS
	for ring in range(1, SquadronRules.FREE_RINGS + 1):
		if ring > last:
			break
		for spoke in SquadronRules.FREE_SPOKES:
			var q := Order.point(p + Vector2.from_angle(TAU * spoke / SquadronRules.FREE_SPOKES) * (ring * SquadronRules.FREE_STEP))
			if not inside.has_point(Vector2(q)) or w.asteroids.blocked(Vector2(q), need):
				continue
			if anywhere == null:
				anywhere = q
			if lanes and not w.map.in_open_lane(Vector2(q)):
				continue
			if found == null:
				found = q
				last = ring + ceili(reach / SquadronRules.FREE_STEP) + 1
			if not w.asteroids.blocked(Vector2(q), need + reach):
				return q
	if found != null:
		return found
	return anywhere if anywhere != null else t


## p1: 500 clicks in and round the drawn map's rocks, the game's free place against the old walk's, bit for bit.
func _p1() -> void:
	await _clear()
	var a := world.asteroids
	var kinds: Array = [["fighter", 3], ["fighter", 1], ["bomber", 3], ["destroyer", 1], ["battlecruiser", 1], ["flak", 1]]
	var shapes: Array = [Formations.WEDGE, Formations.LINE, Formations.LOOSE]
	var same := 0
	var moved := 0
	var n := 0
	var i := 0
	var first := ""
	while n < 500 and i < 40000:
		var rock := (i * 7919) % a.pos.size()
		i += 1
		if a.alive[rock] == 0:
			continue
		var click := Order.point(a.pos[rock] + Vector2.from_angle(float(n) * 2.399963) * a.rad[rock] * (float((n * 37) % 100) / 80.0))
		var kind: Array = kinds[n % kinds.size()]
		var shape: int = shapes[floori(float(n) / 6.0) % shapes.size()]
		var was: Variant = _old_free_point(click, kind[0], kind[1], shape)
		var got: Variant = SquadOrders.free_point(world, click, kind[0], kind[1], shape)
		if typeof(was) == typeof(got) and was == got:
			same += 1
		elif first == "":
			first = "click %s %s shape %d: old %s, new %s" % [str(click), kind[0], shape, str(was), str(got)]
		if SquadronThink.point_of(got) != Vector2(click):
			moved += 1
		n += 1
	_reached("p1", moved)
	_check("p1", n == 500 and same == 500 and moved > 100, "%d of %d answers the same, %d clicks moved %s" % [same, n, moved, first])


## w9 and w11: what the pick of the shortest way does past the cap, and with a last leg that is blocked.
func _w_parts() -> void:
	# w9: with no search left, a squadron takes the place with the shortest straight line: its own side.
	await _clear()
	_rock(_arena, ROCK_R)
	_wall()
	_wall(1.0)
	var recs: Array = []
	for i in 8:
		recs.append(_squad(_arena + Vector2(-1500.0 if i < 4 else 1500.0, -600.0 + 400.0 * float(i % 4))))
	await _frames(3)
	var orders: Variant = _orders_with("way_pick")
	var good := 0
	if orders != null:
		var nearest: Variant = orders.call("free_point", world, Order.point(_arena), "fighter", 3, Formations.WEDGE)
		var spots: Array = orders.call("way_spots", world, Order.point(_arena), nearest, "fighter", 3, Formations.WEDGE)
		for rec: Squad in recs:
			var left: Array[int] = [0]
			var spot := SquadronThink.point_of(orders.call("way_pick", world, rec, spots, false, {}, left))
			var from := SquadronThink.live_ships(world, rec)[0].global_position
			good += 1 if (spot.x - _arena.x) * (from.x - _arena.x) > 0.0 else 0
	_reached("w9", good)
	_check("w9", good == 8, "%d of 8 squadrons take the place on their own side with no search left" % good)

	# w11: a place no route dot sees has no road: the last leg counts.
	await _clear()
	var route := world.map.route
	var to := Vector2.INF
	for ring in 30:
		for k in 16:
			var q := _arena + Vector2.from_angle(TAU * float(k) / 16.0) * (float(ring) * 100.0)
			if to != Vector2.INF or world.asteroids.blocked(q, 600.0):
				continue
			var clear := true
			for d in route.pos.size():
				if route.pos[d].distance_to(q) < 600.0:
					clear = false
					break
			if clear:
				to = q
	var from_at := to + Vector2(-1500.0, 0.0)
	var lone := _squad(from_at)
	await _frames(3)
	var ship := SquadronThink.live_ships(world, lone)[0]
	orders = _orders_with("_road_way")
	var open := -1.0
	var walled := -1.0
	var was := route.no_entry
	var road := RouteGraph.road_length(route.path_level(from_at, to, PilotAI.level_of(ship), ship.radius))
	route.no_entry = was
	if orders != null and to != Vector2.INF:
		open = orders.call("_road_way", world, ship, from_at, to)
		for k in 24:
			_rock(to + Vector2.from_angle(TAU * float(k) / 24.0) * 350.0, 90.0)
		walled = orders.call("_road_way", world, ship, from_at, to)
	_reached("w11", roundi(open) if open < INF else -2)
	_check("w11", open > 0.0 and open < INF and absf(open - road) < 1.0 and walled == INF, "to %s: the way %.0f in the open (the road built %.0f), %.0f walled in" % [str(to), open, road, walled])

	await _w_frigate()
	await _w_boxed()
	await _w_cap_ends()
	await _w_cap_none()


## w13: a Frigate whose nearest route dot sees the place for a small ship only takes a dot that sees it for itself, and
## the route graph's memory of such searches, which pilots' roads read, is left as it was.
func _w_frigate() -> void:
	await _clear()
	var route := world.map.route
	var wide := float(Ships.HULLS["flak"]["radius"])
	var level := RouteGraph.LEVEL_FRIGATE
	var goal_at := Vector2.INF
	var start_at := Vector2.INF
	var near := -1
	for d in route.pos.size():
		if route.level[d] < level or near >= 0:
			continue
		for k in 8:
			var dir := Vector2.from_angle(TAU * float(k) / 8.0)
			var q := (route.pos[d] + dir * 600.0).round()
			var back := (q + dir * 600.0).round()
			if world.asteroids.blocked(q, 250.0) or world.asteroids.blocked(back, 250.0) or route.nearest_level(q, level) != d:
				continue
			if not world.asteroids.segment_hit(route.pos[d], q, wide + 80.0).is_empty():
				continue
			var others := false
			for j in route.pos.size():
				if j != d and route.level[j] >= level and route.pos[j].distance_to(q) < 4000.0 and world.asteroids.segment_hit(q, route.pos[j], wide + 20.0).is_empty():
					others = true
					break
			if others:
				goal_at = q
				start_at = back
				near = d
				break
	var way := -1.0
	var blocked_leg := false
	var unwritten := false
	if near >= 0:
		var big := _crew(0, "flak", start_at)
		await _frames(3)
		_place(big, start_at)
		# A small rock beside the dot's leg: clear for the 16 units nearest_level() asks, blocked for the Frigate.
		_rock((route.pos[near] + goal_at) * 0.5 + (goal_at - route.pos[near]).normalized().orthogonal() * 110.0, 60.0)
		blocked_leg = route.nearest_level(goal_at, level) == near and not world.asteroids.segment_hit(route.pos[near], goal_at, big.radius).is_empty()
		var looked := route.looked_on
		var kept: int = route._seen.size()
		var orders: Variant = _orders_with("_road_way")
		if orders != null:
			way = orders.call("_road_way", world, big, start_at, goal_at)
		unwritten = route.looked_on == looked and route._seen.size() == kept
	_reached("w13", roundi(way) if way < INF else -2)
	_check("w13", blocked_leg and way > 0.0 and way < INF and unwritten, "dot %d to %s, its last leg blocked for the Frigate %s: the way %.0f, the memory left %s" % [near, str(goal_at), str(blocked_leg), way, str(unwritten)])


## w14: a squadron boxed in has no way to any place: it takes the one with the shortest straight line, on its own side,
## not the nearest one to the click.
func _w_boxed() -> void:
	await _clear()
	var route := world.map.route
	var boxed := Vector2.INF
	for ring in 30:
		for k in 16:
			var q := (_arena + Vector2.from_angle(TAU * float(k) / 16.0) * (float(ring) * 200.0)).round()
			if boxed != Vector2.INF or world.asteroids.blocked(q, 600.0) or world.asteroids.blocked(q + Vector2(1500.0, 0.0), 700.0):
				continue
			var clear := true
			for d in route.pos.size():
				if route.pos[d].distance_to(q) < 500.0:
					clear = false
					break
			if clear:
				boxed = q
	var rock_at := boxed + Vector2(1500.0, 0.0)
	_rock(rock_at, ROCK_R)
	for k in 24:
		_rock(boxed + Vector2.from_angle(TAU * float(k) / 24.0) * 400.0, 100.0)
	var lone := _squad(boxed)
	await _frames(3)
	_zero_searches()
	_submit([lone], rock_at + Vector2(ROCK_R - 20.0, 0.0))
	await _frames(3)
	var got := _target(lone)
	_reached("w14", _searches())
	_check("w14", _searches() > 0 and got != Vector2.INF and got.x < rock_at.x, "%d searches, all without a way: to %.0f of the rock's middle (the click east of it)" % [_searches(), got.x - rock_at.x])


## w15 and w16: way_pick() with places made by hand: one walled in (no way), one behind a rock, one with a clear line
## that is the farthest. With one search the allowance ends in the middle of the squadron: the known clear line wins.
## A place already known to have no end dot costs no search.
func _w_cap_ends() -> void:
	await _clear()
	var sq := _squad(_arena)
	await _frames(3)
	var from := SquadronThink.live_ships(world, sq)[0].global_position
	var walled := Order.point(from + Vector2(600.0, 0.0))
	var behind := Order.point(from + Vector2(0.0, 900.0))
	var open := Order.point(from + Vector2(-1200.0, 0.0))
	for k in 12:
		_rock(Vector2(walled) + Vector2.from_angle(TAU * float(k) / 12.0) * 200.0, 60.0)
	_rock(from + Vector2(0.0, 450.0), 80.0)
	var spots: Array = [walled, behind, open]
	var orders: Variant = _orders_with("way_pick")
	var got := Vector2.INF
	var first := 0
	var second := 0
	var same := false
	var lines := ""
	for spot: Vector2i in spots:
		lines += "h" if not world.asteroids.segment_hit(from, Vector2(spot), 14.0).is_empty() else "c"
	if orders != null:
		var one: Array[int] = [1]
		got = SquadronThink.point_of(orders.call("way_pick", world, sq, spots, false, {}, one))
		var ends := {}
		var eight: Array[int] = [8]
		_zero_searches()
		var a: Variant = orders.call("way_pick", world, sq, spots, false, {}, eight, ends)
		first = _searches()
		_zero_searches()
		var more: Array[int] = [8]
		var b: Variant = orders.call("way_pick", world, sq, spots, false, {}, more, ends)
		second = _searches()
		same = a == b
	_reached("w15", first)
	_check("w15", lines == "hhc" and got == Vector2(open), "lines %s (h hidden, c clear): with one search left to %s, the clear one %s" % [lines, str(got), str(open)])
	_reached("w16", second)
	_check("w16", lines == "hhc" and first == 2 and second == 1 and same, "%d searches the first time, %d the second with the same end dots kept, the same answer %s" % [first, second, str(same)])


## w17: every place is behind a rock and the allowance ends with no way known: the place with the shortest straight line
## (the walled one, last in the list) is the answer, both when the allowance ends partway and, once that place is known to
## have no end dot and is passed over, when none is left at all.
func _w_cap_none() -> void:
	await _clear()
	var sq := _squad(_arena)
	await _frames(3)
	var from := SquadronThink.live_ships(world, sq)[0].global_position
	var far := Order.point(from + Vector2(-1200.0, 0.0))
	var mid := Order.point(from + Vector2(0.0, 900.0))
	var walled := Order.point(from + Vector2(600.0, 0.0))
	for k in 12:
		_rock(Vector2(walled) + Vector2.from_angle(TAU * float(k) / 12.0) * 200.0, 60.0)
	_rock(from + Vector2(0.0, 450.0), 80.0)
	_rock(from + Vector2(-600.0, 0.0), 80.0)
	var spots: Array = [far, mid, walled]
	var orders: Variant = _orders_with("way_pick")
	var partway := Vector2.INF
	var past := Vector2.INF
	var passed_over := false
	var lines := ""
	for spot: Vector2i in spots:
		lines += "h" if not world.asteroids.segment_hit(from, Vector2(spot), 14.0).is_empty() else "c"
	if orders != null:
		var ends := {}
		var one: Array[int] = [1]
		partway = SquadronThink.point_of(orders.call("way_pick", world, sq, spots, false, {}, one, ends))
		passed_over = ends.values().has(-1)
		var none: Array[int] = [0]
		past = SquadronThink.point_of(orders.call("way_pick", world, sq, spots, false, {}, none, ends))
	_reached("w17", 1 if passed_over else 0)
	_check("w17", lines == "hhh" and passed_over and partway == Vector2(walled) and past == Vector2(walled), "lines %s, the shortest %s known to have no end dot %s: partway to %s, with none left to %s" % [lines, str(walled), str(passed_over), str(partway), str(past)])


## A squadron of 3 Fighters of team 0 round `at`, standing.
func _squad(at: Vector2) -> Squad:
	var it: Dictionary = world.teams[0].production.spawn_now("fighter", 3)
	var sq: Squad = world.squads.get(int(it["squad"])) as Squad
	var ships := SquadronThink.live_ships(world, sq)
	for i in ships.size():
		_place(ships[i], at + Vector2(0.0, float(i - 1) * 150.0))
	sq.rally = Vector2i(at)
	return sq


## Submit one Move of `recs` to `to`.
func _submit(recs: Array, to: Vector2, mode: String = "replace") -> void:
	var ids: Array = recs.map(func(r: Squad) -> int: return r.id)
	var o := Order.make(OrderKinds.MOVE, 0, Rules.ADMIRAL_SEAT, true, {}, ids, "point", Order.point(to))
	if mode != "replace":
		o["mode"] = mode
	var why := world.orders.submit(o)
	if why != "":
		print("fightview_check: note: the Move was refused: %s" % why)


## The point of the standing order of `sq` (INF with none).
func _target(sq: Squad) -> Vector2:
	return SquadronThink.point_of(sq.order.get("target")) if sq.order.has("target") else Vector2.INF


## The route searches counted so far (0 in a game without the counter).
func _searches() -> int:
	var v: Variant = load(ORDERS_PATH).get("way_searches")
	return 0 if v == null else int(v)


## Set the counter of route searches back to 0 (nothing in a game without it).
func _zero_searches() -> void:
	if load(ORDERS_PATH).get("way_searches") != null:
		load(ORDERS_PATH).set("way_searches", 0)


## The way from `s`'s place to `to`: the straight line where it is clear, else the road (INF with none).
func _way(s: Ship, to: Vector2) -> float:
	var from := s.global_position
	if world.asteroids.segment_hit(from, to, s.radius).is_empty():
		return from.distance_to(to)
	var route := world.map.route
	var was := route.no_entry
	var road := route.path_level(from, to, PilotAI.level_of(s), s.radius)
	route.no_entry = was
	return INF if road.is_empty() else RouteGraph.road_length(road)


## The nearest free place for a squadron of 3 Fighters.
func _nearest(click: Vector2) -> Vector2:
	return SquadronThink.point_of(SquadOrders.free_point(world, Order.point(click), "fighter", 3, Formations.WEDGE))


## Of the places a squadron of 3 Fighters may pick for `click`, the one with the shortest way from `from` for the ship of
## `sq`, worked out here (a tie or no way at all: the first, the nearest place); INF in a game without the places.
func _best_spot(sq: Squad, click: Vector2, from: Vector2) -> Vector2:
	var orders: Variant = _orders_with("_road_way")
	if orders == null:
		return Vector2.INF
	var ship := SquadronThink.live_ships(world, sq)[0]
	var nearest: Variant = orders.call("free_point", world, Order.point(click), "fighter", 3, Formations.WEDGE)
	var spots: Array = orders.call("way_spots", world, Order.point(click), nearest, "fighter", 3, Formations.WEDGE)
	var best := SquadronThink.point_of(spots[0])
	var least := INF
	for spot: Variant in spots:
		var to := SquadronThink.point_of(spot)
		var way: float = from.distance_to(to)
		if not world.asteroids.segment_hit(from, to, ship.radius).is_empty():
			way = orders.call("_road_way", world, ship, from, to)
		if way < least:
			least = way
			best = to
	return best


## Each squadron's point on the pause's lines, by id (the last line of a squadron wins).
func _lines() -> Dictionary:
	var out := {}
	for marks: Array in CommandOverlayDraw.pending_marks(_ov):
		for pair: Array in marks:
			out[(pair[0] as Squad).id] = pair[1]
	return out


## Where the ring of the order just submitted stands (INF with none).
func _ring() -> Vector2:
	var fb := OrderFeedback.for_overlay(_ov)
	fb.rings.clear()
	fb.set("_last_ring_ms", -100000)
	_ov.result_ok = true
	_ov.result_text = ""
	_ov.result_changed.emit()
	return fb.rings.back()["p"] if not fb.rings.is_empty() else Vector2.INF


## The w4 scene: one squadron before the wall, seven behind it, all sent into the big rock in a pause. Returns [lines
## that stand on the filed orders, squadrons, the drawn ring's distance from the first one's filed order, the searches,
## true when the first one's filed point is west of the rock].
func _paused_scene(group: String) -> Array:
	await _clear()
	Game.variants["move_group"] = group
	_rock(_arena, ROCK_R)
	_wall()
	var recs: Array = [_squad(_arena + Vector2(-600.0, 0.0))]
	for i in 7:
		recs.append(_squad(_arena + Vector2(-1500.0, -600.0 + 200.0 * float(i))))
	await _frames(3)
	get_tree().paused = true
	_zero_searches()
	_submit(recs, _arena)
	var lines := _lines()
	var ring := _ring()
	get_tree().paused = false
	await _frames(3)
	var good := 0
	for r: Squad in recs:
		good += 1 if lines.has(r.id) and (lines[r.id] as Vector2).distance_to(_target(r)) <= 2.0 else 0
	return [good, recs.size(), ring.distance_to(_target(recs[0])), _searches(), _target(recs[0]).x < _arena.x]


## p1 and w1 to w12: where a click into a rock goes, and what the previews show.
func _w_cases() -> void:
	var move_group := str(Game.variant("move_group"))
	var move_free := str(Game.variant("move_free"))
	await _p1()
	Game.variants["move_group"] = "off"
	var click := _arena + Vector2(ROCK_R - 20.0, 0.0)

	# w1: the shorter way, not the nearest place.
	await _clear()
	_rock(_arena, ROCK_R)
	var a := _squad(_arena + Vector2(-1500.0, 0.0))
	await _frames(3)
	var lead := SquadronThink.live_ships(world, a)[0]
	var near := _nearest(click)
	var near_way := _way(lead, near)
	_zero_searches()
	_submit([a], click)
	await _frames(3)
	var got := _target(a)
	var spent := _searches()
	var got_way := _way(lead, got)
	_reached("w1", spent)
	_check("w1", got != Vector2.INF and not world.asteroids.blocked(got, lead.radius) and near_way < INF and got_way + 100.0 < near_way, "to %s, way %.0f; the nearest %s, way %.0f" % [str(got), got_way, str(near), near_way])

	# w10: no road can beat a clear line that is shorter than the other places' straight lines: none is asked.
	_reached("w10", roundi(lead.global_position.distance_to(got)) if got != Vector2.INF else 0)
	_check("w10", spent == 0 and got != near, "%d searches for the pick of %s (the nearest %s)" % [spent, str(got), str(near)])

	# w6: "on" keeps the nearest place.
	Game.variants["move_free"] = "on"
	_zero_searches()
	_submit([a], click)
	await _frames(3)
	Game.variants["move_free"] = move_free
	_reached("w6", _searches())
	_check("w6", _target(a) == near and _searches() == 0, "to %s, the nearest %s, %d searches" % [str(_target(a)), str(near), _searches()])

	# w5: a click on open ground.
	var open := _arena + Vector2(-700.0, 900.0)
	_zero_searches()
	_submit([a], open)
	await _frames(3)
	_reached("w5", _searches())
	_check("w5", _target(a) == Vector2(Order.point(open)) and _searches() == 0, "to %s, clicked %s, %d searches" % [str(_target(a)), str(open), _searches()])

	# w8: a preview that asks for roads leaves no_entry as it was. (A guard only: the way search calls nothing that
	# writes it.)
	await _clear()
	_rock(_arena, ROCK_R)
	_wall()
	a = _squad(_arena + Vector2(-1500.0, 0.0))
	await _frames(3)
	var route := world.map.route
	_zero_searches()
	var kept := true
	for flag: bool in [true, false]:
		route.no_entry = flag
		OrderFeedback.new().shown_place(world, a, click)
		kept = kept and route.no_entry == flag
	_reached("w8", _searches())
	_check("w8", kept and _searches() > 0, "kept %s, %d searches" % [str(kept), _searches()])

	# w2: two squadrons on opposite sides.
	await _clear()
	_rock(_arena, ROCK_R)
	a = _squad(_arena + Vector2(-1500.0, 0.0))
	var b := _squad(_arena + Vector2(1500.0, 0.0))
	await _frames(3)
	_submit([a, b], _arena)
	await _frames(3)
	var ax := _target(a).x - _arena.x
	var bx := _target(b).x - _arena.x
	_reached("w2", roundi(_target(a).distance_to(_target(b))))
	_check("w2", ax < 0.0 and bx > 0.0, "the west one to %.0f, the east one to %.0f of the rock's middle" % [ax, bx])

	# w2g: in a group the lead's way places the first one, and only the lead searches.
	await _clear()
	_rock(_arena, ROCK_R)
	_wall()
	a = _squad(_arena + Vector2(-1500.0, 0.0))
	await _frames(3)
	_zero_searches()
	_submit([a], _arena)
	await _frames(3)
	var alone := _target(a)
	var alone_n := _searches()
	await _clear()
	Game.variants["move_group"] = "on"
	_rock(_arena, ROCK_R)
	_wall()
	a = _squad(_arena + Vector2(-1500.0, 0.0))
	b = _squad(_arena + Vector2(1500.0, 0.0))
	await _frames(3)
	_zero_searches()
	_submit([a, b], _arena)
	await _frames(3)
	var ta := _target(a)
	var tb := _target(b)
	var first := ta.distance_to(alone) <= 2.0 or tb.distance_to(alone) <= 2.0
	_reached("w2g", _searches())
	var placed := a.order.has("off") and b.order.has("off")
	_check("w2g", first and placed and alone.x < _arena.x and ta.distance_to(tb) > 100.0 and _searches() == alone_n and alone_n > 0,
		"alone %s with %d searches; in the group %s and %s with %d, both placed %s" % [str(alone), alone_n, str(ta), str(tb), _searches(), str(placed)])
	Game.variants["move_group"] = "off"

	# w3: the cap on searches for one order, and each of eight squadrons behind a wall keeps to its own side.
	await _clear()
	_rock(_arena, ROCK_R)
	_wall()
	_wall(1.0)
	var recs: Array = []
	for i in 8:
		recs.append(_squad(_arena + Vector2(-1500.0 if i < 4 else 1500.0, -600.0 + 400.0 * float(i % 4))))
	await _frames(3)
	_zero_searches()
	_submit(recs, _arena)
	await _frames(3)
	var cap := int((load(RULES_PATH) as Script).get_script_constant_map().get("WAY_SEARCHES", -1))
	var used := _searches()
	var sides := ""
	var right := 0
	for i in 8:
		var east := _target(recs[i]).x > _arena.x
		sides += "e" if east else "w"
		right += 1 if east == (i >= 4) else 0
	_reached("w3", used)
	_check("w3", used > 0 and used <= cap and right == 8, "%d searches, the cap %d; the sides (four from the west, four from the east) %s, %d of 8 on their own" % [used, cap, sides, right])

	# w4: the pause's lines and the drawn ring against the orders as filed, past the cap too; alone and in a group.
	var one: Array = await _paused_scene("off")
	var two: Array = await _paused_scene("on")
	Game.variants["move_group"] = "off"
	_reached("w4", int(one[0]) + int(two[0]))
	_check("w4", one[0] == one[1] and two[0] == two[1] and one[2] <= 2.0 and two[2] <= 2.0 and one[4], "alone %d of %d lines, the ring %.0f off, the first one west %s; in a group %d of %d, the ring %.0f off" % [one[0], one[1], one[2], str(one[4]), two[0], two[1], two[2]])

	# w12: the ring of a click works out its own squadron only (the pause's lines work the order out, once).
	await _clear()
	_rock(_arena, ROCK_R)
	_wall()
	var ringed: Array = [_squad(_arena + Vector2(-600.0, 0.0))]
	for i in 7:
		ringed.append(_squad(_arena + Vector2(-1500.0, -600.0 + 200.0 * float(i))))
	await _frames(3)
	get_tree().paused = true
	_submit(ringed, _arena)
	_zero_searches()
	var ring := _ring()
	var for_ring := _searches()
	get_tree().paused = false
	await _frames(3)
	_reached("w12", for_ring)
	_check("w12", for_ring == 0 and ring.distance_to(_target(ringed[0])) <= 2.0, "%d searches for the ring, which stands %.0f from the filed order" % [for_ring, ring.distance_to(_target(ringed[0]))])

	await _w_parts()
	Game.variants["move_group"] = "off"

	# w7: a waiting order is measured from the goal before it (the click off the middle: the nearest place is west).
	click = _arena + Vector2(-(ROCK_R - 20.0), 0.0)
	await _clear()
	_rock(_arena, ROCK_R)
	a = _squad(_arena + Vector2(-1500.0, 0.0))
	await _frames(3)
	var goal := _arena + Vector2(1500.0, -400.0)
	var from_goal := _best_spot(a, click, goal)
	var from_ship := _best_spot(a, click, SquadronThink.live_ships(world, a)[0].global_position)
	_submit([a], goal)
	_submit([a], click, "append")
	await _frames(3)
	var waiting: Vector2 = SquadronThink.point_of((a.order_list[0] as Dictionary).get("target")) if not a.order_list.is_empty() else Vector2.INF
	await _clear()
	_rock(_arena, ROCK_R)
	a = _squad(_arena + Vector2(-1500.0, 0.0))
	await _frames(3)
	get_tree().paused = true
	_submit([a], goal)
	_submit([a], click, "append")
	var lines := _lines()
	get_tree().paused = false
	await _frames(3)
	var paused: Vector2 = lines.get(a.id, Vector2.INF)
	var carried: Vector2 = SquadronThink.point_of((a.order_list[0] as Dictionary).get("target")) if not a.order_list.is_empty() else Vector2.INF
	_reached("w7", a.order_list.size())
	_check("w7", from_goal != Vector2.INF and from_goal.distance_to(from_ship) > 1.0 and waiting == from_goal and carried == from_goal and paused.distance_to(carried) <= 2.0,
		"best from the goal %s, from the ship %s; at once %s; in a pause the line %s, the order %s" % [str(from_goal), str(from_ship), str(waiting), str(paused), str(carried)])
	Game.variants["move_group"] = move_group
	await _clear()


# --- i: what an ion hit earns -----------------------------------------------------

## A hit of `amount` of kind `kind` by `src` on `target`, from `from`.
func _hit(target: Unit, src: Ship, kind: int, amount: float, from: Vector2) -> void:
	world.combat.apply_damage(target, DamageInfo.from_unit(src, amount, kind, from))


## What `target`'s damage log holds for `src` (-1 with no entry).
func _booked(target: Unit, src: Ship) -> float:
	return float(target.damage_log[src.uid][0]) if target.damage_log.has(src.uid) else -1.0


## A Destroyer of team 0 with whole shields, the front zone's number with it.
func _shielded(at: Vector2) -> Array:
	var s := _crew(0, "destroyer", at)
	s.shields.gate_ready = true
	return [s, ShieldZones.zone_for_local(Vector2(1000.0, 0.0))]


## i1 to i5: what an ion hit books.
func _i_cases() -> void:
	await _clear()
	var was := str(Game.variants.get("ion_share", "off"))
	var two := _pilots(1)
	var pa: PilotProfile = two[0]
	var pb: PilotProfile = two[1]
	var ion := _launch(pa, _arena + Vector2(2000.0, 0.0))
	var other := _launch(pb, _arena + Vector2(2000.0, 400.0))
	var front := Vector2(1000.0, 0.0)

	# i1: an ion hit where there is no shield earns nothing, on a turret and on a post.
	Game.variants["ion_share"] = "on"
	var booked: Array = []
	var gained: Array = []
	var paid: Array = []
	for u: Unit in [_structure(world.turrets), _structure(world.posts)]:
		u.shields = null
		var mine := pa.credits
		var theirs := pb.credits
		_hit(u, ion, Rules.W_ION, 100.0, u.global_position + front)
		booked.append(_booked(u, ion))
		_hit(u, other, Rules.W_BOLT, 1.0e7, u.global_position + front)
		gained.append(pa.credits - mine)
		paid.append(pb.credits - theirs)
	_reached("i1", roundi(float(paid[0]) + float(paid[1])))
	_check("i1", booked == [0.0, 0.0] and gained == [0.0, 0.0] and float(paid[0]) > 0.0 and float(paid[1]) > 0.0, "booked %s, the ion pilot gained %s, the killer %s" % [str(booked), str(gained), str(paid)])

	# i5: an ion hit on a zone in its immunity books nothing.
	var made := _shielded(_arena)
	var t: Ship = made[0]
	var zone: int = made[1]
	_hit(t, other, Rules.W_BOLT, t.shields.values[zone] * 4.0, t.global_position + front)
	var immune := not t.shields.single and t.shields.gate_left[zone] > 0.0
	_hit(t, ion, Rules.W_ION, 100.0, t.global_position + front)
	_reached("i5", roundi(t.shields.gate_left[zone] * 60.0))
	_check("i5", immune and _booked(t, ion) == 0.0, "immune %s, booked %.1f" % [str(immune), _booked(t, ion)])

	# i2: a nearly empty zone books what it held; a full one the whole hit.
	Game.variants["ion_share"] = "off"
	var plain: Ship = _shielded(_arena + Vector2(0.0, 800.0))[0]
	_hit(plain, ion, Rules.W_ION, 100.0, plain.global_position + front)
	var whole := _booked(plain, ion)
	Game.variants["ion_share"] = "on"
	var full: Ship = _shielded(_arena + Vector2(0.0, 1600.0))[0]
	_hit(full, ion, Rules.W_ION, 100.0, full.global_position + front)
	var low: Ship = _shielded(_arena + Vector2(0.0, -800.0))[0]
	low.shields.values[zone] = 10.0
	var held := 10.0 / (1.0 - clampf(low.shields.resist + low.shield_resist_bonus(), 0.0, 0.9))
	_hit(low, ion, Rules.W_ION, 100.0, low.global_position + front)
	_reached("i2", roundi(_booked(low, ion)))
	_check("i2", whole > 20.0 and is_equal_approx(_booked(full, ion), whole) and absf(_booked(low, ion) - held) < 0.05, "off %.2f, full zone %.2f, nearly empty %.2f (held %.2f)" % [whole, _booked(full, ion), _booked(low, ion), held])

	# i3: a wasted hit is still noted everywhere else.
	var bare: Ship = _shielded(_arena + Vector2(800.0, 800.0))[0]
	bare.shields.values[zone] = 0.0
	var done := pa.damage_done
	ion.aggro_time = -999.0
	_hit(bare, ion, Rules.W_ION, 100.0, bare.global_position + front)
	var at: float = float(bare.damage_log[ion.uid][1]) if bare.damage_log.has(ion.uid) else -1.0
	_reached("i3", roundi(pa.damage_done - done))
	_check("i3", is_equal_approx(pa.damage_done - done, whole) and ion.aggro_time == world.time and at >= 0.0 and absf(at - world.time) < 0.05, "damage done %.2f of %.2f, aggro at %.2f, entry at %.2f, now %.2f" % [pa.damage_done - done, whole, ion.aggro_time, at, world.time])

	# i4: other kinds book whole with "on" (shielded and bare), and with "off" the ion hit does too.
	var soak: Ship = _shielded(_arena + Vector2(-800.0, 800.0))[0]
	_hit(soak, other, Rules.W_BOLT, 30.0, soak.global_position + front)
	var on_soaked := _booked(soak, other)
	var naked: Ship = _shielded(_arena + Vector2(-800.0, -800.0))[0]
	naked.shields.values[zone] = 0.0
	_hit(naked, other, Rules.W_BOLT, 30.0, naked.global_position + front)
	var on_bare := _booked(naked, other)
	Game.variants["ion_share"] = "off"
	var soak_off: Ship = _shielded(_arena + Vector2(800.0, -800.0))[0]
	_hit(soak_off, other, Rules.W_BOLT, 30.0, soak_off.global_position + front)
	var empty: Ship = _shielded(_arena + Vector2(1600.0, 0.0))[0]
	empty.shields.values[zone] = 0.0
	_hit(empty, ion, Rules.W_ION, 100.0, empty.global_position + front)
	Game.variants["ion_share"] = was
	_reached("i4", roundi(on_soaked + on_bare))
	_check("i4", on_soaked > 0.0 and is_equal_approx(on_soaked, _booked(soak_off, other)) and on_bare > 0.0 and _booked(empty, ion) > 0.0,
		"on: soaked bolt %.2f (off %.2f), bare bolt %.2f; off: ion on an empty zone %.2f" % [on_soaked, _booked(soak_off, other), on_bare, _booked(empty, ion)])
	await _clear()


# --- the match of the recording pair ------------------------------------------------

## A place at or near `from` with no rock within `r` of it.
func _open(from: Vector2, r: float) -> Vector2:
	for ring in 400:
		for k in 64:
			var q := (from + Vector2.from_angle(TAU * float(k) / 64.0) * (float(ring) * 50.0)).round()
			if q.x > r and q.y > r and q.x < MapLayout.W - r and q.y < MapLayout.H - r and not world.asteroids.blocked(q, r):
				return q
	return from.round()


## A bought squadron of `count` ships of `hull` of team `t` set down round `at`.
func _bought(t: int, hull: String, count: int, at: Vector2) -> Squad:
	var it: Dictionary = world.teams[t].production.spawn_now(hull, count)
	var sq: Squad = world.squads.get(int(it["squad"])) as Squad
	var ships := SquadronThink.live_ships(world, sq)
	for i in ships.size():
		ships[i].global_position = at + Vector2(0.0, float(i - 1) * 150.0)
		ships[i].velocity = Vector2.ZERO
	sq.rally = Vector2i(at)
	return sq


## Submit one order of the person; only the recording run does.
func _send(kind: String, ids: Array, target_kind: String, target: Variant, settings: Dictionary = {}) -> void:
	if world.orders.replaying:
		return
	var why := world.orders.submit(Order.make(kind, world.human_team, Rules.ADMIRAL_SEAT, true, settings, ids, target_kind, target))
	if why != "":
		print("fightview_check: note: %s refused: %s" % [kind, why])


## The largest rock that is not an ore rock within 6,000 of `p` (no larger than the queries are made for).
func _rock_near(p: Vector2) -> int:
	var a := world.asteroids
	var best := 0
	var size := 0.0
	for i in a.pos.size():
		if a.alive[i] == 1 and a.node_rock[i] == 0 and a.pos[i].distance_to(p) < 6000.0 and a.rad[i] > size:
			best = i
			size = a.rad[i]
	return best


## One tick of the match: the same ships in both runs, the person's orders in the recording alone.
func _step_match() -> void:
	var t := world.tick_count
	var team := world.human_team
	if t == 10:
		world.teams[team].treasury = 20000.0
		var mid := Vector2(MapLayout.W, MapLayout.H) * 0.5
		var home := world.mothership(team).global_position
		var front := _open(home.lerp(mid, 0.6), 900.0)
		_bombers = _bought(team, "bomber", 3, front)
		_bought(1 - team, "fighter", 3, _open(front + Vector2(-350.0, 0.0), 200.0))
		var rock := _rock_near(front)
		_click = Order.point(world.asteroids.pos[rock])
		_mover = _bought(team, "fighter", 3, _open(world.asteroids.pos[rock] + Vector2(-1800.0, 0.0), 300.0))
		for tu: Turret in world.turrets:
			if tu.team != team and tu.alive:
				_turret = tu
				break
		var spot := _open(_turret.global_position + (home - _turret.global_position).normalized() * 1300.0, 300.0)
		var ion := _bought(team, "ion", 1, spot)
		_ion_ship = SquadronThink.live_ships(world, ion)[0]
		_ion_ship.rotation = (_turret.global_position - spot).angle()
		_ion_ship.by_function = false
		_wing_lead = _pilots(team)[0]
	if t == 20:
		_send(OrderKinds.SET_STANCE, [_bombers.id], "none", 0, {"fire": 2})
		_send(OrderKinds.ATTACK, [_ion_ship.profile.squad_id], "unit", _turret.uid)
	if t == 30 and not SquadronThink.live_ships(world, _bombers).is_empty():
		# A Hold order as well as Hold fire: the Bombers stand where they are and keep their guns quiet.
		_send(OrderKinds.HOLD, [_bombers.id], "point", Order.point(SquadronThink.live_ships(world, _bombers)[0].global_position))
	if _bombers != null:
		for held: Ship in SquadronThink.live_ships(world, _bombers):
			if held.get("hold_quiet") == true:
				for s: Ship in world.ships:
					if s.alive and s.team != team and s.visible_to(team) and s.global_position.distance_to(held.global_position) < 585.0:
						_quiet += 1
						break
	if t == 60:
		_send(OrderKinds.MOVE, [_mover.id], "point", _click)
	if t == 90 and _mover.order.has("target"):
		_taken = SquadronThink.point_of(_mover.order.get("target"))
	if _wing == null and t >= 600 and _wing_lead != null and _wing_lead.state == "flying" and _wing_lead.ship != null and is_instance_valid(_wing_lead.ship) and _wing_lead.ship.alive:
		Squads.make_wing(world, _wing_lead, PackedStringArray(["bomber"]))
		_wing = Squads.lead_record(world, team, _wing_lead.slot)
		Squads.launch_wingman(world, _wing, _wing, Squads.crew_of(world, _wing), _wing_lead.ship)
		_wing.fire_stance = 2
		_bought(1 - team, "fighter", 3, _open(_wing_lead.ship.global_position + Vector2(-500.0, 0.0), 200.0))
	if _wing != null:
		_wing.fire_stance = 2
		for mate: Ship in SquadronThink.live_ships(world, _wing):
			for s: Ship in world.ships:
				if s.alive and s.team != team and s.visible_to(team) and s.global_position.distance_to(mate.global_position) < 585.0:
					_met += 1
					break
	if _ion_ship != null and is_instance_valid(_ion_ship) and _ion_ship.alive:
		_ion_ship.hull = _ion_ship.hull_max
		if _turret != null and is_instance_valid(_turret) and _turret.damage_log.has(_ion_ship.uid):
			_ion_booked = maxf(_ion_booked, float(_turret.damage_log[_ion_ship.uid][0]))
	if t == MATCH_END:
		_verdicts()


## What the match reached, and, in the playback, what the replay itself says; then leave.
func _verdicts() -> void:
	_reached("wing_met", _met)
	_check("m1 the wingman on Hold fire met an enemy", _met > 0, "%d ticks" % _met)
	_reached("rock_click", roundi(_taken.distance_to(Vector2(_click))) if _taken != Vector2.INF else 0)
	_check("m2 the click in the rock went to a free place", _taken != Vector2.INF and _taken != Vector2(_click) and not world.asteroids.blocked(_taken, 14.0), "clicked %s, taken as %s" % [str(_click), str(_taken)])
	_reached("ion_on_bare", roundi(_ion_booked))
	_check("m3 the ion beam hit a turret with no shield", _ion_booked > 0.0 and (_turret == null or not is_instance_valid(_turret) or _turret.shields == null or _turret.shields.max_total <= 0.0), "booked %.1f" % _ion_booked)
	print("fightview_check: INFO move_free %s, hold_quiet %s, ion_share %s" % [Game.variant("move_free"), Game.variant("hold_quiet"), Game.variant("ion_share")])
	if Game.variant("hold_quiet") == "on":
		_reached("held_quiet", _quiet)
		_check("m4 a held Bomber with an enemy at its back was silent", _quiet > 0, "%d ship ticks" % _quiet)
	world.orders.close(world)
	if Game.options.has("replay"):
		var r := world.orders.replay
		_check("r1 the replay started", r != null)
		if r != null:
			_check("r2 fingerprint lines compared (%d)" % r.compared, r.compared > 0)
			_check("r3 no fingerprint line differed (%d)" % r.mismatches, r.mismatches == 0)
			_check("r4 every order of the log was played (%d left over)" % r.left_over(), r.left_over() == 0)
			_check("r5 the playback's own verdict", r.verdict_ok)
	print("fightview_check: %d checks, %d failures" % [checks, fails])
	if fails == 0:
		print("fightview_check: match 0 failures")
	_match = false
	get_tree().quit()


# --- the time one order takes ------------------------------------------------------

## Set the rule of one timed sample.
func _timed_rule(word: String) -> void:
	Game.variants["move_free"] = word


## With --fv-times: the wall time of (a) one order of w3's scene and (b) the tick in which a pause ends with five such
## orders waiting, the roads not asked before: "on" and "way" one sample each in turn, 50 of each, the middle and the
## worst and their ratios.
func _times() -> void:
	Game.variants["move_group"] = "off"
	var cap := int((load(RULES_PATH) as Script).get_script_constant_map().get("WAY_SEARCHES", -1))
	await _clear()
	_rock(_arena, ROCK_R)
	_wall()
	var recs: Array = []
	for i in 8:
		recs.append(_squad(_arena + Vector2(-1500.0, -700.0 + 200.0 * float(i))))
	await _frames(3)
	var ids: Array = recs.map(func(r: Squad) -> int: return r.id)
	var route := world.map.route
	var one := {"on": [], "way": []}
	var five := {"on": [], "way": []}
	var searched := 0
	for n in 50:
		for word: String in (["on", "way"] if n % 2 == 0 else ["way", "on"]):
			_timed_rule(word)
			route._cache.clear()
			route._cost_cache.clear()
			_zero_searches()
			var o := Order.make(OrderKinds.MOVE, 0, Rules.ADMIRAL_SEAT, true, {}, ids, "point", Order.point(_arena))
			var t0 := Time.get_ticks_usec()
			world.orders.apply_now(o)
			(one[word] as Array).append(float(Time.get_ticks_usec() - t0) / 1000.0)
			if word == "way":
				searched = _searches()
	for n in 50:
		for word: String in (["on", "way"] if n % 2 == 0 else ["way", "on"]):
			_timed_rule(word)
			get_tree().paused = true
			for k in 5:
				_submit(recs, _arena + Vector2(0.0, 15.0 * float(k - 2)))
			route._cache.clear()
			route._cost_cache.clear()
			var t0 := Time.get_ticks_usec()
			get_tree().paused = false
			for i in 8:
				if world.orders.queue.is_empty():
					break
				t0 = Time.get_ticks_usec()
				await get_tree().physics_frame
				await get_tree().process_frame
			(five[word] as Array).append(float(Time.get_ticks_usec() - t0) / 1000.0)
	for words: String in ["on", "way"]:
		(one[words] as Array).sort()
		(five[words] as Array).sort()
	var a1: Array = one["on"]
	var b1: Array = one["way"]
	var a5: Array = five["on"]
	var b5: Array = five["way"]
	print("fightview_check: TIMES cap %d, searches of one way order %d; one order: on middle %.2f worst %.2f ms, way middle %.2f worst %.2f ms, ratio %.2f and %.2f; the step of five: on middle %.2f worst %.2f ms, way middle %.2f worst %.2f ms, ratio %.2f and %.2f" % [cap, searched,
		a1[25], a1[49], b1[25], b1[49], b1[25] / a1[25], b1[49] / a1[49], a5[25], a5[49], b5[25], b5[49], b5[25] / a5[25], b5[49] / a5[49]])
	print("fightview_check: TIMES done")
