class_name PilotCombat
extends RefCounted
## WHAT THIS IS: the AI pilot's hands on the controls, every tick (a part of
## PilotAI): either fight the current target, or fly toward the goal and
## only take the shots that are already lined up.
##
## HOW IT WORKS: steer() runs every tick. If we have a live target, aren't
## heading home or running away, and the target isn't far off, fight()
## flies the attack:
##   - medium and bigger ships hold a spot near the target, keep the nose
##     toward it (while still far from that spot they keep the nose they
##     fly with) and let their turrets aim; a big ship with a FIXED main
##     gun (the ion frigate) fires, and uses its special, only when the nose
##     points at the target;
##   - bombers make torpedo runs (PilotRun): they fly to a launch distance,
##     line up on the lead point, hold fire for the wind-up with the heading
##     locked, and break off;
##   - other strike craft close in, then creep closer while sliding
##     sideways around the target, backing off when they get too close,
##     and fire when the nose points at it; one on a tail, a small enemy
##     behind it with its nose on it, breaks for 1.2 s when break_on() says
##     so (the start-screen switch, or the level table at Hard, Very hard and
##     Extreme for the enemy team);
##   - a beam gun aims straight at the target (a beam hits at once, so
##     there is nothing to lead). All of a ship's turrets take the one aim
##     point, so a ship whose first gun is a beam aims every turret straight
##     at the target: the battlecruiser (first gun: an ion turret) fires its
##     heavy cannon without lead;
##   - a bolt gun (the Lance's one committed bolt, which leaves a moment after
##     the press) aims at where the target will be when the bolt leaves, and
##     its pilot presses only when the gun is ready, the target is in reach and
##     in the open, and a line predicted that moment ahead (the target's move,
##     the own nose turning toward the aim point) would hit it with no rock in
##     the way (bolt_press_ok());
##   - a strike craft holds fire while a rock is between it and the target
##     (the shot would hit the rock), flies the route to its goal instead of
##     straight at a target more than HIDDEN_CLOSE away, and gives the target
##     up for 6 seconds once it has stayed hidden for 3;
##   - a strike craft that pushes forward without moving for 3 seconds is
##     pinned against a rock (PilotFlight.watch_pinned()): it flies back along
##     its own track and gives the target up for 6 seconds.
## Otherwise PilotFlight.travel() flies us to the goal. While an escape or a
## retrace (PilotEscape) is on, travel() flies it, fight or not.
##
## WHO USES IT: PilotAI.update() calls steer() every tick. It uses
## PilotFlight (travel, avoid_rocks, and target_hidden() with its hidden_t
## count) and PilotTargeting.main_reach(); when fight() gives up a hidden
## target it sets PilotAI.skip_id and skip_until and clears target and
## lock_target. It fills the ship's ShipControls (aim_point, face_point,
## forward, strafe, boost, fire, special).
##
## Words used here:
##   aim point   the world point the guns aim at.
##   face point  the world point the ship's nose turns toward.
##   strafe      sliding sideways with the side thrusters (+1 = to the left
##               (port), -1 = to the right (starboard)).
##   lead        aiming ahead of a moving target, where it will be when the
##               shot arrives (Util.lead_point).
##   special     each hull's special ability button (snap turn, focus
##               shot, ping...), see Ships.HULLS.
##   fixed gun   a gun bolted to the hull that fires straight ahead
##               (WeaponMount.FIXED): the whole ship turns to aim it.
##   beam        a gun whose shot hits instantly along a line (the lance,
##               the ion frigate), so it needs no lead.
##   bolt gun    a beam gun with a recharge (the Lance): one committed hit a
##               short delay after a fresh press, then the recharge.
##   angles      in radians: 0.1 is about 6 degrees, 1.0 about 57 degrees.

