extends Node
## WHAT THIS IS: a behaviour fingerprint. It runs a seeded all-AI match and
## every 5 seconds of game time prints a "hash" of the whole game state. (A
## hash is one short number made from a long text: if even one letter of
## the text changes, the number almost always changes too.) It proves that
## a code change did not change what the game does.
##
## HOW IT WORKS: two runs of the same build with the same --seed (the
## starting number for all the game's random rolls) print the same hashes,
## and so does a refactor (a tidy-up of the code) that changes nothing. If
## a change does alter the game, the first line that differs shows when
## the two builds started behaving differently. Each hash is made by
## _fingerprint(): it writes every live unit, every pilot and both
## treasuries into one long text and hashes it.
##
## HOW TO RUN IT ("godot" is the Godot console program, started from the
## folder that holds remake/):
##   godot --headless --path remake --fixed-fps 60 -- --all-ai --seed=1 --test=det_hash --secs=600
## --headless runs with no window; --fixed-fps 60 makes every tick (one
## small step of game time) exactly 1/60 of a game second, which a
## repeatable run needs. --secs is how many game seconds to run (default
## 600).
##
## --det-extra prints one more line after each hash line and the END line:
## "extra t=<seconds> orders=<carried out> queue=<waiting> events=<filed>
## speed=<hundredths>". Without it the output is exactly as before.
##
## --late starts the match at 25:00 with both sides fully teched and rich
## (LateGame.apply, the same setup as tests/endgame.gd), so sieges,
## capital ships and the defend call run within the first minutes;
## --secs then counts from 25:00.
##
## --fell=<seconds> destroys, at that game time and every 60 s after it, every
## turret, defense post and repair bay that the other team has seen and does not
## see now, each with its news line (with --late the time counts from 25:00).
## It changes the match, the same way in every build, and is for comparing two
## builds where such falls must happen. Without it nothing is destroyed.
##
## --det-board (the Admiral's seat with the HUD on) opens the Admiral board on its
## Build tab and keeps it open, so that what the screen reads there is read during
## the match. It prints once that the board is open (a run without that line has
## not read it). It must change no hash.
##
## HOW TO READ THE OUTPUT:
##   "hash t=5 412 units, 1a2b3c4d"  at game time 5 s there were 412 units
##       in the match, and the state's hash was 1a2b3c4d (8 hex digits).
##   "DET_HASH END t=600 ..."  the same, once, at the end.
## Compare the "hash" lines of two runs: they must be the same, line by
## line.
##
## WHO USES IT: main.gd loads it for --test=det_hash (for --test=<name> it
## loads tests/<name>.gd, adds it after the World and calls setup()).
## docs/CODE_STYLE.md (Part 3) uses it to prove that a refactor keeps the
## game's behaviour.

## The running match (set by setup()).
var world: World
## Game time (seconds) at which to stop (--secs, default 600; with --late
## the 25:00 start is added on).
var secs := 600.0
## Game time (seconds) of the next hash line.
var next_t := 5.0
## True with --det-extra: print the second line after each hash line.
var extra := false
## Game time (seconds) of the next --fell, or -1 without the option.
var fell := -1.0
## With --det-board: has the line that says the board is open been printed? (Once a run.)
var _board_said := false


## main.gd calls this once, right after the World is built. Read --secs and,
## with --late, jump to the late-game setup.
func setup(w: World) -> void:
	world = w
	secs = float(Game.opt("secs", 600.0))
	extra = bool(Game.opt("det-extra", false))
	fell = float(Game.opt("fell", -1.0))
	if fell >= 0.0 and Game.opt("late", false):
		fell += LateGame.START
	# With --late: the late-game setup (tests/lib/late_game.gd); --secs
	# and the hash lines then count from 25:00.
	if Game.opt("late", false):
		LateGame.apply(world)
		secs += LateGame.START
		next_t = LateGame.START + 5.0


