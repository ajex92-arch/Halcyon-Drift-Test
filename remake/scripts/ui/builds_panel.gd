class_name BuildsPanel
extends Control
## WHAT THIS IS: the Saved builds screen, opened from the start card: a named set of parts for
## each ship type, to plan with. Nothing is bought here and no match reads it.
##
## HOW IT WORKS: it covers the start screen. Three columns: the ship ("<" name ">") with its
## saved names; a group of part buttons for each place of the hull ("Nothing" first), the one
## column that scrolls; and what the picks change against the stock ship, with the list price.
## Under them the name field and New, Save, Remove, Back. The file (BuildsFile) is read when the
## screen opens and after a save or a remove, never each frame. Picks that differ from what was
## last opened or saved are never dropped without the ask "Keep editing" or "Drop changes". The
## keys are the "builds" rows of the key list (KeyMapData), Esc, and the player's own cancel key
## where it is none of those rows; while the name field has the focus only save and Esc act.
##
## WHO USES IT: ui/start_screen.gd (it adds and frees it) and tests/builds_screen_check.gd.

## Back was taken: the start screen frees the panel.
signal closed

## The builds file (a check names its own before the panel joins the tree).
var path := BuildsFile.PATH
## The ship shown, and the parts picked for it: slot id -> part id.
var hull: String = Ships.HANGAR_LIST[0]
var picks := {}   # slot id -> part id; a slot with Nothing is not in it
## The stored name of the saved build that is open, or null.
var selected: Variant = null
## The name field.
var name_edit: LineEdit
## The saved-name buttons, in list order.
var name_buttons: Array = []
## Slot id -> part id ("" for Nothing) -> its button.
var part_buttons := {}
## The ask's cover over the whole screen.
var ask_box: Control

var _order: Array = []   # the picks in the order picked
var _baseline := {}   # the picks as last opened or saved
var _builds: Array = []   # every build of the file, as loaded
var _lines: Array = []   # "Since you saved it"
var _place := 0   # the place the part keys act on
var _marked: Array = []   # that place's heading and buttons
var _scroll: ScrollContainer   # the middle column
var _ship: Label   # the ship's name between the arrows
var _names: VBoxContainer   # holds the saved-name buttons
var _fitted: Label   # "1 of 2 fitted"
var _groups: VBoxContainer   # holds the places and their part buttons
var _right: VBoxContainer   # holds what changes against the stock ship, the price and the notes
var _status: Label   # why the last thing did not happen
var _ask_words: Label   # the ask's question
var _ask_yes: Button   # the ask's first button
var _ask_no: Button   # the ask's second button
var _ask_action := Callable()   # what the first button does


## Cover the screen, read the file and show the first ship.
func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_layout()
	var notes := _load()
	_fresh()
	# A build of a ship that is gone stands under no ship here, so it is counted once, on opening.
	var gone := _builds.filter(func(e: Dictionary) -> bool: return not Ships.HANGAR_LIST.has(e["build"]["hull"])).size()
	if gone > 0:
		notes += ("\n" if notes != "" else "") + "%d saved build(s) belong to a ship that is not in the game any more." % gone
	_status.text = notes


# --- the layout ------------------------------------------------------------------------

