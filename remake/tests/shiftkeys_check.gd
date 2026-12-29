extends Node
## WHAT THIS IS: the check of the hold key for shortcuts (HoldKey, the launch option --shortcut-hold, default "off"). With
## the word off, Shift does what it always did; with "grave", the key left of 1 stands where Shift stood in every shortcut
## and Shift counts for nothing in one.
##
## HOW IT WORKS: keys and mouse clicks are real events (Input.parse_input_event, physical_keycode set), so they take the
## player's own path through the game. No handler is called with a made-up Shift flag. hold_key.gd is loaded by path, so
## the check also parses on a build that has no hold key and each case fails on its own line. Each case prints
## "REACHED <case> <n>", n the effects it saw in the running match. The cases: k0 off; k1 queueing; k2 groups; k3 orders
## and their lines; k4 the map's selection clicks; k5 letter keys; k6 Vent; k7 world speed and zoom; k9 the key that
## stays down; k10 the player's own keys and the capture; k11 clashes; k12 the words on screen; k13 the mouse's middle and
## fourth buttons and a wheel key let go; k14 the key line; k15 the rows that keep a real Shift; k16 drift and the speed;
## k17 a second speed key; k18 the clicks and the held card that read Shift; k19 no press stored in a pause. The number k8
## (and the other words' halves of k2 and k7) is kept for the words that are not built yet. The word is put back to off.
## It never writes the player's own settings file: it refuses to run on their user folder.
##
## HOW TO RUN IT ("godot" is the Godot console program, started from the folder that holds remake/; the user folder must
## be redirected to a throw-away one):
##   godot --headless --path remake --fixed-fps 60 -- --auto --role=admiral --bot=input --no-admiral-ai --force-hud --seed=7 --test=shiftkeys_check
##   godot --headless --path remake --fixed-fps 60 -- --auto --role=pilot --bot=input --force-hud --seed=7 --practice --test-wing --test=shiftkeys_check
##
## WHO USES IT: main.gd loads it for --test=shiftkeys_check; the run_checks list has two rows for it.

const HOLD_PATH := "res://scripts/control/hold_key.gd"
## The hold key of the word "grave": the key left of 1.
const H := KEY_QUOTELEFT
## How many checks each seat makes.
const EXPECTED_CHECKS := {"admiral": 93, "pilot": 18}

var world: World
var hud: Hud
var team := 0
var checks := 0
var fails := 0
## HoldKey's script, or null on a build without one.
var _hold: GDScript = null
## Is a real Shift down (the events sent then carry it, as a keyboard's do)?
var _shift := false
## The effects seen by the case that runs now.
var _reached := 0


func setup(w: World) -> void:
	world = w
	process_mode = Node.PROCESS_MODE_ALWAYS
	if ResourceLoader.exists(HOLD_PATH):
		_hold = load(HOLD_PATH) as GDScript
	_run.call_deferred()


## A real-time guard: a check that has not finished within 400 seconds says so and quits.
func _process(_dt: float) -> void:
	if world != null and Time.get_ticks_msec() > 400000:
		print("shiftkeys_check: timeout")
		get_tree().quit()


func _check(what: String, ok: bool, detail: String = "") -> void:
	checks += 1
	if not ok:
		fails += 1
	print("%s %s%s" % ["PASS" if ok else "FAIL:", what, (" | " + detail) if detail != "" else ""])


func _reach(n: int = 1) -> void:
	_reached += n


func _case_end(id: String) -> void:
	print("REACHED %s %d" % [id, _reached])
	_reached = 0
	_all_up()
	_word("off")
	KeyMap.reset_to_defaults()
	world.speed.set_factor(1.0)


## Set the hold word; false on a build without the hold key.
func _word(w: String) -> bool:
	if _hold == null:
		return false
	_hold.call("set_word", w)
	return true


# --- the keys and the mouse ------------------------------------------------------------

func _ev(code: Key, down: bool, ctrl: bool = false) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	e.shift_pressed = _shift
	e.ctrl_pressed = ctrl
	return e


func _send(e: InputEvent) -> void:
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _down(code: Key, ctrl: bool = false) -> void:
	if code == KEY_SHIFT:
		_shift = true
	_send(_ev(code, true, ctrl))


func _up(code: Key) -> void:
	if code == KEY_SHIFT:
		_shift = false
	_send(_ev(code, false))


func _tap(code: Key, ctrl: bool = false) -> void:
	_down(code, ctrl)
	_up(code)


## Key `code` tapped while key `mod` (the hold key or Shift) is down.
func _with(mod: Key, code: Key) -> void:
	_down(mod)
	_tap(code)
	_up(mod)


## Let go of the keys the check may have left down.
func _all_up() -> void:
	for code: Key in [H, KEY_SHIFT]:
		if Input.is_physical_key_pressed(code):
			_up(code)
	_shift = false