## A strike craft whose target is hidden behind a rock flies the route to its
## goal instead of straight at the target, unless the target is closer than
## this (world units).
const HIDDEN_CLOSE := 450.0
## The break turn: how long it lasts (seconds of world time).
const BREAK_SECS := 1.2
## The break turn: how long after it ends before another can start (seconds).
const BREAK_COOLDOWN := 4.0
## The break turn starts only when the nose is turned more than this (radians) from the target.
const BREAK_BEHIND := 2.1
## The break turn starts only when the target's nose is within this (radians) of pointing at us.
const BREAK_NOSE := 0.35
## The break turn starts only when the target is within this many times our first gun's reach.
const BREAK_REACH := 1.2
## How far (world units) from the ship the break's face point is, across the line to the target.
const BREAK_AIM := 400.0

## The pilot brain this part belongs to (we read its target, goal, state,
## skill and orbit). It is reached through a weak link: see `_ai_ref`.
## Speed: every use of `ai` goes through the weak link (a small lookup), so each function below looks it up once into a local, `brain`, and uses that.
var ai: PilotAI:
	get:
		return _ai_ref.get_ref() as PilotAI

## A "weak" link to the brain. The brain holds this part with a normal
## (strong) link. If the part held the brain strongly too, each would keep
## the other alive forever and Godot could never free them (a memory leak).
## A weak link points at the brain without keeping it alive.
var _ai_ref: WeakRef

## The break turn: the world time it ends (-1.0 when none was started). A break is running while the
## world time is below this.
var _break_until := -1.0
## The break turn: the world time its cooldown ends, so the next break can start.
var _break_cool_until := -1.0
## The break turn: which way it turns, +1.0 or -1.0, picked from the sideways drift when it started.
var _break_side := 1.0


## Remember which brain we belong to.
func _init(owner: PilotAI) -> void:
	_ai_ref = weakref(owner)


## Is the break turn on for this pilot? Never for a pilot on the human's team (the break is for the computer
## pilots of the enemy team). Otherwise yes when the start screen's "Break turn (test)" switch is on (rule
## variant break_turn, every level), or when the difficulty level says so for this team
## (Difficulty.team_break_turn(): Hard, Very hard and Extreme). With no human seat the level route is off.
static func break_on(brain: PilotAI) -> bool:
	var world := brain.world
	var team := brain.profile.team
	var seat_team := world.human_team if (world.human_role == "pilot" or world.human_role == "admiral") else -1
	if team == seat_team:
		return false
	if FeatureRegistry.is_on_for(team, "break_turn"):
		return true
	return Difficulty.team_break_turn(seat_team, team)


## Every tick: fight the target, or fly to the goal.
func steer(ship: Ship) -> void:
	var brain := ai
	# Step 1: let go of the trigger, boost and special buttons; forget a
	# target that died or was removed.
	var c := ship.controls
	c.fire = false
	c.boost = false
	c.special = false
	if brain.target != null and (not is_instance_valid(brain.target) or not brain.target.alive):
		brain.target = null
	# The breadcrumb trail of free spots (PilotTrail).
	brain.flight.note_position(ship)
	# Step 2: fight, unless going home, retreating, falling back (small
	# ships), or the target is still far away. A ship that is flying an escape
	# or a retrace (PilotEscape) flies it first.
	var leaving := brain.state == "retreat" or (brain.fallback_t > 0.0 and ship.is_small())
	if brain.target != null and brain.state != "home" and not leaving and not target_far(ship) and not brain.flight.escape.is_active():
		fight(ship)
	else:
		# Retreating (or falling back): fly away, and only take shots that
		# are already in front of the nose; never turn back to fight. A Bomber
		# takes none: a torpedo run holds the heading for 1.5 s.
		if brain.run.phase != PilotRun.IDLE:
			brain.run.abandon()
		brain.flight.travel(ship, brain.goal, 160.0)
		c.aim_point = c.face_point
		if leaving and brain.target != null and ship.run_mount == null:
			var to_t := brain.target.global_position - ship.global_position
			# Big ships' turrets swing round on their own; strike craft need
			# the target already in front of the nose (within 0.25 rad), and
			# so does a big ship whose main gun is fixed (the ion frigate;
			# within 0.1 rad).
			var arc_ok := not ship.is_small() or absf(Util.ang_diff(ship.rotation, to_t.angle())) < 0.25
			if not ship.is_small() and not ship.mounts.is_empty() and ship.mounts[0].mount_type == WeaponMount.FIXED:
				arc_ok = absf(Util.ang_diff(ship.rotation, to_t.angle())) < 0.1
			if to_t.length() < PilotTargeting.main_reach(ship) and arc_ok:
				var pd := brain.targeting.part_delta(ship, brain.target)
				c.aim_point = brain.target.global_position + pd if pd != Vector2.ZERO else brain.target.global_position
				c.fire = true
				# A bolt gun takes the shot only when the line worked out for the moment the bolt
				# leaves hits (the nose turns toward the face point meanwhile).
				var bolt := bolt_main(ship)
				if bolt != null:
					c.fire = bolt_press_ok(ship, bolt, brain.target, c.face_point)
	# Step 3: a Bomber's run that this tick's decisions did not carry on is
	# cancelled, not launched (PilotRun.settle()).
	if ship.run_mount != null:
		brain.run.settle(ship)