## Make every control once; _show() fills the columns.
func _build_layout() -> void:
	add_child(_cover(1.0))   # opaque: the start card must not shine through
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 24)
	add_child(margin)
	var col := UiKit.vbox(10)
	margin.add_child(col)
	col.add_child(UiKit.label("Saved builds", 22))
	var columns := UiKit.hbox(20)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(columns)
	# Left: the ship and its saved names.
	var left := UiKit.vbox(8)
	left.custom_minimum_size.x = 250.0
	columns.add_child(left)
	var ship_row := UiKit.hbox(6)
	left.add_child(ship_row)
	ship_row.add_child(UiKit.button("<", _turn_ship.bind(-1)))
	_ship = UiKit.label("", 17)
	_ship.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ship.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ship_row.add_child(_ship)
	ship_row.add_child(UiKit.button(">", _turn_ship.bind(1)))
	_names = UiKit.vbox(4)
	left.add_child(_names)
	# Middle: the places of the hull.
	var middle := UiKit.vbox(8)
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(middle)
	_fitted = UiKit.label("", 15)
	middle.add_child(_fitted)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	middle.add_child(_scroll)
	_groups = UiKit.vbox(10)
	_groups.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_groups)
	# Right: stock against planned.
	_right = UiKit.vbox(6)
	_right.custom_minimum_size.x = 390.0
	columns.add_child(_right)
	_status = UiKit.label("", 13, UiKit.accent(), true)
	col.add_child(_status)
	var bottom := UiKit.hbox(8)
	col.add_child(bottom)
	bottom.add_child(UiKit.label("Name", 13, Palette.MIST))
	name_edit = LineEdit.new()
	name_edit.max_length = BuildsFile.NAME_MAX
	name_edit.custom_minimum_size.x = 300.0
	bottom.add_child(name_edit)
	bottom.add_child(UiKit.button("New", _new_build))
	bottom.add_child(UiKit.button("Save", _save.bind(false)))
	bottom.add_child(UiKit.button("Remove", _remove))
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(gap)
	bottom.add_child(UiKit.button("Back", _back))
	# The ask, over everything: it takes every click.
	ask_box = Control.new()
	ask_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ask_box.visible = false
	add_child(ask_box)
	ask_box.add_child(_cover(0.7))
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ask_box.add_child(centre)
	var box := UiKit.panel(20)
	centre.add_child(box)
	var words := UiKit.vbox(12)
	box.add_child(words)
	_ask_words = UiKit.label("", 17)
	words.add_child(_ask_words)
	var answers := UiKit.hbox(10)
	words.add_child(answers)
	_ask_yes = UiKit.button("", _answer.bind(true))
	_ask_no = UiKit.button("", _answer.bind(false))
	answers.add_child(_ask_yes)
	answers.add_child(_ask_no)


## A dark sheet over the whole screen that takes the clicks under it (`alpha` 1 hides what is under).
func _cover(alpha: float) -> ColorRect:
	var c := ColorRect.new()
	c.color = Palette.with_alpha(Palette.VOID, alpha)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c


# --- showing ---------------------------------------------------------------------------

## Is the switch parts_wave on for the buyer?
func _wave() -> bool:
	return Game.variant_for(Game.human_team, "parts_wave") == "on"


## Are the paid guns on sale to the buyer?
func _guns() -> bool:
	return PilotProfileShop.guns_switch_on(Game.human_team)


## The loaded builds of the ship shown.
func _saved() -> Array:
	return _builds.filter(func(e: Dictionary) -> bool: return e["build"]["hull"] == hull)


## The parts picked in every slot but `sid`.
func _others(sid: String) -> Array:
	return picks.keys().filter(func(s: String) -> bool: return s != sid).map(func(s: String) -> String: return picks[s])


## The build as picked.
func _build() -> Dictionary:
	return {"v": 1, "hull": hull, "parts": picks.duplicate(), "order": _order.duplicate(), "name": name_edit.text, "role": "ship", "tags": []}


## Take every child of `box` off.
func _clear(box: Node) -> void:
	for c: Node in box.get_children():
		box.remove_child(c)
		c.queue_free()


## Make the three columns again from the state (the name field is left as it is).
func _show() -> void:
	_ship.text = String(Ships.HULLS[hull]["label"])
	_clear(_names)
	name_buttons = []
	var saved := _saved()
	for i in saved.size():
		var title: String = saved[i]["name"]
		var b := UiKit.button(title, _open_saved.bind(i), 30.0)
		b.toggle_mode = true
		b.set_pressed_no_signal(selected == title)
		b.clip_text = true
		_names.add_child(b)
		name_buttons.append(b)
	_clear(_groups)
	part_buttons = {}
	var places := BuildsPlan.slots(hull, _wave(), _guns())
	_place = clampi(_place, 0, maxi(places.size() - 1, 0))
	_fitted.text = "%d of %d fitted" % [picks.size(), Modules.MAX_PER_SHIP]
	if places.is_empty():
		_groups.add_child(UiKit.label("No parts for this ship right now.", 14, Palette.MIST))
	for i in places.size():
		var sid: String = places[i]["id"]
		var title := "%s slot" % String(places[i]["kind"]).capitalize()
		if places[i]["kind"] == "utility":
			title += " " + sid.right(1)
		var heading := UiKit.label(("> " if i == _place else "") + title, 13, UiKit.accent() if i == _place else Palette.MIST)
		_groups.add_child(heading)
		var flow := HFlowContainer.new()
		_groups.add_child(flow)
		if i == _place:
			_marked = [heading, flow]
		part_buttons[sid] = {}
		for pid: String in [""] + BuildsPlan.choices(hull, sid, _wave(), _guns(), _others(sid)):
			var b := UiKit.button("Nothing" if pid == "" else String(Parts.ROWS[pid]["label"]), _pick.bind(sid, pid), 32.0)
			b.toggle_mode = true
			b.set_pressed_no_signal(String(picks.get(sid, "")) == pid)
			if pid != "":
				b.tooltip_text = String(Parts.ROWS[pid]["blurb"])
			flow.add_child(b)
			part_buttons[sid][pid] = b
	_clear(_right)
	_line("What changes against the stock ship", Palette.MIST)
	var build := _build()
	for c: Array in BuildsPlan.changes(build):
		if c[1] == "":
			_line(c[0], Palette.ICE)
		else:
			_line("%s  -  %s" % c, Palette.REPAIR if c[1] == "better" else Palette.DANGER)
	_line("Ship and parts: %d" % int(Fit.value(build)), Palette.ICE)
	if Tech.ship_unlock_label(hull) != "":
		# A facility is built; only research is researched.
		var verb := "builds" if String(Ships.HULLS[hull]["unlock"]).begins_with("fac:") else "researches"
		_line("Needs %s (the Admiral %s it)" % [Tech.ship_unlock_label(hull), verb], UiKit.accent())
	if not _lines.is_empty():
		_line("Since you saved it", Palette.MIST)
		for text: String in _lines:
			_line(text, UiKit.accent())


