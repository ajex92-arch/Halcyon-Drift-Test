extends Node
## WHAT THIS IS: the check of the computer pilots' use of the energy pools (rule variant energy_pools "on"): they set the
## pools' priorities by what they are doing (five moods), their boosts ask the main pool, no computer reads the unused
## battery, braking counts on a weakened push, and the meter of the match probe counts right. With the switch off a
## computer asks and boosts as before. It prints one PASS or FAIL line for each case and
## "pools3_check: N failures (M checks)".
##
## HOW IT WORKS: it builds the normal match, clears the rocks and lets the world tick only for the squadron case; every
## other case stands the match still, launches real ships and calls the brain's own functions by hand (the pools' words
## are read BEFORE a ship steps, because a step wipes the request). A ship that must fly has a small stand-in at the
## controls that calls one flight function a tick. Parts of the game that an older build lacks are reached only by
## load() and call(), so there each case fails on its own line.
##
## HOW TO RUN IT ("godot" is the Godot console program, started from the folder that holds remake/):
##   godot --headless --path remake --fixed-fps 60 -- --auto --all-ai --no-pilots --no-jungle --no-admiral-ai --test=pools3_check
##
## WHO USES IT: main.gd loads it for --test=pools3_check (it calls setup()).

## The match probe's meter of the pools.
const METER_PATH := "res://tests/lib/fun_probe_pools.gd"
## One tick in seconds.
const DT := 1.0 / 60.0
## The words of the five moods (guns + 4 x shields + 16 x engines).
const WORDS := {"rest": 0, "travel": 16, "fight": 7, "flee": 52, "flee_hit": 28}
## The twelve hulls.
const HULLS := ["scout", "fighter", "lance", "bomber_light", "bomber", "bomber_heavy", "logistics", "support", "flak", "ion", "destroyer", "battlecruiser"]
## How far nine tail-first runs of a Fighter overshot, added up, with the sum that counted on the full main engine
## (printed by this case on the build before the change), in world units.
const OLD_OVERSHOOT := 812.0


## Someone at a ship's controls who does one thing each tick (a computer's boost rules apply to it).
class Hand extends RefCounted:
	var step: Callable

	func flies_by_computer() -> bool:
		return true

	func update(ship: Ship, _dt: float) -> void:
		step.call(ship)


## The running match (set by setup()).
var world: World
## How many checks ran, and how many failed.
var checks := 0
var failures := 0
## An open spot the ships stand at, and a place and heading on the open lane.
var _mid := Vector2.ZERO
var _lane := Vector2.ZERO
var _dir := Vector2.RIGHT


## main.gd calls this once, right after the World is built.
func setup(w: World) -> void:
	world = w
	_mid = Vector2(MapLayout.CX, MapLayout.CY - 1400.0)
	_run.call_deferred()


## Run the cases, print the verdict and quit.
func _run() -> void:
	for _i in 5:
		await get_tree().process_frame
	world.asteroids.alive.fill(0)
	world.asteroids.queries.reset_clear()
	_find_lane()
	await _case_squadron_orders()
	world.set_physics_process(false)
	_case_off_answers()
	_case_off_limits()
	_case_moods()
	_case_ticks()
	_case_every_brain()
	_case_takeover_words()
	_case_key_boost()
	_case_closing_boost()
	_case_auto_boost()
	_case_follower()
	_case_hot_core()
	_case_braking()
	_case_tail_first()
	_case_meter()
	_case_one_team()
	print("pools3_check: %d failures (%d checks)" % [failures, checks])
	get_tree().quit()


## Count one check: print PASS or FAIL.
func _check(name: String, ok: bool, detail: String = "") -> void:
	checks += 1
	if not ok:
		failures += 1
	print("%s %s %s" % ["PASS" if ok else "FAIL", name, detail])


# --- helpers -----------------------------------------------------------------------------------

## A place on the open lane between the motherships with room ahead.
func _find_lane() -> void:
	var a: Vector2 = world.map.mothership_pos[0]
	var b: Vector2 = world.map.mothership_pos[1]
	_dir = (b - a).normalized()
	for t: float in [0.3, 0.35, 0.4, 0.25, 0.2, 0.5, 0.15]:
		_lane = a.lerp(b, t)
		if world.map.in_open_lane(_lane) and world.map.in_open_lane(_lane + _dir * 3000.0) and world.map.in_open_lane(_lane - _dir * 800.0):
			break
	print("pools3_check: REACHED lane place %s, open there and 3000 ahead: %s" % [_lane, world.map.in_open_lane(_lane) and world.map.in_open_lane(_lane + _dir * 3000.0)])