## A push/assault target still far away (a mothership or turret 15,000
## off): follow the route to our goal (the standoff point) first. Far means
## more than 3,500 from its edge (mothership: its hull), or more than 2.5
## times our main reach if that is bigger. (Playtest: fight() pointed the
## nose straight at it, through the jungle and around the base, and big
## ships crawled ~30 units a second toward a siege for minutes.)
func target_far(ship: Ship) -> bool:
	var brain := ai
	var target := brain.target
	var d: float
	if target is Mothership:
		d = (target as Mothership).hull_dist(ship.global_position)
	else:
		d = ship.global_position.distance_to(target.global_position) - target.radius
	return d > maxf(3500.0, PilotTargeting.main_reach(ship) * 2.5)


## The ship's first gun when it is a bolt gun that a beam-role strike craft carries (the Lance's one
## committed bolt: a weapon with a recharge), else null. Such a ship leads its aim by the delay and
## presses only when bolt_press_ok() says the bolt would hit.
static func bolt_main(ship: Ship) -> WeaponMount:
	if ship.mounts.is_empty() or not ship.mounts[0].is_bolt:
		return null
	if not Ships.has_role(ship.hull_id, "beam"):
		return null
	return ship.mounts[0]


## Would a bolt pressed now hit `target`? Yes only when the gun is ready (neither its delay nor its
## recharge runs) and a line worked out for the moment the bolt leaves (the gun's delay from now)
## hits the target's hull with no rock in the way. That line starts at the gun, moved on by the
## ship's own speed, and points along the nose as it will be then: the nose turns toward
## `face_point` at the ship's own turn rate (as ShipFlight.fly() does it), no further than the delay
## allows. The target's own move over the delay is taken off the line instead of added to the
## target, so the hull's real hit shape (a circle, a capsule or a mothership's keel) answers. The hit
## is asked with no padding, so a graze that the game's own beam would still count is not taken (a
## small margin). The rock test is the field's own segment test from the gun to the predicted hit.
## `target` is passed in: a squadron's one target is not always the brain's own.
func bolt_press_ok(ship: Ship, main: WeaponMount, target: Unit, face_point: Vector2) -> bool:
	if main == null or target == null or not main.is_bolt or not main.ready():
		return false
	var delay := float(main.def.get("delay", 0.0))
	var speed_frac := minf(1.0, ship.velocity.length() / ship.f_max) if ship.f_max > 0.0 else 0.0
	var max_turn := ship.f_turn * (1.0 - ship.f_bleed * speed_frac) * delay
	var want := Util.ang_diff(ship.rotation, (face_point - ship.global_position).angle())
	var rot := Util.wrap_angle(ship.rotation + clampf(want, -max_turn, max_turn))
	var from := ship.global_position + ship.velocity * delay + main.offset.rotated(rot)
	var length := main.reach * ship.range_mult
	var dir := Vector2.from_angle(rot + main.angle)
	var shift := target.velocity * delay
	var t := target.hit_t(from - shift, from + dir * length - shift, 0.0)
	if t < 0.0:
		return false
	# A rock on the line before the target takes the bolt, so no press.
	return not ship.world.asteroids.segment_blocked(from, from + dir * length * maxf(t, 0.01))


