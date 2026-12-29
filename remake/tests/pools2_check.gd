extends Node
## WHAT THIS IS: the check of the energy pools' readout, mouse and keys (builds 2A and 2B): with the rule variant
## energy_pools "on" the ship readout shows the main pool and three system pools, a click on one raises or lowers its
## priority, keys 1, 2 and 3 pick one, E and Q raise and lower the picked one, the key list, the help and the Controls page
## say so, nothing of it reaches the settings file, the priorities are recorded, and the ring's marks follow. With the
## switch off nothing a player sees or hears changes. It prints one PASS or FAIL line for each case, a "VALUE" line for
## each thing that must be equal on two builds, a "WORD" line for each new text a player reads, and
## "pools2_check: N failures (M checks)".
##
## HOW IT WORKS: it flies real ships for the human at the keyboard, sends real mouse and key events and presses the real
## actions. The new things are reached only by load(), get() and call(), so on a build without them every case fails on
## its own line. With the switch off it runs the five "off" cases, with --variant=energy_pools:on all the others.
##
## HOW TO RUN IT ("godot" is the Godot console program, started from the folder that holds remake/):
##   godot --headless --path remake --fixed-fps 60 -- --auto --role=pilot --force-hud --seed=7 --test=pools2_check
##   the same with --variant=energy_pools:on, and that once more with --role=admiral --bot=input
##
## WHO USES IT: main.gd loads it for --test=pools2_check (it calls setup()).

## Where the readout's pool part lives.
const PANEL_PATH := "res://scripts/ui/pool_panel.gd"
## How many cases a run with the switch off makes, and one with it on.
const EXPECTED_OFF := 5
const EXPECTED_ON := 31
## Where the key list lives.
const KEY_MAP_PATH := "res://scripts/control/key_map.gd"
## A settings file of this check's own (never the player's).
const KEYS_FILE := "user://pools2_keys_check.cfg"

## The running match (set by setup()).
var world: World
## The HUD, once found.
var hud: Hud
## How many cases were made.
var checks := 0
## How many cases failed.
var fails := 0
## Frames seen so far.
var _seen := 0
## True once the cases have started.
var _started := false
## Where each ship of this check stands.
var _spot := Vector2.ZERO
## How many "ui" sounds have been asked for.
var _ui_cues := 0
## Every pop-up message asked for.
var _toasts: Array[String] = []


## main.gd calls this once, right after the World is built.
func setup(w: World) -> void:
	world = w
	process_mode = Node.PROCESS_MODE_ALWAYS
	world.minion_director.next_wave = INF
	get_tree().root.size = Vector2i(1280, 720)
	Events.cue.connect(func(cue: String, _at: Vector2) -> void:
		if cue == "ui":
			_ui_cues += 1)
	Events.toast.connect(func(text: String) -> void: _toasts.append(text))


## Wait for the HUD, run the cases once, print the count and quit.
func _process(_dt: float) -> void:
	_seen += 1
	if _seen > 200000:
		print("pools2_check: FAIL timeout: the cases did not finish")
		get_tree().quit()
	if hud == null:
		hud = get_tree().root.find_child("Hud", true, false) as Hud
	if _started or world == null or hud == null or hud.status == null or world.human == null or world.phase != "play" or _seen < 30:
		return
	_started = true
	_run()


## The whole run.
func _run() -> void:
	var home := world.mothership(world.human_team).global_position
	var foe := world.mothership(1 - world.human_team).global_position
	_spot = home + (foe - home).normalized() * 1500.0
	var on := Game.variant_for(world.human_team, "energy_pools") == "on"
	print("pools2_check: seat %s, energy pools %s" % [world.human_role, "on" if on else "off"])
	if on:
		await _cases_on()
	else:
		await _cases_off()
	var wanted := EXPECTED_ON if on else EXPECTED_OFF
	if checks != wanted:
		fails += 1
		print("FAIL count: %d cases ran, %d wanted" % [checks, wanted])
	print("pools2_check: %d failures (%d checks)" % [fails, checks])
	get_tree().quit()


## Count one case: print PASS or FAIL.
func _check(name: String, ok: bool, detail: String = "") -> void:
	checks += 1
	if not ok:
		fails += 1
	print("%s %s %s" % ["PASS" if ok else "FAIL", name, detail])


## Print a text a player reads, on one line.
func _word(row: String, text: String) -> void:
	print("WORD %s %s" % [row, text.replace("\n", "\\n")])


## The pool part of the readout, or null on a build without it.
func _panel() -> GDScript:
	return (load(PANEL_PATH) as GDScript) if ResourceLoader.exists(PANEL_PATH) else null


## On a build without the pool part a case fails here, on its own name; true then.
func _lacking(name: String) -> bool:
	if _panel() != null:
		return false
	_check(name, false, "this build has no pool readout")
	return true


## Does `script` have a function named `fn`?
func _has(script: GDScript, fn: String) -> bool:
	return script.get_script_method_list().any(func(m: Dictionary) -> bool: return str(m["name"]) == fn)


## One tick of the match.
func _ticks(n: int = 1) -> void:
	for i in n:
		await get_tree().physics_frame


## Frames of the screen.
func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## A fresh ship of hull `hid` for the human, flown by a PlayerController, at rest on the check's spot. The old one is retired.
func _fly(hid: String = "fighter") -> Ship:
	var h := world.human
	var old: Ship = h.ship
	if old != null and is_instance_valid(old):
		old.alive = false
		old.global_position = Vector2(-50000.0, -50000.0)
	h.ship = null
	h.state = "docked"
	h.hull_id = hid
	var s := world.launch(h)
	if not (s.controller is PlayerController):
		s.controller = PlayerController.new(world)
	s.global_position = _spot
	s.rotation = 0.0
	s.velocity = Vector2.ZERO
	world.registry.rebuild_hashes()
	await _ticks(2)
	await _frames(15)
	return s


## The priorities of ship `s` as three numbers.
func _prio(s: Ship) -> Array:
	var p: Object = s.get("pools")
	if p == null:
		return []
	var out: PackedInt32Array = p.get("prio")
	return [out[0], out[1], out[2]]