## A launched ship of hull `hid` for `team`, with the pools on or off, standing at `at` facing east, nobody at it.
func _launch(hid: String, on: bool, team: int = 1, at: Vector2 = Vector2.INF) -> Ship:
	Game.team_variants[team] = {"energy_pools": "on"} if on else {}
	var p := PilotProfile.new("P%d" % world.profiles.size(), team, 20 + world.profiles.size(), false)
	p.hull_id = hid
	world.profiles.append(p)
	var s := world.launch(p)
	Game.team_variants[team] = {}
	s.controller = null
	_hold(s, _mid if at == Vector2.INF else at)
	world.registry.rebuild_hashes()
	return s


## Stand `s` at `at`, at rest, facing east.
func _hold(s: Ship, at: Vector2) -> void:
	s.global_position = at
	s.rotation = 0.0
	s.velocity = Vector2.ZERO
	s.controls.aim_point = at + Vector2(2000.0, 0.0)
	s.controls.face_point = s.controls.aim_point


## Put ship `s` away and make it dead so nothing looks at it again.
func _retire(s: Ship) -> void:
	s.controller = null
	s.global_position = Vector2(-50000.0, -50000.0)
	s.alive = false
	world.registry.rebuild_hashes()


## A brain for ship `s`, skill `skill`.
func _brain(s: Ship, skill: float = 1.0) -> PilotAI:
	var b := PilotAI.new(world, s.profile)
	b.skill = skill
	return b


## Make the facts of one think: the brain's state, the hull's share, a hit just now or long ago, the target (or none)
## and how far the goal is.
func _facts(b: PilotAI, s: Ship, state: String, hull: float, hit: bool, target: Unit, goal_far: float) -> void:
	b.state = state
	s.hull = s.hull_max * hull
	s.last_damage_time = world.time if hit else -999.0
	b.target = target
	b.goal = s.global_position + Vector2(goal_far, 0.0)


## Let the brain set its energy and return [priority request, energy request] as written, before any ship step.
func _asks(b: PilotAI, s: Ship) -> Array:
	s.controls.priority_request = -1
	s.controls.energy_request = -1
	b.systems.set_energy_and_shields(s)
	return [s.controls.priority_request, s.controls.energy_request]


## The facts that stand for one mood; `foe` is a near enemy.
func _mood_facts(b: PilotAI, s: Ship, mood: String, foe: Ship) -> void:
	match mood:
		"rest":
			_facts(b, s, "lane", 1.0, false, null, 100.0)
		"travel":
			_facts(b, s, "lane", 1.0, false, null, 4000.0)
		"fight":
			_facts(b, s, "lane", 1.0, false, foe, 100.0)
		"flee":
			_facts(b, s, "retreat", 1.0, false, null, 100.0)
		"flee_hit":
			_facts(b, s, "retreat", 1.0, true, null, 100.0)


## Set pool `which` of `s` to the share `share` of its size.
func _share(s: Ship, which: String, share: float) -> void:
	var c: PoolCell = s.pools.get(which)
	c.take(c.mp)
	c.put(roundi(c.cap_mp * share))


## An enemy of `s`, `away` world units ahead of it, seen.
func _foe(s: Ship, away: float, hid: String = "fighter") -> Ship:
	var f := _launch(hid, false, 1 - s.team, s.global_position + Vector2(away, 0.0))
	f.visible_mask |= 1 << s.team
	return f


# --- off: as before ----------------------------------------------------------------------------

## c1: the answers with the pools off in twelve made states, and nothing from a skill of 0.
func _case_off_answers() -> void:
	var s := _launch("fighter", false, 0)
	var near := _foe(s, 500.0)
	var far := _foe(s, 9000.0)
	var rows := [
		["lane", 1.0, false, null, 100.0], ["lane", 1.0, false, null, 4000.0], ["lane", 1.0, false, near, 100.0], ["lane", 1.0, true, near, 100.0],
		["home", 1.0, false, near, 4000.0], ["home", 1.0, false, near, 100.0], ["retreat", 1.0, false, null, 100.0], ["retreat", 1.0, true, null, 100.0],
		["lane", 0.3, false, near, 100.0], ["lane", 0.3, true, null, 4000.0], ["lane", 1.0, false, far, 4000.0], ["lane", 1.0, true, null, 100.0],
	]
	var got: Array = []
	var priority: Array = []
	var zero: Array = []
	for r: Array in rows:
		var b := _brain(s)
		_facts(b, s, r[0], r[1], r[2], r[3], r[4])
		var a := _asks(b, s)
		priority.append(a[0])
		got.append(a[1])
		var z := _brain(s, 0.0)
		_facts(z, s, r[0], r[1], r[2], r[3], r[4])
		zero.append(_asks(z, s)[1])
	var want := [0, 3, 1, 1, 3, 0, 3, 2, 3, 2, 3, 0]
	_check("c1 off: the twelve answers", got == want, "got %s want %s" % [got, want])
	_check("c1 off: no priority is asked", priority.count(-1) == rows.size(), str(priority))
	_check("c1 off: a skill of 0 asks nothing", zero.count(-1) == rows.size(), str(zero))
	for x: Ship in [s, near, far]:
		_retire(x)


