class_name Turret
extends Unit
## WHAT THIS IS: a gun tower that the admiral builds on a turret spot (a
## "slot") of an ore node, to guard a lane. DESIGN.md A9.
##
## HOW IT WORKS:
##   - Two types (TurretData.TURRETS): "pd" (point defense: any node; rapid
##     fire that shreds strike craft and shoots down torpedoes) and "torp"
##     (only at inner nodes, the ones near our mothership: homing torpedoes
##     that punish big hulls while the damage modifiers are kept).
##   - Building: a new turret is "under construction" for `build_left`
##     seconds (25 s for PD, 35 s for torpedo). It starts at 30% hull and
##     its hull grows to full while it builds. It can't shoot until it is
##     finished.
##   - No shield and no repair: a turret has only its hull (TurretData
##     "shield" is 0 for both types, so `shields` stays null), and nothing
##     raises that hull once it is built: Unit.heal() refuses turrets, so a
##     Logistics Corvette's repair drones and its Emergency Repair pass it by.
##     What does raise it is only the build itself, Platform Armor research
##     (which keeps the share of hull left, WorldResearch) and, in the rule
##     set that has node_persist, the slow repair of a turret rebuilt on a node
##     (NodePersistFeature).
##   - Choosing a target, 5 times a second: every enemy in range gets a
##     score, its distance plus a penalty by kind, and the LOWEST wins:
##        enemy ship that just hurt one of our ships near us   distance - 15000
##        enemy minion                                         distance
##        enemy ship                                           distance + 5000
##        anything else (drones, wards, structures)            distance + 8000
##     "Just hurt" means within the last 3 s (TurretData.AGGRO_WINDOW), with
##     the victim inside our range. Gamers call this "aggro": the turret's
##     anger goes to whoever attacks our pilots (the same rule as in League
##     of Legends). The current target gets 300 off, so the turret doesn't
##     flip between two equally close targets. It never shoots through
##     asteroids, and it only shoots a unit that our team can see.
##   - It does the same damage with every shot.
##   - By its site: a lane turret's full hull and rate of fire have a factor for
##     the site kind ("outer", "inner", "inhibitor": TurretData.SITE_HULL and
##     SITE_RATE; an ore node's turret has 1.0). A turret bought back has the
##     back numbers instead when they are given (TurretData.BACK_HULL).
##   - Size and batteries, also by its site: at "inner" and "inhibitor" the
##     radius has a factor (TurretData.SITE_SIZE), and while "turret_kit" is above
##     0 the turret has extra guns after its main one (TurretData.SITE_KIT),
##     each on its own seat. A battery chooses its own target within its own
##     reach (_pick_battery_targets()), by the main gun's scores except that the
##     point-defense one takes close torpedoes first and then small craft only,
##     the flak one prefers small craft, and the ion cannon takes ships, a minion
##     only when no enemy ship is in its reach, and only a unit with shield left.
##     The site's rate factor is the main gun's alone; "turret_kit" is the factor
##     on a battery's damage. A battery never changes `target`.
##   - A pair (the switch TurretData.PAIR): an "inhibitor" lane site then has two slots, one turret on each side of
##     the lane line. Each is a turret like any other, with TurretData.TWIN_HULL on its hull and, on its death, a
##     rebuild lock of its own slot.
##   - Combat's special rules for turrets, while the damage modifiers are
##     kept: pilot damage is x0.3 unless a minion of the attacker's team is
##     within 1,800 ("backdoor protection": push a minion wave in to take a
##     turret), and minion damage is x0.35. With the damage modifiers
##     removed a turret takes the raw damage of every hit. The AI pilots
##     still like to push a turret together with a minion wave
##     (TurretData.BACKDOOR_RADIUS).
##   - When it is destroyed its slot frees up, but nobody can build on that
##     node for 60 s (TurretData.REBUILD_LOCK, tuned "rebuild_lock").
## Distances are in world units (1 world unit is about one pixel at normal
## zoom).
##
## WHO USES IT: AdmiralCommand builds turrets (World.spawn_turret ->
## WorldSpawner, which calls setup()); tests build finished ones. World
## calls sim_update() every tick. ResourceNode keeps the turret in its
## `slots`. WorldResearch raises hull_max after armour research. AI pilots
## read range_r, ttype and is_built(); UnitVisual draws it (ttype,
## is_built(), build_left, target); WeaponMount asks homing_target() for
## torpedoes; Economy pays the turret bounty when it dies.

