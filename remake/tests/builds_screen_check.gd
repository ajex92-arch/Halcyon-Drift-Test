extends Node
## WHAT THIS IS: the check of the Saved builds screen: the button on the start card, the panel
## (scenes/ui/start_screen.tscn and ui/builds_panel.gd), its keys (the "builds" rows of the key
## list), and the start card's seat keys; and of the "Saved builds" block of the match's own
## hangar (cases p1 to p8: ui/hangar_ships.gd and BuildsPlan.plan_lines).
##
## HOW IT WORKS: the world is frozen and the start screen is put on a canvas layer above the
## match's HUD. Each case builds a fresh screen with its own file under
## user://builds_screen_check/ and drives it with real mouse events and real key events
## (Viewport.push_input). The panel's members are reached with get(), so that a build without them
## fails on an assert and not on a parse error. Each case prints
## "builds_screen_check: REACHED <case> <n>" (the asks it made). Before any file call the user
## data folder is printed; unless it is the test's own (an override.cfg beside project.godot
## that names hd_cs8file_test, and no AppData/Roaming), the run fails and quits.
## With --shots=<folder> (a window) it then saves pictures of the panel there.
##
## HOW TO RUN IT:
##   godot --headless --path remake --fixed-fps 60 -- --auto --role=pilot --bot=input --force-hud
##   --test=builds_screen_check
##
## HOW TO READ THE OUTPUT: a "builds_screen_check: FAIL <case> <what>" line for each difference,
## then "builds_screen_check: N checks, K failures" (and, only when K is 0,
## "builds_screen_check: 0 failures").
##
## WHO USES IT: main.gd loads it for --test=builds_screen_check; a check list may run it. It
## changes the switches saved_builds, parts_wave, gun_parts and kept_parts and the human pilot's
## ship, parts and credits, so it is only for this check.

## The folder of the test's own files.
const DIR := "user://builds_screen_check/"
## The start screen's scene.
const START := "res://scenes/ui/start_screen.tscn"
## A file with no build.
const EMPTY := {"v": 1, "builds": []}
## The cases, in the order they run.
const CASES := ["s1", "s2", "s3", "s4", "s5", "s6", "s7", "s8", "s9", "s10", "s11", "s12", "s13", "s14", "s15", "s16", "s17", "k1", "p1", "p2", "p3", "p4", "p5", "p6", "p7", "p8"]
## How many checks a run makes.
const EXPECTED_CHECKS := 138


## A stand-in pilot record with the store of the kept parts, in the shape of PilotProfile.kept (ship size -> "owned" and
## "order"), so that BuildsPlan.owned is asked on a game without kept parts too.
class Keeper extends RefCounted:
	var team := 0
	var kept := {0: {"owned": {"interceptor_drive": {"paid": 130, "flown": false}}, "order": ["interceptor_drive"]}}

## The running match, its checks and the ones that failed.
var world: World
var checks := 0   # asks made
var failures := 0   # asks that failed
## The canvas layer the screen stands on.
var _layer: CanvasLayer = null
var _start: Control = null   # the screen
var _file := ""   # its builds file
var _chosen: Array = []   # the seats it sent


## main.gd calls this once, right after the World is built.
func setup(w: World) -> void:
	world = w
	world.set_physics_process(false)
	_run.call_deferred()


## Ask whose user data folder this is, run every case and print the verdict.
func _run() -> void:
	# First of all: whose user data folder is this? No file call happens before the answer.
	var dir := OS.get_user_data_dir()
	print("builds_screen_check: user data folder %s" % dir)
	if not dir.contains("hd_cs8file_test") or dir.contains("AppData/Roaming"):
		print("builds_screen_check: FAIL guard the user data folder is not the test's own: %s" % dir)
		get_tree().quit()
		return
	get_window().size = Vector2i(1280, 720)
	await _frames(10)
	DirAccess.make_dir_recursive_absolute(DIR)
	for tag: String in CASES:
		var before := checks
		_chosen = []
		await call("_case_" + tag)
		print("builds_screen_check: REACHED %s %d" % [tag, checks - before])
	if checks != EXPECTED_CHECKS:
		failures += 1
		print("builds_screen_check: FAIL check count %d, expected %d" % [checks, EXPECTED_CHECKS])
	print("builds_screen_check: %d checks, %d failures" % [checks, failures])
	if failures == 0:
		print("builds_screen_check: 0 failures")
	if Game.opt("shots") != null:
		await _shots(str(Game.opt("shots")))
	_drop()
	get_tree().quit()