## The system the player of ship `s` has picked (-9 on a build without a pick).
func _pick(s: Ship) -> int:
	var v: Variant = (s.controller as Object).get("energy_pick") if s.controller != null else null
	return int(v) if v != null else -9


## Pool `which` ("main", "guns", "shields", "engines") of ship `s`.
func _cell(s: Ship, which: String) -> Object:
	return (s.get("pools") as Object).get(which)


## Set what pool `which` of `s` holds, in thousandths.
func _set_mp(s: Ship, which: String, n: int) -> void:
	var c := _cell(s, which)
	c.call("take", int(c.get("mp")))
	c.call("put", n)


## The constant `name` of the pool part.
func _const(name: String) -> Variant:
	return _panel().get_script_constant_map().get(name)


## The middle of clickable part `part` of the readout, in the readout's own pixels.
func _part_at(part: String) -> Vector2:
	var panel := _panel()
	if part == "pool_main":
		return (_const("MAIN") as Rect2).get_center()
	return (panel.call("cell_rect", int(part.substr(5))) as Rect2).get_center()


## A mouse button down or up on the readout's own point `local`.
func _mouse(local: Vector2, button: int, down: bool) -> void:
	var p: Vector2 = hud.status.get_global_transform_with_canvas() * local
	var move := InputEventMouseMotion.new()
	move.position = p
	move.global_position = p
	get_viewport().push_input(move, true)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = down
	if down:
		var mask: int = MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
		ev.button_mask = mask
	ev.position = p
	ev.global_position = p
	get_viewport().push_input(ev, true)


## Press and let go on `part` with `button`, then let the tick take it.
func _click(part: String, button: int = MOUSE_BUTTON_LEFT) -> void:
	_mouse(_part_at(part), button, true)
	_mouse(_part_at(part), button, false)
	await _ticks(3)


## Press and let go the action `action`, as a key does.
func _key(action: String) -> void:
	await get_tree().physics_frame
	Input.action_press(action)
	await _ticks(2)
	Input.action_release(action)
	await _ticks(2)


# --- with the switch off ------------------------------------------------------------------------------

## The four cases of a game without the pools: the same on the base and on every later build.
func _cases_off() -> void:
	await _fly()
	var help := KeyMapText.help_text() + "\n".join(HelpPanel.page_entries("Flying").map(func(e: Array) -> String: return "%s\n%s" % [e[0], e[1]]))
	print("VALUE p1 %s %d" % [help.md5_text(), help.length()])
	_check("p1 the Keys page and the Flying page have their text", help.length() > 500, help.md5_text())
	var parts := PackedStringArray()
	for y in 132:
		for x in 430:
			parts.append(hud.status.part_at(Vector2(x, y)))
	var map := "|".join(parts)
	print("VALUE p2 %s %d" % [map.md5_text(), parts.size()])
	_check("p2 every point of the readout has its part, and the energy buttons are there", parts.has("energy_0") and parts.has("energy_3") and parts.has("vent"), map.md5_text())
	var lines := PackedStringArray()
	for row: Array in [[0.0, 0.0, false, -1, -1], [1.0, 0.0, false, -1, -1], [0.5, -1.0, true, 2, -1], [-1.0, 1.0, false, -1, 3], [1.0, 0.0, true, 0, 0], [0.0, 0.0, false, 4, 1]]:
		var c := ShipControls.new()
		c.aim_point = Vector2(100.0, 200.0)
		c.face_point = c.aim_point if float(row[0]) >= 0.0 else Vector2(300.5, 400.25)
		c.forward = row[0]
		c.strafe = row[1]
		c.boost = row[2]
		c.focus_request = row[3]
		c.energy_request = row[4]
		lines.append(HumanLines.controls_body(c))
	var text := " / ".join(lines)
	print("VALUE p3 %s" % text)
	_check("p3 six fixed controls write the lines they wrote before", not text.contains(" p") and lines.size() == 6, text.md5_text())
	var keys: Array = []
	for ev: InputEvent in InputMap.action_get_events("strafe_left"):
		if ev is InputEventKey:
			var k := ev as InputEventKey
			keys.append(OS.get_keycode_string(k.physical_keycode if k.physical_keycode != 0 else k.keycode))
	print("VALUE p4 %s" % str(keys))
	_check("p4 no action pool_up, and sliding left is on A and Q", not InputMap.has_action("pool_up") and not InputMap.has_action("pool_down") and keys == ["A", "Q"], str(keys))
	var texts := _switched_texts()
	var all := "\n".join(texts)
	print("VALUE p25 %s %d" % [all.md5_text(), texts.size()])
	_check("p25 the gear, the pause switch and the key sets read as before", all.contains("less wait to switch power or focus shields") and all.contains("energy routing recover") and all.contains("W A S D Q E") and all.contains("Energy route: "), all.md5_text())


## Every text that the switch may word differently: all gear at both marks, the pause menu's switch of the ring's
## triangle, and every key set's description as the Controls page shows it.
func _switched_texts() -> PackedStringArray:
	var out := PackedStringArray()
	for id: String in Items.ITEMS:
		for mk: int in [1, 2]:
			for hull: String in ["fighter", ""]:
				out.append(HangarGear.effect_line(id, mk, hull))
	var menu: Object = (load("res://scripts/ui/pause_menu.gd") as GDScript).new()
	out.append(str(menu.call("_part_text", "route_triangle")))
	(menu as Node).free()
	var page := _page()
	for m: String in ["home", "flying"]:
		page.show_mode(m)
		out.append_array(_labels(page))
	page.free()
	return out


## A Controls page in the test, writing to this check's own file.
func _page() -> ControlsPage:
	var page: ControlsPage = (load("res://scenes/ui/controls_page.tscn") as PackedScene).instantiate()
	page.save_path = KEYS_FILE
	add_child(page)
	return page


## The text of every label under `node`, hidden ones too.
func _labels(node: Node) -> PackedStringArray:
	var out := PackedStringArray()
	for l: Node in node.find_children("*", "Label", true, false):
		out.append((l as Label).text)
	return out