## The turret type: "pd" or "torp" (a key of TurretData.TURRETS).
var ttype := "pd"
## This type's data row from TurretData.TURRETS (hull, range, guns...).
var tdef: Dictionary
## The ore node it stands on.
var node: ResourceNode = null
## Which turret spot of that node it uses (an index into node.slots and
## node.slot_pos).
var slot := 0
## Its guns (WeaponMount): TURRET mounts that can swing all the way round. mounts[0] is the main gun, at its centre; the
## batteries, when it has any, follow, each on its seat.
var mounts: Array[WeaponMount] = []
## The strength its batteries were built with ("turret_kit"): the factor on their damage; 0 = it has no batteries.
var kit_mult := 0.0
## The unit a round fired now should chase: sim_update() sets it before each gun's turn (homing_target()).
var _chase: Unit = null
## Its rate of fire, as a factor on each gun's own (rate_factor()). setup() sets it, and NodePersistFeature again when it
## marks the turret bought back.
var fire_mult := 1.0
## True for a turret that was bought back: NodePersistFeature sets it on a turret it treats as "rebuilt" (one put up at a
## node where a turret was destroyed and not yet replaced), at its first tick after the turret is made, and it stays for
## the turret's life. It is never set without node_persist.
var bought_back := false
## Seconds of building left (0 = finished).
var build_left := 0.0
## Seconds the whole build takes (tdef "build").
var build_total := 1.0
## The enemy it is shooting, or null.
var target: Unit = null
## Seconds until its next target choice.
var think_t := 0.0
## Its range in world units before research (1,500 for PD, 2,300 for
## torpedo). reach() adds the research bonus.
var range_r := 1500.0
## A reusable list for searching the spatial hash (World.unit_hash, a grid
## that quickly finds the units near a point).
var _scratch: Array = []


## The full hull of a turret whose data row is `row` (TurretData.TURRETS)
## when its team's turret armour research adds the share `armour`: the row's
## "hull" x (1 + armour) x the tuned number "turret_hull" (Rules.tune; 1.0
## unless --tune or a feature sets it) x its own factor (hull_factor()) on a
## node of kind `site`, bought back or not (`back`). setup() reads it for a new
## turret, NodePersistFeature when it sees that the turret is a rebuilt one, and
## WorldResearch for the ones already standing.
static func full_hull(row: Dictionary, armour: float, back: bool = false, site: String = "") -> float:
	return float(row["hull"]) * (1.0 + armour) * float(Rules.tune("turret_hull", 1.0)) * hull_factor(back, site)


## A turret's own hull factor on a node of kind `site`, bought back or not (`back`). Each turret of a pair (the switch
## on, the "inhibitor" site) has the twin factor on top (TurretData.TWIN_HULL).
static func hull_factor(back: bool, site: String) -> float:
	var own := _own_factor(back, "turret_hull", TurretData.BACK_HULL, TurretData.SITE_HULL, site)
	if site == "inhibitor" and TurretData.pair_on():
		own *= float(Rules.tune("turret_hull_twin", TurretData.TWIN_HULL))
	return own


## A turret's rate-of-fire factor, as hull_factor().
static func rate_factor(back: bool, site: String) -> float:
	return _own_factor(back, "turret_rate", TurretData.BACK_RATE, TurretData.SITE_RATE, site)