## c2: the pilot's, the wingman's and the squadron's boost limit over a battery of 0 to 100 percent.
func _case_off_limits() -> void:
	var s := _launch("fighter", false, 0, _lane)
	var pilot := ""
	var wing := ""
	var squad := ""
	var want := ""
	for i in 21:
		s.energy.value = s.energy.max_value * (i / 20.0)
		want += "1" if i > 10 else "0"
		pilot += "1" if PilotFlight.boost_room(s, 5000.0, false) else "0"
		wing += "1" if _wing_boost(s) else "0"
		squad += "1" if _squad_boost(s) else "0"
	_check("c2 off: the pilot's boost needs more than half the battery", pilot == want, pilot)
	_check("c2 off: the wingman's boost needs more than half the battery", wing == want, wing)
	_check("c2 off: the squadron's boost needs more than half the battery", squad == want, squad)
	_retire(s)


## Would a wingman of `s`, holding a place far ahead on the lane, boost on the way?
func _wing_boost(s: Ship) -> bool:
	_hold(s, _lane)
	s.rotation = _dir.angle()
	var b := WingmanAI.new(world, s.profile)
	b.mode = "hold"
	b.rock_between = false
	s.controls.boost = false
	b.call("_fly_to", s, _lane + _dir * 900.0)
	return s.controls.boost


## The same for a bought squadron's ship.
func _squad_boost(s: Ship) -> bool:
	_hold(s, _lane)
	s.rotation = _dir.angle()
	var b := SquadronBrain.new(world, s.profile)
	b.sq = Squad.new()
	b.sq.engine = {"mode": "stop"}
	b.rock_between = false
	s.controls.boost = false
	b.call("_fly_to", s, _lane + _dir * 900.0)
	return s.controls.boost


# --- on: moods ---------------------------------------------------------------------------------

## c3: five moods, five words; never a routing setting; also for a skill of 0. Each once from word 0 and once from 63.
func _case_moods() -> void:
	var s := _launch("fighter", true)
	var foe := _foe(s, 500.0)
	for skill: float in [1.0, 0.0]:
		for mood: String in WORDS:
			var got: Array = []
			var settings: Array = []
			for from: int in [0, 63]:
				s.pools.set_priority_word(from)
				var b := _brain(s, skill)
				_mood_facts(b, s, mood, foe)
				var a := _asks(b, s)
				got.append(a[0])
				settings.append(a[1])
			var word: int = WORDS[mood]
			var want := [word if word != 0 else -1, word]
			_check("c3 on: %s asks the word %d (skill %.0f) and no setting" % [mood, word, skill], got == want and settings == [-1, -1], "asked %s, settings %s" % [got, settings])
	_retire(s)
	_retire(foe)


## One think at tick `tick` in mood `mood`; the ship takes the word at once. Returns the ship's word.
func _think_at(b: PilotAI, s: Ship, tick: int, mood: String, foe: Ship) -> int:
	world.tick_count = tick
	_mood_facts(b, s, mood, foe)
	var a := _asks(b, s)
	if a[0] >= 0:
		s.pools.set_priority_word(a[0])
	return s.pools.priority_word()


