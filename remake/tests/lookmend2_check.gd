extends Node
## WHAT THIS IS: the check of the second round of small repairs of how the screens look (LOOKMEND2, the part that needs
## no new words): squadron tags that say their whole name (p1), key hints that name keys which do what the hint says (p2),
## a research card that is in sight when the Research tab opens (p3), a "there is more below" cue on scroll areas (p4),
## the pause menu's questions (p5), the lead bar with no data (p6), the words of a disabled main button (p7), the death
## message's lines (p8), the hint of an armed tool (p9), the alert header (p10), the class cards' levels (p11) and the
## letters of the death card's Attackers page (p12).
## HOW IT WORKS: it waits for the HUD, runs each case on its own state and reads numbers from the screen's controls. It
## changes only what a case needs and puts it back. It writes no user file (the key changes it makes are never saved).
## HOW TO RUN IT: godot --headless --path remake --fixed-fps 60 -- --auto --role=admiral --bot=tour --force-hud --seed=7
##   --test=lookmend2_check (and again with --role=pilot and no --bot for the pilot's cases). Extra words after "--":
##   --win=WxH the window, --shots=<dir> save pictures (windowed only), --cache-under=<dir> print whether the game's cache
##   folder lies under that folder.
## OUTPUT: "lookmend2_check: FAIL <case> <what>", "lookmend2_check INFO <case>: ..." with the numbers read, and last
## "lookmend2_check: N checks, K failures".
## WHO USES IT: main.gd loads it for --test=lookmend2_check.

## The real-time guard (milliseconds).
const TIMEOUT_MS := 420000
## The wide window some cases are run at too.
const WIDE := Vector2i(1720, 720)
## The docked Admiral's key line for each home layout (the B layout's Base page adds the hangar).
const LINES := {
	"A": "Tab Admiral board · B hangar · Space center camera (hold to follow) · H help · P pause · F9 note",
	"B": "Tab Admiral board · C camera · Space center camera (hold to follow) · F12 help · P pause · F9 note",
	"C": "Tab Admiral board · B hangar · C camera · Space center camera (hold to follow) · H help · P pause · F9 note",
}
## The flying Admiral's key line, with the command view or without it, in every layout.
const FREE_LINE := "Tab Admiral board · B hangar · C camera · Space center camera (hold to follow) · H help · P pause · F9 note"
## The hulls of the long-name case, one class tag each: the first seven make 19 tags, all ten make 22.
const LONG_HULLS := ["battlecruiser", "bomber_light", "bomber_heavy", "fighter", "lance", "bomber", "logistics", "support", "flak", "ion"]

## The running match (set by setup()).
var world: World
## The HUD (found once it exists).
var hud: Hud
## The Admiral's command view (null for a pilot).
var view: CommandView
## Our team.
var team := 0
## How many checks ran and how many failed.
var checks := 0
var fails := 0
## The window the check runs at, and the folder for pictures ("" for none).
var win := Vector2i(1280, 720)
var shots := ""
## When the check started (real milliseconds).
var _t0 := 0
## The next seat number for a ship the check makes.
var _next_slot := 40


## main.gd calls this once, right after the World is built.
func setup(w: World) -> void:
	world = w
	process_mode = Node.PROCESS_MODE_ALWAYS
	world.minion_director.next_wave = INF
	_t0 = Time.get_ticks_msec()
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--win="):
			var p := a.substr(6).split("x")
			win = Vector2i(int(p[0]), int(p[1]))
		elif a.begins_with("--shots="):
			shots = a.substr(8)
		elif a.begins_with("--cache-under="):
			var under := a.substr(14).replace("\\", "/").to_lower()
			print("lookmend2_check CACHE under the work folder: %s" % ("yes" if OS.get_cache_dir().replace("\\", "/").to_lower().begins_with(under) else "no"))
	_run()


## A real-time guard.
func _process(_dt: float) -> void:
	if world != null and Time.get_ticks_msec() - _t0 > TIMEOUT_MS:
		print("lookmend2_check: FAIL timeout")
		get_tree().quit()