## The tuned number "<name>_back" for a turret bought back, when it is above 0; else the one of the site, "<name>_<site>"
## (normal value in `by_site`), and 1.0 on a node that is not a lane turret site.
static func _own_factor(back: bool, name: String, back_default: float, by_site: Dictionary, site: String) -> float:
	if back:
		var b := float(Rules.tune(name + "_back", back_default))
		if b > 0.0:
			return b
	if not MapLayout.is_lane_site_kind(site):
		return 1.0
	return float(Rules.tune(name + "_" + site, by_site[site]))


## A turret's radius factor on a node of kind `site`: the tuned number "turret_size_<site>" at "inner" and
## "inhibitor" (normal value TurretData.SITE_SIZE), 1.0 on every other node.
static func site_size(site: String) -> float:
	if site != "inner" and site != "inhibitor":
		return 1.0
	return float(Rules.tune("turret_size_" + site, TurretData.SITE_SIZE[site]))


## Build a `type_id` turret for team `t` on slot `slot_index` of ore node
## `n`. Normally it starts at 30% hull and builds up over time; `instant` =
## finished at once with full hull (tests use this).
## WorldSpawner.spawn_turret() calls it.
func setup(w: World, t: int, n: ResourceNode, slot_index: int, type_id: String, instant: bool = false) -> void:
	# Step 1: who and what we are. Turret armour research makes the hull
	# bigger.
	world = w
	team = t
	node = n
	slot = slot_index
	ttype = type_id
	tdef = TurretData.TURRETS[type_id]
	kind = Unit.K_TURRET
	size_class = Rules.SIZE_STRUCTURE
	radius = float(tdef["radius"]) * MapLayout.TURRET_SCALE * site_size(n.node_kind)
	var ts: TeamState = w.teams[t]
	hull_max = full_hull(tdef, ts.turret_armor, bought_back, n.node_kind)
	fire_mult = rate_factor(bought_back, n.node_kind)
	# No shield: both turret types have 0 (TurretData), so `shields` stays null
	# and every hit goes straight to the hull. A type with a shield number would
	# get one shared pool (no zones), refilling at 2% of its size per second
	# after 8 s without a hit.
	if float(tdef["shield"]) > 0.0:
		shields = ShieldZones.new()
		shields.setup(float(tdef["shield"]), float(tdef["shield"]) * 0.02, 8.0, true)
	range_r = float(tdef["range"])
	vision_radius = float(tdef["vision"])
	display_name = tdef["label"]
	# Step 2: stand on the slot, facing away from the node's centre. With the tuned number "turret_face" a turret on
	# a lane site faces along its lane toward the enemy's end instead (an ore node's turret is not changed).
	position = n.slot_pos[slot_index]
	rotation = (position - n.global_position).angle()
	if float(Rules.tune("turret_face", TurretData.FACE)) > 0.0 and MapLayout.is_lane_site_kind(n.node_kind):
		rotation = MapLayout.lane_dir(n.lane, t, position).angle()
	# Physics: collision_layer is a "bitmask" (a number whose binary digits
	# are on/off switches); 4 switches on layer 3, the "structures" layer
	# that pilot ships bump into. The mask is 0: the turret itself never
	# checks for bumps. Its collision shape is a circle of our radius.
	collision_layer = 4
	collision_mask = 0
	var cs := get_node_or_null("Shape") as CollisionShape2D
	if cs != null:
		var circ := CircleShape2D.new()
		circ.radius = radius
		cs.shape = circ
	# Step 3: the guns, free to swing 180 degrees either side: the main one at our centre, then the site's batteries,
	# each on its seat and facing outward.
	for wid: String in tdef["weapons"]:
		mounts.append(WeaponMount.new(self, wid, "turret", Vector2.ZERO, 180.0))
	kit_mult = float(Rules.tune("turret_kit", TurretData.KIT))
	if kit_mult > 0.0:
		for wid: String in TurretData.SITE_KIT.get(n.node_kind, []):
			var deg := float(TurretData.SEAT_DEG[wid])
			var out := radius * float(TurretData.SEAT_AT[ttype][0 if absf(deg) < 90.0 else 1])
			mounts.append(WeaponMount.new(self, wid, "turret", Vector2.from_angle(deg_to_rad(deg)) * out, 180.0, deg))
	# Step 4: start building (or be finished at once), and take our slot on
	# the node.
	build_total = float(tdef["build"])
	build_left = 0.0 if instant else build_total
	hull = hull_max if instant else hull_max * 0.3
	n.slots[slot_index] = self