# --- with the switch on -------------------------------------------------------------------------------

## All the cases of a game with the pools.
func _cases_on() -> void:
	await _case_layout()
	await _case_sign()
	await _case_clicks()
	await _case_slide()
	await _case_guns_untouched()
	await _case_release()
	await _case_scaled()
	await _case_keys()
	await _case_six()
	await _case_request()
	await _case_word()
	await _case_old_lines()
	await _case_warning()
	await _case_marks()
	await _case_empty()
	await _case_hold()
	await _case_absence()
	await _case_other_team()
	await _case_relaunch()
	await _case_words()
	await _case_real_keys()
	await _case_card()
	await _case_wheel()
	await _case_key_four()
	await _case_one_press()
	await _case_kept_keys()
	await _case_given_keys()
	_case_pages()
	_case_nothing_saved()
	# The last two end the trial's keys, so they come last.
	_case_match_over()
	_case_world_left()


func _case_layout() -> void:
	var name := "p5 the main bar and the three cells stand apart, above the ability line, and the widest texts fit"
	if _lacking(name):
		return
	var panel := _panel()
	var font := ThemeDB.fallback_font
	var main: Rect2 = _const("MAIN")
	var bad: Array = []
	var cells: Array[Rect2] = []
	for i in 3:
		cells.append(panel.call("cell_rect", i) as Rect2)
	if main.position != Vector2(140, 37) or main.size != Vector2(206, 13):
		bad.append("main %s" % main)
	for i in 3:
		var c := cells[i]
		if c.intersects(main) or c.position.x < 140.0 or c.end.x > 420.01 or c.position.y < main.end.y or c.end.y > ShipStatus.ABILITY_Y:
			bad.append("cell %d %s" % [i, c])
		if i > 0 and c.position.x < cells[i - 1].end.x + 2.9:
			bad.append("gap %d" % i)
		var strip: Rect2 = panel.call("strip_rect", i)
		var bar: Rect2 = panel.call("bar_rect", i)
		var marks: Rect2 = panel.call("marks_rect", i)
		if strip.size.y != 3.0 or bar.position.y < strip.end.y or marks.end.y > strip.position.y or not c.encloses(bar) or not c.encloses(marks):
			bad.append("parts %d strip %s bar %s marks %s" % [i, strip, bar, marks])
		# The widest name with a two-letter key, and the largest number a pool can reach (capacitor and upgraded gear).
		var label: String = "F2 %s" % ["Guns", "Shields", "Engines"][i]
		var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		var name_end := c.position.x + float(_const("PAD")) + width
		if name_end > marks.position.x - 1.0:
			bad.append("name %d ends at %.1f, marks at %.1f" % [i, name_end, marks.position.x])
		var num := font.get_string_size("180 / 180", HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		if num + float(_const("PAD")) > bar.size.x:
			bad.append("number %d %.1f in %.1f" % [i, num, bar.size.x])
	if font.get_string_size("Main 720 / 720", HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 4.0 > main.size.x:
		bad.append("main text")
	if ShipStatus.SPEED_Y < cells[0].end.y:
		bad.append("speed line")
	_check(name, bad.is_empty(), str(bad))


func _case_sign() -> void:
	var name := "p5b the danger sign of an empty cell stays inside its cell and out of the 3 px strip"
	if _lacking(name):
		return
	var panel := _panel()
	var bad: Array = []
	for i in 3:
		var c: Rect2 = panel.call("cell_rect", i)
		var strip: Rect2 = panel.call("strip_rect", i)
		var at: Vector2 = panel.call("sign_centre", i)
		var side := float(_const("SIGN_SIDE"))
		var line := clampf(2.0 * side / Glyphs.SIDE, 1.5, 3.0)
		var pts := Glyphs.triangle(at, side)
		var top := pts[0].y - line * 0.5
		var bottom := pts[1].y + line * 0.5
		var left := pts[2].x - line * 0.5
		if side != 10.0 or top < strip.end.y or bottom > c.end.y or left < c.position.x:
			bad.append("cell %d: top %.2f (strip ends %.2f), bottom %.2f (cell ends %.2f)" % [i, top, strip.end.y, bottom, c.end.y])
	_check(name, bad.is_empty(), str(bad))


func _case_clicks() -> void:
	var name := "p6 left clicks raise 0, 1, 2, 3 and stay at 3, right clicks lower and stay at 0, the click picks"
	if _lacking(name):
		return
	var s: Ship = await _fly()
	var got: Array = [_prio(s)[0]]
	var picks: Array = []
	for i in 4:
		await _click("pool_0")
		got.append(_prio(s)[0])
	var up := got.duplicate()
	got.clear()
	for i in 4:
		await _click("pool_0", MOUSE_BUTTON_RIGHT)
		got.append(_prio(s)[0])
	await _click("pool_1")
	picks.append(_pick(s))
	await _click("pool_2", MOUSE_BUTTON_RIGHT)
	picks.append(_pick(s))
	var after := _prio(s)
	await _click("pool_main")
	_check(name, up == [0, 1, 2, 3, 3] and got == [2, 1, 0, 0] and picks == [1, 2] and after == [0, 1, 0] and _prio(s) == after and _pick(s) == 2,
		"up %s down %s picks %s after %s" % [up, got, picks, after])


func _case_slide() -> void:
	var name := "p6b a press that slides off its cell, and a release outside the readout, do nothing"
	if _lacking(name):
		return
	var s: Ship = await _fly()
	_mouse(_part_at("pool_2"), MOUSE_BUTTON_LEFT, true)
	_mouse(_part_at("pool_0"), MOUSE_BUTTON_LEFT, false)
	await _ticks(3)
	_mouse(_part_at("pool_1"), MOUSE_BUTTON_LEFT, true)
	_mouse(Vector2(200.0, -200.0), MOUSE_BUTTON_LEFT, false)
	await _ticks(3)
	_mouse(_part_at("pool_1"), MOUSE_BUTTON_RIGHT, true)
	_mouse(_part_at("pool_2"), MOUSE_BUTTON_RIGHT, false)
	await _ticks(3)
	_check(name, _prio(s) == [0, 0, 0] and _pick(s) == 0, "%s pick %d" % [_prio(s), _pick(s)])


func _case_guns_untouched() -> void:
	var name := "p6c a press on a cell fires nothing, uses no special and cancels no torpedo run"
	if _lacking(name):
		return
	var s: Ship = await _fly()
	var seen: Array = []
	for button: int in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		_mouse(_part_at("pool_0"), button, true)
		for i in 4:
			await _ticks(1)
			if world.mouse_fire or world.mouse_special or s.controls.cancel_run or s.controls.fire:
				seen.append("button %d tick %d" % [button, i])
		_mouse(_part_at("pool_0"), button, false)
		await _ticks(2)
	_check(name, seen.is_empty() and _prio(s) == [0, 0, 0], "%s, after a left and a right click %s" % [seen, _prio(s)])


func _case_release() -> void:
	var name := "p6d a release after a new launch, or after a pause, does nothing"
	if _lacking(name):
		return
	var s: Ship = await _fly()
	_mouse(_part_at("pool_0"), MOUSE_BUTTON_LEFT, true)
	s = await _fly()
	_mouse(_part_at("pool_0"), MOUSE_BUTTON_LEFT, false)
	await _ticks(3)
	var first := _prio(s)
	_mouse(_part_at("pool_1"), MOUSE_BUTTON_LEFT, true)
	get_tree().paused = true
	await _frames(3)
	get_tree().paused = false
	await _frames(3)
	_mouse(_part_at("pool_1"), MOUSE_BUTTON_LEFT, false)
	await _ticks(3)
	var second := _prio(s)
	await _click("pool_1")
	_check(name, first == [0, 0, 0] and second == [0, 0, 0] and _prio(s) == [0, 1, 0], "after a launch %s, after a pause %s, a whole click then %s" % [first, second, _prio(s)])


func _case_scaled() -> void:
	var name := "p6e at a 1366 x 657 window a click still lands on its cell"
	if _lacking(name):
		return
	get_tree().root.size = Vector2i(1366, 657)
	await _frames(10)
	var s: Ship = await _fly()
	await _click("pool_2")
	await _click("pool_0")
	var got := _prio(s)
	get_tree().root.size = Vector2i(1280, 720)
	await _frames(10)
	_check(name, got == [1, 0, 1], str(got))


func _case_keys() -> void:
	var name := "p7a keys 1, 2 and 3 pick guns, shields and engines; key 4 picks nothing and the old routing does nothing"
	if _lacking(name):
		return
	var s: Ship = await _fly()
	var mode := s.energy.mode
	var picks: Array = []
	for a: String in ["energy_shields", "energy_thrusters", "energy_balanced", "energy_weapons", "energy_shields", "energy_balanced"]:
		await _key(a)
		picks.append(_pick(s))
	_check(name, picks == [1, 2, 2, 0, 1, 1] and _prio(s) == [0, 0, 0] and s.energy.mode == mode and s.energy_cd == 0.0, "picks %s, priorities %s" % [picks, _prio(s)])


func _case_six() -> void:
	var name := "p11 six changes in one tick (three picks, three clicks) all count: one request with the end state"
	if _lacking(name):
		return
	var s: Ship = await _fly()
	await get_tree().physics_frame
	for a: String in ["energy_weapons", "energy_shields", "energy_thrusters"]:
		Input.action_press(a)
	for i in 3:
		world.speed.tap("pool_raise_%d" % i)
	await _ticks(2)
	for a: String in ["energy_weapons", "energy_shields", "energy_thrusters"]:
		Input.action_release(a)
	await _ticks(2)
	_check(name, _prio(s) == [1, 1, 1] and _pick(s) == 2, "priorities %s pick %d" % [_prio(s), _pick(s)])


func _case_request() -> void:
	var name := "p12r the ship takes the request, with the ui sound only for a real change by the player"
	if _lacking(name):
		return
	var s: Ship = await _fly()
	var got: Array = []
	var before := _ui_cues
	s.controls.set("priority_request", 1 + 4 * 2 + 16 * 3)
	s._requests()
	got.append([_prio(s), _ui_cues - before])
	s._requests()
	got.append([_prio(s), _ui_cues - before])
	s.controller = null
	s.controls.set("priority_request", 0)
	s._requests()
	got.append([_prio(s), _ui_cues - before])
	s.controls.clear_edges()
	got.append(s.controls.get("priority_request"))
	_check(name, got == [[[1, 2, 3], 1], [[1, 2, 3], 1], [[0, 0, 0], 1], -1], str(got))


func _case_word() -> void:
	var name := "p13 the request is written as a last word with a p, read back and put into the controls"
	if _lacking(name):
		return
	var got: Array = []
	for n: int in [0, 27, 63]:
		var c := ShipControls.new()
		c.set("priority_request", n)
		var body := HumanLines.controls_body(c)
		var vec := HumanLines.parse_controls(body)
		var d := ShipControls.new()
		HumanLines.apply_controls(vec, d)
		got.append([body.get_slice(" ", body.get_slice_count(" ") - 1), vec.get("priority"), d.get("priority_request")])
	var plain := ShipControls.new()
	var none := HumanLines.controls_body(plain)
	got.append([none.contains(" p"), HumanLines.parse_controls(none).get("priority")])
	_check(name, got == [["p0", 0, 0], ["p27", 27, 27], ["p63", 63, 63], [false, -1]], str(got))


func _case_old_lines() -> void:
	var name := "p13b a line without a p word gives no request, whatever its length"
	if _lacking(name):
		return
	var got: Array = []
	for body: String in ["100 200 = 1 0 64 -1 -1", "100 200 300 400 1 0 64 -1 -1", "100 200 = 1 0 64 -1 -1 7", "100 200 300 400 1 0 64 -1 -1 7",
			"100 200 = 1 0 64 -1 -1 p5", "100 200 300 400 1 0 64 -1 -1 p5"]:
		var vec := HumanLines.parse_controls(body)
		got.append(vec.get("priority"))
	_check(name, got == [-1, -1, -1, -1, 5, 5], str(got))


func _case_warning() -> void:
	var name := "p15 the ring warns only when neither the guns' pool nor the main pool can pay: no pulse for a fired Lance, one for all empty"
	if _lacking(name):
		return
	var s: Ship = await _fly("lance")
	(s.get("pools") as Object).set("reactor_ms", 0)
	var ring := hud.ship_ring
	await _frames(10)
	var p0 := ring.energy_pulses
	_set_mp(s, "guns", 8000)
	await _ticks(20)
	var p1 := ring.energy_pulses
	var mid := ShipRing.energy_empty(s)
	for w: String in ["main", "guns", "shields", "engines"]:
		_set_mp(s, w, 0)
	await _ticks(90)
	var p2 := ring.energy_pulses
	_check(name, not mid and p1 == p0 and ShipRing.energy_empty(s) and p2 == p0 + 1, "fired: empty %s, pulses %d; all empty: pulses %d" % [mid, p1 - p0, p2 - p0])


func _case_marks() -> void:
	var name := "p15b the ring's triangle stands at the picked system; a ship no player flies shows no frame and the triangle at Guns"
	if _lacking(name):
		return
	var s: Ship = await _fly()
	var ring := load("res://scripts/ui/ship_ring.gd") as GDScript
	var panel := _panel()
	if not _has(ring, "route_mode"):
		_check(name, false, "the ring has no route_mode()")
		return
	await _key("energy_thrusters")
	var flown: Array = [ring.call("route_mode", s), panel.call("frame_pick", s)]
	var mine: Variant = s.controller
	s.controller = null
	var other: Array = [ring.call("route_mode", s), panel.call("frame_pick", s)]
	s.controller = mine
	_check(name, flown == [Rules.ENERGY_THRUSTERS, 2] and other == [Rules.ENERGY_WEAPONS, -1], "flown %s, not flown %s" % [flown, other])


func _case_empty() -> void:
	var name := "p16 the empty mark of each system and of the main pool"
	if _lacking(name):
		return
	var s: Ship = await _fly()
	var panel := _panel()
	var p: Object = s.get("pools")
	var got: Array = []
	_set_mp(s, "guns", 0)
	got.append(panel.call("empty_now", s, 0))
	_set_mp(s, "main", 0)
	got.append(panel.call("empty_now", s, 0))
	_set_mp(s, "shields", 999)
	got.append(panel.call("empty_now", s, 1))
	_set_mp(s, "shields", 1000)
	got.append(panel.call("empty_now", s, 1))
	_set_mp(s, "engines", 999)
	got.append(panel.call("empty_now", s, 2))
	_set_mp(s, "engines", 1500)
	got.append(panel.call("empty_now", s, 2))
	p.set("_short", true)
	p.set("_short_pm", 400)
	got.append(panel.call("empty_now", s, 2))
	got.append(panel.call("main_empty", s))
	_set_mp(s, "main", 1000)
	got.append(panel.call("main_empty", s))
	_check(name, got == [false, true, true, false, true, false, true, true, false], str(got))


func _case_hold() -> void:
	var name := "p16b the empty mark stays 0.5 s of match time after it was last true"
	if _lacking(name):
		return
	var s: Ship = await _fly()
	var st: Object = hud.status
	if not st.has_method("empty_shown"):
		_check(name, false, "the readout has no empty_shown()")
		return
	(s.get("pools") as Object).set("reactor_ms", 0)
	_set_mp(s, "main", 0)
	_set_mp(s, "shields", 0)
	await _ticks(5)
	await _frames(2)
	var dry: bool = st.call("empty_shown", 1)
	_set_mp(s, "shields", 20000)
	var t0 := world.time
	while world.time - t0 < 0.3:
		await _ticks(1)
	var soon: bool = st.call("empty_shown", 1)
	while world.time - t0 < 0.8:
		await _ticks(1)
	var late: bool = st.call("empty_shown", 1)
	_check(name, dry and soon and not late, "dry %s, 0.3 s after %s, 0.8 s after %s" % [dry, soon, late])


func _case_absence() -> void:
	var name := "p17 a pick or a click counts as the player being there, also while their ship coasts"
	if _lacking(name):
		return
	var absence := (load("res://scripts/rts/absence.gd") as GDScript).new(world, world.human_team) as Absence
	var role := world.human_role
	var view := world.view_open
	var got: Array = []
	for coasting: bool in [false, true]:
		world.human_role = "admiral"
		world.view_open = coasting
		var c := ShipControls.new()
		absence.last_input = -500
		absence.note_controls(c)
		got.append(absence.last_input)
		c.set("priority_request", 0)
		absence.note_controls(c)
		got.append(absence.last_input == world.tick_count)
	world.human_role = role
	world.view_open = view
	_check(name, got == [-500, true, -500, true], str(got))


func _case_other_team() -> void:
	var name := "p18 only the other team has the pools: the player's readout, keys and clicks are today's"
	if _lacking(name):
		return
	var t := world.human_team
	var kept: Array = [(Game.team_variants[t] as Dictionary).duplicate(), Game.team_variants_given]
	Game.team_variants[t] = {"energy_pools": "off"}
	Game.team_variants_given = true
	var s: Ship = await _fly()
	var buttons: bool = hud.status.part_at(Vector2(150.0, 66.0)) == "energy_0"
	await _key("energy_shields")
	var mode := s.energy.mode
	var request: Variant = s.controls.get("priority_request")
	Game.team_variants[t] = kept[0]
	Game.team_variants_given = kept[1]
	_check(name, s.get("pools") == null and buttons and mode == Rules.ENERGY_SHIELDS and request == -1, "buttons %s, routing %d, request %s" % [buttons, mode, request])


func _case_relaunch() -> void:
	var name := "p19 a new launch starts with all priorities 0 and Guns picked"
	if _lacking(name):
		return
	var s: Ship = await _fly()
	await _key("energy_thrusters")
	await _click("pool_1")
	var before: Array = [_prio(s), _pick(s)]
	s = await _fly()
	_check(name, before == [[0, 1, 0], 1] and _prio(s) == [0, 0, 0] and _pick(s) == 0, "before %s, after %s %d" % [before, _prio(s), _pick(s)])


func _case_words() -> void:
	var name := "p20 the new words of the readout and its hovers, with the keys E and Q"
	if _lacking(name):
		return
	var s: Ship = await _fly()
	var panel := _panel()
	var texts := PackedStringArray()
	texts.append(panel.call("main_text", s) as String)
	_set_mp(s, "main", 0)
	texts.append(panel.call("main_text", s) as String)
	for i in 3:
		texts.append(panel.call("name_text", i) as String)
	texts.append(str(_const("EMPTY_WORD")))
	var hovers := PackedStringArray()
	hovers.append(hud.status._get_tooltip(_part_at("pool_main")))
	await _click("pool_1")
	await _click("pool_1")
	for i in 3:
		hovers.append(hud.status._get_tooltip(_part_at("pool_%d" % i)))
	hovers.append(hud.status._get_tooltip(ShipStatus.vent_rect().get_center()))
	for t in texts:
		_word("p20", t)
	for t in hovers:
		_word("p20", t)
	var all := "\n".join(hovers)
	var ok: bool = texts[0].begins_with("Main ") and texts[1] == "Main empty" and texts[2] == "1 Guns" and texts[3] == "2 Shields" and texts[4] == "3 Engines" and texts[5] == "empty"
	ok = ok and hovers[0] == "The main pool. The reactor fills it, and it feeds guns, shields and engines."
	ok = ok and hovers[2] == "Shields: priority 2 of 3. Click to raise, right-click to lower. Keys: 2 picks, E raises, Q lowers. When empty, shields refill slower."
	ok = ok and hovers[4] == "Vent (Z): the main pool fills half again as fast, but feeds nothing until it is full. You can't stop it." and all.contains("E raises, Q lowers")
	_check(name, ok, "%d texts, %d hovers" % [texts.size(), hovers.size()])


# --- the keys (2B) ------------------------------------------------------------------------------------

## The key list's script.
func _km() -> GDScript:
	return load(KEY_MAP_PATH) as GDScript


## On a build without the pools' key list a case fails here, on its own name; true then.
func _no_keys(name: String) -> bool:
	if _lacking(name):
		return true
	if _has(_km(), "set_pools"):
		return false
	_check(name, false, "this build's key list has no pools")
	return true


## The key list as a fresh match with the pools has it: no change of the player's.
func _fresh_keys() -> void:
	_km().call("set_pools", false)
	KeyMap.reset_to_defaults()
	_km().call("set_pools", true)


## A real key press or release through Godot's input, applied at once.
func _press(code: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


## Press and let go the real key `code`.
func _tap_key(code: Key) -> void:
	await get_tree().physics_frame
	_press(code, true)
	await _ticks(2)
	_press(code, false)
	await _ticks(2)


func _case_real_keys() -> void:
	var name := "p7 real keys: A and D slide and E and Q do not; 2, E, E, Q give shields 1; a pick and E in one tick both count"
	if _no_keys(name):
		return
	var s: Ship = await _fly()
	var slid: Array = []
	for code: Key in [KEY_A, KEY_D, KEY_Q, KEY_E]:
		await get_tree().physics_frame
		_press(code, true)
		await _ticks(3)
		slid.append(s.controls.strafe)
		_press(code, false)
		await _ticks(2)
	s = await _fly()
	for code: Key in [KEY_2, KEY_E, KEY_E, KEY_Q]:
		await _tap_key(code)
	var first: Array = [_prio(s), _pick(s)]
	await get_tree().physics_frame
	_press(KEY_3, true)
	_press(KEY_E, true)
	await _ticks(2)
	_press(KEY_3, false)
	_press(KEY_E, false)
	await _ticks(2)
	_check(name, slid == [1.0, -1.0, 0.0, 0.0] and first == [[0, 1, 0], 1] and _prio(s) == [0, 1, 1] and _pick(s) == 2, "slid %s, after 2 E E Q %s, then %s pick %d" % [slid, first, _prio(s), _pick(s)])


func _case_card() -> void:
	var name := "p8 with the command card open the keys are the card's, as with the pools off; E and Q move no camera; a click still works"
	if _no_keys(name):
		return
	var hulls: Array = [KeyMap.effective_keys("home", "hull_1"), KeyMap.effective_keys("home", "hull_4")]
	if world.human_role != "admiral":
		# A pilot has no command card. The docked camera follows the slide keys, so it lost Q with them.
		var camera := KeyMap.effective_keys("home", "camera_left")
		_check(name, hulls == [["1"], ["4"]] and camera == ["A"], "pilot: hull keys %s, camera left %s" % [hulls, camera])
		return
	var s: Ship = await _fly()
	await _tap_key(KEY_TAB)
	await _ticks(2)
	var open := world.mode3()
	_toasts.clear()
	var panned: Array = []
	for code: Key in [KEY_E, KEY_Q]:
		await get_tree().physics_frame
		_press(code, true)
		await _ticks(2)
		panned.append(Input.get_action_strength("strafe_right") - Input.get_action_strength("strafe_left"))
		_press(code, false)
		await _ticks(2)
	for code: Key in [KEY_1, KEY_2, KEY_3, KEY_4]:
		await _tap_key(code)
	var keys: Array = [_prio(s), _pick(s), s.controls.strafe]
	# Key 4 was the card's: nothing is overcharged.
	var over: Variant = (s.get("pools") as Object).get("over")
	await _click("pool_1")
	var clicked := _prio(s)
	await _tap_key(KEY_TAB)
	await _ticks(2)
	_check(name, open and panned == [0.0, 0.0] and keys == [[0, 0, 0], 0, 0.0] and over == -1 and clicked == [0, 1, 0] and hulls == [["1"], ["4"]] and not world.mode3(),
		"open %s, panned %s, after the keys %s (overcharged %s), after a click %s, hull keys %s" % [open, panned, keys, over, clicked, hulls])


func _case_wheel() -> void:
	var name := "p9 with the X wheel open the keys change nothing of the pools; let go, E raises again"
	if _no_keys(name):
		return
	if world.human_role == "pilot":
		# The wing wheel needs a wing: buy the free Scout wingman at the dock, then launch.
		Game.variants["wing_shop"] = "on"
		var h := world.human
		if h.ship != null and is_instance_valid(h.ship):
			h.ship.alive = false
			h.ship.global_position = Vector2(-50000.0, -50000.0)
		h.ship = null
		h.state = "docked"
		print("pools2_check: the wingman answered [%s]" % HumanCmd._do(world, h, "buy_wing", ["scout"]))
	var s: Ship = await _fly()
	# A panel left open (the hangar of a docked pilot) would keep the wheel shut.
	hud._close_others(null)
	await _frames(10)
	_toasts.clear()
	_press(KEY_X, true)
	var from := Time.get_ticks_msec()
	while not world.wheel_hold and Time.get_ticks_msec() - from < 4000:
		await get_tree().process_frame
	var open := world.wheel_hold
	for code: Key in [KEY_1, KEY_2, KEY_3, KEY_4, KEY_E, KEY_Q]:
		await _tap_key(code)
	var during: Array = [_prio(s), _pick(s), (s.get("pools") as Object).get("over")]
	await _tap_key(KEY_ESCAPE)
	_press(KEY_X, false)
	await _ticks(3)
	var shut := not world.wheel_hold
	await _tap_key(KEY_E)
	_check(name, open and shut and during == [[0, 0, 0], 0, -1] and _prio(s) == [1, 0, 0],"open %s, during %s, shut %s, after E %s" % [open, during, shut, _prio(s)])


func _case_key_four() -> void:
	var name := "p10 key 4 overcharges the picked system, again stops it, with no pop-up, and changes nothing else"
	if _no_keys(name):
		return
	var s: Ship = await _fly()
	await _click("pool_1")
	var before: Array = [_prio(s), _pick(s), s.energy.mode]
	_toasts.clear()
	await _tap_key(KEY_4)
	var on: Variant = (s.get("pools") as Object).get("over")
	await _tap_key(KEY_4)
	var off: Variant = (s.get("pools") as Object).get("over")
	var after: Array = [_prio(s), _pick(s), s.energy.mode]
	_check(name, on == _pick(s) and off == -1 and _toasts.is_empty() and after == before and s.controls.energy_request == -1, "on %s, off %s, pop-ups %s, before %s, after %s" % [on, off, _toasts, before, after])


func _case_one_press() -> void:
	var name := "p21 one press is one action at a slow speed: what the card took picks nothing when it closes before the tick, and the other way round"
	if _no_keys(name):
		return
	var got: Array = []
	for card_first: bool in [true, false]:
		var s: Ship = await _fly()
		world.speed.set_factor(0.25)
		# A frame with no tick on it and none on the two after it.
		for i in 12:
			await get_tree().physics_frame
			if float(world.speed.get("_acc")) < 0.1:
				break
		world.view_open = card_first
		Input.action_press("energy_shields")
		var taken := world.mode3() == card_first
		# The World steps two frames with the press (Godot may hand it to the second); then the card closes (or opens),
		# before the tick. The HUD may set the flag back between frames, so it is set again on each.
		await get_tree().physics_frame
		world.view_open = card_first
		await get_tree().physics_frame
		for i in 8:
			world.view_open = not card_first
			await get_tree().physics_frame
		got.append([taken, _pick(s)])
		Input.action_release("energy_shields")
		world.view_open = false
		world.speed.set_factor(1.0)
		await _ticks(2)
	_check(name, got == [[true, 0], [true, 1]], "card open at the press %s, card opened after it %s" % [got[0], got[1]])


func _case_kept_keys() -> void:
	var name := "p11k keys the player had stay theirs: a kit on E leaves no raise key; sliding on Q still slides and leaves no lower key"
	if _no_keys(name):
		return
	_km().call("set_pools", false)
	KeyMap.reset_to_defaults()
	var made := KeyMap.try_set("flying", "strafe_right", ["D", ""]) and KeyMap.try_set("flying", "use_kit", ["E", ""]) and KeyMap.try_set("flying", "strafe_left", ["L", "Q"])
	KeyMap.save(KEYS_FILE)
	KeyMap.reset_to_defaults()
	KeyMap.load_from(KEYS_FILE)
	var dropped := KeyMap.last_dropped
	_km().call("set_pools", true)
	var keys: Array = [KeyMap.effective_keys("flying", "pool_up"), KeyMap.effective_keys("flying", "pool_down"), KeyMap.effective_keys("flying", "strafe_left"), KeyMap.effective_keys("flying", "use_kit")]
	var s: Ship = await _fly()
	await get_tree().physics_frame
	_press(KEY_Q, true)
	await _ticks(3)
	var slid := s.controls.strafe
	_press(KEY_Q, false)
	await _ticks(2)
	await _tap_key(KEY_E)
	var still: Array = _prio(s)
	_fresh_keys()
	_check(name, made and dropped == 0 and keys == [[], [], ["L", "Q"], ["E"]] and slid == 1.0 and still == [0, 0, 0], "made %s, dropped %d, keys %s, Q slid %s, priorities %s" % [made, dropped, keys, slid, still])


func _case_given_keys() -> void:
	var name := "p22 E given to a fleet group and Q given to the target are theirs; the board's resting rows cannot be changed"
	if _no_keys(name):
		return
	_fresh_keys()
	KeyMap.set_keys("shared", "group_1", ["Ctrl+E", ""])
	KeyMap.set_keys("flying", "target", ["Q", "Mouse3"])
	var got: Array = [KeyMap.effective_keys("flying", "pool_up"), KeyMap.effective_keys("flying", "pool_down")]
	_fresh_keys()
	got.append(KeyMap.effective_keys("flying", "pool_up"))
	got.append(KeyMap.effective_keys("flying", "pool_down"))
	var loose: Array = []
	for id: String in ["energy_weapons", "energy_shields", "energy_thrusters", "energy_balanced", "pool_up", "pool_down", "strafe_left", "strafe_right"]:
		var r := KeyMap.row("flying_board", id)
		if r.is_empty() or not bool(r["fixed"]) or not KeyMap.effective_keys("flying_board", id).is_empty():
			loose.append(id)
	_check(name, got == [[], [], ["E"], ["Q"]] and loose.is_empty(), "raise and lower %s, board rows not fixed %s" % [got, loose])


func _case_pages() -> void:
	var name := "p24 the Keys page, the Flying help, the pause switch, the gear and the key sets say what the keys do now"
	if _no_keys(name):
		return
	_fresh_keys()
	var keys := KeyMapText.help_text()
	var entries := HelpPanel.page_entries("Flying")
	var help := "\n".join(entries.map(func(e: Array) -> String: return "%s\n%s" % [e[0], e[1]]))
	var switched := _switched_texts()
	var all := "\n".join(switched)
	var missing: Array = []
	for want: String in ["Pick guns | 1 |  |", "Pick shields | 2 |  |", "Pick engines | 3 |  |", "Overcharge the picked system | 4 |", "Raise the picked system | E |  |", "Lower the picked system | Q |  |",
		"Slide left | A |  |", "Slide right | D |  |", "Raise the picked system (rests) |  |  |"]:
		if not keys.contains(want):
			missing.append("Keys: " + want)
	# A row's route stands on the Controls page, never in the help text.
	if str(KeyMap.row("flying", "energy_balanced").get("route", "")) != "Overcharge button on the readout":
		missing.append("the route of the overcharge row")
	for want: String in ["E · Raise it, up to 3.", "Q · Lower it.", "1, 2, 3 · Pick guns, shields or engines.", "The triangle shows the system you picked.", "\nVent\n"]:
		if not help.contains(want):
			missing.append("help: " + want)
	for want: String in ["Picked system: ", "Shield focus recovers 30% faster; ability cooldown -15%.", "shield focus recovers 20% faster.", "less wait to focus shields",
		"The camera stays on W A S D, as when you fly.", "Energy pools are a trial: key changes made now last only for this match."]:
		if not all.contains(want):
			missing.append("text: " + want)
	for gone: String in ["switch power", "energy routing", "routing and focus", "W A S D Q E", "Energy route"]:
		if all.contains(gone):
			missing.append("still there: " + gone)
	for t: Dictionary in KeyMapText.help_table("flying"):
		if String(t["label"]).contains("picked") or String(t["label"]).begins_with("Pick "):
			_word("p24", "%s | %s | %s" % [t["label"], t["key1"], t["comes"]])
	for e: Array in entries:
		if e[0] == "Power" or e[0] == "Read the rings":
			_word("p24", "%s: %s" % [e[0], e[1]])
	_check(name, missing.is_empty(), str(missing))


func _case_nothing_saved() -> void:
	var name := "p12 with the pools no tab of the Controls page saves: the player's file stays byte for byte, and every tab says so"
	if _no_keys(name):
		return
	_km().call("set_pools", false)
	KeyMap.reset_to_defaults()
	KeyMap.set_keys("flying", "use_kit", ["Y", ""])
	KeyMap.save(KEYS_FILE)
	var mine := KeyMap.overrides()
	var before := FileAccess.get_file_as_bytes(KEYS_FILE)
	_km().call("set_pools", true)
	var page := _page()
	page.show_mode("flying")
	var began := page.begin_capture("flying", "strafe_left", 0)
	page.capture_text("L")
	var changed: Array = KeyMap.effective_keys("flying", "strafe_left")
	page.show_mode("home")
	page.pick_preset("home_layout", "A")
	var said: Array = []
	for m: String in ["home", "flying", "flying_board"]:
		page.show_mode(m)
		said.append(_labels(page).has("Energy pools are a trial: key changes made now last only for this match."))
	var after := FileAccess.get_file_as_bytes(KEYS_FILE)
	page.free()
	# The way out of the world, then a new start that reads the file.
	_km().call("set_pools", false)
	var back: Array = [KeyMap.overrides(), KeyMap.choices()]
	KeyMap.reset_to_defaults()
	KeyMap.load_from(KEYS_FILE)
	var read: Array = [KeyMap.overrides(), KeyMap.choices()]
	_fresh_keys()
	_check(name, began and changed == ["L"] and said == [true, true, true] and before.size() > 0 and after == before and back == [mine, {}] and read == [mine, {}],
		"changed %s, said %s, file %d then %d bytes, back %s, read %s" % [changed, said, before.size(), after.size(), back, read])


## Are the keys those of a game without the pools?
func _plain_keys() -> bool:
	return not bool(_km().get("pools")) and not InputMap.has_action("pool_up") and not InputMap.has_action("pool_down") \
		and KeyMap.effective_keys("flying", "strafe_left") == ["A", "Q"] and KeyMap.overrides() == {}


func _case_match_over() -> void:
	var name := "p23 the end of the match puts the keys back, a change made in the trial included"
	if _no_keys(name):
		return
	_fresh_keys()
	KeyMap.set_keys("flying", "use_kit", ["Y", ""])
	var on := bool(_km().get("pools")) and InputMap.has_action("pool_up")
	Events.match_over.emit(world.human_team, "The check ends the match.")
	_check(name, on and _plain_keys(), "on before %s, plain after %s" % [on, _plain_keys()])


func _case_world_left() -> void:
	var name := "p26 a world that leaves the tree (quit, restart, a new match) puts the keys back"
	if _no_keys(name):
		return
	_km().call("set_pools", true)
	var on := bool(_km().get("pools"))
	world.set_physics_process(false)  # released by hand below, so it must not tick again (its sight parts are let go)
	world._exit_tree()
	_check(name, on and _plain_keys(), "on before %s, plain after %s" % [on, _plain_keys()])
