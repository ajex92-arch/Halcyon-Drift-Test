extends Node
## WHAT THIS IS: the scripted human of the replay proof of the two paid guns (switch gun_parts): it buys one gun through the hangar's
## command door, launches and holds fire, so a recording holds a buy, a launch and flight controls, and a replay of it must give
## the same match.
##
## HOW IT WORKS: setup() adds the det_hash test as its child (the hash lines the two runs are compared by) and, when no replay is
## running, plays. Both runs give the human the same credits at the same tick (a gift is not a command, so a replay does not hold
## it). The recording run then buys the hull (a Scout for the Needle, a Fighter for the Scattergun), buys the gun, launches and
## holds fire with the aim ahead. Both runs check that the launched ship carries the paid gun and that rounds of it left. When the
## run ends it prints "gun_parts_drive: N failures".
##
## HOW TO RUN IT ("godot" is the Godot console program; the recording lands in <dir>):
##   record: godot --headless --path remake --fixed-fps 60 -- --auto --role=pilot --bot=input --seed=7 --secs=40 --record --recordings-dir=<dir> --record-name=gn --test=gun_parts_drive --gun=gun_needle --variant=gun_parts:on,parts_wave:on
##   (gun_parts counts as on only while parts_wave is on)
##   replay: godot --headless --path remake --fixed-fps 60 -- --seed=7 --secs=40 --replay=<dir>/gn.log --test=gun_parts_drive --gun=gun_needle
##
## WHO USES IT: main.gd loads it for --test=gun_parts_drive; a check list may run it.

## The weapon each paid gun puts on the hull.
const WEAPON := {"gun_needle": "needle_gun", "gun_scatter": "scatter_gun"}
## The hull the drive buys for each gun.
const HULL := {"gun_needle": "scout", "gun_scatter": "fighter"}
## The credits both runs give the human.
const PURSE := 100000.0
## The tick of the gift.
const GIFT_AT := 5
## The tick of the hull.
const HULL_AT := 10
## The tick of the gun.
const BUY_AT := 20
## The tick of the launch.
const LAUNCH_AT := 30
## The first tick of fire.
const FIRE_AT := 60

## The running match.
var world: World
## How many checks failed.
var fails := 0
## The hash test whose lines the two runs are compared by.
var _det: Node
## True when this run plays the human (no replay is running).
var _driving := false
## The paid gun of this run (--gun=<id>).
var _gun := ""
## The launched gun seen at the first tick the human flies, "" before it.
var _mounted := ""
## How many times the gun fired.
var _shots := 0
## In how many ticks a round of it was in flight.
var _rounds := 0
## The gun's cooldown at the last tick (a jump up is a shot).
var _last_cd := 0.0


## main.gd calls this once, right after the World is built.
func setup(w: World) -> void:
	world = w
	process_physics_priority = -100
	_gun = str(Game.opt("gun", "gun_needle"))
	_det = load("res://tests/det_hash.gd").new()
	add_child(_det)
	_det.call("setup", w)
	_driving = not Game.options.has("replay")


## Before the World's tick: give the credits, play the seat (not on a replay) and watch the ship.
func _physics_process(_dt: float) -> void:
	if world == null or world.human == null:
		return
	var n := world.tick_count
	var h := world.human
	if n == GIFT_AT:
		h.credits = PURSE
		print("gun_parts_drive: credits at tick %d: %.0f" % [n, h.credits])
	if n == BUY_AT + 5:
		print("gun_parts_drive: credits at tick %d: %.0f, parts %s" % [n, h.credits, str(h.modules)])
	if _driving:
		_play(n)
	_watch()


## Play the seat: the hull, the gun, the launch, then fire with the aim ahead of the nose.
func _play(n: int) -> void:
	var h := world.human
	if n == HULL_AT:
		_check("the hull is bought", HumanCmd.run(world, "buy_hull", [HULL[_gun]]) == "")
	elif n == BUY_AT:
		var said := HumanCmd.run(world, "toggle_module", [_gun])
		_check("the gun is bought (%s)" % said, said == "")
	elif n == LAUNCH_AT:
		var out := HumanCmd.run(world, "launch")
		_check("the launch (%s)" % out, out == "")
	elif n >= FIRE_AT and h.ship != null and is_instance_valid(h.ship) and h.ship.alive:
		world.test_mouse = h.ship.global_position + Vector2.from_angle(h.ship.rotation) * 600.0
		world.mouse_fire = true
		Input.action_press("thrust_forward")


## Look at the flown ship: its gun, the shots of the gun and the rounds in flight.
func _watch() -> void:
	var s := world.human.ship
	if s == null or not is_instance_valid(s) or s.mounts.is_empty():
		return
	var m: WeaponMount = s.mounts[0]
	if _mounted == "":
		_mounted = m.weapon_id
		print("gun_parts_drive: launched with %s (mounts %d)" % [_mounted, s.mounts.size()])
	if m.cd > _last_cd:
		_shots += 1
	_last_cd = m.cd
	var want := float(Weapons.WEAPONS.get(WEAPON[_gun], {}).get("dmg", -1.0)) * s.dmg_mult
	for i: int in world.projectiles.active:
		if world.projectiles.src_uid[i] == s.uid and is_equal_approx(world.projectiles.dmg[i], want):
			_rounds += 1
			break


## Print a PASS or FAIL line and count a failure.
func _check(what: String, ok: bool) -> void:
	print("%s %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		fails += 1


## The match is over (the hash test quit): the verdict.
func _exit_tree() -> void:
	if world == null or not is_instance_valid(world):
		return
	Input.action_release("thrust_forward")
	world.mouse_fire = false
	var q := world.orders
	_check("the launched ship carried the paid gun (%s)" % _mounted, _mounted == WEAPON.get(_gun, "?"))
	_check("shots left it (%d shots, %d ticks with its rounds in flight)" % [_shots, _rounds], _shots > 0 and _rounds > 0)
	if _driving:
		_check("the match log is open", q != null and q.log != null)
	else:
		_check("the replay started (the log could be read)", q != null and q.replay != null)
		if q != null and q.replay != null:
			var r := q.replay
			_check("the replay compared fingerprint lines (%d)" % r.compared, r.compared > 0)
			_check("the replay's header agreed with the match", r.header_ok)
			_check("no fingerprint line differed (%d differ)" % r.mismatches, r.mismatches == 0)
			_check("no hangar command gave another result (%d differ)" % r.command_diffs, r.command_diffs == 0)
			_check("every hangar command of the log was played (%d left over)" % r.commands_left(), r.commands_left() == 0)
			_check("flight controls were played (%d ticks)" % r.controls_played, r.controls_played > 100)
	print("gun_parts_drive: %d failures" % fails)