## One wrapping line of the right column.
func _line(text: String, color: Color) -> void:
	var l := UiKit.label(text, 14, color, true)
	UiKit.pin_width(l, 390.0)
	_right.add_child(l)


# --- what the buttons and keys do --------------------------------------------------------

## Read the file again; returns the file's own notes, one a line.
func _load() -> String:
	var got := BuildsFile.load_file(path)
	_builds = got["builds"]
	return "\n".join(PackedStringArray(got["notes"].map(func(n: Dictionary) -> String: return n["msg"])))


## The ship's label and the lowest number no saved name of it has.
func _default_name() -> String:
	return BuildsPlan.next_name(String(Ships.HULLS[hull]["label"]), _saved().map(func(e: Dictionary) -> String: return e["name"]))


## The ship with nothing picked and nothing open.
func _fresh() -> void:
	picks = {}
	_order = []
	_baseline = {}
	selected = null
	_lines = []
	_place = 0
	name_edit.text = _default_name()
	_status.text = ""
	_show()


## Let the name field go, so that the keys act again.
func _unfocus() -> void:
	if name_edit.has_focus():
		name_edit.release_focus()


## Do `go`, which would replace the picks: at once when they are as last opened or saved, else after an ask.
func _guard(go: Callable) -> void:
	if picks == _baseline:
		_unfocus()
		go.call()
	else:
		_ask("Unsaved picks", "Drop changes", "Keep editing", go)


## Ask `text`; the first button does `action`, the second nothing.
func _ask(text: String, yes: String, no: String, action: Callable) -> void:
	_unfocus()
	_ask_words.text = text
	_ask_yes.text = yes
	_ask_no.text = no
	_ask_action = action
	ask_box.visible = true
	_show()   # a pressed name button goes back up


## An answer of the ask was taken.
func _answer(yes: bool) -> void:
	ask_box.visible = false
	if yes:
		_ask_action.call()


## The arrows: the ship before or after, with nothing picked.
func _turn_ship(step: int) -> void:
	_guard(func() -> void:
		hull = Ships.HANGAR_LIST[wrapi(Ships.HANGAR_LIST.find(hull) + step, 0, Ships.HANGAR_LIST.size())]
		_fresh())


## Open saved name number `i` of this ship: set its parts and list what changed.
func _open_saved(i: int) -> void:
	var entry: Dictionary = _saved()[i]
	_guard(func() -> void:
		var got := BuildsPlan.open(entry, _wave(), _guns())
		picks = got["picks"]
		_order = got["order"]
		_lines = got["lines"]
		_baseline = picks.duplicate()
		selected = entry["name"]
		name_edit.text = entry["name"]
		_status.text = ""
		_show())


## Put part `pid` ("" is Nothing) in slot `sid`, unless the rules refuse it.
func _pick(sid: String, pid: String) -> void:
	_unfocus()
	var why := "" if pid == "" else BuildsPlan.refusal(hull, _others(sid), pid)
	_status.text = why
	if why == "":
		_order.erase(picks.get(sid, ""))
		picks.erase(sid)
		if pid != "":
			picks[sid] = pid
			_order.append(pid)
	_show()