## Godot calls this every tick. Print a hash line every 5 game seconds, and
## a last line (then quit) at the end time or when the match is over.
func _physics_process(_dt: float) -> void:
	if world == null:
		return
	if Game.opt("det-board", false):
		_keep_board_open()
	if fell >= 0.0 and world.time >= fell:
		fell += 60.0
		print("FELL t=%d %d structures the other team had lost sight of" % [int(world.time), _fell_unseen()])
	if world.time >= next_t:
		next_t += 5.0
		print("hash t=%d %s" % [int(world.time), _fingerprint()])
		if extra:
			print(_extra_line())
	if world.time >= secs or world.phase != "play":
		# A match with a screen that remembers the enemy's structures says what its memory did.
		if world.has_meta(StructureMemory.META):
			var m := StructureMemory.of(world)
			print("MEMORY taken %d, dropped by a feed line %d" % [m.taken, m.dropped_by_feed])
		print("DET_HASH END t=%d %s" % [int(world.time), _fingerprint()])
		if extra:
			print(_extra_line())
		# The match log (if one is open) gets its end line and a replay prints its last
		# lines, both at this moment.
		world.orders.close(world)
		get_tree().quit()


## For --det-board: the Admiral board open on its Build tab, opened again when something closed it.
func _keep_board_open() -> void:
	var hud := get_tree().root.find_child("Hud", true, false) as Hud
	if hud != null and hud.panels != null and (hud.board == null or not hud.board.visible):
		hud.panels.open_board_at("Build")
	if not _board_said and hud != null and hud.board != null and hud.board.is_visible_in_tree():
		_board_said = true
		print("det_hash: --det-board: the Admiral board is open (t=%.1f)" % world.time)


## For --fell: destroy every turret, post and bay the other team has seen and does
## not see now. Returns how many.
func _fell_unseen() -> int:
	var n := 0
	for u: Unit in world.units.duplicate():
		if not u.alive or u.team < 0 or not [Unit.K_TURRET, Unit.K_POST, Unit.K_BAY].has(u.kind):
			continue
		var bit := 1 << Rules.enemy_of(u.team)
		if (u.seen_mask & bit) != 0 and (u.visible_mask & bit) == 0:
			world.combat.kill(u, DamageInfo.new())
			n += 1
	return n


## With --det-extra: one more line after each hash line, about the order queue and the
## event stream (orders carried out, orders waiting, events filed, the speed in
## hundredths). It is separate so that the hash lines stay comparable with every
## baseline.
func _extra_line() -> String:
	return "extra t=%d orders=%d queue=%d events=%d speed=%d" % [int(world.time), world.orders.applied, world.orders.queue.size(), world.events_rts.total, roundi(world.speed.factor * 100.0)]


## One string that changes if anything about the match changes: every unit's
## kind, team, position and hull (rounded so float printing can't wobble),
## every pilot's credits and state, both treasuries, and the projectile count.
func _fingerprint() -> String:
	var parts := PackedStringArray()
	# Every live unit: "kind:team:x,y:hull" (whole numbers).
	for u: Unit in world.units:
		if u.alive:
			parts.append("%d:%d:%d,%d:%d" % [u.kind, u.team, roundi(u.global_position.x), roundi(u.global_position.y), roundi(u.hull)])
	# Every pilot: "callsign:credits:state".
	for p: PilotProfile in world.profiles:
		parts.append("%s:%d:%s" % [p.callsign, roundi(p.credits), p.state])
	# Kept parts (the switch kept_parts): the pilots' stores, only while one owns a part.
	parts.append_array(KeptParts.marks(world))
	# Both treasuries, and how many shots are in flight.
	for t in 2:
		parts.append("tr%d:%d" % [t, roundi(world.teams[t].treasury)])
	parts.append("proj:%d" % world.projectiles.count())
	# Abandon ship: the countdowns and the wrecks, only while there are any.
	parts.append_array(ShipWreck.marks(world))
	# Join it all into one long text and hash it (%08x = 8 hex digits).
	var s := "|".join(parts)
	return "%d units, %08x" % [world.units.size(), hash(s)]