## True once building is finished.
func is_built() -> bool:
	return build_left <= 0.0


## One tick of `dt` seconds: build, or choose a target and shoot. World
## calls it every tick.
func sim_update(dt: float) -> void:
	if not alive:
		return
	if flash > 0.0:
		flash = maxf(0.0, flash - dt)
	# Step 1: still building: the hull grows by 70% of hull_max spread over
	# the build time (on top of the 30% we started with). Nothing else
	# happens while building.
	if build_left > 0.0:
		build_left -= dt
		hull = minf(hull_max, hull + hull_max * 0.7 * dt / build_total)
		return
	# Step 2: refill the shield (if the type has one); choose a target every
	# 0.2 s.
	if shields != null:
		shields.tick(dt, 1.0)
	think_t -= dt
	if think_t <= 0.0:
		think_t = 0.2
		_pick_target()
		if mounts.size() > 1:
			_pick_battery_targets()
	# Step 3: by default aim 100 straight ahead, hold fire.
	var aim := global_position + Vector2.from_angle(rotation) * 100.0
	var firing := false
	if target != null and is_instance_valid(target) and target.alive:
		# Step 4: aim where the target will be when our round gets there (a
		# "lead" shot, using the first gun's round speed; the turret itself
		# doesn't move), and fire once it is in reach (to its edge).
		var m := mounts[0]
		aim = Util.lead_point(global_position, Vector2.ZERO, target.global_position, target.velocity, float(m.def.get("speed", 1000.0)))
		firing = global_position.distance_to(target.global_position) < reach() + target.hit_radius()
	else:
		target = null
	# Step 5: every gun takes its turn: range x (1 + the team's range research). Shots are
	# free (no battery). The main gun first, then each battery on its own.
	var ts: TeamState = world.teams[team]
	var range_mult: float = 1.0 + ts.team_range
	_chase = target
	mounts[0].update(dt, aim, firing, fire_mult, 1.0, range_mult, null)
	for i in range(1, mounts.size()):
		_battery_step(mounts[i], dt, range_mult)


## One tick of battery `m`: aim at its own target (the point a round has to fly to) or outward from its seat, fire when
## _may_fire() says so, and count the shot.
func _battery_step(m: WeaponMount, dt: float, range_mult: float) -> void:
	var mp := m.world_pos()
	var aim := mp + Vector2.from_angle(rotation + m.face) * 100.0
	var firing := false
	var point := WeaponMountTargeting.target_point(m)
	if point.x != INF:
		aim = point
		firing = _may_fire(m, mp, m.reach * range_mult, dt)
	_chase = m.target
	var cd := m.cd
	var burst := m.beam_on
	# Its rate is the gun's own (no site factor); "turret_kit" is its damage factor.
	m.update(dt, aim, firing, 1.0, kit_mult, range_mult, null)
	if m.cd > cd or m.beam_on > burst:
		Game.count_usage("turret_shot_" + m.weapon_id)