func _motion(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = get_viewport().get_final_transform() * p
	e.global_position = e.position
	_send(e)


## Button `button` down or up at viewport point `p`.
func _button(p: Vector2, button: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = down
	e.position = get_viewport().get_final_transform() * p
	e.global_position = e.position
	e.shift_pressed = _shift
	_send(e)


## A click (press and release) of `button` at viewport point `p`; no frame passes.
func _click(p: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	_motion(p)
	for down: bool in [true, false]:
		_button(p, button, down)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## The viewport point of world point `p`.
func _screen(p: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform() * p


## The viewport point of the middle of control `c`.
func _middle(c: Control) -> Vector2:
	return c.get_global_transform_with_canvas() * (c.size * 0.5)


func _look_at(p: Vector2) -> void:
	world.camera.look_at_point(p)
	world.camera.global_position = p
	await _frames(20)


# --- the frame ---------------------------------------------------------------------------

func _run() -> void:
	var dir := OS.get_user_data_dir().replace("\\", "/")
	print("shiftkeys_check: seat=%s user=%s" % [world.human_role, dir])
	if dir.to_lower().contains("appdata/roaming"):
		print("FAIL: not run: the user folder is the player's own; redirect it first")
		get_tree().quit()
		return
	get_window().size = Vector2i(1280, 720)
	for i in 900:
		hud = get_tree().root.find_child("Hud", true, false) as Hud
		if hud != null and world.phase == "play":
			break
		await get_tree().process_frame
	if hud == null:
		_check("the HUD exists (use --force-hud)", false)
	else:
		team = world.human_team
		await _frames(15)
		if world.human_role == "admiral":
			await _admiral()
		else:
			await _pilot()
	_word("off")
	var want: int = int(EXPECTED_CHECKS.get(world.human_role, 0))
	if checks != want:
		fails += 1
		print("FAIL: %d checks were made, %d expected" % [checks, want])
	print("shiftkeys_check: %d failures (%d checks)" % [fails, checks])
	get_tree().create_timer(0.3).timeout.connect(func() -> void: get_tree().quit())


# --- the Admiral's cases -------------------------------------------------------------------

func _admiral() -> void:
	var rounds := 0
	while FleetFill.apply(world) > 0 and rounds < 6:
		rounds += 1
	hud.command_view.refresh()
	await _frames(5)
	var all := RtsSelect.our_squads(world, team)
	_check("setup: a docked Admiral with at least 3 squadrons", world.teams[team].admiral_docked and all.size() >= 3, "%d" % all.size())
	if all.size() < 3:
		return
	await _k0_admiral(all)
	await _k1()
	await _k2(all)
	await _k3(all)
	await _k4(all)
	await _k5_admiral(all)
	await _k7()
	await _k9(all)
	await _k10(all)
	_k11()
	await _k12()
	_k15()
	_k16()
	_k17()
	await _k18(all)
	await _k19()


## A second key taken for a row whose Shift stays the real one.
func _k15() -> void:
	_word("grave")
	var page := _new_page()
	page.begin_capture("flying", "thrust_forward", 1, null)
	_with(KEY_SHIFT, KEY_K)
	var thrust := KeyMap.effective_keys("flying", "thrust_forward")
	_check("k15: thrust takes a real Shift+K", thrust == ["W", "Shift+K"], str(thrust))
	_check("k15: and it is written Shift+K", KeyCodes.display("Shift+K") == "Shift+K", KeyCodes.display("Shift+K"))
	page.begin_capture("shared", "zoom_in", 1, null)
	_with(KEY_SHIFT, KEY_L)
	var zoom := KeyMap.effective_keys("shared", "zoom_in")
	_check("k15: zoom takes and shows a real Shift+L", zoom == ["Equal", "Shift+L"] and KeyCodes.display("Shift+L") == "Shift+L", "%s %s" % [zoom, KeyCodes.display("Shift+L")])
	page.free()
	_case_end("k15")


## A second faster key added with the hold key off leaves "Shift+`" in the row: drifting, ` must not answer it.
func _k16() -> void:
	KeyMap.set_keys("shared", "fast_motion", ["Shift+QuoteLeft", "Shift+K"])
	_word("grave")
	var fast := KeyMap.effective_keys("shared", "fast_motion")
	_check("k16: the faster row holds no Shift+` under grave", not fast.has("Shift+QuoteLeft") and fast.has("Shift+K"), str(fast))
	world.speed.set_factor(1.0)
	_with(KEY_SHIFT, H)
	_check("k16: drifting, ` leaves the speed alone", world.speed.factor == 1.0, str(world.speed.factor))
	_case_end("k16")


## A second speed key added with the hold key on is saved as pressed, and the first stays the standard one.
func _k17() -> void:
	_word("grave")
	var page := _new_page()
	page.begin_capture("shared", "slow_motion", 1, null)
	_with(H, KEY_K)
	var keys := KeyMap.effective_keys("shared", "slow_motion")
	_check("k17: under grave, Minus still slows beside the new key", keys == ["Shift+Minus", "Shift+K"], str(keys))
	_word("off")
	keys = KeyMap.effective_keys("shared", "slow_motion")
	_check("k17: with off, ` still slows beside the new key", keys == ["QuoteLeft", "Shift+K"], str(keys))
	page.free()
	_case_end("k17")


## The readers no other case presses: a click on a strip cell, a click on a group card, the card of a held group key.
func _k18(all: Array[Squad]) -> void:
	_word("grave")
	var g := hud.command_view.groups
	var army := hud.command_view.army
	var vs := get_viewport().get_visible_rect().size
	hud.order_wheel.open_at(Vector2(vs.x * 0.5, vs.y * 0.35), Vector2.ZERO)
	var rect := hud.order_wheel.strip_rect()
	var at := Vector2.INF
	for y in range(int(rect.position.y) + 4, int(rect.end.y), 6):
		for x in range(int(rect.position.x) + 4, int(rect.end.x), 6):
			if at == Vector2.INF and BuildStrip.cell_at(Vector2(x, y) - rect.position) == 1:
				at = Vector2(x + 6, y + 6)
	_down(H)
	var made := _orders_of(_click.bind(at)) if at != Vector2.INF else 0
	_up(H)
	_check("k18: H+click on a strip cell fills the queue", made == RtsHulls.DEPTH_SHIPS, "%d at %s" % [made, at])
	hud.order_wheel.close()
	var first: Array[int] = [all[0].id]
	g.set_group(1, first)
	_select([all[1].id])
	army.refresh()
	await _frames(8)
	var card: ArmyCard = null
	for c: ArmyCard in army._shown:
		if c.kind == "group" and int(c.data.get("n", 0)) == 1:
			card = c
	_down(H)
	if card != null:
		_click(_middle(card))
	_up(H)
	_check("k18: H+click on a group card adds the selection", g.members(1).has(all[1].id), "%s %s" % [card != null, g.members(1)])
	_reach(g.members(1).size())
	army.refresh()
	await _frames(3)
	_down(KEY_F1)
	_check("k18: a held group key has its card", army._held_card() != null)
	_up(KEY_F1)
	_down(H)
	_down(KEY_F1)
	_check("k18: with ` down too it has none", army._held_card() == null)
	_up(KEY_F1)
	_up(H)
	_case_end("k18")


## The flying Admiral pauses, presses the Vent key and goes on: nothing may have been kept. Last, as it launches.
func _k19() -> void:
	_word("grave")
	KeyMap.set_preset("home_layout", "C")
	world.human.credits = 6000.0
	HumanCmd.run(world, "buy_hull", [Ships.DEFAULT_HULL])
	HumanCmd.run(world, "launch")
	await _ticks(60)
	hud._close_others(null)
	await _frames(5)
	var s: Ship = world.human.ship
	var flies := s != null and is_instance_valid(s) and s.alive
	_check("k19: the Admiral flies", flies)
	if flies:
		_load_battery(s)
		_tap(KEY_P)
		await _frames(3)
		_check("k19: P pauses the match", get_tree().paused)
		_with(H, KEY_Z)
		_tap(KEY_P)
		await _ticks(5)
		_check("k19: H+Z pressed in the pause starts no Vent after it", not s.venting)
		_check("k19: out of the pause H+Z vents", await _vents(s, H))
	_case_end("k19")


## The queue emptied, so one press's orders can be counted.
func _queue_clear() -> void:
	(world.teams[team] as TeamState).production.items.clear()


## How many orders pressing `press` files.
func _orders_of(press: Callable) -> int:
	_queue_clear()
	var before := world.orders.next_id
	press.call()
	var n := world.orders.next_id - before
	_reach(n)
	return n


func _select(ids: Array) -> void:
	var typed: Array[int] = []
	for id: int in ids:
		typed.append(id)
	hud.overlay.set_selection(typed, false)


## Put the card on page `page` and let it stay there.
func _card_page(page: String) -> void:
	var card := hud.command_view.card
	await _frames(4)
	card.page = page
	card._open = ""
	card.relayout()
	card.refresh()
	await _frames(3)


func _join_f1(ids: Array) -> void:
	_select(ids)
	_tap(KEY_F1, true)


func _k0_admiral(all: Array[Squad]) -> void:
	var g := hud.command_view.groups
	var ov := hud.overlay
	_check("k0: the launch leaves the hold key off", _hold == null or str(_hold.get("word")) == "off", "" if _hold == null else str(_hold.get("word")))
	_word("off")
	_check("k0: Shift+1 fills the queue", _orders_of(_with.bind(KEY_SHIFT, KEY_1)) == RtsHulls.DEPTH_SHIPS)
	_join_f1([all[0].id])
	_select([all[1].id])
	g.fake_ms = 10000
	_with(KEY_SHIFT, KEY_F1)
	_check("k0: Shift+F1 adds to the group", g.members(1).has(all[1].id), str(g.members(1)))
	_select([all[2].id])
	await _look_at(RtsSelect.centre_of(world, all[2]) + Vector2(900.0, 700.0))
	var rec: Squad = world.squads[all[2].id]
	var vs := get_viewport().get_visible_rect().size
	_click(vs * Vector2(0.45, 0.4), MOUSE_BUTTON_RIGHT)
	await _ticks(3)
	_down(KEY_SHIFT)
	_check("k0: held Shift shows the order lines", OrderLines.shown(ov))
	_click(vs * Vector2(0.55, 0.4), MOUSE_BUTTON_RIGHT)
	_up(KEY_SHIFT)
	_check("k0: Shift+right click appends", str(world.orders.last_submitted.get("mode", "replace")) == "append")
	await _ticks(3)
	_check("k0: and the squadron has a waiting order", rec.order_list.size() == 1, str(rec.order_list.size()))
	_reach(rec.order_list.size())
	_check("k0: the help says Shift fills the queue", _help_says("Shift fills the queue."))
	_check("k0: the group row and the Add button say Shift", str(KeyMap.row("shared", "group_1")["label"]).contains("Shift adds") and ArmyCards.detail_label("add", "F1") == "Shift+F1  Add selection")
	_check("k0: a key is written with Shift", KeyCodes.display("Shift+J") == "Shift+J")
	_check("k0: the InputMap is as before", _input_texts("fast_motion") == ["Shift+QuoteLeft"] and _input_texts("slow_motion") == ["QuoteLeft"] and _input_texts("vent") == ["Z"], "%s %s %s" % [_input_texts("fast_motion"), _input_texts("slow_motion"), _input_texts("vent")])
	_case_end("k0")


func _help_says(words: String) -> bool:
	for p: String in HelpPanel.PAGES:
		for entry: Array in HelpPanel.page_entries(p):
			if str(entry[1]).contains(words):
				return true
	return false


## The key texts of the events of InputMap action `action`.
func _input_texts(action: String) -> Array:
	var out := []
	if InputMap.has_action(action):
		for ev: InputEvent in InputMap.action_get_events(action):
			var copy := ev.duplicate() as InputEventKey
			if copy != null:
				copy.pressed = true
				out.append(KeyCodes.event_text(copy))
	return out


func _k1() -> void:
	_word("grave")
	_check("k1: H+number fills the queue", _orders_of(_with.bind(H, KEY_1)) == RtsHulls.DEPTH_SHIPS)
	_check("k1: with no repeat", int((world.orders.last_submitted.get("settings", {}) as Dictionary).get("repeat", -1)) == 0)
	_check("k1: Shift+number queues one", _orders_of(_with.bind(KEY_SHIFT, KEY_1)) == 1)
	await _card_page("build")
	var card := hud.command_view.card
	var cell: Control = null
	for i in card._grid_ids.size():
		if card._grid_ids[i] == "fighter":
			cell = card._grid[i]
	_check("k1: the build page shows the Fighter cell", cell != null and cell.is_visible_in_tree())
	if cell != null:
		var at := _middle(cell)
		_down(H)
		_check("k1: H+cell click fills the queue", _orders_of(_click.bind(at)) == RtsHulls.DEPTH_SHIPS)
		_up(H)
		_down(KEY_SHIFT)
		_check("k1: Shift+cell click queues one", _orders_of(_click.bind(at)) == 1)
		_up(KEY_SHIFT)
	hud.order_wheel.open_at(get_viewport().get_visible_rect().size * 0.5, Vector2.ZERO)
	_down(H)
	_check("k1: H+strip key fills the queue", _orders_of(_tap.bind(KEY_2)) == RtsHulls.DEPTH_SHIPS)
	_up(H)
	_down(KEY_SHIFT)
	_check("k1: Shift+strip key queues one", _orders_of(_tap.bind(KEY_2)) == 1)
	_up(KEY_SHIFT)
	hud.order_wheel.close()
	_case_end("k1")


func _k2(all: Array[Squad]) -> void:
	var g := hud.command_view.groups
	var a := all[0].id
	var b := all[1].id
	var c := all[2].id
	_word("grave")
	g.fake_ms = 20000
	_join_f1([a])
	_check("k2: Ctrl+F1 still sets the group", g.members(1) == [a], str(g.members(1)))
	_select([b])
	g.fake_ms = 30000
	_with(H, KEY_F1)
	_check("k2: H+F1 adds to the group", g.members(1) == [a, b], str(g.members(1)))
	_reach(g.members(1).size())
	_select([c])
	g.fake_ms = 40000
	_with(KEY_SHIFT, KEY_F1)
	_check("k2: Shift+F1 only picks", g.members(1) == [a, b] and hud.overlay.sel_squads == [a, b], "%s %s" % [g.members(1), hud.overlay.sel_squads])
	_case_end("k2")


func _k3(all: Array[Squad]) -> void:
	var ov := hud.overlay
	var rec: Squad = world.squads[all[1].id]
	var vs := get_viewport().get_visible_rect().size
	_word("grave")
	_select([rec.id])
	await _look_at(RtsSelect.centre_of(world, rec) + Vector2(900.0, 700.0))
	# The lines first, before anything is appended: a line stands for a moment after an append and would hide a dead hold.
	if ov.has_meta(OrderLines.META_UNTIL):
		ov.remove_meta(OrderLines.META_UNTIL)
	_down(H)
	_check("k3: held H shows the order lines", OrderLines.shown(ov))
	_up(H)
	_check("k3: let go, they are gone", not OrderLines.shown(ov))
	_down(KEY_SHIFT)
	_check("k3: held Shift does not show them", not OrderLines.shown(ov))
	_up(KEY_SHIFT)
	_click(vs * Vector2(0.45, 0.4), MOUSE_BUTTON_RIGHT)
	await _ticks(3)
	_down(H)
	_click(vs * Vector2(0.56, 0.36), MOUSE_BUTTON_RIGHT)
	_check("k3: H+right click on the map appends", str(world.orders.last_submitted.get("mode", "replace")) == "append")
	await _ticks(3)
	var dot := Vector2.INF
	for m: Dictionary in OrderLines.marks(world, rec):
		if int(m["n"]) == 1:
			dot = m["p"]
	_check("k3: the waiting order has its dot", rec.order_list.size() == 1 and dot != Vector2.INF, str(rec.order_list.size()))
	_reach(rec.order_list.size())
	if dot != Vector2.INF:
		_click(_screen(dot), MOUSE_BUTTON_RIGHT)
	await _ticks(3)
	_check("k3: H+right click on the dot takes it off", dot != Vector2.INF and str(world.orders.last_submitted.get("kind", "")) == OrderKinds.STOP and rec.order_list.is_empty(), "%s %d" % [world.orders.last_submitted.get("kind", ""), rec.order_list.size()])
	_up(H)
	_down(KEY_SHIFT)
	_click(vs * Vector2(0.62, 0.45), MOUSE_BUTTON_RIGHT)
	_up(KEY_SHIFT)
	_check("k3: Shift+right click on the map replaces", str(world.orders.last_submitted.get("mode", "replace")) == "replace" and str(world.orders.last_submitted.get("kind", "")) == OrderKinds.MOVE)
	await _ticks(3)
	var mm := hud.minimap
	var at := mm.get_global_transform_with_canvas() * (Vector2(150.0, 100.0) * mm.size_scale())
	var next := world.orders.next_id
	_down(H)
	_click(at, MOUSE_BUTTON_RIGHT)
	_up(H)
	_check("k3: H+right click on the minimap appends", world.orders.next_id == next + 1 and str(world.orders.last_submitted.get("mode", "replace")) == "append")
	_reach(world.orders.next_id - next)
	await _ticks(3)
	_down(KEY_SHIFT)
	_click(at + Vector2(12.0, 0.0), MOUSE_BUTTON_RIGHT)
	_up(KEY_SHIFT)
	_check("k3: Shift+right click on the minimap replaces", world.orders.next_id == next + 2 and str(world.orders.last_submitted.get("mode", "replace")) == "replace")
	_case_end("k3")


func _k4(all: Array[Squad]) -> void:
	var ov := hud.overlay
	var vs := get_viewport().get_visible_rect().size
	_word("grave")
	await _look_at(RtsSelect.centre_of(world, all[2]))
	var at := _screen(RtsSelect.centre_of(world, world.squads[all[2].id]))
	ov.clear_selection()
	_click(at)
	_check("k4: a click selects a squadron", ov.sel_squads.size() == 1, "%s at %s of %s" % [ov.sel_squads, at, vs])
	if not ov.sel_squads.is_empty():
		var hit: int = ov.sel_squads[0]
		var other: int = all[0].id if all[0].id != hit else all[1].id
		_select([other])
		_down(KEY_SHIFT)
		_click(at)
		_up(KEY_SHIFT)
		_check("k4: Shift+click still adds (grave)", ov.sel_squads.has(hit) and ov.sel_squads.has(other), str(ov.sel_squads))
		_reach(ov.sel_squads.size())
		_select([other])
		_down(H)
		_click(at)
		_up(H)
		_check("k4: H+click does not add (grave)", ov.sel_squads == [hit], str(ov.sel_squads))
	_case_end("k4")


func _k5_admiral(all: Array[Squad]) -> void:
	var ov := hud.overlay
	var card := hud.command_view.card
	_word("grave")
	ov.clear_selection()
	await _frames(4)
	# The camera starts where no alert is: older alerts lie at the mothership, so a second jump there would look like Back.
	var home := Vector2(MapLayout.CX, MapLayout.CY)
	# Put there outright: Back returns to where the camera was drawn, which must not still be sliding.
	await _look_at(home)
	world.alerts[team].on_event({"kind": "ship_lost", "team": team, "pos": Vector2i(6000, 6000), "uid": 1, "data": {}}, world.tick_count)
	await _frames(20)
	var from: Vector2 = world.camera._free_pos
	_tap(KEY_J)
	var there: Vector2 = world.camera._free_pos
	_check("k5: J jumps to the alert", from.distance_to(there) > 500.0, str(from.distance_to(there)))
	_with(H, KEY_J)
	_check("k5: H+J puts the camera back", world.camera._free_pos.distance_to(from) < 5.0, str(world.camera._free_pos.distance_to(from)))
	_reach(1)
	world.camera.look_at_point(home)
	await _frames(70)
	from = world.camera._free_pos
	_with(KEY_SHIFT, KEY_J)
	_check("k5: Shift+J is J now and jumps", world.camera._free_pos.distance_to(from) > 500.0, str(world.camera._free_pos.distance_to(from)))
	# Layout B: the second meanings of Y, F and V.
	await _card_page("base")
	var next := world.orders.next_id
	_with(H, KEY_Y)
	var preset := str((world.orders.last_submitted.get("settings", {}) as Dictionary).get("preset", ""))
	_check("k5: H+Y steps the deputy's preset", world.orders.next_id == next + 1 and str(world.orders.last_submitted.get("kind", "")) == OrderKinds.DEPUTY and preset != "off" and preset != "balanced", preset)
	_reach(world.orders.next_id - next)
	# The plain key puts the deputy off again.
	await _card_page("base")
	_tap(KEY_Y)
	await _card_page("base")
	ov.disarm()
	_with(H, KEY_F)
	var need: String = world.command.torpedo_research_blocker(team)
	_check("k5: H+F is the torpedo tool", ov.tool == "torpedo" or (need != "" and ov.tool == "" and ov.result_text == need), "tool=%s said=%s" % [ov.tool, ov.result_text])
	ov.disarm()
	_select([all[0].id])
	await _card_page("orders")
	_with(H, KEY_V)
	_check("k5: H+V opens the position pick", card._open == "pop", card._open)
	# Layouts A and C: the second meaning of Z.
	for row: Array in [["A", OrderKinds.SET_FORMATION], ["C", OrderKinds.STOP]]:
		KeyMap.set_preset("home_layout", str(row[0]))
		_select([all[0].id])
		await _card_page("orders")
		next = world.orders.next_id
		_with(H, KEY_Z)
		_check("k5: layout %s H+Z gives %s" % [row[0], row[1]], world.orders.next_id > next and str(world.orders.last_submitted.get("kind", "")) == str(row[1]), str(world.orders.last_submitted.get("kind", "")))
		_reach(world.orders.next_id - next)
		await _ticks(3)
	ov.clear_selection()
	_case_end("k5")


func _k7() -> void:
	var cam := world.camera
	_word("grave")
	world.speed.set_factor(1.0)
	_tap(H)
	_check("k7: ` alone leaves the speed", world.speed.factor == 1.0, str(world.speed.factor))
	# A zoom in the middle of the allowed range, so both keys have room.
	var lim := cam.zoom_limits()
	cam.target_zoom = sqrt(lim.x * lim.y)
	await _frames(3)
	var zoom_was: float = cam.target_zoom
	_down(H)
	_down(KEY_MINUS)
	await _frames(10)
	_up(KEY_MINUS)
	var slow: float = world.speed.factor
	_check("k7: H+minus is slower", slow < 1.0, str(slow))
	_check("k7: and the zoom is left alone", is_equal_approx(cam.target_zoom, zoom_was), "%s %s" % [zoom_was, cam.target_zoom])
	_down(KEY_EQUAL)
	await _frames(10)
	_up(KEY_EQUAL)
	_up(H)
	_check("k7: H+equals is faster", world.speed.factor > slow, str(world.speed.factor))
	_check("k7: and the zoom is left alone again", is_equal_approx(cam.target_zoom, zoom_was), "%s %s" % [zoom_was, cam.target_zoom])
	_down(KEY_MINUS)
	await _frames(10)
	_up(KEY_MINUS)
	_check("k7: minus without H still zooms", cam.target_zoom < zoom_was, "%s %s" % [zoom_was, cam.target_zoom])
	_reach(2)
	_case_end("k7")


func _focus_lost() -> void:
	get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	Input.flush_buffered_events()


## Each way the hold key could stay down after it was let go: a press of 1 must then queue one. First H+1 must fill, or
## the way was never tried.
func _k9(all: Array[Squad]) -> void:
	_word("grave")
	_down(H)
	_check("k9: H down fills (before the focus loss)", _orders_of(_tap.bind(KEY_1)) == RtsHulls.DEPTH_SHIPS)
	_focus_lost()
	_check("k9: after a lost focus 1 queues one", _orders_of(_tap.bind(KEY_1)) == 1)
	var echo := _ev(H, true)
	echo.echo = true
	_send(echo)
	_check("k9: an echo of H after the loss does not take it up again", _orders_of(_tap.bind(KEY_1)) == 1)
	_up(H)
	# A panel opened and closed over the release.
	_down(H)
	_tap(KEY_F12)
	_check("k9: H+F12 opens the help", hud._any_panel_open())
	_up(H)
	_tap(KEY_F12)
	_check("k9: released under the help, 1 queues one", not hud._any_panel_open() and _orders_of(_tap.bind(KEY_1)) == 1)
	# The note box.
	_down(H)
	_tap(KEY_F9)
	_check("k9: F9 opens the note box with H down", hud._note_is_open())
	_up(H)
	_tap(KEY_ESCAPE)
	await _frames(3)
	_check("k9: released in the note box, 1 queues one", not hud._note_is_open() and _orders_of(_tap.bind(KEY_1)) == 1)
	# A paused match.
	var g := hud.command_view.groups
	g.fake_ms = 50000
	_join_f1([all[0].id])
	_tap(KEY_P)
	await _frames(3)
	_check("k9: P pauses", hud.panels.command_paused)
	_select([all[1].id])
	g.fake_ms = 60000
	_down(H)
	_tap(KEY_F1)
	_check("k9: paused, H+F1 adds", g.members(1).has(all[1].id), str(g.members(1)))
	_focus_lost()
	_select([all[2].id])
	g.fake_ms = 70000
	_tap(KEY_F1)
	_check("k9: paused, after a lost focus F1 only picks", not g.members(1).has(all[2].id), str(g.members(1)))
	_up(H)
	_tap(KEY_P)
	await _frames(3)
	# The capture of the Controls page.
	var page := _new_page()
	_down(H)
	_focus_lost()
	page.begin_capture("home", "idle_next", 0, null)
	_tap(KEY_K)
	_check("k9: captured after a lost focus, K is K", KeyMap.effective_keys("home", "idle_next") == ["K"], str(KeyMap.effective_keys("home", "idle_next")))
	_up(H)
	page.free()
	_case_end("k9")


## A Controls page that writes nothing.
func _new_page() -> ControlsPage:
	var page: ControlsPage = load("res://scenes/ui/controls_page.tscn").instantiate()
	page.autosave = false
	page.save_path = "user://shiftkeys_check_page.cfg"
	add_child(page)
	return page


func _k10(all: Array[Squad]) -> void:
	KeyMap.set_keys("shared", "all_squadrons", ["Shift+K", ""])
	_word("grave")
	hud.overlay.clear_selection()
	await _frames(3)
	_with(H, KEY_K)
	var ours := RtsSelect.our_squads(world, team).size()
	_check("k10: a player's own Shift+K answers H+K", ours >= all.size() - 1 and hud.overlay.sel_squads.size() == ours, "%d of %d" % [hud.overlay.sel_squads.size(), ours])
	_reach(hud.overlay.sel_squads.size())
	# A player's own Shift+Minus on a home row, made while the hold key was off.
	_word("off")
	KeyMap.reset_to_defaults()
	KeyMap.set_keys("home", "idle_next", ["Shift+Minus", ""])
	var file := "user://shiftkeys_check_keys.cfg"
	KeyMap.save(file)
	_word("grave")
	KeyMap.load_from(file)
	_check("k10: a player's own Shift+Minus survives grave", KeyMap.effective_keys("home", "idle_next") == ["Shift+Minus"] and KeyMap.last_dropped == 0, "%s dropped %d" % [KeyMap.effective_keys("home", "idle_next"), KeyMap.last_dropped])
	_check("k10: and the slower key goes without it", KeyMap.effective_keys("shared", "slow_motion").is_empty(), str(KeyMap.effective_keys("shared", "slow_motion")))
	# The capture. Shift+J is the alert row's key: it is taken off so the captured one is no clash.
	KeyMap.reset_to_defaults()
	KeyMap.set_keys("home", "alert_back", ["", ""])
	var page := _new_page()
	page.begin_capture("home", "idle_next", 0, null)
	_down(H)
	_tap(KEY_J)
	_up(H)
	_check("k10: H then J stores Shift+J", KeyMap.effective_keys("home", "idle_next") == ["Shift+J"], str(KeyMap.effective_keys("home", "idle_next")))
	page.begin_capture("home", "idle_next", 0, null)
	_tap(H)
	_check("k10: H alone stores nothing and the page waits on", page.capture.active and KeyMap.effective_keys("home", "idle_next") == ["Shift+J"], "%s %s" % [page.capture.active, KeyMap.effective_keys("home", "idle_next")])
	_with(KEY_SHIFT, KEY_K)
	_check("k10: a real Shift is dropped from a combination", KeyMap.effective_keys("home", "idle_next") == ["K"], str(KeyMap.effective_keys("home", "idle_next")))
	page.begin_capture("home", "idle_next", 0, null)
	_down(KEY_SHIFT)
	_up(KEY_SHIFT)
	_check("k10: Shift alone still binds", KeyMap.effective_keys("home", "idle_next") == ["Shift"], str(KeyMap.effective_keys("home", "idle_next")))
	page.free()
	_case_end("k10")


## Every built word with every key set: no two rows share a key.
func _k11() -> void:
	for w: String in ["off", "grave"]:
		KeyMap.reset_to_defaults()
		_word(w)
		var bad := []
		for home: String in ["A", "B", "C"]:
			for wing: String in ["A", "B"]:
				KeyMap.set_preset("home_layout", home)
				KeyMap.set_preset("wing_commands", wing)
				for m: String in KeyMapData.MODES:
					for c: Dictionary in KeyMap.mode_clashes(m):
						bad.append("%s%s %s/%s" % [home, wing, c["mode"], c["action"]])
				_reach(1)
		_check("k11: no clash in any key set, word %s" % w, bad.is_empty(), str(bad.slice(0, 4)))
	KeyMap.reset_to_defaults()
	_check("k11: grave's speed keys are Shift+Minus and Shift+Equal", KeyMap.effective_keys("shared", "slow_motion") == ["Shift+Minus"] and KeyMap.effective_keys("shared", "fast_motion") == ["Shift+Equal"], "%s %s" % [KeyMap.effective_keys("shared", "slow_motion"), KeyMap.effective_keys("shared", "fast_motion")])
	# The player's own Shift+Minus, in the home mode, is there before the check.
	KeyMap.set_keys("home", "idle_next", ["Shift+Minus", ""])
	var found := []
	for m: String in KeyMapData.MODES:
		for c: Dictionary in KeyMap.mode_clashes(m):
			found.append("%s/%s" % [c["mode"], c["action"]])
	_check("k11: no clash beside a player's own home Shift+Minus", found.is_empty(), str(found.slice(0, 4)))
	_case_end("k11")


func _k12() -> void:
	_word("grave")
	_check("k12: a key is written with `", KeyCodes.display("Shift+J") == "`+J" and KeyCodes.display("Ctrl+Shift+J") == "Ctrl+`+J", KeyCodes.display("Shift+J"))
	_check("k12: the lone boost key stays Shift", KeyCodes.display("Shift") == "Shift")
	_check("k12: the group row says `", str(KeyMap.row("shared", "group_1")["label"]) == "Group 1 (Ctrl sets, ` adds)", str(KeyMap.row("shared", "group_1")["label"]))
	_check("k12: the queue rows say `", str(KeyMap.row("home", "hull_1")["label"]).contains("(`: to the cap") and str(KeyMap.row("wheel", "hull_1")["label"]).contains("(`: to the cap"))
	_check("k12: the help says Hold ` to fill the queue", _help_says("Hold ` to fill the queue. Alt sets repeat."))
	_check("k12: the Add button says `", ArmyCards.detail_label("add", "F1") == "`+F1  Add selection", ArmyCards.detail_label("add", "F1"))
	var tip := str(CardState.snapshot(hud.command_view.card, "orders", "then")["tip"])
	_check("k12: the Then cell says `", tip.contains("` and a right-click"), tip)
	KeyMap.set_preset("home_layout", "C")
	var page := _new_page()
	page.show_mode("home")
	var said := false
	for c: Node in page._pickers.get_children():
		if c is Label and (c as Label).text.contains("`+Z stop"):
			said = true
	_check("k12: layout C's text says `+Z stop", said)
	page.free()
	_case_end("k12")


# --- the pilot's cases ---------------------------------------------------------------------

func _pilot() -> void:
	HumanCmd.run(world, "buy_hull", [Ships.DEFAULT_HULL])
	HumanCmd.run(world, "launch")
	await _ticks(60)
	hud._close_others(null)
	await _frames(5)
	var h := world.human
	_check("setup: the pilot flies, launched by hand", h != null and h.ship != null and is_instance_valid(h.ship) and h.ship.alive)
	if h == null or h.ship == null:
		return
	await _k0_pilot(h.ship)
	await _k6(h.ship)
	await _k5_pilot()
	await _k14()
	await _k13(h.ship)


## A player's own "Shift+" key on dock or the kit has no InputMap event under grave: the key line still names it.
func _k14() -> void:
	KeyMap.set_keys("flying", "dock", ["Shift+F", ""])
	KeyMap.set_keys("flying", "use_kit", ["Shift+R", ""])
	_word("grave")
	await _frames(3)
	var line := KeyMapText.key_line("pilot", hud)
	_check("k14: the key line names a player's own dock key", KeyMapText.key_for("dock", hud) == "`+F" and line.contains("`+F"), line)
	_check("k14: and their own kit key", KeyMapText.key_for("use_kit", hud) == "`+R" and line.contains("`+R"), line)
	_case_end("k14")


## The mouse's middle and fourth buttons while drifting (a real Shift down), and a wheel key let go with ` down.
func _k13(s: Ship) -> void:
	_word("grave")
	KeyMap.set_preset("home_layout", "B")
	var enemy: Unit = null
	for u: Unit in world.units:
		if enemy == null and u.alive and u.team != world.human_team and (u.team == Rules.HALCYON or u.team == Rules.CINDER):
			enemy = u
	if enemy != null:
		s.global_position = enemy.global_position + Vector2(500.0, 0.0)
		s.velocity = Vector2.ZERO
	await _ticks(10)
	await _frames(20)
	_check("k13: an enemy is in view", TargetKeys.nearest(world, s.global_position) != null)
	TargetKeys.clear(world)
	var mid := get_viewport().get_visible_rect().size * 0.5
	_down(KEY_SHIFT)
	_click(mid, MOUSE_BUTTON_MIDDLE)
	_check("k13: drifting, a middle click marks the target", TargetKeys.held_unit(world, s) != null)
	_button(mid, MOUSE_BUTTON_XBUTTON1, true)
	_check("k13: drifting, the fourth button takes the team wheel", hud.team_wheel.holding())
	_button(mid, MOUSE_BUTTON_XBUTTON1, false)
	_up(KEY_SHIFT)
	hud.team_wheel.cancel()
	_down(KEY_T)
	var was := hud.team_wheel.holding()
	_down(H)
	_up(KEY_T)
	_check("k13: T let go with ` down leaves no team wheel behind", was and not hud.team_wheel.holding() and not hud.team_wheel.is_open, "%s %s" % [was, hud.team_wheel.holding()])
	_up(H)
	hud.team_wheel.cancel()
	_reach(1)
	_case_end("k13")


## Load the battery of `s` so that a Vent can start, and end the one that runs.
func _load_battery(s: Ship) -> void:
	s.venting = false
	s.energy.hard = 40.0
	s.energy.value = 20.0


## Does `mod`+Z start a Vent?
func _vents(s: Ship, mod: Key) -> bool:
	_load_battery(s)
	await _ticks(3)
	_load_battery(s)
	_down(mod)
	_down(KEY_Z)
	await _ticks(3)
	var got := s.venting
	_up(KEY_Z)
	_up(mod)
	await _ticks(3)
	if got:
		_reach(1)
	return got


func _k0_pilot(s: Ship) -> void:
	_check("k0: the launch leaves the hold key off", _hold == null or str(_hold.get("word")) == "off")
	_word("off")
	KeyMap.set_preset("home_layout", "C")
	_check("k0: layout C's Vent is the InputMap's Shift+Z", _input_texts("vent") == ["Shift+Z"], str(_input_texts("vent")))
	_check("k0: Shift+Z vents", await _vents(s, KEY_SHIFT))
	_case_end("k0")


func _k6(s: Ship) -> void:
	_word("grave")
	KeyMap.set_preset("home_layout", "C")
	_check("k6: Shift+Z does not vent", not await _vents(s, KEY_SHIFT))
	_check("k6: H+Z vents", await _vents(s, H))
	_check("k6: the polled Vent has no InputMap event", _input_texts("vent").is_empty(), str(_input_texts("vent")))
	s.venting = false
	_case_end("k6")


func _k5_pilot() -> void:
	_word("grave")
	KeyMap.set_preset("wing_commands", "B")
	await _ticks(5)
	_check("k5: the range has a wing to order", hud.wing_ready())
	var next := world.orders.next_id
	_tap(KEY_N)
	_check("k5: N is the next formation", world.orders.next_id > next and str(world.orders.last_submitted.get("kind", "")) == OrderKinds.SET_FORMATION, str(world.orders.last_submitted.get("kind", "")))
	await _ticks(3)
	next = world.orders.next_id
	_with(H, KEY_N)
	_check("k5: H+N is the next fire setting", world.orders.next_id > next and str(world.orders.last_submitted.get("kind", "")) == OrderKinds.SET_STANCE, str(world.orders.last_submitted.get("kind", "")))
	_reach(world.orders.next_id - next)
	var panel := hud.get_node_or_null("PracticePanel") as PracticePanel
	_check("k5: the range has its panel", panel != null)
	if panel != null:
		var was := panel.is_open()
		_with(H, KEY_O)
		await _frames(3)
		_check("k5: H+O opens or closes the practice panel", panel.is_open() != was, "%s -> %s" % [was, panel.is_open()])
	_case_end("k5")
