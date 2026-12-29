extends Node
## WHAT THIS IS: the picture tour of the energy pools on the ship readout (rule variant energy_pools "on"). It saves five
## pictures of ShipStatus at a readable size: 1 a Fighter at rest, 2 the same with priorities set and the main pool at 40%,
## 3 its engines' pool empty, 4 a Battlecruiser with full pools, 5 the same with damage_model on. It is for people to look
## at, not a pass/fail check: in each picture no text may touch another, the 3 pixel strip under a cell's name is empty, and
## the picked cell wears its frame. It prints "pools2_shots: N pictures" as its last line.
##
## HOW IT WORKS: setup() reads --shots, freezes the match and lays an opaque layer over the world with the readout made from
## its scene, scaled up, and a caption. For each picture it sets the ship's numbers by hand (the match is frozen, so nothing
## moves them), waits for the frame to draw and saves the viewport. Headless it takes no picture.
##
## HOW TO RUN IT (needs a window; park it off the screen):
##   godot --path remake --resolution 1280x720 --position 30000,30000 --disable-vsync --audio-driver Dummy -- --auto
##       --all-ai --no-pilots --no-admiral-ai --no-jungle --variant=energy_pools:on --test=pools2_shots --shots=<dir>
##
## WHO USES IT: main.gd loads it for --test=pools2_shots; the lead runs it through the windowed queue.

## How many times the readout is enlarged in the picture.
const SCALE := 2.5

## The running match (set by setup()).
var world: World
## The folder the pictures go into (--shots).
var dir := ""
## Pictures saved so far.
var taken := 0
## The caption drawn over each picture.
var caption: Label
## The readout under test.
var status: ShipStatus


## Main calls this once the match is built: read the options, freeze the match, lay the readout over it and start.
func setup(w: World) -> void:
	world = w
	dir = str(Game.opt("shots", OS.get_user_data_dir()))
	DirAccess.make_dir_recursive_absolute(dir)
	world.set_physics_process(false)
	process_mode = Node.PROCESS_MODE_ALWAYS
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var back := ColorRect.new()
	back.color = Color(0.05, 0.06, 0.08)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(back)
	caption = Label.new()
	caption.position = Vector2(24.0, 24.0)
	caption.add_theme_font_size_override("font_size", 28)
	caption.add_theme_color_override("font_color", Color.WHITE)
	layer.add_child(caption)
	status = (load("res://scenes/ui/ship_status.tscn") as PackedScene).instantiate() as ShipStatus
	status.position = Vector2(24.0, 110.0)
	status.scale = Vector2(SCALE, SCALE)
	layer.add_child(status)
	_run.call_deferred()


## A ship of hull `hid` as a human flies it (so a system is picked), at the middle of the map.
func _ship(hid: String) -> Ship:
	var p := PilotProfile.new("Shot %d" % world.profiles.size(), 0, 90 + world.profiles.size(), false)
	p.hull_id = hid
	world.profiles.append(p)
	var s := world.launch(p)
	s.controller = PlayerController.new(world)
	s.global_position = Vector2(MapLayout.CX, MapLayout.CY)
	s.shields.fill()
	return s


## Set what pool `c` holds to `share` of its size.
func _share(c: PoolCell, share: float) -> void:
	c.take(c.mp)
	c.put(roundi(float(c.cap_mp) * share))


## Take one picture named `file` (without the extension) of ship `s`, with `text` as its caption.
func _shoot(s: Ship, file: String, text: String) -> void:
	caption.text = text
	status.set_ship(s)
	if DisplayServer.get_name() == "headless":
		return
	for i in 12:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join(file + ".png"))
	taken += 1
	print("shot ", file)


## The whole tour.
func _run() -> void:
	for _i in 5:
		await get_tree().process_frame
	var s := _ship("fighter")
	if s.pools == null:
		print("pools2_shots: the ship has no pools: start it with --variant=energy_pools:on")
		get_tree().quit()
		return
	await _shoot(s, "pools2_1_rest", "Fighter at rest: all pools full, no priority, Guns picked")
	s.pools.set_priority(EnergyPoolRules.GUNS, 3)
	s.pools.set_priority(EnergyPoolRules.ENGINES, 1)
	_share(s.pools.main, 0.4)
	_share(s.pools.guns, 0.5)
	_share(s.pools.shields, 0.72)
	await _shoot(s, "pools2_2_priorities", "Guns at priority 3, engines at 1, the main pool at 40%")
	_share(s.pools.engines, 0.0)
	await _shoot(s, "pools2_3_engines_empty", "The engines' pool is empty")
	var big := _ship("battlecruiser")
	await _shoot(big, "pools2_4_battlecruiser", "Battlecruiser with full pools")
	Game.team_variants[0] = {"damage_model": "on"}
	Game.team_variants_given = true
	var hurt := _ship("battlecruiser")
	await _shoot(hurt, "pools2_5_damage_model", "Battlecruiser with full pools, damage_model on")
	print("pools2_shots: %d pictures" % taken)
	get_tree().quit()