## c4: the hold, tick by tick.
func _case_ticks() -> void:
	var was := world.tick_count
	var s := _launch("fighter", true)
	var foe := _foe(s, 500.0)
	var b := _brain(s)
	var t0 := 1000
	_check("c4 on: travel at once", _think_at(b, s, t0, "travel", foe) == 16, str(s.pools.priority_word()))
	_check("c4 on: a contact 15 ticks later is taken at once", _think_at(b, s, t0 + 15, "fight", foe) == 7, str(s.pools.priority_word()))
	var seen: Array = []
	for i in range(1, 41):
		var w := _think_at(b, s, t0 + 15 + i * 15, "fight" if i % 2 == 0 else "travel", foe)
		if not seen.has(w):
			seen.append(w)
	_check("c4 on: a target there and gone at every think for 10 s changes nothing", seen == [7], str(seen))
	var last := t0 + 15 + 600
	var at_105 := _think_at(b, s, last + 105, "travel", foe)
	var at_119 := _think_at(b, s, last + 119, "travel", foe)
	var at_120 := _think_at(b, s, last + 120, "travel", foe)
	_check("c4 on: gone for good, the fight stays until the first think 120 ticks after it was last seen", at_105 == 7 and at_119 == 7 and at_120 == 16, str([at_105, at_119, at_120]))
	_retire(s)
	s = _launch("fighter", true)
	b = _brain(s)
	var t := 5000
	var got: Array = [_think_at(b, s, t, "travel", foe), _think_at(b, s, t + 30, "flee_hit", foe)]
	got.append(_think_at(b, s, t + 45, "flee", foe))
	got.append(_think_at(b, s, t + 149, "flee", foe))
	got.append(_think_at(b, s, t + 150, "flee", foe))
	got.append(_think_at(b, s, t + 165, "fight", foe))
	got.append(_think_at(b, s, t + 269, "fight", foe))
	got.append(_think_at(b, s, t + 270, "fight", foe))
	var want := [16, 28, 28, 28, 52, 52, 52, 7]
	_check("c4 on: hit in a retreat, then quiet, then the fight again, each at its tick", got == want, "got %s want %s" % [got, want])
	var s2 := _launch("fighter", true)
	s2.pools.set_priority_word(63)
	var fresh := _think_at(b, s2, t + 271, "rest", foe)
	_check("c4 on: a new ship takes its mood at once", fresh == 0 and s2.uid != s.uid, str(fresh))
	world.tick_count = was
	for x: Ship in [s, s2, foe]:
		_retire(x)


## c5: a wingman, a bought squadron's ship, the stand-in and the deputy's brain ask the same words.
func _case_every_brain() -> void:
	var s := _launch("fighter", true)
	var foe := _foe(s, 500.0)
	var brains := {"wingman": WingmanAI.new(world, s.profile), "squadron": SquadronBrain.new(world, s.profile), "stand-in": PilotAI.new(world, s.profile), "deputy": PilotAI.new(world, s.profile)}
	(brains["squadron"] as SquadronBrain).sq = Squad.new()
	(brains["stand-in"] as PilotAI).skill = RtsHulls.STANDIN_SKILL
	(brains["stand-in"] as PilotAI).hold_point = s.global_position
	var was := world.tick_count
	for name: String in brains:
		var b: PilotAI = brains[name]
		var got: Array = []
		var tick := 2000
		for mood: String in ["rest", "travel", "fight", "flee", "flee_hit"]:
			got.append(_think_at(b, s, tick, mood, foe))
			tick += 15
		_check("c5 on: the %s brain asks the five words" % name, got == [0, 16, 7, 52, 28], str(got))
		s.pools.set_priority_word(0)
	var sq_brain := brains["squadron"] as SquadronBrain
	sq_brain.sq.engine = {"mode": "retreat"}
	var word := _think_at(sq_brain, s, 9000, "fight", foe)
	var leaving: bool = sq_brain.has_method("leaving") and bool(sq_brain.call("leaving"))
	_check("c5 on: a squadron whose plan is Retreat counts as leaving and takes the flee mood", leaving and word == 52, "leaving %s, word %d" % [leaving, word])
	world.tick_count = was
	_retire(s)
	_retire(foe)