## May battery `m`, standing at `mp` with reach `r`, fire at what it holds? Asked again on the tick it could shoot: our
## team still sees it, it is within reach of the seat, no rock is in the way and, for the ion cannon, it has shield left.
func _may_fire(m: WeaponMount, mp: Vector2, r: float, dt: float) -> bool:
	# Not on this tick: still cooling, or a burst that runs by itself or rests.
	if (m.beam_on > 0.0 or m.beam_off > dt) if m.is_beam else m.cd > dt:
		return false
	if m.target_torp >= 0:
		var at: Vector2 = world.projectiles.pos[m.target_torp]
		return world.vision.is_visible(team, at) and mp.distance_to(at) <= r and not world.asteroids.segment_blocked(mp, at)
	var u := m.target
	return u.visible_to(team) and mp.distance_to(u.global_position) <= r + u.hit_radius() \
			and not world.asteroids.segment_blocked(mp, u.global_position) and (m.kind != Rules.W_ION or u.shield_total() > 0.0)


## The unit a torpedo fired by this turret should chase: the target of the gun whose turn it is (the main gun's is our
## `target`). WeaponMount asks this when a gun fires.
func homing_target() -> Unit:
	return _chase


## Engagement range including Fire Control research: range_r x (1 + the
## team's range bonus), in world units.
func reach() -> float:
	return range_r * (1.0 + world.teams[team].team_range)


## Choose what to shoot: sets `target` (null for nothing). See "Choosing a
## target" at the top for the scores.
func _pick_target() -> void:
	var now := world.time
	var best: Unit = null
	var best_score := INF
	var r := reach()
	# Step 1: look at every unit near us (a little past our reach).
	for u: Unit in world.unit_hash.query(global_position, r + Projectiles.BODY_UNIT_RADIUS, _scratch):
		# Skip the dead, the unshootable, friends and neutrals.
		if not u.alive or u.team == team or u.team == Rules.NEUTRAL:
			continue
		# It must be in reach (measured to its edge, the size shots see).
		var d := global_position.distance_to(u.global_position)
		if d > r + u.hit_radius():
			continue
		# Only shoot what our team can see (a ward follows its own stealth rule inside visible_to).
		if not u.visible_to(team):
			continue
		# No shooting through asteroids.
		if world.asteroids.segment_blocked(global_position, u.global_position):
			continue
		# Step 2: the score (lower is better).
		var score := d
		if u.kind == Unit.K_SHIP:
			score += 5000.0
			# The LoL rule: hurting one of our ships near us draws fire.
			if now - u.aggro_time < TurretData.AGGRO_WINDOW and u.aggro_victim_pos.distance_to(global_position) < range_r:
				score -= 20000.0
		elif u.kind == Unit.K_MINION:
			score += 0.0
		else:
			score += 8000.0
		# Keep shooting the current target unless something better turns up.
		if u == target:
			score -= 300.0
		if score < best_score:
			best_score = score
			best = u
	target = best