## Count one check; print a FAIL line with `what` (it starts with the case's id) when `ok` is false.
func _expect(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		print("lookmend2_check: FAIL " + what)


## Print the numbers a case read.
func _info(what: String) -> void:
	print("lookmend2_check INFO " + what)


## Wait `n` drawn frames.
func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## Save the screen as `shot` when the run was asked for pictures.
func _shot(shot: String) -> void:
	if shots == "":
		return
	await _frames(4)
	await RenderingServer.frame_post_draw
	var size := get_tree().root.size
	get_viewport().get_texture().get_image().save_png("%s/%s_%dx%d.png" % [shots, shot, size.x, size.y])


## Wait for the HUD, run the cases of our seat, print the total and quit.
func _run() -> void:
	var pilot := world.human_role == "pilot"
	for i in 1800:
		hud = get_tree().root.find_child("Hud", true, false) as Hud
		if hud != null and (hud.command_view != null if not pilot else (world.human != null and world.human.ship != null)):
			break
		await get_tree().process_frame
	if hud == null or world.human == null:
		print("lookmend2_check: FAIL no HUD (run with --role=admiral or --role=pilot, and --force-hud)")
		get_tree().quit()
		return
	team = world.human_team
	get_tree().root.size = win
	# A windowless run's mouse sits in the screen corner, where the camera's edge pan would act: put it in the middle.
	Input.use_accumulated_input = false
	var park := InputEventMouseMotion.new()
	park.position = get_viewport().get_final_transform() * (get_viewport().get_visible_rect().size * 0.5)
	park.global_position = park.position
	Input.parse_input_event(park)
	await _frames(6)
	_start_hint()
	KeyMap.reset_to_defaults()
	if pilot:
		await _pilot_cases()
	else:
		view = hud.command_view
		var rounds := 0
		while FleetFill.apply(world) > 0 and rounds < 6:
			rounds += 1
		for i in 1200:
			if view.is_showing() and view.prod != null and view.prod.visible:
				break
			await get_tree().process_frame
		view.refresh()
		await _frames(6)
		await _case_lead_bar()
		await _case_tags()
		await _case_admiral_keys()
		await _case_right_click()
		_case_alerts()
		await _case_research()
		await _case_scrolls()
		await _case_pause_questions()
		# Last, as it adds squadrons to the fleet.
		await _case_long_names()
	print("lookmend2_check: %d checks, %d failures" % [checks, fails])
	get_tree().quit()


## Every shown label under `node` whose text holds `part`.
func _labels(node: Node, part: String) -> Array[Label]:
	var out: Array[Label] = []
	for n: Node in node.find_children("*", "Label", true, false):
		if (n as Label).text.contains(part) and (n as Label).is_visible_in_tree():
			out.append(n as Label)
	return out


## p2: the Admiral's first hint names a help key that opens the help (read before the check touches the key list).
func _start_hint() -> void:
	if world.human_role != "admiral":
		return
	var found := _labels(hud.toast_box, "explains everything")
	var want := "F12 explains" if KeyMap.preset_choice("home_layout") == "B" else "H explains"
	_info("p2 start hint: %s" % [found[0].text if not found.is_empty() else "(gone)"])
	_expect(not found.is_empty() and found[0].text.contains(want), "p2 the start hint says '%s...' for this layout" % want)


# --- p2: the key hints ------------------------------------------------------------------------------

## Close whatever a key opened and give the game back.
func _calm() -> void:
	if hud._note_is_open():
		hud.note_box.cancel()
	hud.overlay.disarm()
	if hud.pause_menu != null and hud.pause_menu.active:
		hud.pause_menu.resume()
	if hud.panels.command_paused:
		hud.panels.toggle_command_pause()
	hud.panels.close_others(null)


## Send key text `key` through the HUD's key router, pressed or let go. False when the text is no key.
func _send(key: String, down: bool = true) -> bool:
	var ev := KeyCodes.make_event(key) as InputEventKey
	if ev == null:
		return false
	ev.pressed = down
	hud.router.handle(ev)
	return true


## What the screen shows of the things a hint can name.
func _marks() -> Dictionary:
	return {"board": hud.board != null and hud.board.visible, "view": world.view_open, "hangar": hud.hangar != null and hud.hangar.visible,
		"help": hud.help != null and hud.help.visible, "free": world.camera.free, "paused": get_tree().paused, "note": hud._note_is_open(),
		"scores": hud.scoreboard != null and hud.scoreboard.visible, "tool": hud.overlay.tool}


## Does the key a hint names do what the hint says ("" for yes, else what happened instead)? `words` are the hint's words.
## The flight keys (dock, repair kit, wing orders, center camera) are read by the ship and the camera, not the key router:
## for them the key must be the action's.
func _key_does(key: String, words: String) -> String:
	var before := _marks()
	var action: String = {"dock/launch": "dock", "repair kit": "use_kit", "wing orders (hold)": "wheel", "center camera (hold to follow)": "center_on_ship"}.get(words, "")
	var ev := KeyCodes.make_event(key) as InputEventKey
	if ev == null:
		return "no such key"
	ev.pressed = true
	if action != "" and not ev.is_action(action):
		return "not the %s key" % action
	if action == "wheel" or action == "dock" or action == "use_kit":
		return ""
	hud.router.handle(ev)
	var after := _marks()
	var ok := false
	match words:
		"Admiral board":
			ok = after["board"] != before["board"] or after["view"] != before["view"]
		"hangar":
			ok = after["hangar"]
		"camera":
			ok = after["free"] != before["free"]
			world.camera.free = before["free"]
		"help":
			ok = after["help"]
		"pause":
			ok = after["paused"] != before["paused"]
		"note":
			ok = after["note"]
		"scores":
			ok = after["scores"]
			_send(key, false)
		"center camera (hold to follow)":
			ok = after == before
	world.view_open = before["view"]
	_calm()
	return "" if ok else "did %s" % str(after)


## The key of hint piece `piece` does what the piece says; `where` names the state for a FAIL line.
func _piece_key(where: String, piece: String) -> void:
	var w := piece.split(" ", false)
	var key := w[1] if w[0] == "hold" else w[0]
	var words := w[2] if w[0] == "hold" else piece.substr(w[0].length() + 1)
	var got := _key_does(key, words)
	_expect(got == "", "p2 %s: '%s' (%s)" % [where, piece, got])


## Put the Admiral in state `st`: "build", "orders", "base" (docked, on that card page), "flying", "view" (flying with the
## command view), "dead" (docked and waiting to respawn, on the Build page) or "deadbase" (the same on the Base page).
func _state(st: String) -> void:
	_calm()
	var ts: TeamState = world.teams[team]
	var h := world.human
	ts.admiral_docked = not (st == "flying" or st == "view")
	world.board_open = false
	world.view_open = st == "view"
	h.state = "dead" if st.begins_with("dead") else "docked"
	h.respawn_t = 500.0 if st.begins_with("dead") else 0.0
	view.overlay.clear_selection()
	if st == "orders":
		var one: Array[int] = [RtsSelect.our_squads(world, team)[0].id]
		view.overlay.set_selection(one, false)
	view.card.refresh()
	view.card.page = "base" if st == "base" or st == "deadbase" else ("orders" if st == "orders" else "build")
	view.card._open = ""
	view.card.relayout()
	view.card.refresh()
	hud._refresh()


## What the tooltips of the bar's three keyed buttons should read, for layout `preset` with card page `page` in reach.
func _seat_tips(where: String, preset: String, page: String) -> void:
	var hangar_free := not (preset == "B" and page != "base")
	var camera_free := preset != "A"
	var help_key := "F12" if preset == "B" else "H"
	var want := {"hangar": "Open the hangar" + (" (B)" if hangar_free else ""), "view": "Camera: free or follow your ship" + (" (C)" if camera_free else ""), "help": "Help (%s)" % help_key}
	for id: String in want:
		var tip: String = (hud.seat_bar.buttons[id] as Button).tooltip_text
		_expect(tip == want[id], "p2 %s: the %s button's tooltip is '%s' (now '%s')" % [where, id, want[id], tip])


## The key line as words: a key and its word may be joined by a space that does not break.
func _key_text() -> String:
	return hud.slots._keys.text.replace("\u00a0", " ")


## p2: the key line breaks between pieces or words, never between a key and its word.
func _keys_together(where: String) -> void:
	var lines := _lines_of(hud.slots._keys)
	var apart: Array[String] = []
	for piece: String in _key_text().split(" · "):
		var w := piece.split(" ", false)
		var pairs: Array[String] = ["%s %s" % [w[0], w[1]]]
		if w[0] == "hold":
			pairs.append("%s %s" % [w[1], w[2]])
		for pair: String in pairs:
			if not lines.any(func(s: String) -> bool: return s.replace("\u00a0", " ").contains(pair)):
				apart.append(pair)
	_expect(apart.is_empty(), "p2 %s: no line break between a key and its word (%s apart in %s)" % [where, str(apart), str(lines)])


## p2: after a rebind of the flying Hangar row to a key that selects squadrons or jumps to an alert, no hint names it where
## the game gives that key to the selection, and it is still named where it opens the hangar (flying without the view).
func _case_rebound_keys() -> void:
	var h := world.human
	for preset: String in ["B", "C"]:
		for key: String in ["I", "U", "J"]:
			KeyMap.reset_to_defaults()
			KeyMap.set_preset("home_layout", preset)
			var moved := KeyMap.set_keys("flying", "hangar", [key, ""])
			for st: String in ["build", "view", "dead", "flying"]:
				_state(st)
				var line := _key_text()
				var where := "%s %s, flying Hangar on %s" % [preset, st, key]
				if st == "flying":
					_expect(moved and line.contains("· %s hangar ·" % key), "p2 %s: the key opens the hangar here and the line names it (changed %s, %s)" % [where, moved, line])
					continue
				_expect(moved and not line.contains("%s hangar" % key), "p2 %s: the game gives that key to the selection, so the line does not name it (changed %s, %s)" % [where, moved, line])
				if st == "build":
					var tip: String = (hud.seat_bar.buttons["hangar"] as Button).tooltip_text
					_expect(not tip.contains("(%s)" % key), "p2 %s: nor does the hangar button's tooltip ('%s')" % [where, tip])
				if st == "dead":
					hud.banner.refresh()
					hud.death_card._update()
					var sub: String = hud.banner._sub.text
					var shop: String = hud.death_card._shop.text
					_expect(not sub.contains("press %s to shop" % key) and not shop.contains("· %s" % key), "p2 %s: nor do the death message and card ('%s', '%s')" % [where, sub, shop])
	KeyMap.reset_to_defaults()
	h.respawn_t = 0.0


## p2: the key the line names for centering the camera, held down, brings a camera that is far away to our place.
func _centres(where: String) -> void:
	var cam := world.camera
	var ship := world.human.ship
	var goal: Vector2 = ship.global_position if ship != null and is_instance_valid(ship) and ship.alive else world.mothership(team).global_position
	var far: Vector2 = world.mothership(1 - team).global_position
	var key := ""
	for piece: String in _key_text().split(" · "):
		if piece.ends_with("center camera (hold to follow)"):
			key = piece.split(" ", false)[0]
	var was := cam.free
	cam.free = true
	cam._free_pos = far
	cam.global_position = far
	var ev := KeyCodes.make_event(key) as InputEventKey
	if ev != null:
		ev.pressed = true
		Input.parse_input_event(ev)
	await _frames(90)
	var left := cam.global_position.distance_to(goal)
	if ev != null:
		var up := ev.duplicate() as InputEventKey
		up.pressed = false
		Input.parse_input_event(up)
	_expect(ev != null and left < far.distance_to(goal) * 0.25, "p2 %s: '%s' held centres the camera (%.0f left of %.0f)" % [where, key, left, far.distance_to(goal)])
	cam.free = was
	await _frames(2)


## The command card's cells that print a key.
func _cells_with_keys() -> Array[String]:
	var out: Array[String] = []
	for i in view.card._grid.size():
		if view.card._grid[i].visible and str(view.card._grid[i].data.get("key", "")) != "":
			out.append(view.card._grid_ids[i])
	for i in view.card._extra.size():
		if view.card._extra[i].visible and view.card._extra_ids[i] != "" and str(view.card._extra[i].data.get("key", "")) != "":
			out.append(view.card._extra_ids[i])
	return out


## Turn the card to page `page` without changing the state.
func _card_page(page: String) -> void:
	view.card.page = page
	view.card.relayout()
	view.card.refresh()


## p2: the Admiral's key line, tooltips, card cells, death message and death card, for each home layout and state.
func _case_admiral_keys() -> void:
	var h := world.human
	var was_state: String = h.state
	for preset: String in ["A", "B", "C"]:
		KeyMap.set_preset("home_layout", preset)
		for st: String in ["build", "orders", "base", "flying", "view", "dead", "deadbase"]:
			_state(st)
			var where := "%s %s" % [preset, st]
			var line := _key_text()
			var page: String = view.card.page
			var want: String = FREE_LINE if st == "flying" or st == "view" else LINES[preset]
			if preset == "B" and (st == "base" or st == "deadbase"):
				want = want.replace("Tab Admiral board · ", "Tab Admiral board · B hangar · ")
			_expect(line == want, "p2 %s: the key line is '%s' (now '%s')" % [where, want, line])
			_keys_together(where)
			if st == "build" or st == "orders" or st == "base":
				_seat_tips(where, preset, page)
			_info("p2 %s: %s" % [where, line])
			for piece: String in line.split(" · "):
				_state(st)
				_piece_key(where, piece)
			_state(st)
			if st == "flying":
				var keyed := _cells_with_keys()
				_expect(keyed.is_empty(), "p2 %s: no card cell shows a key in flight without the command view (%s)" % [where, str(keyed)])
				_card_page("base")
				keyed = _cells_with_keys()
				_expect(keyed.is_empty(), "p2 %s: nor on the Base page (%s)" % [where, str(keyed)])
			elif st == "view":
				_card_page("base")
				var keyed := _cells_with_keys()
				# Only the B layout gives Research a key.
				var only: Array[String] = []
				if KeyMap.first_key("home", "base_research") != "":
					only.append("research")
				_expect(keyed == only, "p2 %s: with the view open the Base page shows no key but Research's (%s)" % [where, str(keyed)])
			elif st.begins_with("dead"):
				hud.banner.refresh()
				var sub: String = hud.banner._sub.text
				var free := not (preset == "B" and st == "dead")
				var said := sub.contains("press B to shop") if free else sub.contains("Gear is kept.") and not sub.contains("press ")
				_expect(said, "p2 %s: the death message names B only when B shops ('%s')" % [where, sub])
				hud.death_card._update()
				var shop: String = hud.death_card._shop.text
				_expect(shop.begins_with("Shop · B") if free else not shop.contains("B"), "p2 %s: the death card's button names B only when B shops ('%s')" % [where, shop])
	# A change to the card's own "help" row moves a cell and changes no hint.
	KeyMap.set_preset("home_layout", "C")
	_state("build")
	var first := _key_text()
	var moved := KeyMap.set_keys("home", "help", ["K", ""])
	_state("build")
	_expect(moved and _key_text() == first, "p2 the home help row changed to K changes no hint (changed %s, line '%s')" % [moved, _key_text()])
	_case_rebound_keys()
	for st: String in ["build", "flying"]:
		_state(st)
		await _centres(st)
	# Pictures: the B layout's Build and Base pages docked, and flying.
	for st: String in ["build", "base", "flying"]:
		_state(st)
		await _shot("p2_%s" % st)
	_state("build")
	h.state = was_state
	h.respawn_t = 0.0
	hud._refresh()


# --- p1: the squadron tags --------------------------------------------------------------------------

## Select `ids`, lay the screen out again and read the tags: {n, badges, cut (tags that do not say their whole name in
## their room), crossed (words on a pip, bar or badge), words}.
func _read_tags(ids: Array[int]) -> Dictionary:
	var squads := RtsSelect.our_squads(world, team)
	view.overlay.set_selection(ids, false)
	view.refresh()
	hud.layout.apply()
	view.refresh()
	await _frames(4)
	view.refresh()
	var sel := view.sel
	var n := 0
	var badges := 0
	var cut: Array[String] = []
	var crossed: Array[String] = []
	var words: Array[String] = []
	for i in SelectionPanel.POOL:
		var t: SelectionTag = sel._tags[i]
		if not t.visible:
			continue
		var tag_ids: Array = sel._tag_ids[i]
		var hull := ""
		for rec: Squad in squads:
			if rec.id == int(tag_ids[0]):
				hull = rec.hull_id
		var want := Formations.short_hull(hull) if n < SelectionPanel.MAX_SINGLE else "%s x%d" % [Formations.short_hull(hull), tag_ids.size()]
		n += 1
		badges += int(t._badge.visible)
		var font := t.get_theme_font("font")
		var px := t.get_theme_font_size("font_size")
		var box := t.get_theme_stylebox("normal")
		var room := t.size.x - box.get_margin(SIDE_LEFT) - box.get_margin(SIDE_RIGHT)
		var wide := font.get_string_size(t.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px).x
		words.append(t.text)
		if t.text != want or wide > room:
			cut.append("'%s' for '%s' (%.0f in %.0f)" % [t.text, want, wide, room])
		var high := font.get_height(px)
		var area := t.size.y - box.get_margin(SIDE_TOP) - box.get_margin(SIDE_BOTTOM)
		var word := Rect2(box.get_margin(SIDE_LEFT), box.get_margin(SIDE_TOP) + (area - high) * 0.5, minf(wide, room), high)
		for part: Control in [t._bar_bg, t._badge, t._pips[0], t._pips[1], t._pips[2]]:
			if part.visible and word.intersects(Rect2(part.position, part.size)):
				crossed.append("'%s' %s by %s" % [t.text, str(word), str(Rect2(part.position, part.size))])
		if t._badge.visible:
			var badge := Rect2(t._badge.position, t._badge.size)
			if badge.intersects(Rect2(t._bar_bg.position, t._bar_bg.size)):
				crossed.append("'%s' badge lies on the bar" % t.text)
			if not Rect2(Vector2.ZERO, t.size).grow(0.5).encloses(badge):
				crossed.append("'%s' badge outside" % t.text)
	return {"n": n, "badges": badges, "cut": cut, "crossed": crossed, "words": words}


## p1: 21 squadrons selected: every tag says its whole name, and no word crosses a pip, bar or badge.
func _case_tags() -> void:
	var ids: Array[int] = []
	for rec: Squad in RtsSelect.our_squads(world, team):
		if ids.size() < 21:
			ids.append(rec.id)
	view.groups.set_group(1, ids.slice(0, 3))
	view.groups.set_group(2, ids.slice(12, ids.size()))
	var read: Dictionary = await _read_tags(ids)
	var sel := view.sel
	var n: int = read["n"]
	var badges: int = read["badges"]
	var cut: Array = read["cut"]
	var crossed: Array = read["crossed"]
	var words: Array = read["words"]
	var one: SelectionTag = sel._tags[0]
	_info("p1: %d squadrons, %d tags %s wide, %d badges, words %s" % [ids.size(), n, str(one.size), badges, str(words)])
	# The longest names a tag can say, for the report: how wide each is beside the room (a longer one ends in dots).
	var edge := one.get_theme_stylebox("normal")
	var long_names: Array[String] = []
	for who: String in ["Battlecruiser", "Battlecruiser x2", "Light Bomber x2", "Heavy Bomber x2"]:
		long_names.append("%s %.0f" % [who, one.get_theme_font("font").get_string_size(who, HORIZONTAL_ALIGNMENT_LEFT, -1.0, one.get_theme_font_size("font_size")).x])
	_info("p1: room %.0f; longest names %s" % [one.size.x - edge.get_margin(SIDE_LEFT) - edge.get_margin(SIDE_RIGHT), "; ".join(long_names)])
	_expect(ids.size() == 21 and n > 12 and badges > 0, "p1 a big selection with badges (%d squadrons, %d tags, %d badges)" % [ids.size(), n, badges])
	_expect(cut.is_empty(), "p1 every tag says its whole name and it fits: %s" % "; ".join(cut.slice(0, 6)))
	_expect(crossed.is_empty(), "p1 no word crosses a pip, bar or badge: %s" % "; ".join(crossed.slice(0, 4)))
	await _shot("p1_tags")
	view.overlay.clear_selection()
	view.groups.set_group(1, [])
	view.groups.set_group(2, [])
	view.refresh()


## p1: the longest names a tag can say (pairs of Battlecruisers, Light and Heavy Bombers) among 19 and 22 tags, in the
## B layout and in layout A, whose wider command card leaves the tags less room.
func _case_long_names() -> void:
	_calm()
	var prod: Production = world.teams[team].production
	var first: Array[int] = []
	var old := {}
	for rec: Squad in RtsSelect.our_squads(world, team):
		old[rec.id] = true
		if first.size() < SelectionPanel.MAX_SINGLE:
			first.append(rec.id)
	# Past the fleet limit on purpose: the case needs two squadrons of each hull beyond the first twelve.
	var was: int = prod.capacity.reserved
	for hull: String in LONG_HULLS:
		for i in 2:
			# Set each time: an arrival never lets the reserve go below 0.
			prod.capacity.reserved = -200
			prod.spawn_now(hull, 1)
	prod.capacity.reserved = was
	var by_hull := {}
	for i in 600:
		by_hull.clear()
		var found := 0
		for rec: Squad in RtsSelect.our_squads(world, team):
			if not old.has(rec.id):
				if not by_hull.has(rec.hull_id):
					by_hull[rec.hull_id] = []
				(by_hull[rec.hull_id] as Array).append(rec.id)
				found += 1
		if found >= LONG_HULLS.size() * 2:
			break
		await get_tree().process_frame
	for preset: String in ["B", "A"]:
		KeyMap.set_preset("home_layout", preset)
		_state("build")
		view.card.relayout()
		for classes: int in [7, 10]:
			var ids := first.duplicate()
			for hull: String in LONG_HULLS.slice(0, classes):
				for id: int in by_hull.get(hull, []):
					ids.append(id)
			var read: Dictionary = await _read_tags(ids)
			var one: SelectionTag = view.sel._tags[0]
			var words: Array = read["words"]
			var have := ["Battlecruiser x2", "Light Bomber x2", "Heavy Bomber x2"].all(func(w: String) -> bool: return words.has(w))
			var tags := "layout %s, %d tags" % [preset, int(read["n"])]
			_info("p1 long names, %s: tags %s wide, panel %.0f, %s" % [tags, str(one.size), view.sel.size.x, str(words.slice(SelectionPanel.MAX_SINGLE))])
			_expect(int(read["n"]) == SelectionPanel.MAX_SINGLE + classes and have, "p1 %s: the three long pairs are on the panel (%s)" % [tags, str(words)])
			_expect((read["cut"] as Array).is_empty(), "p1 %s: every tag says its whole name and it fits: %s" % [tags, "; ".join((read["cut"] as Array).slice(0, 6))])
			_expect((read["crossed"] as Array).is_empty(), "p1 %s: no word crosses a pip, bar or badge: %s" % [tags, "; ".join((read["crossed"] as Array).slice(0, 4))])
			await _shot("p1_long_%s_%d" % [preset, int(read["n"])])
	KeyMap.reset_to_defaults()
	view.overlay.clear_selection()
	view.refresh()


# --- p3 and p11: the Research tab -------------------------------------------------------------------

## p3: the first research card is in sight when the tab opens; p11: the four classes' level lines.
func _case_research() -> void:
	_calm()
	hud.panels.open_board_at("Research")
	await _frames(6)
	var b := hud.board
	b._scroll.scroll_vertical = 0
	await _frames(2)
	var column: String = Tech.COLUMNS[0]
	var first := ""
	for id: String in Tech.ORDER:
		if first == "" and Tech.TECHS[id]["column"] == column:
			first = id
	var card: Control = b._cards["tech:" + first]
	var area := b._scroll.get_global_rect()
	var box := card.get_global_rect()
	_info("p3: first research card %s in scroll area %s, %.0f px to spare above the last 20" % [str(box), str(area), area.end.y - 20.0 - box.end.y])
	_expect(box.position.y >= area.position.y and box.end.y <= area.end.y - 20.0, "p3 the first research card lies whole in sight above the lowest 20 px (short by %.0f)" % (box.end.y - area.end.y + 20.0))
	await _shot("p3_research")
	var ts: TeamState = world.teams[team]
	var want := {"small": "Drive 0 of 2", "medium": "Drive 0 of 2 · Armor 0 of 2", "large": "Drive 0 of 2 · Armor 0 of 2", "capital": "Drive 0 of 2 · Armor 0 of 2"}
	for tier: String in want:
		var got := TechEffects.level_text(ts, tier)
		_expect(got == want[tier], "p11 the %s class's levels read '%s' (now '%s')" % [tier, want[tier], got])
	b._scroll.scroll_vertical = int(b._scroll.get_v_scroll_bar().max_value)
	await _frames(2)
	await _shot("p11_cards")
	b._scroll.scroll_vertical = 0
	_calm()


# --- p4: the cue that there is more below -----------------------------------------------------------

## The cue of scroll area `s`: there while more lies below, gone at the end.
func _cue(where: String, s: ScrollContainer, shot: String) -> void:
	s.scroll_vertical = 0
	await _frames(6)
	var bar := s.get_v_scroll_bar()
	var below := bar.max_value - bar.page
	var fade := bar.get_node_or_null("MoreBelow") as Control
	if below <= 1.0:
		_info("p4 %s: the content fits (%.0f of %.0f)" % [where, bar.max_value, bar.page])
		_expect(fade == null or not fade.visible, "p4 %s: no cue when everything fits" % where)
		if shot != "":
			await _shot(shot)
		return
	var low := 0.0
	var wide := 0.0
	if fade != null:
		var xf := fade.get_global_transform()
		low = (xf * Vector2(0.0, fade.size.y)).y - (s.get_global_transform() * Vector2(0.0, s.size.y)).y
		wide = fade.size.x / maxf(1.0, s.size.x)
	_info("p4 %s: %.0f px below; cue %s, %.0f off the lower edge, %.2f of the width" % [where, below, fade != null and fade.visible, low, wide])
	_expect(fade != null and fade.is_visible_in_tree() and absf(low) <= 2.0 and wide > 0.9, "p4 %s: a cue at the lower edge while more lies below" % where)
	_expect(fade == null or fade.mouse_filter == Control.MOUSE_FILTER_IGNORE, "p4 %s: the cue takes no mouse" % where)
	if shot != "":
		await _shot(shot)
	s.scroll_vertical = int(bar.max_value)
	await _frames(4)
	_expect(fade == null or not fade.visible, "p4 %s: no cue at the end" % where)
	s.scroll_vertical = 0
	await _frames(2)


## The cue of the open area `s` at the run's window, and then, with the panel left open, in the window widened to
## 1720x720; the window is the run's again afterwards.
func _cue_both(where: String, s: ScrollContainer, shot: String) -> void:
	await _cue(where, s, shot)
	get_tree().root.size = WIDE
	await _frames(6)
	_expect(s.is_visible_in_tree(), "p4 %s: the panel stays open while the window widens" % where)
	await _cue(where + " widened to 1720", s, "")
	get_tree().root.size = win
	await _frames(6)


## p4: the six scroll areas, at the run's window and widened to 1720x720.
func _case_scrolls() -> void:
	_calm()
	hud.panels.open_board_at("Research")
	await _cue_both("board", hud.board._scroll, "p4_board")
	_calm()
	hud.panels.open_hangar()
	await _frames(4)
	await _cue_both("hangar", hud.hangar._card_scroll, "p4_hangar")
	_calm()
	hud.panels.toggle_help()
	await _frames(4)
	await _cue_both("help", hud.help.get_node("Col/Scroll") as ScrollContainer, "p4_help")
	_calm()
	hud.panels.toggle_controls()
	await _frames(4)
	await _cue_both("controls", hud.controls._scroll, "p4_controls")
	_calm()
	hud.panels.show_scoreboard(true)
	await _frames(4)
	await _cue_both("scoreboard", hud.scoreboard._scroll, "p4_scoreboard")
	hud.panels.show_scoreboard(false)
	var layer := CanvasLayer.new()
	layer.layer = 50
	var start: Control = (load("res://scenes/ui/start_screen.tscn") as PackedScene).instantiate()
	add_child(layer)
	layer.add_child(start)
	await _frames(6)
	await _cue_both("start screen", start.get_node("Scroll") as ScrollContainer, "p4_start")
	layer.queue_free()
	await _frames(2)


# --- p5: the pause menu's questions -----------------------------------------------------------------

## p5: the three questions: Back is the main button, Yes has the danger edge, the lost sentence stands alone.
func _case_pause_questions() -> void:
	_calm()
	hud._toggle_pause_menu()
	await _frames(3)
	var pm := hud.pause_menu
	for which: String in [PauseMenu.VIEW_RESTART, PauseMenu.VIEW_START, PauseMenu.VIEW_QUIT]:
		pm.ask(which)
		await _frames(3)
		var yes: Button = null
		var back: Button = null
		var order: Array[String] = []
		for n: Node in pm.find_children("*", "Button", true, false):
			var b := n as Button
			if not b.is_visible_in_tree():
				continue
			if b.text == PauseMenu.YES_TEXTS[which]:
				yes = b
				order.append("yes")
			elif b.text == "Back":
				back = b
				order.append("back")
		_expect(yes != null and back != null and order == ["yes", "back"], "p5 %s: both buttons, Yes first (%s)" % [which, str(order)])
		if yes == null or back == null:
			continue
		_expect(yes.theme_type_variation != &"PrimaryButton" and back.theme_type_variation == &"PrimaryButton", "p5 %s: Back is the main button, not Yes (yes '%s', back '%s')" % [which, yes.theme_type_variation, back.theme_type_variation])
		var edge := yes.get_theme_stylebox("normal") as StyleBoxFlat
		_expect(edge != null and edge.border_color == Palette.DANGER, "p5 %s: Yes has the danger edge" % which)
		# The triangle is drawn by the button's own draw signal; a windowed run also reads its pixels.
		_expect(yes.draw.get_connections().size() > back.draw.get_connections().size(), "p5 %s: Yes draws the danger triangle" % which)
		if shots != "":
			await _frames(4)
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			var at := get_viewport().get_final_transform() * (yes.get_global_rect().position + Vector2(18.0, yes.size.y * 0.5))
			var red := 0
			for x in range(int(at.x) - 9, int(at.x) + 10):
				for y in range(int(at.y) - 9, int(at.y) + 10):
					var c := img.get_pixel(clampi(x, 0, img.get_width() - 1), clampi(y, 0, img.get_height() - 1))
					red += int(Vector3(c.r - Palette.DANGER.r, c.g - Palette.DANGER.g, c.b - Palette.DANGER.b).length() < 0.2)
			_expect(red > 10, "p5 %s: the danger triangle's colour is on the Yes button (%d pixels)" % [which, red])
		var lost: Label = null
		for l in _labels(pm, "This match is lost."):
			if l.text == "This match is lost.":
				lost = l
		var said := " ".join(_labels(pm, ".").map(func(l: Label) -> String: return l.text))
		_expect(lost != null and lost.get_theme_color("font_color") == Palette.DANGER, "p5 %s: 'This match is lost.' stands on its own in the danger colour" % which)
		_expect(said.contains(pm._question_text()) and pm._question_text().ends_with("This match is lost."), "p5 %s: the words are the question's words, in order ('%s')" % [which, said])
		if which == PauseMenu.VIEW_RESTART:
			await _shot("p5_restart")
	pm.resume()
	await _frames(2)


# --- p6, p9, p10 ------------------------------------------------------------------------------------

## p6: the lead bar is one grey with no data and the team colours with it.
func _case_lead_bar() -> void:
	var bar := hud.top_bar
	var enemy := 1 - team
	for key: String in bar._has:
		bar._has[key] = false
	bar._ms_seen_t[enemy] = -1.0
	bar._nums[enemy] = {}
	bar._refresh_lead(team, true)
	var fill := (bar._lead.get_theme_stylebox("fill") as StyleBoxFlat).bg_color
	var back := (bar._lead.get_theme_stylebox("background") as StyleBoxFlat).bg_color
	_expect(fill == back and fill != Palette.team(0) and fill != Palette.team(1), "p6 with no data the bar is one neutral colour (fill %s, rest %s)" % [fill, back])
	_info("p6: no data words '%s', value %.2f" % [bar._lead_text.text, bar._lead.value])
	await _shot("p6_nodata")
	bar._nums[enemy] = {"turrets": 1}
	bar._refresh_lead(team, true)
	fill = (bar._lead.get_theme_stylebox("fill") as StyleBoxFlat).bg_color
	back = (bar._lead.get_theme_stylebox("background") as StyleBoxFlat).bg_color
	_expect(fill == Palette.team(0) and back == Palette.team(1), "p6 with data the team colours are back (fill %s, rest %s)" % [fill, back])


## The lines label `l` draws its text in, as strings.
func _lines_of(l: Label) -> Array[String]:
	var shaped := TextParagraph.new()
	shaped.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	shaped.width = l.size.x
	shaped.add_string(l.text, l.get_theme_font("font"), l.get_theme_font_size("font_size"))
	var out: Array[String] = []
	for i in shaped.get_line_count():
		var r := shaped.get_line_range(i)
		out.append(l.text.substr(r.x, r.y - r.x).strip_edges())
	return out


## p9: an armed tool's hint breaks before "Right-click", at 1280 and 1920.
func _case_right_click() -> void:
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		get_tree().root.size = size
		await _frames(6)
		_calm()
		hud.overlay.tool = "bay"
		hud.banner.refresh()
		await _frames(2)
		var l := hud.banner._title
		var lines := _lines_of(l)
		var starts := lines.any(func(s: String) -> bool: return s.begins_with("Right-click"))
		var split := lines.any(func(s: String) -> bool: return s.ends_with("-"))
		_info("p9 at %d: %s (drawn %d lines)" % [size.x, str(lines), l.get_line_count()])
		_expect(starts and not split and l.get_line_count() == lines.size(), "p9 at %d: 'Right-click' starts a line and no line ends in '-' (%s)" % [size.x, str(lines)])
		hud.overlay.disarm()
	get_tree().root.size = win
	await _frames(6)
	hud.overlay.tool = "bay"
	hud.banner.refresh()
	await _shot("p9_rightclick")
	hud.overlay.disarm()
	hud.banner.refresh()


## p10: the alert header says "none" only with no live and no older alert.
func _case_alerts() -> void:
	var feed := view.alert_feed
	var keep := feed._older_list.duplicate()
	feed._older_list.clear()
	feed._head_sig = ""
	feed._head(0, 0)
	_expect(feed._title.text == "ALERTS none", "p10 no live and no older alert: 'ALERTS none' (%s)" % feed._title.text)
	feed._older_list.append({})
	feed._head_sig = ""
	feed._head(0, 0)
	_expect(feed._title.text == "ALERTS" and feed._older.visible, "p10 no live alert but one older: 'ALERTS' beside '%s' (%s)" % [feed._older.text, feed._title.text])
	feed._older_list.clear()
	feed._older_list.append_array(keep)
	feed._head_sig = ""


# --- the pilot's seat: p2, p7, p8, p12 --------------------------------------------------------------

## A ship of team `side` for a test pilot `who`, far from the fight.
func _spawn(who: String, side: int, hull: String) -> Ship:
	var p := PilotProfile.new(who, side, _next_slot, false)
	_next_slot += 1
	p.hull_id = hull
	world.profiles.append(p)
	var s := world.launch(p)
	if s != null:
		s.velocity = Vector2.ZERO
		s.controller = null
	return s


## Log a hit of `amount` by `src` on `target` as Combat would (the death card listens to the same signal).
func _hit(target: Ship, src: Unit, kind: int, amount: float) -> void:
	var d := DamageInfo.from_unit(src, amount, kind, target.global_position + Vector2(400.0, 0.0))
	target.log_damage(d, amount)
	Events.damage_applied.emit(target, d, amount, amount)


## Kill the human's ship by `enemies`, with every damage family among the first of them.
func _kill_by(enemies: Array[Ship]) -> void:
	var ship := world.human.ship
	ship.damage_log.clear()
	hud.death_card.recap.entries.clear()
	for e: Ship in enemies:
		e.visible_mask |= 1 << team
		_hit(ship, e, Rules.W_BOLT, 100.0)
	for f in DeathRecap.FAMILIES:
		var e := enemies[f % mini(enemies.size(), 2)]
		hud.death_card.recap.entries.append({"t": world.time, "uid": e.uid, "key": "p:" + e.profile.callsign, "label": e.profile.callsign, "kind": -1, "team": e.team, "pilot": true, "seen": true, "wkind": Rules.W_BOLT, "family": f, "amount": 30.0, "hull": 0.0, "zones": [30.0, 0.0, 0.0, 0.0]})
	world.combat.kill(ship, DamageInfo.from_unit(enemies[0], 500.0, Rules.W_BOLT, ship.global_position))
	world.human.respawn_t = 500.0


## The Attackers page's legend: each letter in the rows has its name, on one label that crosses nothing.
func _legend(where: String) -> void:
	var card := hud.death_card
	card._set_page(1)
	await _frames(2)
	card.refresh(true)
	# The HUD places the card on its own beat: ask for it at once, as the card's height has just changed.
	hud.layout.apply()
	await _frames(3)
	var letters := ""
	for r: Array in card._row_labels:
		if (r[3] as Label).visible:
			letters += (r[3] as Label).text
	var want: Array[String] = []
	for f in DeathRecap.FAMILIES:
		if letters.contains(DeathRecap.FAMILY_TAGS[f]):
			want.append("%s %s" % [DeathRecap.FAMILY_TAGS[f], DeathRecap.FAMILY_NAMES[f]])
	var legend: Label = null
	for l in _labels(card, "G Guns"):
		legend = l
	_info("p12 %s: letters '%s', legend '%s', card %s, more '%s'" % [where, letters, legend.text if legend != null else "", str(card.size), card._more.text if card._more.visible else ""])
	_expect(want.size() == 6 and legend != null and want.all(func(w: String) -> bool: return legend.text.contains(w)), "p12 %s: all six letters have their names (%d families, legend '%s')" % [where, want.size(), legend.text if legend != null else ""])
	if legend == null:
		return
	var font := legend.get_theme_font("font")
	var wide := font.get_string_size(legend.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, legend.get_theme_font_size("font_size")).x
	var box := Rect2(legend.position, Vector2(minf(wide, legend.size.x), legend.size.y))
	var hit: Array[String] = []
	for n: Node in card.get_children():
		var c := n as Control
		if c != null and c != legend and c.visible and c != card._watch_label and box.intersects(Rect2(c.position, c.size)):
			hit.append("%s %s" % [c.get("text"), str(Rect2(c.position, c.size))])
	_expect(hit.is_empty() and wide <= legend.size.x and Rect2(Vector2.ZERO, card.size).encloses(box), "p12 %s: the legend %s crosses nothing and lies in the card %s (%s)" % [where, str(box), str(card.size), "; ".join(hit)])
	_expect(card.get_global_rect().end.y <= hud.get_viewport_rect().size.y + 0.5, "p12 %s: the card stays on screen" % where)
	# The legend stands under the lowest line of the page, not at the card's foot.
	var low := 0.0
	for r: Array in card._row_labels:
		if (r[0] as Label).visible:
			low = maxf(low, (r[0] as Label).position.y + (r[0] as Label).size.y)
	if card._more.visible:
		low = maxf(low, card._more.position.y + card._more.size.y)
	_expect(legend.position.y - low >= 0.0 and legend.position.y - low <= 12.0, "p12 %s: the legend stands close under the lines (%.0f px under them)" % [where, legend.position.y - low])
	var watch: Label = card._watch_label
	if watch.visible:
		var said := watch.get_global_rect()
		_expect(said.position.y >= 0.0 and said.end.y <= card.get_global_rect().position.y + 1.0, "p12 %s: the watch words stand whole above the card (%s, card %s)" % [where, str(said), str(card.get_global_rect())])


## The pilot's cases: p2 flying and dead, p8 the death message, p12 the Attackers page, p7 the hangar's button.
func _pilot_cases() -> void:
	var h := world.human
	_calm()
	await _frames(6)
	var line := _key_text()
	_info("p2 pilot flying: " + line)
	# A pilot's H is free (no command card): the line names it as it always did, not the card layout's F12.
	_expect(line.contains("· H help ·"), "p2 pilot flying: the help key named is H (%s)" % line)
	_keys_together("pilot flying")
	for piece: String in line.split(" · "):
		_piece_key("pilot flying", piece)
	await _centres("pilot flying")
	var moved := KeyMap.set_keys("flying", "hangar", ["K", ""])
	hud._refresh()
	line = _key_text()
	_expect(moved and line.begins_with("K hangar"), "p2 the flying hangar row changed to K changes the pilot's line (%s)" % line)
	_piece_key("pilot flying, hangar on K", "K hangar")
	# A docked pilot with the hangar closed and no key for it: the message names the launch key alone.
	moved = KeyMap.set_keys("flying", "hangar", ["", ""])
	var state: String = h.state
	h.state = "docked"
	hud.banner.refresh()
	var docked: String = hud.banner._sub.text
	_expect(moved and docked.contains("launches.") and not docked.contains("none") and not docked.contains("hangar"), "p2 docked with Hangar unbound: the message leaves the hangar out (changed %s, '%s')" % [moved, docked])
	h.state = state
	KeyMap.reset_to_defaults()
	hud.banner.refresh()
	var mates: Array[Ship] = [_spawn("Tester1", team, "fighter"), _spawn("Tester2", team, "lance")]
	var foes: Array[Ship] = [_spawn("Atlas", 1 - team, "fighter"), _spawn("Boreas", 1 - team, "lance")]
	_expect(not mates.has(null) and not foes.has(null), "p8 the test ships exist")
	_calm()
	_kill_by(foes)
	await _frames(6)
	if hud.hangar != null:
		hud.hangar.visible = false
	await _frames(4)
	hud._refresh()
	line = _key_text()
	_info("p2 pilot dead: " + line)
	var sub: String = hud.banner._sub.text
	_info("p8: '%s'" % sub)
	_expect(sub.contains("\nC: watch a teammate"), "p8 the watch words start a line of their own ('%s')" % sub)
	var seen := world.camera.watched_ship()
	_send("C")
	_expect(world.camera.watched_ship() != null and world.camera.watched_ship() != seen, "p2 pilot dead: C watches a teammate")
	KeyMap.set_keys("flying", "center_camera", ["K", ""])
	hud.banner.refresh()
	sub = hud.banner._sub.text
	_expect(sub.contains("K: watch a teammate"), "p2 the watch key changed to K: the message names it ('%s')" % sub)
	KeyMap.reset_to_defaults()
	hud._refresh()
	hud.death_card.refresh(true)
	await _shot("p8_death")
	await _legend("few attackers")
	await _shot("p12_attackers")
	# p7: the hangar's button while dead.
	hud._open_hangar()
	await _frames(8)
	var go: Button = hud.hangar._launch
	var fill := (go.get_theme_stylebox("disabled") as StyleBoxFlat).bg_color
	var behind := Palette.PANEL.lerp(Color(fill.r, fill.g, fill.b), fill.a)
	var ink := go.get_theme_color("font_disabled_color")
	var a := behind.srgb_to_linear().get_luminance()
	var b := ink.srgb_to_linear().get_luminance()
	var ratio := (maxf(a, b) + 0.05) / (minf(a, b) + 0.05)
	_info("p7: '%s' disabled %s, contrast %.2f" % [go.text, go.disabled, ratio])
	_expect(go.disabled and go.text.begins_with("Respawn in") and ratio >= 4.5, "p7 the dead hangar button's words reach 4.5 contrast (%.2f, '%s')" % [ratio, go.text])
	await _shot("p7_respawn")
	hud.hangar.visible = false
	# The second death: more attackers than lines.
	h.respawn_t = 0.05
	for i in 600:
		await get_tree().process_frame
		if h.ship != null and is_instance_valid(h.ship) and h.ship.alive:
			break
		if h.state == "docked" and hud.hangar != null:
			hud.hangar.launch()
	if h.ship == null or not is_instance_valid(h.ship) or not h.ship.alive:
		_expect(false, "p12 the second launch (state %s)" % h.state)
		return
	hud.panels.close_others(null)
	for who: String in ["Caelum", "Dione", "Electra", "Freya", "Gaia"]:
		foes.append(_spawn(who, 1 - team, "fighter"))
	_kill_by(foes)
	await _frames(6)
	if hud.hangar != null:
		hud.hangar.visible = false
	await _frames(4)
	await _legend("many attackers")
	_expect(hud.death_card._more.visible, "p12 more attackers than lines are counted under them")
	await _shot("p12_more")