## The point a big ship turns its hull toward to bring its guns to bear on `tp`: the point itself for
## every hull but a ship of the line (its main guns sit on the beams), whose nearer beam is turned to
## the target instead: a spot 400 units off, in the direction of the target turned a quarter turn away
## on the side that needs the smaller turn from the nose.
static func face_toward(ship: Ship, tp: Vector2) -> Vector2:
	if not bool(ship.def.get("side_battery", false)):
		return tp
	var bearing := (tp - ship.global_position).angle()
	var best := INF
	var want := bearing
	for side in [1.0, -1.0]:
		var desired: float = bearing - float(side) * PI * 0.5
		var turn := absf(Util.ang_diff(ship.rotation, desired))
		if turn < best:
			best = turn
			want = desired
	return ship.global_position + Vector2.from_angle(want) * 400.0


## Fly the attack on the brain's target (see HOW IT WORKS at the top).
func fight(ship: Ship) -> void:
	var brain := ai
	var c := ship.controls
	var target := brain.target
	# Step 1: where the target is. For a mothership, the closest point on
	# its spine (the line from bow to stern).
	var tp := target.global_position
	if target is Mothership:
		tp = Util.closest_on_segment(ship.global_position,
			target.global_position + Vector2.from_angle(target.rotation) * (target as Mothership).half_len,
			target.global_position - Vector2.from_angle(target.rotation) * (target as Mothership).half_len)
	var d := ship.global_position.distance_to(tp)
	# Step 2: our first gun's shot speed and reach (1,200 and 700 if we
	# have no gun).
	var main := ship.mounts[0] if not ship.mounts.is_empty() else null
	var speed := float(main.def.get("speed", 1200.0)) if main != null else 1200.0
	var reach := (main.reach * ship.range_mult) if main != null else 700.0
	# Step 3: aim ahead of the target (lead). Weaker pilots aim a little
	# off: an error of up to 0.06 rad at skill 0.5, swinging slowly back and
	# forth over time (a sine wave).
	var lead := Util.lead_point(ship.global_position, ship.velocity * 0.35, tp, target.velocity, speed)
	# A beam hits at once, so there is nothing to lead: aim straight at the
	# target. Every turret gets this one aim point, so it holds for all of the
	# ship's turrets when the first gun is a beam (the battlecruiser's heavy
	# cannon fires without lead; its two ion turrets are beams).
	if main != null and main.is_beam:
		lead = tp
	# A bolt gun's bolt leaves a moment after the press, so the nose tracks where the target will
	# be then: its own move over the delay.
	var bolt := bolt_main(ship)
	if bolt != null:
		lead = tp + target.velocity * float(bolt.def.get("delay", 0.0))
	var err := (1.0 - brain.skill) * 0.12 * sin(brain.world.time * 1.3 + float(brain.profile.slot))
	var aim := ship.global_position + (lead - ship.global_position).rotated(err)
	# A strike craft at a big ship with parts aims at the part it picked (PartAim), not at the middle.
	var part_off := brain.targeting.part_delta(ship, target)
	c.aim_point = aim + part_off if part_off != Vector2.ZERO else aim
	if ship.size_class >= Rules.SIZE_MEDIUM:
		# Big ships: turrets aim; the hull holds its station facing the enemy.
		c.face_point = face_toward(ship, tp) if d > 200.0 else ship.global_position + Vector2.from_angle(ship.rotation) * 400.0
		# Where to hold: for a push, the standoff point (goal); if our goal
		# is far from the target (more than 60% of our reach), the goal;
		# otherwise a spot at 75% of our reach from the target, on our side.
		var hold: Vector2
		if brain.intent == "push":
			# goal is already the standoff point for the structure.
			hold = brain.goal
		elif brain.goal.distance_to(tp) > reach * 0.6:
			hold = brain.goal
		else:
			hold = tp + (ship.global_position - tp).normalized() * reach * 0.75
		brain.flight.travel(ship, hold, 200.0, false)
		# Far from the hold point (more than 500), keep the nose that travel()
		# chose (its thrust was worked out for it) and let the turrets aim.
		# The ion frigate's beam is fixed, so it turns to the target as soon as
		# the target is in reach.
		var far_hold := ship.global_position.distance_to(hold) > 500.0
		if not (far_hold and (not Ships.has_role(ship.hull_id, "fixed_beam") or d > reach + target.hit_radius())):
			c.face_point = face_toward(ship, tp)
		c.fire = d < reach + target.hit_radius()
		# A FIXED main gun (the ion frigate's burst beam) only starts when
		# the nose points at the target: one trigger pull commits the ship to
		# a whole 2 s burst.
		var fixed_main := main != null and main.mount_type == WeaponMount.FIXED
		if fixed_main and c.fire:
			var mp := main.world_pos()
			var tol := asin(clampf((target.hit_radius() + 2.0) / maxf(mp.distance_to(tp), 1.0), 0.0, 1.0)) + 0.02
			if absf(Util.ang_diff(ship.rotation, (tp - mp).angle())) > tol:
				c.fire = false
		# Use the special in reach (a logistics ship saves its emergency
		# repair, which heals allies nearby, until its own hull is below
		# 70%). With a fixed main gun it goes off together with the burst.
		if ship.special_ready() and d < reach:
			c.special = String(ship.def.get("special", "")) != "emergency_repair" or ship.hull_frac() < 0.7
			if fixed_main:
				c.special = c.fire
		return
	# A target hidden behind rocks: hold fire (a shot would only hit the
	# rock), and once it has stayed hidden for 3 s give it up for 6 s (the
	# brain picks another target, or goes back to its station).
	var hidden := brain.flight.target_hidden(ship, tp)
	if hidden and brain.flight.hidden_t > 3.0:
		brain.skip_id = target.get_instance_id()
		brain.skip_until = brain.world.time + 6.0
		brain.target = null
		brain.lock_target = null
		brain.flight.hidden_t = 0.0
		brain.flight.travel(ship, brain.goal, 160.0, false)
		c.aim_point = c.face_point
		return
	# A rock between us and a target that is not close: flying straight at it,
	# as the code below does, only pins the ship against the rock (the lane
	# walls). Go the way round instead: travel() to the goal, which is the
	# stand-off point for a push or a hunt and our station otherwise. Close to
	# the target the dogfight goes on, a rock that near can be flown round.
	if hidden and d > HIDDEN_CLOSE:
		brain.flight.travel(ship, brain.goal, 160.0, false)
		c.aim_point = c.face_point
		return
	# How far (in radians) the nose is from the aim point.
	var ang_err := absf(Util.ang_diff(ship.rotation, (aim - ship.global_position).angle()))
	match Ships.has_role(ship.hull_id, "torpedo"):
		true:
			# Torpedo runs: fly to a launch distance well inside the torpedo's
			# reach, line the nose up on the lead point, hold fire for the
			# wind-up with the heading locked, then break off (PilotRun).
			brain.run.fly(ship, target, tp, d, reach)
		_:
			# Dogfight: close to within 90% of our reach, then creep in at
			# 30% thrust while sliding sideways; back off when closer than
			# 60% of the "desired" distance (55% of our reach, 60% in a
			# lance), i.e. about a third of our reach.
			c.face_point = aim
			var desired := reach * (0.6 if Ships.has_role(ship.hull_id, "beam") else 0.55)
			if d > reach * 0.9:
				# Out of reach: full ahead (boost when far and lined up).
				c.forward = 1.0
				c.boost = d > reach * 1.8 and ang_err < 0.25
				c.strafe = 0.0
			elif d < desired * 0.6:
				# Too close: back off while sliding.
				c.forward = -0.5
				c.strafe = brain.orbit
			else:
				c.forward = 0.3
				c.strafe = brain.orbit * 0.8
			if bolt != null:
				# A bolt gun presses only for a hit: ready, in reach, not hidden, and the line
				# worked out for the moment the bolt leaves hits with no rock on it. The press is
				# fresh by itself: while the delay or the recharge runs the gun is not ready, so
				# the trigger is let go on the next tick.
				c.fire = d < reach + target.hit_radius() and not hidden and bolt_press_ok(ship, bolt, target, c.face_point)
			else:
				c.fire = d < reach + target.hit_radius() and ang_err < (0.2 if Ships.has_role(ship.hull_id, "beam") else 0.16)
			# Fighters snap-turn when the target is far off the nose (more
			# than 1.2 rad) and within 600; scouts ping (reveal enemies)
			# when within 1,500.
			if String(ship.def.get("special", "")) == "snap" and ang_err > 1.2 and d < 600.0:
				c.special = ship.special_ready()
			if String(ship.def.get("special", "")) == "ping":
				c.special = ship.special_ready() and d < 1500.0
			# The break turn (see break_on()). It sits last in the arm so it overrides the face point, the
			# range rules, the fire line and the special rules above. A small craft that is behind us, within
			# 1.2 times our reach, with its nose on us, starts a break when none is running and the cooldown is
			# over; for BREAK_SECS the face point is across the line to it on the side picked at the start,
			# at full thrust and boost, with no fire and no special (never the Snap turn).
			var now := brain.world.time
			var to_t := tp - ship.global_position
			if (now >= _break_until and now >= _break_cool_until and not hidden
					and ship.is_small() and target is Ship and (target as Ship).is_small()
					and d <= reach * BREAK_REACH
					and absf(Util.ang_diff(ship.rotation, to_t.angle())) > BREAK_BEHIND
					and absf(Util.ang_diff(target.rotation, (-to_t).angle())) < BREAK_NOSE
					and break_on(brain)):
				_break_side = 1.0 if brain.orbit > 0.0 else -1.0
				_break_until = now + BREAK_SECS
				_break_cool_until = _break_until + BREAK_COOLDOWN
			if now < _break_until:
				c.face_point = ship.global_position + Vector2.from_angle(to_t.angle() + _break_side * PI * 0.5) * BREAK_AIM
				c.forward = 1.0
				c.strafe = 0.0
				c.boost = true
				c.fire = false
				c.special = false
	# No shots into the rock between us and a hidden target (and no focus
	# shot spent on it).
	if hidden:
		c.fire = false
		if String(ship.def.get("special", "")) in ["focus"]:
			c.special = false
	# Step 4: don't fly into rocks while dogfighting (PilotFlight).
	brain.flight.avoid_rocks(ship)
	# Step 5: a ship that pushes forward and does not move is pinned against a
	# rock. travel()'s stuck timer does not run in a fight, so PilotFlight
	# watches for it here; the ship is then stalled (it flies back along its
	# track) and gives the target up for 6 s, as for a hidden one.
	if brain.flight.watch_pinned(ship):
		brain.skip_id = target.get_instance_id()
		brain.skip_until = brain.world.time + 6.0
		brain.target = null
		brain.lock_target = null