## c5, in the live match: a bought squadron in a fight gets the order Retreat, then Move.
func _case_squadron_orders() -> void:
	Game.team_variants[0] = {"energy_pools": "on"}
	world.teams[0].admiral = "ai"
	world.teams[0].treasury = 0.0
	var it := world.teams[0].production.spawn_now("fighter", 2)
	var sq: Squad = world.squads.get(int(it["squad"])) as Squad
	var foe_item := world.teams[1].production.spawn_now("battlecruiser", 1)
	var foe_sq: Squad = world.squads.get(int(foe_item["squad"])) as Squad
	var ships: Array[Ship] = []
	for uid: int in sq.member_uids:
		ships.append(world.by_uid.get(uid) as Ship)
	var foe := world.by_uid.get(foe_sq.member_uids[0]) as Ship
	foe.controller = null
	foe.global_position = _lane + _dir * 700.0
	for i in ships.size():
		ships[i].global_position = _lane + Vector2(0.0, 150.0 * i)
		ships[i].velocity = Vector2.ZERO
		ships[i].rotation = _dir.angle()
	sq.rally = Vector2i(_lane)
	await _live(foe, 90)
	var a := ships[0]
	var fought := a.pools.priority_word()
	print("pools3_check: REACHED squadron brain %s, word in the fight %d" % [a.controller is SquadronBrain, fought])
	_check("c5 live: a bought squadron in a fight asks the fight's word", a.controller is SquadronBrain and fought == 7, str(fought))
	world.orders.submit(Order.make(OrderKinds.RETREAT, 0, Rules.ADMIRAL_SEAT, true, {}, [sq.id]))
	await _live(foe, 18)
	var back := a.pools.priority_word()
	_check("c5 live: within 15 ticks of the order Retreat it feeds its engines (hit just now, its shields)", back == 52 or back == 28, str(back))
	await _live(foe, 60)
	world.orders.submit(Order.make(OrderKinds.MOVE, 0, Rules.ADMIRAL_SEAT, true, {}, [sq.id], "point", Vector2i(_lane - _dir * 600.0)))
	await _live(foe, 60)
	var held := a.pools.priority_word()
	await _live(foe, 180)
	var after := a.pools.priority_word()
	_check("c5 live: after the order Move the flight's word is held and then let go", (held == 52 or held == 28) and after != 52 and after != 28, "after 60 ticks %d, after 240 %d" % [held, after])
	for s: Ship in ships:
		world.combat.kill_silently(s)
	world.combat.kill_silently(foe)
	world.squads.erase(sq.id)
	world.squads.erase(foe_sq.id)
	Game.team_variants[0] = {}


## Let the match tick `n` times with `foe` seen by team 0.
func _live(foe: Ship, n: int) -> void:
	for _i in n:
		foe.visible_mask |= 1
		await get_tree().physics_frame


## c6 (the words only; the whole takeover is recorded and replayed by tests/pools3_drive.gd): a deputy's takeover gives
## the ship back with the word it took.
func _case_takeover_words() -> void:
	var s := _launch("fighter", true)
	var human := PlayerController.new(world)
	var d := Deputy.new(world, 1)
	var drv := Deputy.TakeoverDriver.new()
	drv.deputy = d
	drv.human = human
	s.controller = drv
	s.pools.set_priority_word(1)
	d.set("_driver", drv)
	d.set("_taken_ship", s)
	if d.get("_taken_word") != null:
		d.set("_taken_word", 1)
	s.pools.set_priority_word(52)
	s.controls.priority_request = 17
	d.call("_end_takeover")
	_check("c6 on: a takeover ends with the word it began with and no request left", s.pools.priority_word() == 1 and s.controls.priority_request == -1, "word %d, request %d" % [s.pools.priority_word(), s.controls.priority_request])
	_retire(s)


# --- on: boosts --------------------------------------------------------------------------------

## c7: the key boost asks the main pool, with the engines' pool full.
func _case_key_boost() -> void:
	var s := _launch("fighter", true, 0, _lane)
	for share: float in [0.49, 0.51]:
		var got: Array = []
		for who in 3:
			_share(s, "main", share)
			_share(s, "engines", 1.0)
			got.append(PilotFlight.boost_room(s, 5000.0, false) if who == 0 else (_wing_boost(s) if who == 1 else _squad_boost(s)))
		var want := share > 0.5
		_check("c7 on: at a main pool of %d percent, pilot, wingman and crew %s" % [roundi(share * 100.0), "boost" if want else "do not boost"], got == [want, want, want], str(got))
	_retire(s)


## c7: the closing boost of a fight keeps a quarter of the main pool; the break turn keeps none.
func _case_closing_boost() -> void:
	var s := _launch("fighter", true, 1, _lane)
	var reach := PilotTargeting.main_reach(s)
	var foe := _foe(s, reach * 2.2)
	var got: Array = []
	for share: float in [0.24, 0.26]:
		_hold(s, _lane)
		var b := _brain(s)
		b.target = foe
		_share(s, "main", share)
		s.controls.boost = false
		b.combat.fight(s)
		got.append(s.controls.boost)
	_check("c7 on: the closing boost of a fight needs more than a quarter of the main pool", got == [false, true], "at 24 and 26 percent: %s (reach %.0f, away %.0f)" % [got, reach, reach * 2.2])
	_hold(s, _lane)
	var b2 := _brain(s)
	b2.target = foe
	_share(s, "main", 0.01)
	b2.combat.set("_break_until", world.time + 1.0)
	s.controls.boost = false
	b2.combat.fight(s)
	_check("c7 on: the break turn asks for its boost at 1 percent", s.controls.boost and not s.controls.drift, "boost %s, drift %s" % [s.controls.boost, s.controls.drift])
	_retire(s)
	_retire(foe)