## Count one check of case `tag` and say what went wrong when `ok` is false.
func _expect(tag: String, ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("builds_screen_check: FAIL %s %s" % [tag, what])


## Wait `n` drawn frames.
func _frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame


# --- the screen ------------------------------------------------------------------------

## Take the screen of the case before off.
func _drop() -> void:
	if _layer != null and is_instance_valid(_layer):
		remove_child(_layer)
		_layer.queue_free()
	_layer = null
	_start = null


## A fresh start screen with the switches as named and the file `text` ("" is an empty file) as its builds file.
func _screen(tag: String, on: bool, wave: bool = true, guns: bool = false, text: String = "") -> void:
	_drop()
	Game.variants["saved_builds"] = "on" if on else "off"
	Game.variants["parts_wave"] = "on" if wave else "off"
	Game.variants["gun_parts"] = "on" if guns else "off"
	_file = DIR + tag + ".json"
	_put(_file, text if text != "" else JSON.stringify(EMPTY))
	_layer = CanvasLayer.new()
	_layer.layer = 100
	add_child(_layer)
	_start = load(START).instantiate()
	_layer.add_child(_start)
	_start.set("builds_path", _file)
	_start.connect("chosen", func(role: String) -> void: _chosen.append(role))
	await _frames(10)


## The panel, or null when it is shut (or there is none).
func _panel() -> Control:
	if _start == null:
		return null
	var v: Variant = _start.get("builds_panel")
	if v is Control and is_instance_valid(v) and not (v as Control).is_queued_for_deletion():
		return v
	return null


## The panel's member `key`, or null.
func _get_member(key: String) -> Variant:
	var p := _panel()
	return p.get(key) if p != null else null


## The shown button under `node` whose text is `text`, or null.
func _find(node: Variant, text: String) -> Button:
	if not (node is Node):
		return null
	for c: Node in (node as Node).find_children("*", "Button", true, false):
		var b := c as Button
		if b.text == text and b.is_visible_in_tree() and not b.is_queued_for_deletion():
			return b
	return null


## Every shown label's text under `node`, one a line.
func _words(node: Variant) -> String:
	var out := PackedStringArray()
	if node is Node:
		for c: Node in (node as Node).find_children("*", "Label", true, false):
			if (c as Label).is_visible_in_tree() and not c.is_queued_for_deletion():
				out.append((c as Label).text)
	return "\n".join(out)


## The picks of the panel ({"no panel": true} without one).
func _picks() -> Dictionary:
	var v: Variant = _get_member("picks")
	return v if v is Dictionary else {"no panel": true}


## The button of part `pid` ("" is Nothing) in the group of slot `sid`, or null.
func _part(sid: String, pid: String) -> Button:
	var v: Variant = _get_member("part_buttons")
	if v is Dictionary and (v as Dictionary).has(sid) and (v[sid] as Dictionary).has(pid):
		return v[sid][pid]
	return null


## The button of the saved name `title` in the left column, or null.
func _name_button(title: String) -> Button:
	var v: Variant = _get_member("name_buttons")
	if v is Array:
		for b: Button in v:
			if b.text == title:
				return b
	return null


## Is an ask open?
func _asking() -> bool:
	var v: Variant = _get_member("ask_box")
	return v is Control and (v as Control).is_visible_in_tree()


## Click control `c` with the left mouse button through the viewport's GUI path. False when there is no such control.
func _click(c: Control) -> bool:
	if c == null or not is_instance_valid(c) or not c.is_visible_in_tree():
		return false
	var up: Node = c.get_parent()
	while up != null:
		if up is ScrollContainer:
			(up as ScrollContainer).ensure_control_visible(c)
			await _frames(2)
		up = up.get_parent()
	await _click_at(c.get_global_rect().get_center())
	return true


## Click the left mouse button at `pos` through the viewport's GUI path.
func _click_at(pos: Vector2) -> void:
	var mv := InputEventMouseMotion.new()
	mv.position = pos
	mv.global_position = pos
	get_viewport().push_input(mv, true)
	await _frames(1)
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		ev.position = pos
		ev.global_position = pos
		get_viewport().push_input(ev, true)
		await _frames(1)
	await _frames(4)


## Press and let go of key `code`; `echo` is a held key repeating.
func _key(code: Key, ctrl: bool = false, alt: bool = false, echo: bool = false, unicode: int = 0) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.ctrl_pressed = ctrl
		ev.alt_pressed = alt
		ev.pressed = down
		ev.echo = echo and down
		ev.unicode = unicode if down else 0
		get_viewport().push_input(ev)
		await _frames(1)
	await _frames(3)


## Type `text` key by key.
func _type(text: String) -> void:
	for i in text.length():
		var c := text.substr(i, 1)
		var code := KEY_SPACE if c == " " else OS.find_keycode_from_string(c.to_upper())
		await _key(code, false, false, false, c.unicode_at(0))


## Open the panel by a click on the start card's button; false when that does not open it.
func _open_builds() -> bool:
	await _click(_find(_start, "Builds"))
	return _panel() != null


## Open the panel and go to the Fighter with one click of ">"; false without a panel.
func _open_fighter() -> bool:
	if not await _open_builds():
		return false
	await _click(_find(_panel(), ">"))
	return true


# --- the file --------------------------------------------------------------------------

## The test's own write of a file (never through BuildsFile).
func _put(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


## The raw entries of the case's file.
func _entries() -> Array:
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(_file))
	return v["builds"] if v is Dictionary else []


## The names the file holds for hull `hull`.
func _saved(hull: String = "fighter") -> Array:
	var out: Array = []
	for e: Dictionary in _entries():
		if e["hull"] == hull:
			out.append(e["name"])
	return out


## The parts the file holds under `title` ({"gone": true} when it holds no such build).
func _parts_of(title: String) -> Dictionary:
	for e: Dictionary in _entries():
		if e["name"] == title:
			return e["parts"]
	return {"gone": true}


## A hand-written entry with today's prices and stats, made-up ones for a part that is gone.
func _hand(title: String, hull: String, parts: Dictionary) -> Dictionary:
	var prices := {}
	var stats := {}
	for pid: String in parts.values():
		prices[pid] = Parts.price_for(pid, hull) if Parts.ROWS.has(pid) else 100.0
		stats[pid] = (Parts.ROWS[pid]["stats"] as Dictionary).duplicate() if Parts.ROWS.has(pid) else {}
	return {"name": title, "hull": hull, "parts": parts, "order": parts.values(), "price": {"hull": float(Ships.HULLS[hull]["price"]), "parts": prices}, "stats": stats}


## The text of a version 1 file that holds `entries`.
func _file_of(entries: Array) -> String:
	return JSON.stringify({"v": 1, "builds": entries})


# --- the cases -------------------------------------------------------------------------

## s1, a guard: the switch off: no button, B does nothing, no file call.
func _case_s1() -> void:
	var mark := BuildsFile.io_log.size()
	await _screen("s1", false)
	_expect("s1", _find(_start, "Builds") == null, "there is a Builds button with the switch off")
	await _key(KEY_B)
	_expect("s1", _panel() == null, "B opened the panel with the switch off")
	_expect("s1", BuildsFile.io_log.size() == mark, "io_log gained %s" % str(BuildsFile.io_log.slice(mark)))


## s2, by mouse: two parts, Save, Back, and the saved name brings them back.
func _case_s2() -> void:
	await _screen("s2", true)
	if not await _open_fighter():
		_expect("s2", false, "no panel after a click on Builds")
		return
	var sheet := _panel().get_child(0) as ColorRect
	_expect("s2", sheet != null and sheet.color.a == 1.0, "the start card shines through the panel")
	await _click(_part("util1", "sensor_mast"))
	await _click(_part("engine", "interceptor_drive"))
	_expect("s2", _words(_panel()).contains("2 of 2 fitted"), "no '2 of 2 fitted'")
	var edit: Variant = _get_member("name_edit")
	_expect("s2", edit is LineEdit and (edit as LineEdit).text == "Fighter 1", "the name is not 'Fighter 1'")
	await _click(_find(_panel(), "Save"))
	_expect("s2", _parts_of("Fighter 1") == {"util1": "sensor_mast", "engine": "interceptor_drive"}, "the file holds %s" % str(_entries()))
	await _click(_find(_panel(), "Back"))
	_expect("s2", _panel() == null, "Back left the panel")
	await _open_fighter()
	_expect("s2", _picks().is_empty(), "a fresh panel holds %s" % str(_picks()))
	await _click(_name_button("Fighter 1"))
	_expect("s2", _picks() == {"util1": "sensor_mast", "engine": "interceptor_drive"}, "opening set %s" % str(_picks()))
	_expect("s2", _words(_panel()).contains("2 of 2 fitted"), "no '2 of 2 fitted' after opening")


## s3, by keys only.
func _case_s3() -> void:
	await _screen("s3", true)
	await _key(KEY_B)
	_expect("s3", _panel() != null, "B did not open the panel")
	if _panel() == null:
		return
	for code: Key in [KEY_RIGHT, KEY_S, KEY_D, KEY_S, KEY_D]:
		await _key(code)
	var want := {"util2": "sensor_mast", "engine": "interceptor_drive"}
	_expect("s3", _picks() == want, "the keys picked %s" % str(_picks()))
	await _key(KEY_D, false, false, true)
	_expect("s3", _picks() == want, "a held D moved on to %s" % str(_picks()))
	await _key(KEY_N)
	await _type("Raider")
	var edit: Variant = _get_member("name_edit")
	_expect("s3", edit is LineEdit and (edit as LineEdit).text == "Raider", "the name field holds '%s'" % ((edit as LineEdit).text if edit is LineEdit else "?"))
	_expect("s3", _picks() == want, "typing moved the picks to %s" % str(_picks()))
	await _key(KEY_ENTER, false, true)
	_expect("s3", _entries().is_empty(), "Alt+Enter saved")
	await _key(KEY_ENTER)
	_expect("s3", _parts_of("Raider") == want, "Enter saved %s" % str(_entries()))
	await _key(KEY_ESCAPE)
	_expect("s3", _panel() == null, "Esc did not go back")
	await _key(KEY_B)
	_expect("s3", _panel() != null and _picks().is_empty(), "a fresh panel holds %s" % str(_picks()))
	await _key(KEY_RIGHT)
	await _key(KEY_DOWN)
	_expect("s3", _picks() == want, "Down opened %s" % str(_picks()))
	edit = _get_member("name_edit")
	_expect("s3", edit is LineEdit and (edit as LineEdit).text == "Raider", "the name did not come back")


## s4: the same name again asks; Cancel leaves the bytes, Replace writes.
func _case_s4() -> void:
	await _screen("s4", true, true, false, _file_of([_hand("Fighter 1", "fighter", {"engine": "interceptor_drive"})]))
	var before := FileAccess.get_file_as_bytes(_file)
	if not await _open_fighter():
		_expect("s4", false, "no panel")
		return
	await _click(_name_button("Fighter 1"))
	await _click(_part("engine", "vector_drive"))
	await _click(_find(_panel(), "Save"))
	_expect("s4", _asking() and _words(_panel()).contains("Fighter 1 already exists"), "no ask to replace")
	await _click(_find(_get_member("ask_box"), "Cancel"))
	_expect("s4", not _asking() and FileAccess.get_file_as_bytes(_file) == before, "after Cancel the file changed")
	_expect("s4", _picks() == {"engine": "vector_drive"}, "after Cancel the picks are %s" % str(_picks()))
	await _click(_find(_panel(), "Save"))
	await _click(_find(_get_member("ask_box"), "Replace"))
	_expect("s4", _parts_of("Fighter 1") == {"engine": "vector_drive"}, "after Replace the file holds %s" % str(_entries()))


## s5: a ninth build gets the file's words; Remove asks first.
func _case_s5() -> void:
	var eight: Array = []
	for i in 8:
		eight.append(_hand("n%d" % (i + 1), "fighter", {"engine": "interceptor_drive"}))
	await _screen("s5", true, true, false, _file_of(eight))
	if not await _open_fighter():
		_expect("s5", false, "no panel")
		return
	await _click(_part("util1", "sensor_mast"))
	await _click(_find(_panel(), "Save"))
	_expect("s5", _words(_panel()).contains("A ship holds 8 saved builds at most"), "the file's words are not shown")
	_expect("s5", _saved().size() == 8 and _picks() == {"util1": "sensor_mast"}, "the ninth: %d builds, picks %s" % [_saved().size(), str(_picks())])
	await _click(_name_button("n1"))
	await _click(_find(_get_member("ask_box"), "Drop changes"))
	await _key(KEY_R, true)
	_expect("s5", _asking() and _words(_panel()).contains("Remove n1?"), "Ctrl+R did not ask")
	await _click(_find(_get_member("ask_box"), "Cancel"))
	_expect("s5", not _asking() and _saved().size() == 8, "after Cancel %d builds" % _saved().size())
	await _key(KEY_R, true)
	await _key(KEY_ENTER)
	_expect("s5", _saved() == ["n2", "n3", "n4", "n5", "n6", "n7", "n8"], "after Remove the file holds %s" % str(_saved()))
	_expect("s5", _name_button("n1") == null and _name_button("n2") != null, "the list was not read again")


## s6: "Since you saved it": the old price and the part that is gone, and the gone part is not set.
func _case_s6() -> void:
	var old := _hand("Old", "fighter", {"util1": "sensor_mast", "reactor": "no_such_part"})
	old["price"]["parts"]["sensor_mast"] = 999.0
	await _screen("s6", true, true, false, _file_of([old]))
	if not await _open_fighter():
		_expect("s6", false, "no panel")
		return
	await _click(_name_button("Old"))
	var words := _words(_panel())
	_expect("s6", words.contains("Since you saved it") and words.contains("999") and words.contains("Sensor mast"), "the old price is not named")
	_expect("s6", words.contains("no_such_part"), "the gone part is not named")
	_expect("s6", _picks() == {"util1": "sensor_mast"}, "opening set %s" % str(_picks()))


## s7: whole gain and loss lines, the longer shield wait as a loss, the price, and the lock line.
func _case_s7() -> void:
	await _screen("s7", true)
	if not await _open_fighter():
		_expect("s7", false, "no panel")
		return
	await _click(_part("engine", "interceptor_drive"))
	var words := _words(_panel())
	var lines := words.split("\n")
	_expect("s7", lines.has("Top speed +12%  -  better"), "no gain line: %s" % words)
	_expect("s7", lines.has("Turn rate -10%  -  worse"), "no loss line: %s" % words)
	var value := Fit.value({"hull": "fighter", "parts": {"engine": "interceptor_drive"}, "order": ["interceptor_drive"]})
	_expect("s7", lines.has("Ship and parts: %d" % int(value)), "no 'Ship and parts: %d'" % int(value))
	_expect("s7", lines.has("What changes against the stock ship"), "no heading over the changes")
	_expect("s7", not words.contains("Needs "), "a lock line on the Fighter")
	# Bulwark: the one stat whose rise is a loss is the wait before the shields refill.
	await _click(_part("shield", "bulwark_shield"))
	lines = _words(_panel()).split("\n")
	_expect("s7", lines.has("Shield refill delay +1 s  -  worse"), "the longer refill delay: %s" % str(lines))
	_expect("s7", lines.has("Shields +30%  -  better"), "the stronger shields: %s" % str(lines))
	await _click(_find(_panel(), ">"))
	await _click(_find(_get_member("ask_box"), "Drop changes"))
	_expect("s7", _words(_panel()).contains("Needs %s (the Admiral researches it)" % Tech.ship_unlock_label("lance")), "no lock line on the Lance")
	await _click(_find(_panel(), ">"))
	await _click(_find(_panel(), ">"))
	_expect("s7", _words(_panel()).contains("Needs the Corvette Facility (the Admiral builds it)"), "a facility is not 'built': %s" % _words(_panel()))


## s8: a third part is refused with the shop's words.
func _case_s8() -> void:
	await _screen("s8", true)
	if not await _open_fighter():
		_expect("s8", false, "no panel")
		return
	await _click(_part("util1", "sensor_mast"))
	await _click(_part("engine", "interceptor_drive"))
	await _click(_part("reactor", "deep_cells"))
	var words := _words(_panel())
	_expect("s8", words.contains("ship already has 2 parts"), "no refusal words")
	_expect("s8", words.contains("2 of 2 fitted") and not _picks().has("reactor"), "the picks are %s" % str(_picks()))


## s9, a guard: with the switch off a remembered Pause on Enter stays when it is loaded again.
func _case_s9() -> void:
	Game.variants["saved_builds"] = "off"
	KeyMap.reset_to_defaults()
	var path := DIR + "keys.cfg"
	KeyMap.set_keys("shared", "pause", ["Enter", ""])
	KeyMap.save(path)
	KeyMap.load_from(path)
	_expect("s9", KeyMap.effective_keys("shared", "pause") == ["Enter"], "Pause is %s" % str(KeyMap.effective_keys("shared", "pause")))
	KeyMap.reset_to_defaults()


## s10: unsaved picks are not lost without a question.
func _case_s10() -> void:
	await _screen("s10", true, true, false, _file_of([_hand("A", "fighter", {"engine": "interceptor_drive"}), _hand("B", "fighter", {"reactor": "deep_cells"})]))
	if not await _open_fighter():
		_expect("s10", false, "no panel")
		return
	await _click(_name_button("A"))
	_expect("s10", not _asking(), "opening with nothing picked asks")
	await _click(_part("util1", "sensor_mast"))
	var want := {"engine": "interceptor_drive", "util1": "sensor_mast"}
	await _click(_find(_panel(), ">"))
	_expect("s10", _asking() and _words(_panel()).contains("Unsaved picks"), "the arrow did not ask")
	await _click(_find(_get_member("ask_box"), "Keep editing"))
	_expect("s10", _picks() == want and _get_member("hull") == "fighter", "Keep editing gave %s on %s" % [str(_picks()), str(_get_member("hull"))])
	await _click(_name_button("B"))
	_expect("s10", _asking(), "another saved name did not ask")
	await _key(KEY_ESCAPE)
	_expect("s10", not _asking() and _picks() == want, "Esc (Keep editing) gave %s" % str(_picks()))
	await _click(_find(_panel(), "Back"))
	_expect("s10", _asking() and _panel() != null, "Back did not ask")
	await _click(_find(_get_member("ask_box"), "Keep editing"))
	var edit: Variant = _get_member("name_edit")
	if edit is LineEdit:
		(edit as LineEdit).text = "   "
	await _click(_find(_panel(), "Save"))
	_expect("s10", _words(_panel()).contains("A name is 1 to 24 characters") and _picks() == want and edit is LineEdit and (edit as LineEdit).text == "   ", "a refused save: picks %s" % str(_picks()))
	await _click(_name_button("B"))
	await _click(_find(_get_member("ask_box"), "Drop changes"))
	_expect("s10", _picks() == {"reactor": "deep_cells"}, "Drop changes opened %s" % str(_picks()))
	await _click(_part("util1", "sensor_mast"))
	await _click(_find(_panel(), ">"))
	await _click(_find(_get_member("ask_box"), "Drop changes"))
	_expect("s10", _get_member("hull") == "lance" and _picks().is_empty(), "Drop changes went to %s with %s" % [str(_get_member("hull")), str(_picks())])


## s11, by mouse: two numbered builds, and Remove takes the selected one, whatever the Name field says.
func _case_s11() -> void:
	await _screen("s11", true)
	if not await _open_fighter():
		_expect("s11", false, "no panel")
		return
	await _click(_part("util1", "sensor_mast"))
	await _click(_find(_panel(), "Save"))
	await _click(_find(_panel(), "New"))
	var edit: Variant = _get_member("name_edit")
	_expect("s11", edit is LineEdit and (edit as LineEdit).text == "Fighter 2" and _picks() == {"util1": "sensor_mast"}, "New: picks %s" % str(_picks()))
	await _click(_find(_panel(), "Save"))
	_expect("s11", _saved() == ["Fighter 1", "Fighter 2"], "the file holds %s" % str(_saved()))
	await _click(_name_button("Fighter 1"))
	edit = _get_member("name_edit")
	if edit is LineEdit:
		(edit as LineEdit).text = "Fighter 2"
	await _click(_find(_panel(), "Remove"))
	_expect("s11", _asking() and _words(_panel()).contains("Remove Fighter 1?"), "no ask to remove Fighter 1")
	await _click(_find(_get_member("ask_box"), "Remove"))
	_expect("s11", _saved() == ["Fighter 2"], "after Remove the file holds %s" % str(_saved()))
	await _click(_find(_panel(), ">"))
	_expect("s11", _asking(), "after Remove the picks, saved nowhere, are dropped unasked")


## s12, parts_wave and gun_parts on: every place lists only parts for sale and none twice; Nothing on the gun
## place leaves the stock gun.
func _case_s12() -> void:
	var plan: Script = load("res://scripts/data/builds_plan.gd")
	var has := false
	for m: Dictionary in plan.get_script_method_list():
		has = has or m["name"] == "choices"
	_expect("s12", has, "no BuildsPlan.choices")
	if has:
		var bad: Array = []
		var seen := 0
		for wave in [false, true]:
			for hull: String in Ships.HANGAR_LIST:
				for slot: Dictionary in Ships.HULLS[hull]["slots"]:
					var list: Array = plan.call("choices", hull, slot["id"], wave, wave)
					seen += list.size()
					for pid: String in list:
						if not Parts.for_sale_to(pid, wave, wave) or list.count(pid) != 1 or Parts.fit_blocker(pid, hull) != "":
							bad.append("%s/%s %s wave %s" % [hull, slot["id"], pid, str(wave)])
		_expect("s12", bad.is_empty() and seen > 0, "%d listed, wrong: %s" % [seen, str(bad)])
		var held: Array = plan.call("choices", "fighter", "util2", true, false, ["sensor_mast"])
		_expect("s12", not held.has("sensor_mast") and held.has("command_array"), "util2 with a mast held lists %s" % str(held))
	await _screen("s12", true, true, true)
	if not await _open_fighter():
		_expect("s12", false, "no panel")
		return
	var groups: Variant = _get_member("part_buttons")
	var listed: Array = []
	if groups is Dictionary:
		for sid: String in groups:
			for pid: String in groups[sid]:
				if pid != "" and not Parts.for_sale_to(pid, true, true):
					listed.append(pid)
	_expect("s12", groups is Dictionary and (groups as Dictionary).has("m1") and listed.is_empty(), "not for sale but listed: %s" % str(listed))
	await _click(_part("m1", "gun_needle"))
	_expect("s12", _picks() == {"m1": "gun_needle"} and _words(_panel()).contains("Needle"), "the gun pick: %s" % str(_picks()))
	await _click(_part("m1", ""))
	_expect("s12", _picks().is_empty(), "Nothing left %s" % str(_picks()))
	await _click(_part("util1", "sensor_mast"))
	_expect("s12", _part("util2", "sensor_mast") == null and _part("util2", "command_array") != null, "with a mast in the first utility place the second offers it")
	await _click(_find(_panel(), "Save"))
	var kept := _parts_of("Fighter 1")
	_expect("s12", not kept.has("m1") and Fit.apply({"hull": "fighter", "parts": kept, "order": []})["mounts"][0]["w"] == "fighter_cannon", "the saved parts are %s" % str(kept))


## s13: on the start card, 1 takes the Admiral's seat and 2 a pilot's; nothing while the seats are off or the
## switch is.
func _case_s13() -> void:
	await _screen("s13", true)
	await _key(KEY_1)
	await _key(KEY_2)
	_expect("s13", _chosen == ["admiral", "pilot"], "1 then 2 chose %s" % str(_chosen))
	var error := Game.variant_error
	Game.variant_error = "test"
	_start.call("_refresh_seats")
	_chosen = []
	await _key(KEY_1)
	await _key(KEY_2)
	_expect("s13", _chosen == [], "with the seats off chose %s" % str(_chosen))
	Game.variant_error = error
	await _screen("s13", false)
	_chosen = []
	await _key(KEY_1)
	await _key(KEY_2)
	_expect("s13", _chosen == [], "with the switch off chose %s" % str(_chosen))


## s14: the player's own "cancel" key takes neither a key of the screen nor a letter of a name, and Esc
## still cancels.
func _case_s14() -> void:
	await _screen("s14", true)
	KeyMap.set_keys("shared", "cancel", ["Enter", ""])
	if await _open_fighter():
		await _click(_part("util1", "sensor_mast"))
		await _key(KEY_N)
		await _type("Raider")
		await _key(KEY_ENTER)
		_expect("s14", _parts_of("Raider") == {"util1": "sensor_mast"}, "cancel on Enter: Enter saved %s" % str(_entries()))
		await _click(_part("engine", "interceptor_drive"))
		await _key(KEY_ENTER)
		await _key(KEY_ENTER)
		_expect("s14", _parts_of("Raider") == {"util1": "sensor_mast", "engine": "interceptor_drive"}, "cancel on Enter: the ask's yes gave %s" % str(_entries()))
		await _key(KEY_ESCAPE)
		_expect("s14", _panel() == null, "cancel on Enter: Esc did not go back")
	await _screen("s14b", true)
	KeyMap.set_keys("shared", "cancel", ["X", ""])
	if await _open_fighter():
		await _key(KEY_N)
		await _type("Xray")
		var edit: Variant = _get_member("name_edit")
		_expect("s14", edit is LineEdit and (edit as LineEdit).text == "Xray", "cancel on X: the name field holds '%s'" % ((edit as LineEdit).text if edit is LineEdit else "?"))
		await _key(KEY_ESCAPE)
		await _key(KEY_ESCAPE)
		_expect("s14", _panel() == null, "cancel on X: Esc did not go back")
	KeyMap.reset_to_defaults()


## Make the read right after the next rename of the case's file fail, as a scanner holding the file would.
func _fail_the_read_back() -> void:
	var file := _file
	BuildsFile.io_hook = func(op: String, path: String) -> void:
		if path == file and op == "rename":
			BuildsFile.io_fail = [["read", file]]
		elif path == file and op == "exists":
			BuildsFile.io_fail = []


## s15: "could not be checked" is a save, and a removal, that happened.
func _case_s15() -> void:
	await _screen("s15", true)
	if await _open_fighter():
		await _click(_part("util1", "sensor_mast"))
		_fail_the_read_back()
		await _click(_find(_panel(), "Save"))
		BuildsFile.io_hook = Callable()
		BuildsFile.io_fail = []
		_expect("s15", _words(_panel()).contains("Saved, but the file could not be checked"), "the save's words are not shown")
		var b := _name_button("Fighter 1")
		_expect("s15", b != null and b.button_pressed, "the saved build is not the open one")
		await _click(_find(_panel(), ">"))
		_expect("s15", not _asking() and _get_member("hull") == "lance", "the arrow asked about unsaved picks")
	await _screen("s15b", true, true, false, _file_of([_hand("Fighter 1", "fighter", {"util1": "sensor_mast"})]))
	if await _open_fighter():
		await _click(_name_button("Fighter 1"))
		await _click(_find(_panel(), "Remove"))
		_fail_the_read_back()
		await _click(_find(_get_member("ask_box"), "Remove"))
		BuildsFile.io_hook = Callable()
		BuildsFile.io_fail = []
		_expect("s15", _words(_panel()).contains("Removed, but the file could not be checked"), "the removal's words are not its own")
		_expect("s15", typeof(_get_member("selected")) == TYPE_NIL, "the removed build is still selected")
		_expect("s15", _saved().is_empty(), "the file holds %s" % str(_saved()))


## s16: builds of a ship that is not in the game are counted in one line on opening.
func _case_s16() -> void:
	var gone := {"name": "Old", "hull": "no_such_hull", "parts": {}, "order": [], "price": {"hull": 100.0, "parts": {}}, "stats": {}}
	await _screen("s16", true, true, false, _file_of([gone, _hand("Here", "fighter", {"util1": "sensor_mast"}), gone]))
	if not await _open_builds():
		_expect("s16", false, "no panel")
		return
	_expect("s16", _words(_panel()).split("\n").has("2 saved build(s) belong to a ship that is not in the game any more."), "no line: %s" % _words(_panel()))


## Is control `c` wholly inside the column that scrolls?
func _in_view(c: Control) -> bool:
	var up: Node = c.get_parent() if c != null else null
	while up != null and not (up is ScrollContainer):
		up = up.get_parent()
	return up != null and (up as ScrollContainer).get_global_rect().grow(1.0).encloses(c.get_global_rect())


## s17: on a panel too low for every place, W and S bring the marked place into view.
func _case_s17() -> void:
	await _screen("s17", true, true, true)
	if not await _open_fighter():
		_expect("s17", false, "no panel")
		return
	var p := _panel()
	p.anchor_bottom = 0.0
	p.size.y = 400.0   # the column no longer holds every place
	await _frames(6)
	await _key(KEY_W)   # up from the first place: the last one
	_expect("s17", _in_view(_part("armour", "")), "the last place is out of view")
	await _key(KEY_S)
	_expect("s17", _in_view(_part("m1", "")), "the first place is out of view")


## k1: the key list holds the "builds" table, no default key of it is a shared one, and the start card's button
## follows the switch when the team row is shown again.
func _case_k1() -> void:
	_expect("k1", not KeyMapData.MODES.is_empty() and String(KeyMapData.MODES[-1]) == "builds", "the last mode is %s" % str(KeyMapData.MODES[-1]))
	KeyMap.reset_to_defaults()
	var shared: Array = []
	for r: Dictionary in KeyMap.rows("shared"):
		shared.append_array(KeyMap.effective_keys("shared", String(r["id"])))
	var both: Array = []
	var rows: Array = KeyMap.rows("builds")
	for r: Dictionary in rows:
		for k: String in KeyMap.effective_keys("builds", String(r["id"])):
			if shared.has(k):
				both.append(k)
	_expect("k1", not rows.is_empty() and both.is_empty(), "%d rows, shared keys among them %s" % [rows.size(), str(both)])
	_expect("k1", rows.all(func(r: Dictionary) -> bool: return bool(r["fixed"]) and String(r["route"]) != ""), "a row is not fixed or has no mouse route")
	_expect("k1", KeyMap.effective_keys("builds", "remove") == ["Ctrl+R"] and KeyMap.effective_keys("builds", "save").has("Enter"), "remove %s, save %s" % [str(KeyMap.effective_keys("builds", "remove")), str(KeyMap.effective_keys("builds", "save"))])
	_expect("k1", not rows.is_empty() and KeyMap.mode_clashes("builds").is_empty(), "clashes %s" % str(KeyMap.mode_clashes("builds")))
	var notes: Array = KeyMapText.help_table("builds").map(func(t: Dictionary) -> String: return t["note"])
	_expect("k1", not notes.is_empty() and notes.all(func(n: String) -> bool: return n == "Off while saved builds are off"), "the Keys page's notes are %s" % str(notes))
	await _screen("k1", false)
	Game.variants["saved_builds"] = "on"
	_start.call("_show_team")
	await _frames(3)
	_expect("k1", _find(_start, "Builds") != null, "no button after the switch came on")
	Game.variants["saved_builds"] = "off"
	_start.call("_show_team")
	await _frames(3)
	_expect("k1", _find(_start, "Builds") == null, "the button stayed with the switch off")


# --- the hangar ------------------------------------------------------------------------

## The match's own hangar on its Ships tab, the human pilot docked with ship `hull`, parts `mods` and `credits`,
## and `builds` in the case's file.
func _hangar(tag: String, builds: Array, hull: String, credits: float, mods: Array = [], on: bool = true) -> Hangar:
	_drop()
	Game.variants["saved_builds"] = "on" if on else "off"
	Game.variants["parts_wave"] = "on"
	Game.variants["gun_parts"] = "off"
	_file = DIR + tag + ".json"
	_put(_file, _file_of(builds))
	var p := world.human
	p.hull_id = hull
	p.modules.assign(mods)
	p.credits = credits
	var hud := get_tree().root.find_child("Hud", true, false) as Hud
	hud._open_hangar()
	var h: Hangar = hud.hangar
	h.set("builds_path", _file)
	h.set("pin", [])
	h._set_tab("Ships")
	await _frames(10)
	return h


## The card of ship `hull` on the Ships tab.
func _card(h: Hangar, hull: String) -> CardButton:
	return h._cards["ship:" + hull]


## The "Saved builds" block of the Ships tab, null when there is none.
func _block(h: Hangar) -> Control:
	for c: Node in h._content.get_children():
		if c.has_meta("saved_builds") and not c.is_queued_for_deletion():
			return c
	return null


## The block's button of build `title` of ship `hull`, or null.
func _build_button(h: Hangar, hull: String, title: String) -> Button:
	return _find(_block(h), "%s: %s" % [Ships.HULLS[hull]["label"], title])


## The block's shown lines.
func _lines(h: Hangar) -> PackedStringArray:
	return _words(_block(h)).split("\n")


## The label that holds the pinned plan (the block's last one), or null.
func _plan_label(h: Hangar) -> Label:
	var block := _block(h)
	var found: Array[Node] = [] if block == null else block.find_children("*", "Label", true, false)
	return null if found.is_empty() else found[-1] as Label


## Does a line of `lines` begin with `start`?
func _begins(lines: Variant, start: String) -> bool:
	return Array(lines).any(func(l: String) -> bool: return l.begins_with(start))


## Two presses on `pos` as fast as they come, the second one marked as a double click.
func _double_click(pos: Vector2) -> void:
	for i in 2:
		for down in [true, false]:
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = down
			ev.double_click = down and i == 1
			ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
			ev.position = pos
			ev.global_position = pos
			get_viewport().push_input(ev, true)
			await _frames(1)
	await _frames(4)


## The hangar's pinned build, [] when there is none.
func _pinned(h: Hangar) -> Array:
	var v: Variant = h.get("pin")
	return v if v is Array else []


## Is nothing bought: still ship `hull` with no part and `credits`?
func _unbought(hull: String, credits: float) -> bool:
	var p := world.human
	return p.hull_id == hull and p.modules.is_empty() and p.credits == credits


## p1: a press on a listed build, on the block's margins, lines or gaps never buys a ship; one press pins, a second
## unpins, one pin in the whole tab; the cards do not move when the pin does.
func _case_p1() -> void:
	var h: Hangar = await _hangar("p1", [_hand("A", "fighter", {"util1": "sensor_mast", "engine": "interceptor_drive"}), _hand("B", "fighter", {"reactor": "deep_cells"})], "scout", 2000.0)
	var card := _card(h, "fighter")
	_expect("p1", h.can_shop() and not card.disabled, "the Fighter cannot be bought here, so a press proves nothing")
	var a := _build_button(h, "fighter", "A")
	var b := _build_button(h, "fighter", "B")
	_expect("p1", a != null and b != null and card.extra.get_child_count() == 0, "no block with a button per build, or something in the Fighter's card")
	if a == null or b == null:
		return
	h._card_scroll.scroll_vertical = 0
	await _frames(3)
	await _click(a)
	# Where the card stands with A (three lines) pinned: every later state is held against it.
	var at := card.global_position
	_expect("p1", _begins(_lines(h), "Interceptor drive: "), "no plan lines after a press on A: %s" % str(_lines(h)))
	var r := _block(h).get_global_rect()
	for pos: Vector2 in [r.position + Vector2(1, 1), Vector2(r.end.x - 2.0, r.position.y + 1.0), Vector2(r.position.x + 1.0, r.end.y - 2.0), r.end - Vector2(2, 2), Vector2(r.end.x - 2.0, r.get_center().y), Vector2((a.get_global_rect().end.x + b.get_global_rect().position.x) / 2.0, a.get_global_rect().get_center().y)]:
		await _click_at(pos)
		await _frames(2)
	await _click(_plan_label(h))
	_expect("p1", _unbought("scout", 2000.0) and _block(h).mouse_filter == Control.MOUSE_FILTER_STOP, "a press bought or went through: ship %s, %s credits" % [world.human.hull_id, str(world.human.credits)])
	await _click(a)
	_expect("p1", not _begins(_lines(h), "Interceptor drive: ") and _unbought("scout", 2000.0), "a second press did not unpin")
	await _click(a)
	await _click(b)
	_expect("p1", _begins(_lines(h), "Deep cells: ") and not _begins(_lines(h), "Interceptor drive: "), "two pins: %s" % str(_lines(h)))
	# A double click on A while the pin is on B: the pin goes to A and off again, and nothing shifts under the pointer.
	await _double_click(a.get_global_rect().get_center())
	_expect("p1", _unbought("scout", 2000.0) and card.global_position == at, "a double click: ship %s, the card moved %s" % [world.human.hull_id, str(card.global_position - at)])
	var moved := 0
	for i in 3:
		await _key(KEY_B, true)
		await _frames(4)
		moved += 0 if card.global_position == at else 1
	_expect("p1", moved == 0 and _unbought("scout", 2000.0), "Ctrl+B to A, B and none moved the cards %d times" % moved)


## p2: each line is judged alone: fitted, buy, short, locked; the ship line counts the trade-in as its card does.
func _case_p2() -> void:
	var full := _hand("Full", "fighter", {"util1": "sensor_mast", "engine": "interceptor_drive", "reactor": "deep_cells"})
	var builds := [full, _hand("L", "lance", {"engine": "interceptor_drive"}), _hand("Big", "bomber", {}), _hand("S", "scout", {})]
	# The drive (130) and the cells (110) can each be paid with 130, not both.
	var h: Hangar = await _hangar("p2", builds, "fighter", 130.0, ["sensor_mast"])
	await _click(_build_button(h, "fighter", "Full"))
	var lines := _lines(h)
	_expect("p2", lines.has("Fighter: Fitted") and lines.has("Sensor mast: Fitted"), "the fitted ship and part: %s" % str(lines))
	_expect("p2", lines.has("Interceptor drive: Buy for 130") and lines.has("Deep cells: Buy for 110"), "each line alone against 130: %s" % str(lines))
	h = await _hangar("p2b", builds, "scout", 100.0)
	await _click(_build_button(h, "fighter", "Full"))
	lines = _lines(h)
	_expect("p2", lines.has("Fighter: 50 short") and lines.has("Sensor mast: Buy for 100") and lines.has("Interceptor drive: 30 short"), "from a Scout with 100: %s" % str(lines))
	await _click(_build_button(h, "lance", "L"))
	lines = _lines(h)
	_expect("p2", lines.has("Lance Fighter: Locked: needs %s" % Tech.ship_unlock_label("lance")), "the locked ship: %s" % str(lines))
	# The Bomber (350) researched, with its facility: the Fighter (75) and its mast (40) trade in.
	var ts := world.teams[world.human.team]
	var had := ts.facilities.has("fighter")
	ts.facilities["fighter"] = true
	ts.done["fusionBombs"] = true
	h = await _hangar("p2c", builds, "fighter", 200.0, ["sensor_mast"])
	await _click(_build_button(h, "bomber", "Big"))
	lines = _lines(h)
	_expect("p2", lines.has("Bomber: 35 short") and _card(h, "bomber").foot.text.contains("35 short"), "the trade-in: %s, the card says %s" % [str(lines), _card(h, "bomber").foot.text])
	ts.done.erase("fusionBombs")
	if not had:
		ts.facilities.erase("fighter")
	# The money words are the card's: the trade-in of a Bomber (175) is more than a Fighter (150) costs.
	h = await _hangar("p2d", builds, "bomber", 100.0)
	await _click(_build_button(h, "fighter", "Full"))
	lines = _lines(h)
	_expect("p2", lines.has("Fighter: you get 25 back") and _card(h, "fighter").foot.text.contains("you get 25 back"), "the money back: %s, the card says %s" % [str(lines), _card(h, "fighter").foot.text])
	h = await _hangar("p2e", builds, "", 100.0)
	await _click(_build_button(h, "scout", "S"))
	_expect("p2", _lines(h).has("Scout: Free") and _card(h, "scout").foot.text == "Free", "a free ship: %s" % str(_lines(h)))


## p3: the lines follow the credits at the next refresh, with the tab left open.
func _case_p3() -> void:
	var h: Hangar = await _hangar("p3",[_hand("A", "fighter", {"engine": "interceptor_drive"})], "scout", 100.0)
	await _click(_build_button(h, "fighter", "A"))
	var lines := _lines(h)
	_expect("p3", lines.has("Interceptor drive: 30 short"), "with 100 credits: %s" % str(lines))
	world.human.credits = 500.0
	await _frames(30)
	lines = _lines(h)
	_expect("p3", lines.has("Interceptor drive: Buy for 130") and lines.has("Fighter: Buy for 150"), "with 500 credits: %s" % str(lines))


## p4: "Owned" only where the game has kept parts and the switch is on. The hangar's part of the case asks what this
## game can hold; the stand-in record asks BuildsPlan.owned with the store's shape on any game.
func _case_p4() -> void:
	var p := world.human
	var has_kept: bool = p.get("kept") is Dictionary
	Game.variants["kept_parts"] = "on"
	if has_kept:
		p.set("kept", Keeper.new().kept)
	var h: Hangar = await _hangar("p4",[_hand("A", "fighter", {"engine": "interceptor_drive"})], "scout", 1000.0)
	await _click(_build_button(h, "fighter", "A"))
	var lines := _lines(h)
	_expect("p4", lines.has("Interceptor drive: Owned" if has_kept else "Interceptor drive: Buy for 130"), "switch on, kept parts %s: %s" % [str(has_kept), str(lines)])
	Game.variants["kept_parts"] = "off"
	await _frames(30)
	lines = _lines(h)
	_expect("p4", lines.has("Interceptor drive: Buy for 130"), "switch off: %s" % str(lines))
	var plan: Script = load("res://scripts/data/builds_plan.gd")
	var has := false
	for m: Dictionary in plan.get_script_method_list():
		has = has or m["name"] == "owned"
	_expect("p4", has, "no BuildsPlan.owned")
	if has:
		var keeper := Keeper.new()
		var on := true
		for word: String in ["on", "on_full"]:
			Game.variants["kept_parts"] = word
			on = on and plan.call("owned", keeper, "fighter", "interceptor_drive") and not plan.call("owned", keeper, "fighter", "deep_cells") and not plan.call("owned", keeper, "logistics", "interceptor_drive")
		_expect("p4", on, "the store is not read as size -> owned")
		Game.variants["kept_parts"] = "off"
		_expect("p4", not plan.call("owned", keeper, "fighter", "interceptor_drive"), "owned with the switch off")
	if has_kept:
		p.set("kept", {})
	Game.variants.erase("kept_parts")


## p5: Ctrl+B walks the saved builds on the Ships tab (and is used up there); elsewhere the pin does not move.
func _case_p5() -> void:
	var h: Hangar = await _hangar("p5",[_hand("A", "fighter", {"engine": "interceptor_drive"}), _hand("B", "battlecruiser", {"reactor": "deep_cells"})], "scout", 1000.0)
	await _key(KEY_B, true)
	await _frames(8)
	_expect("p5", h.visible and _pinned(h) == ["fighter", 0], "Ctrl+B: pin %s, hangar shown %s" % [str(_pinned(h)), str(h.visible)])
	await _key(KEY_B, true, false, true)
	_expect("p5", h.visible and _pinned(h) == ["fighter", 0], "a held Ctrl+B: pin %s, hangar shown %s" % [str(_pinned(h)), str(h.visible)])
	await _key(KEY_B, true)
	await _frames(8)
	var b := _build_button(h, "battlecruiser", "B")
	_expect("p5", h.visible and _pinned(h) == ["battlecruiser", 0] and b != null and _in_view(b), "the second Ctrl+B: pin %s, its button in view %s" % [str(_pinned(h)), str(b != null and _in_view(b))])
	await _key(KEY_B, true)
	_expect("p5", h.visible and _pinned(h) == [] and not _begins(_lines(h), "Deep cells: "), "after the last: pin %s" % str(_pinned(h)))
	_expect("p5", _unbought("scout", 1000.0), "Ctrl+B bought something")
	await _key(KEY_B, true)
	h._set_tab("Parts")
	await _frames(5)
	await _key(KEY_B, true)
	_expect("p5", _pinned(h) == ["fighter", 0], "on the Parts tab the pin is %s" % str(_pinned(h)))
	h._set_tab("Ships")
	h.visible = false
	await _key(KEY_B, true)
	_expect("p5", _pinned(h) == ["fighter", 0], "with the hangar shut the pin is %s" % str(_pinned(h)))
	# With the note box open the keys are its own.
	h.visible = true
	var hud := get_tree().root.find_child("Hud", true, false) as Hud
	hud._open_note()
	await _frames(4)
	await _key(KEY_B, true)
	_expect("p5", hud._note_is_open() and _pinned(h) == ["fighter", 0], "with the note box open the pin is %s" % str(_pinned(h)))
	hud.note_box.cancel()
	await _frames(4)


## p6, a guard: the switch off: no block, nothing in the cards, no file call, and Ctrl+B is the hangar key as before.
func _case_p6() -> void:
	var mark := BuildsFile.io_log.size()
	var h: Hangar = await _hangar("p6", [_hand("A", "fighter", {"engine": "interceptor_drive"})], "scout", 1000.0, [], false)
	_expect("p6", _block(h) == null and _card(h, "fighter").extra.get_child_count() == 0, "a block, or something under the Fighter card, with the switch off")
	_expect("p6", BuildsFile.io_log.size() == mark, "io_log gained %s" % str(BuildsFile.io_log.slice(mark)))
	await _key(KEY_B, true)
	_expect("p6", _pinned(h) == [] and not h.visible, "Ctrl+B was taken with the switch off: pin %s, hangar shown %s" % [str(_pinned(h)), str(h.visible)])


## Eight builds, two parts each, for each of the Fighter, the Lance Fighter and the Battlecruiser.
func _twenty_four() -> Array:
	var out: Array = []
	for hull: String in ["fighter", "lance", "battlecruiser"]:
		for i in 8:
			out.append(_hand("Long named build no. %d x" % (i + 1), hull, {"engine": "interceptor_drive", "util1": "sensor_mast"} if i > 0 else {}))
	return out


## p7: no build, no block. With 24 builds one block stands above the classes, as wide as the list, its names wrapped
## inside it; walking the pin through all of them moves no card, keeps the lines clear of the foot's fade, never greyed.
func _case_p7() -> void:
	var h: Hangar = await _hangar("p7", [], "", 100.0)
	_expect("p7", _block(h) == null and _card(h, "fighter").extra.get_child_count() == 0, "a block with no build saved")
	h = await _hangar("p7b", _twenty_four(), "", 100.0)
	var buttons: Array[Button] = []
	for hull: String in ["fighter", "lance", "battlecruiser"]:
		for i in 8:
			var found := _build_button(h, hull, "Long named build no. %d x" % (i + 1))
			if found != null:
				buttons.append(found)
	_expect("p7", buttons.size() == 24, "%d of 24 names in the block" % buttons.size())
	if buttons.size() != 24:
		return
	var block := _block(h)
	var r := block.get_global_rect()
	_expect("p7", r.end.y <= _card(h, "scout").global_position.y and block.size.x >= h._content.size.x - 1.0, "the block %s is not above the cards, as wide as the list (%d)" % [str(r), int(h._content.size.x)])
	var bad := 0
	for i in buttons.size():
		var one := buttons[i].get_global_rect()
		if not r.encloses(one):
			bad += 1
		for j in i:
			if one.intersects(buttons[j].get_global_rect()):
				bad += 1
	_expect("p7", bad == 0, "%d names stick out or overlap" % bad)
	await _key(KEY_B, true)
	await _frames(4)
	var at := _card(h, "scout").global_position
	var moved := 0
	var unclear := 0
	var faint := 0
	for n in 25:
		await _key(KEY_B, true)
		await _frames(4)
		var plan := _plan_label(h)
		var view := h._card_scroll.get_global_rect()
		moved += 0 if _card(h, "scout").global_position == at else 1
		if not _pinned(h).is_empty():
			var key := _pinned(h)
			var b := _build_button(h, key[0], "Long named build no. %d x" % (int(key[1]) + 1))
			unclear += 0 if _in_view(b) and plan.get_global_rect().end.y <= view.end.y - 19.0 else 1
		var up: Node = plan
		while up is CanvasItem and up != h:
			faint += 0 if (up as CanvasItem).modulate.a * (up as CanvasItem).self_modulate.a == 1.0 else 1
			up = up.get_parent()
	_expect("p7", moved == 0, "the cards moved after %d of 25 presses (block %d high, list %d)" % [moved, int(r.size.y), int(h._card_scroll.size.y)])
	_expect("p7", unclear == 0 and faint == 0, "lines or name hidden after %d presses, greyed %d times" % [unclear, faint])


## p8: the shop's reason on a locked and on an owned part, in flight and while waiting to respawn, and one file read.
func _case_p8() -> void:
	var p := world.human
	var drive := [_hand("A", "fighter", {"engine": "interceptor_drive", "util1": "sensor_mast"})]
	var h: Hangar = await _hangar("p8", drive, "fighter", 1000.0, ["vector_drive"])
	await _click(_build_button(h, "fighter", "A"))
	_expect("p8", _begins(_lines(h), "Interceptor drive: Locked: Only one engine part fits"), "the shop's reason: %s" % str(_lines(h)))
	# Owned, with the reason: a pilot record with the store of the kept parts (the game's own where it has one).
	var made: GDScript = load("res://scripts/team/pilot_profile.gd")
	if not (p.get("kept") is Dictionary):
		made = GDScript.new()
		made.source_code = "extends PilotProfile\nvar kept := {}\n"
		made.reload()
	var keeper: PilotProfile = made.new("Keeper", p.team, 0, true)
	keeper.set("kept", Keeper.new().kept)
	keeper.hull_id = "fighter"
	Game.variants["kept_parts"] = "on"
	var said: PackedStringArray = load("res://scripts/data/builds_plan.gd").call("plan_lines", keeper, world.teams[p.team], {"hull": "fighter", "parts": {"engine": "interceptor_drive"}, "order": ["interceptor_drive"]}, ["fighter", ["vector_drive"]])
	_expect("p8", _begins(said, "Interceptor drive: Owned, Only one engine part fits"), "owned with a reason: %s" % str(said))
	Game.variants.erase("kept_parts")
	# In flight the flying ship's parts count, not the next launch's.
	h = await _hangar("p8f", drive, "fighter", 100.0, ["sensor_mast"])
	var ship := world.launch(p)
	var none: Array[String] = []
	p.modules = none
	var hud := get_tree().root.find_child("Hud", true, false) as Hud
	hud._open_hangar()
	h._set_tab("Ships")
	await _frames(10)
	await _click(_build_button(h, "fighter", "A"))
	_expect("p8", ship != null and h.mode() == "flying" and _lines(h).has("Sensor mast: Fitted"), "in flight (%s): %s" % [h.mode(), str(_lines(h))])
	p.state = "docked"
	p.ship = null
	h = await _hangar("p8d", drive, "scout", 100.0)
	p.state = "dead"
	await _click(_build_button(h, "fighter", "A"))
	p.credits = 500.0
	await _frames(30)
	_expect("p8", h.mode() == "dead" and _lines(h).has("Fighter: Buy for 150"), "waiting to respawn (%s): %s" % [h.mode(), str(_lines(h))])
	p.state = "docked"
	# The file is read once as the tab is built, not at the refreshes.
	h = await _hangar("p8r", drive, "scout", 100.0)
	await _click(_build_button(h, "fighter", "A"))
	var mark := BuildsFile.io_log.size()
	BuildsFile.load_file(_file)
	var one := BuildsFile.io_log.size() - mark
	mark = BuildsFile.io_log.size()
	h._set_tab("Ships")
	for i in 10:
		h._refresh()
	await _frames(30)
	_expect("p8", one > 0 and BuildsFile.io_log.size() - mark == one, "a build of the tab and ten refreshes made %d file calls, one read makes %d" % [BuildsFile.io_log.size() - mark, one])


# --- the pictures ----------------------------------------------------------------------

## Save pictures of the panel to `folder` at 1280x720 and 1920x1080 (a window is needed).
func _shots(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var eight: Array = []
	for i in 8:
		eight.append(_hand("Long named build no. %d x" % (i + 1), "fighter", {"engine": "interceptor_drive", "util1": "sensor_mast"}))
	eight[0]["price"]["parts"]["sensor_mast"] = 999.0
	eight[0]["parts"]["reactor"] = "no_such_part"
	eight[0]["price"]["parts"]["no_such_part"] = 100.0
	eight[0]["stats"]["no_such_part"] = {}
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		get_window().size = size
		await _screen("shots", true, true, true, _file_of(eight))
		if not await _open_fighter():
			print("builds_screen_check: no pictures, no panel")
			return
		await _click(_name_button(String(eight[0]["name"])))
		await _snap(folder, "panel_%d" % size.x)
		await _click(_find(_panel(), "Save"))
		await _snap(folder, "replace_%d" % size.x)
		# The hangar's "Saved builds" block with eight builds for each of three ships and one pinned.
		var h: Hangar = await _hangar("shotsh", _twenty_four(), "scout", 100.0)
		await _click(_build_button(h, "fighter", "Long named build no. 2 x"))
		h._card_scroll.scroll_vertical = 0
		await _snap(folder, "hangar_%d" % size.x)
		h.visible = false


## Save the window as <folder>/<title>.png.
func _snap(folder: String, title: String) -> void:
	await _frames(20)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(folder.path_join(title + ".png"))
	print("builds_screen_check: picture %s" % folder.path_join(title + ".png"))