## Choose each battery's own target (m.target, or m.target_torp for the point-defense one): one search of the hash for
## all of them, as wide as the widest of them; side, sight and score are worked out once for a unit, and every battery
## takes its lowest within its own reach from its seat, with 300 off the one it holds. A rock is looked for from the
## seat, and only for a unit in reach that would become the battery's choice.
##   point defense  an enemy torpedo within 0.7 of its reach; else a small craft; else a torpedo within its whole reach
##   flak           3,000 more for a unit that is not small
##   missile        the main gun's scores
##   ion cannon     a ship with shield left; a minion with shield left only when no enemy ship is in its reach at all
func _pick_battery_targets() -> void:
	var now := world.time
	var range_mult: float = 1.0 + world.teams[team].team_range
	# Per battery (index i - 1): its seat, its reach, the best unit so far and that unit's score.
	var seats: Array[Vector2] = []
	var reaches: Array[float] = []
	var best: Array[Unit] = []
	var scores: Array[float] = []
	var widest := 0.0
	for i in range(1, mounts.size()):
		var m := mounts[i]
		seats.append(m.world_pos())
		reaches.append(m.reach * range_mult)
		widest = maxf(widest, m.reach * range_mult)
		best.append(null)
		scores.append(INF)
		m.target_torp = -1
		if str(m.def.get("prefer", "")) == "torp_small":
			m.target_torp = _seen_torp(seats[i - 1], reaches[i - 1] * 0.7)
	var ion_ship := false
	var ion_minion: Unit = null
	var ion_minion_score := INF
	for u: Unit in world.unit_hash.query(global_position, widest + Projectiles.BODY_UNIT_RADIUS, _scratch):
		if not u.alive or u.team == team or u.team == Rules.NEUTRAL:
			continue
		if not u.visible_to(team):
			continue
		# The main gun's score (see _pick_target()); "just hurt" is measured by the turret's range for every gun.
		var score := global_position.distance_to(u.global_position)
		if u.kind == Unit.K_SHIP:
			score += 5000.0
			if now - u.aggro_time < TurretData.AGGRO_WINDOW and u.aggro_victim_pos.distance_to(global_position) < range_r:
				score -= 20000.0
		elif u.kind != Unit.K_MINION:
			score += 8000.0
		for i in range(1, mounts.size()):
			var m := mounts[i]
			var k := i - 1
			if seats[k].distance_to(u.global_position) > reaches[k] + u.hit_radius():
				continue
			var prefer := str(m.def.get("prefer", ""))
			var s := score - (300.0 if u == m.target else 0.0)
			if prefer == "torp_small" and (m.target_torp >= 0 or u.size_class != Rules.SIZE_SMALL):
				continue
			if prefer == "small" and u.size_class != Rules.SIZE_SMALL:
				s += 3000.0
			if m.kind == Rules.W_ION:
				if u.kind == Unit.K_SHIP and not ion_ship:
					ion_ship = not world.asteroids.segment_blocked(seats[k], u.global_position)
				if u.shield_total() <= 0.0 or (u.kind != Unit.K_SHIP and u.kind != Unit.K_MINION):
					continue
				if u.kind == Unit.K_MINION:
					if s < ion_minion_score and not world.asteroids.segment_blocked(seats[k], u.global_position):
						ion_minion_score = s
						ion_minion = u
					continue
			if s < scores[k] and not world.asteroids.segment_blocked(seats[k], u.global_position):
				scores[k] = s
				best[k] = u
	for i in range(1, mounts.size()):
		var m := mounts[i]
		var k := i - 1
		if m.kind == Rules.W_ION and not ion_ship:
			best[k] = ion_minion
		m.target = best[k]
		# Point defense with no small craft to shoot: any torpedo in its reach.
		if str(m.def.get("prefer", "")) == "torp_small" and m.target_torp < 0 and m.target == null:
			m.target_torp = _seen_torp(seats[k], reaches[k])


## The nearest enemy torpedo within `r` of `from` that our team sees with no rock in the way, as a slot, or -1: the
## point-defense battery holds no torpedo _may_fire() would refuse.
func _seen_torp(from: Vector2, r: float) -> int:
	var p := world.projectiles
	var best := -1
	var near := r
	for i: int in p.torps:
		if p.is_live_torp(i, team) and from.distance_to(p.pos[i]) < near and world.vision.is_visible(team, p.pos[i]) \
				and not world.asteroids.segment_blocked(from, p.pos[i]):
			near = from.distance_to(p.pos[i])
			best = i
	return best


## Combat.kill() calls this when we die: an explosion, our slot on the node
## is freed (if it is still ours), and nobody can build on the node for
## TurretData.REBUILD_LOCK (60 s; a feature module may tune it for one
## match as "rebuild_lock", see Rules.tune).
func on_killed(_info: DamageInfo) -> void:
	world.effects.explosion(global_position, radius * 2.5, Palette.team(team))
	if node != null and slot < node.slots.size() and node.slots[slot] == self:
		node.slots[slot] = null
	if node != null:
		node.rebuild_lock_until = world.time + float(Rules.tune("rebuild_lock", TurretData.REBUILD_LOCK))
		if slot < node.slot_lock_until.size():
			node.slot_lock_until[slot] = node.rebuild_lock_until