## c7: the boost that starts by itself starts after a straight run at top speed and stops under half the main pool.
func _case_auto_boost() -> void:
	var s := _launch("fighter", true, 0, _lane)
	var b := _brain(s)
	var hand := Hand.new()
	var goal := _lane + _dir * 2600.0
	hand.step = func(ship: Ship) -> void: b.flight.travel(ship, goal, 160.0)
	s.rotation = _dir.angle()
	s.velocity = _dir * s.f_max
	s.controller = hand
	var started := -1
	for i in 150:
		_share(s, "main", 0.8)
		s.sim_update(DT)
		s.global_position = _lane
		if s.boosting and started < 0:
			started = i
	var gone := -1
	for i in 60:
		_share(s, "main", 0.49)
		s.sim_update(DT)
		s.global_position = _lane
		if not s.boosting and gone < 0:
			gone = i
	_check("c7 on: the boost starts by itself on a straight run", started >= 60, "started at tick %d" % started)
	_check("c7 on: with the main pool at 49 percent it is gone within 15 ticks", started >= 0 and gone >= 0 and gone <= 15, "gone after %d ticks" % gone)
	_retire(s)


## c7: a follower at 40 percent of its main pool behind a boosting leader gets over half and boosts again.
func _case_follower() -> void:
	var lead := _launch("fighter", true, 0, _lane + _dir * 700.0)
	var s := _launch("fighter", true, 0, _lane)
	lead.velocity = _dir * lead.f_max
	lead.rotation = _dir.angle()
	s.velocity = lead.velocity
	s.rotation = _dir.angle()
	var b := WingmanAI.new(world, s.profile)
	b.leader = lead
	b.mode = "follow"
	b.rock_between = false
	var hand := Hand.new()
	hand.step = func(ship: Ship) -> void: b.call("_fly_to", ship, lead.global_position - _dir * 200.0)
	s.controller = hand
	_share(s, "main", 0.4)
	var over := -1
	var again := -1
	var held := 0
	for i in 1200:
		s.sim_update(DT)
		s.global_position -= lead.velocity * DT
		held += 1 if s.controls.forward >= 0.99 else 0
		if over < 0 and s.pools.main.fraction() > 0.5:
			over = i
		if over >= 0 and again < 0 and s.boosting:
			again = i
	print("pools3_check: REACHED follower: W full on %d of 1200 ticks, main over half at %d, boost again at %d" % [held, over, again])
	_check("c7 on: the follower's main pool gets over half within 20 s and it boosts again", over >= 0 and again >= 0, "over at %d, boost at %d" % [over, again])
	_retire(s)
	_retire(lead)


## c8: a Heavy Bomber whose gun pool is 28 with a run that costs 25 commits when the pool is full, and waits below.
func _case_hot_core() -> void:
	var s := _launch("bomber_heavy", true, 0, _lane)
	var m := s.run_mount
	m.def = m.def.duplicate()
	m.def["energy"] = 25.0
	s.pools.guns.resize(28000)
	var foe := _foe(s, 900.0, "destroyer")
	var got: Array = []
	for mp: int in [28000, 27900]:
		_hold(s, _lane)
		var b := _brain(s)
		var reach := PilotTargeting.main_reach(s)
		b.run.call("_pick_launch", foe)
		var away: float = float(b.run.call("_hit_size", foe)) + reach * float(b.run.get("_launch_frac"))
		foe.global_position = _lane + Vector2(away, 0.0)
		b.run.set("_frac_for", foe.get_instance_id())
		s.fan_points = 100000
		s.pools.guns.take(s.pools.guns.mp)
		s.pools.guns.put(mp)
		s.controls.fire = false
		b.run.call("_get_ready", s, foe, foe.global_position, away, reach)
		got.append(s.controls.fire)
	_check("c8 on: at 28 of 28 the run is committed, at 27.9 it waits", got == [true, false], "committed %s" % [got])
	_retire(s)
	_retire(foe)