## Keep the picks, let go of the saved name, and offer the next free number.
func _new_build() -> void:
	_unfocus()
	selected = null
	_lines = []
	name_edit.text = _default_name()
	_status.text = ""
	_show()


## Save under the name field's name; a name that is there asks first. The list is read again.
func _save(replace: bool) -> void:
	_unfocus()
	var title := name_edit.text
	var res := BuildsFile.save_build(title, _build(), replace, path)
	var notes := _load()
	if res["err"] == "exists":
		_ask("%s already exists" % title.strip_edges(), "Replace", "Cancel", _save.bind(true))
		return
	if res["err"] == "" or res["err"] == BuildsFile.UNCHECKED:
		selected = title.strip_edges()
		_baseline = picks.duplicate()
		_lines = []
	_status.text = res["err"] if res["err"] != "" else notes
	_show()


## Remove the open saved build (by its stored name, whatever the name field says), after an ask.
func _remove() -> void:
	if selected == null:
		_status.text = "Open a saved build to remove it"
		return
	var title: String = selected
	_ask("Remove %s?" % title, "Remove", "Cancel", func() -> void:
		var err := BuildsFile.remove_build(title, hull, path)
		var notes := _load()
		if err == "" or err == BuildsFile.REMOVED_UNCHECKED:
			# The picks are saved nowhere now: they count as unsaved unless they are the stock ship.
			_baseline = {}
			selected = null
			_lines = []
			name_edit.text = _default_name()
		_status.text = err if err != "" else notes
		_show())


## Leave the screen.
func _back() -> void:
	_guard(func() -> void: closed.emit())


## Up and Down: open the saved name before or after the open one.
func _step_name(step: int) -> void:
	var saved := _saved()
	if saved.is_empty():
		return
	var at := saved.map(func(e: Dictionary) -> String: return e["name"]).find(selected) if selected != null else -1
	_open_saved(wrapi(at + step, 0, saved.size()) if at >= 0 else (0 if step > 0 else saved.size() - 1))


## W and S: the place before or after; A and D: its part before or after.
func _step(place: int, part: int) -> void:
	var places := BuildsPlan.slots(hull, _wave(), _guns())
	if places.is_empty():
		return
	_place = wrapi(_place + place, 0, places.size())
	if part == 0:
		_show()
	else:
		var sid: String = places[_place]["id"]
		var ids: Array = [""] + BuildsPlan.choices(hull, sid, _wave(), _guns(), _others(sid))
		_pick(sid, ids[wrapi(ids.find(picks.get(sid, "")) + part, 0, ids.size())])
	_into_view()


## Scroll the marked place into view, once the column has laid itself out again.
func _into_view() -> void:
	for _i in 2:
		await get_tree().process_frame
	for c: Control in _marked:
		if is_instance_valid(c):
			_scroll.ensure_control_visible(c)


## The keys, before the name field sees them. A key with Alt is never one of these (Alt+Enter stays full screen).
func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.alt_pressed:
		return
	var id := ""
	for r: Dictionary in KeyMap.rows("builds"):
		if BuildsPlan.key_is(k, "builds", r["id"]):
			id = r["id"]
	# Esc is always cancel here. The player's own "cancel" key is one too where it takes nothing: a key of this screen
	# keeps its own work, and a letter typed in the name field is a letter.
	var escape := k.keycode == KEY_ESCAPE or k.physical_keycode == KEY_ESCAPE
	if id == "" and (escape or (not name_edit.has_focus() and BuildsPlan.key_is(k, "shared", "cancel"))):
		id = "cancel"
	if id == "" or (name_edit.has_focus() and id != "save" and id != "cancel"):
		return
	get_viewport().set_input_as_handled()
	if k.echo:
		return
	if ask_box.visible:
		if id == "save" or id == "cancel":
			_answer(id == "save")
		return
	match id:
		"ship_prev": _turn_ship(-1)
		"ship_next": _turn_ship(1)
		"name_prev": _step_name(-1)
		"name_next": _step_name(1)
		"place_prev": _step(-1, 0)
		"place_next": _step(1, 0)
		"part_prev": _step(0, -1)
		"part_next": _step(0, 1)
		"new": _new_build()
		"save": _save(false)
		"remove": _remove()
		"name_field":
			name_edit.grab_focus()
			name_edit.edit()
			name_edit.select_all()
		"cancel":
			if name_edit.has_focus():
				name_edit.release_focus()
			else:
				_back()