# --- on: braking -------------------------------------------------------------------------------

## c9: on all twelve hulls the reverse and side push are never weakened, and a ship that has neither plans its slot
## speed with the weakened main push.
func _case_braking() -> void:
	var kept: Array = []
	var planned: Array = []
	for hid: String in HULLS:
		var s := _launch(hid, true, 0, _lane)
		var rev := s.f_reverse
		var side := s.f_strafe
		s.pools.engines.take(s.pools.engines.mp)
		s.pools.pay_thrust(1.0)
		if not (s.pools.push_factor() < 0.99 and s.f_reverse == rev and s.f_strafe == side):
			kept.append(hid)
		s.f_reverse = 0.0
		s.f_strafe = 0.0
		var away := 0.0
		var full := 0.0
		var weak := 0.0
		for d in range(40, 3000, 20):
			full = minf(minf(d * 1.6, sqrt(2.0 * 0.5 * s.f_accel * d)), s.f_max)
			weak = minf(minf(d * 1.6, sqrt(2.0 * 0.5 * s.f_accel * s.pools.push_factor() * d)), s.f_max)
			if full - weak > 20.0:
				away = d
				break
		var b := SquadronBrain.new(world, s.profile)
		b.sq = Squad.new()
		b.sq.engine = {"mode": "stop"}
		b.rock_between = false
		_hold(s, _lane)
		s.velocity = Vector2((full + weak) * 0.5, 0.0)
		b.call("_fly_to", s, _lane + Vector2(away, 0.0))
		if not (away > 0.0 and s.controls.forward < 0.0):
			planned.append("%s %.2f at %.0f" % [hid, s.controls.forward, away])
		_retire(s)
	_check("c9 on: with half push the reverse and side push are whole on all twelve hulls", kept.is_empty(), str(kept))
	_check("c9 on: without them the slot speed counts on the weakened push", planned.is_empty(), str(planned))


## c10: a Fighter sliding tail first toward its goal with empty pools overshoots less than with the old sum. Nine goals,
## 200 to 1,000 ahead: the ship turns as it goes, so only some distances find it still tail first at the braking point.
func _case_tail_first() -> void:
	var s := _launch("fighter", true, 0, _lane)
	var total := 0.0
	var each: Array = []
	var boosted := 0
	for away: int in range(200, 1001, 100):
		var b := _brain(s)
		var goal := _lane + _dir * away
		var hand := Hand.new()
		hand.step = func(ship: Ship) -> void: b.flight.travel(ship, goal, 0.0)
		_hold(s, _lane)
		s.rotation = _dir.angle() + PI
		s.velocity = _dir * s.f_max
		s.controller = hand
		# The engines have run short before the run begins: a ship's push is only weakened after a payment fell short.
		_share(s, "main", 0.0)
		_share(s, "engines", 0.0)
		s.pools.pay_thrust(1.0)
		var past := 0.0
		for _i in 360:
			_share(s, "main", 0.0)
			_share(s, "engines", 0.0)
			s.sim_update(DT)
			boosted += 1 if s.boosting else 0
			past = maxf(past, (s.global_position - goal).dot(_dir))
		each.append(roundi(past))
		total += past
	print("pools3_check: c10 overshoots %s, together %.1f (the old sum: %.1f), boost ticks %d" % [each, total, OLD_OVERSHOOT, boosted])
	_check("c10 on: the tail-first Fighter overshoots less than with the old sum", total < OLD_OVERSHOOT and boosted == 0, "%.1f against %.1f" % [total, OLD_OVERSHOOT])
	_retire(s)


# --- the meter ---------------------------------------------------------------------------------

## The meter's row for ship `s`'s team, kind and hull, or {} when there is none.
func _row(meter: Object, s: Ship) -> Dictionary:
	for r: Dictionary in meter.call("rows"):
		if int(r["team"]) == s.team and str(r["hull"]) == s.hull_id:
			return r
	return {}


## Step `s` `n` ticks and let the meter read after each. `before` is called before each step.
func _metered(meter: Object, s: Ship, n: int, before: Callable = Callable()) -> void:
	for _i in n:
		if before.is_valid():
			before.call()
		s.sim_update(DT)
		meter.call("read")


## c13: the meter counts paid shots, spent energy, empty ticks, unpaid bursts, guns that fire without a trigger and a
## ship's last tick.
func _case_meter() -> void:
	if not ResourceLoader.exists(METER_PATH):
		_check("c13 meter: this build has the meter", false, "no tests/lib/fun_probe_pools.gd")
		return
	var part: GDScript = load(METER_PATH)
	for s0: Ship in world.ships:
		s0.alive = false
	var s := _launch("fighter", true)
	var meter: Object = part.new()
	meter.call("start", world)
	meter.call("read")
	s.controls.fire = true
	_metered(meter, s, 300)
	var r := _row(meter, s)
	_check("c13 meter: a Fighter firing for 5 s: paid shots times 2000 are what its guns spent", int(r.get("shots", 0)) > 0 and int(r.get("shots", 0)) * 2000 == int(r.get("spent_guns", -1)), "shots %s, spent %s" % [r.get("shots"), r.get("spent_guns")])
	_retire(s)
	s = _launch("fighter", true)
	meter = part.new()
	meter.call("start", world)
	s.controls.fire = true
	_share(s, "guns", 0.0)
	_share(s, "main", 0.0)
	meter.call("read")
	# No reactor: a ship works its stats out again now and then, so it is put out before every step.
	var dark := func() -> void: s.pools.reactor_ms = 0
	_metered(meter, s, 120, dark)
	r = _row(meter, s)
	_check("c13 meter: with the gun and main pool empty there is no shot and every engaged tick is an empty one", int(r.get("shots", -1)) == 0 and int(r.get("engaged", 0)) > 0 and r.get("empty_guns") == r.get("engaged"), "shots %s, engaged %s, empty %s" % [r.get("shots"), r.get("engaged"), r.get("empty_guns")])
	_retire(s)
	s = _launch("ion", true)
	meter = part.new()
	meter.call("start", world)
	_share(s, "guns", 0.0)
	_share(s, "main", 0.0)
	s.controls.fire = true
	meter.call("read")
	dark = func() -> void: s.pools.reactor_ms = 0
	_metered(meter, s, 200, dark)
	r = _row(meter, s)
	_check("c13 meter: an Ion Frigate with empty pools: one unpaid burst and no shot", int(r.get("unpaid_bursts", 0)) == 1 and int(r.get("shots", -1)) == 0, "unpaid %s, shots %s" % [r.get("unpaid_bursts"), r.get("shots")])
	_retire(s)
	s = _launch("destroyer", true)
	var foe := _launch("battlecruiser", false, 0, _mid + Vector2(0.0, -600.0))
	foe.visible_mask |= 1 << s.team
	world.registry.rebuild_hashes()
	meter = part.new()
	meter.call("start", world)
	s.controls.fire = false
	s.controls.aim_point = _mid + Vector2(0.0, 2000.0)
	meter.call("read")
	_metered(meter, s, 180, func() -> void: foe.visible_mask |= 1 << s.team)
	r = _row(meter, s)
	_check("c13 meter: a Destroyer's guns of the other side count without a trigger", int(r.get("trigger", -1)) == 0 and int(r.get("shots", 0)) > 0 and int(r.get("engaged", 0)) > 0, "trigger %s, shots %s, engaged %s" % [r.get("trigger"), r.get("shots"), r.get("engaged")])
	_retire(s)
	_retire(foe)
	s = _launch("fighter", true)
	meter = part.new()
	meter.call("start", world)
	meter.call("read")
	s.controls.fire = true
	s.sim_update(DT)
	meter.call("on_unit_killed", s)
	r = _row(meter, s)
	_check("c13 meter: the spending of a ship's last tick is in", int(r.get("shots", 0)) == 1 and int(r.get("spent_guns", 0)) == 2000, "shots %s, spent %s" % [r.get("shots"), r.get("spent_guns")])
	_retire(s)


## c14: with one team on, its computers write words and the other's write settings, and neither writes both.
func _case_one_team() -> void:
	var on := _launch("fighter", true, 1)
	var off := _launch("fighter", false, 0, _mid + Vector2(0.0, 4000.0))
	var foe_on := _foe(on, 500.0)
	var foe_off := _foe(off, 500.0)
	var b_on := _brain(on)
	_facts(b_on, on, "lane", 1.0, false, foe_on, 100.0)
	var a := _asks(b_on, on)
	var b_off := _brain(off)
	_facts(b_off, off, "lane", 1.0, false, foe_off, 100.0)
	var c := _asks(b_off, off)
	_check("c14: the team with pools writes a word and no setting", a == [7, -1], str(a))
	_check("c14: the team without writes a setting and no word", c == [-1, 1], str(c))
	for x: Ship in [on, off, foe_on, foe_off]:
		_retire(x)
