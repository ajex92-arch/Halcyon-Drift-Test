class_name WingStrip
extends Control
## WHAT THIS IS: the small strip above the pilot's ship readout that shows the wing: one chip for each of
## the three places in the wing (the hull's short name and a thin hull bar), and a "Wing" button at its left
## that opens the order wheel for a player who has no order key to hold. A chip says how the wingman is doing:
## its name is bright while it is in its place and grey while it is catching up, regrouping or going home; its
## border takes the interface colour while an attack, a guard or a hold stands (an attack only while some wingman
## carries it out, attack_carried(); a guard only while the guarded ship is there); the bar goes to the danger
## colour with the danger triangle below 35 percent hull; the triangle also marks a wingman with an open breach (the damage
## model on); a place with no wingman is a hollow chip with a dash. With the switch aiw_wing on "home" a wingman that
## flies home hurt, or with every engine out, keeps its name in grey with a small repair sign (a plus), and the player
## hears of the trip: a pop-up that names the ship as it begins and one when it starts again (all the words of the
## trip are here), and one short quiet sound as it leaves (one for departures close together, SOUND_WINDOW).
##
## HOW IT WORKS: it is a child of the ship readout (ShipStatus), so it sits over it, moves with it when the
## layout shifts it sideways, and is hidden with it. Hud._refresh() calls refresh() ten times a second: it
## shows the strip only when the human flies a ship, has a wing and no big panel is open, and redraws it. The
## chips are drawn in code in _draw() (a handful of commands). confirm() starts the one 120 ms pulse of the
## border in ICE that says an order was carried out (never repeated, and at most one in 334 ms: the flash
## table row "wing confirm").
##
## WHO USES IT: Hud.setup() makes it and Hud._refresh() refreshes it and lets it watch the flights home
## (watch_repairs(), also while the strip does not show); Hud.wing_command() asks it to confirm; Hud asks it what a
## launch was (repaired_back()); HudLayout reads whether it shows to lift the pop-up hint above it; HelpPanel takes
## HELP_HOME from it. It reads World.squads (the records) and, for the flights home, the wingmen's brains.

## Width of one chip (pixels): wide enough for a wingman's name with the danger triangle at its left and the repair sign
## at its right, neither over the name.
const CHIP_W := 86.0
## Height of the strip, chips and button (pixels).
const CHIP_H := 26.0
## Space between two chips (pixels).
const GAP := 6.0
## Width of the Wing button (pixels).
const BUTTON_W := 40.0
## How far above the ship readout's top edge the strip sits (pixels).
const LIFT := 6.0
## The text size of a chip (pixels).
const TEXT_SIZE := 14
## How long (milliseconds) the confirm pulse lasts.
const PULSE_MS := 120
## The shortest gap (milliseconds) between two confirm pulses: three a second at most.
const PULSE_GAP_MS := 334
## A hull bar below this fraction turns to the danger colour.
const LOW_HULL := 0.35
## The height of a chip's hull bar (pixels).
const BAR_H := 2.0

## The words of a wingman's flight home (the switch aiw_wing). The pop-ups name the ship (the designer's choice); the Help
## sentence below is a DRAFT (the designer's to read).
## The pop-up as wingmen of the player turn home hurt or without an engine; their ships' short names go in (name_list()).
const HOME := "%s flying home for repairs"
## The pop-up when they start again while the others fly, in place of "Wing launched (1)"; the names go in.
const BACK_REPAIRED := "%s back, repaired"
## The side of the repair sign (pixels): a plus of two lines SIGN_LINE thick, centred SIGN_IN pixels in from the chip's
## right edge and SIGN_IN below its top (DRAFT).
const SIGN_SIDE := 8.0
## The thickness of the repair sign's two lines (pixels).
const SIGN_LINE := 2.0
## How far the repair sign's centre lies from the chip's right edge and from its top (pixels).
const SIGN_IN := 5.0
## A flight home that begins within this many match seconds of the last one that sounded is silent (GUESS).
const SOUND_WINDOW := 10.0
## Behind the Help's "Wingmen" paragraph (HelpPanel.page_text() adds it, marks() fills {hurt_home}).
const HELP_HOME := " Below {hurt_home}% ship function a wingman flies home by itself and comes back repaired when you launch or pass your mothership. Under Cover me, Attack my target, Guard that ship or Hold here it stays, unless all its engines are out."

## The HUD this belongs to.
var hud: Hud
## The "Wing" button.
var button: Button
## When the confirm pulse began (Time.get_ticks_msec()), or -10000.
var _pulse_at := -10000
## What each chip shows, refreshed every tenth of a second: for slot 0 to 2 a Dictionary {state, name, hull, in_slot, leak,
## repair}.
var chips: Array = [{}, {}, {}]
## True when the standing order is an attack, a guard or a hold (the borders take the interface colour).
var marked := false
## What _draw() last drew on each chip, for a check to read: {} for an empty place, else {"name_color", "name_rect",
## "danger_rect" (when the triangle is drawn), "sign" (when the repair plus is drawn)}.
var drawn: Array = [{}, {}, {}]
## For each place in the wing (slot_index) whose flight home has been said: the uid of the ship it was said for.
var _said := {}
## The uid of the player's ship at the last watch_repairs() (another one is a new launch).
var _own_uid := -1
## The wingmen's ships (uid -> true) whose flight home has had its sound, or was silent for the window. The player's own
## launch does not clear it; a ship that turns round is taken out.
var _sounded := {}
## The match time of the last flight home that sounded.
var _sounded_at := -INF


## `names` as words, those of a kind counted (DRAFT): "Fighter", "Fighter and Bomber", "Scout, Fighter and Bomber",
## "2 Fighters", "Scout and 2 Fighters".
static func name_list(names: PackedStringArray) -> String:
	var counts := {}
	for n: String in names:
		counts[n] = int(counts.get(n, 0)) + 1
	var said := PackedStringArray()
	for n: String in counts:
		said.append(n if int(counts[n]) == 1 else "%d %ss" % [int(counts[n]), n])
	if said.size() < 2:
		return ", ".join(said)
	return "%s and %s" % [", ".join(said.slice(0, said.size() - 1)), said[said.size() - 1]]


## Called by Hud.setup(): remember the HUD, make the button and put the strip above the readout.
func setup(h: Hud) -> void:
	hud = h
	mouse_filter = Control.MOUSE_FILTER_STOP
	var total := BUTTON_W + GAP + CHIP_W * 3.0 + GAP * 2.0
	custom_minimum_size = Vector2(total, CHIP_H)
	size = Vector2(total, CHIP_H)
	# The three chips are centred over the readout; the button hangs at their left.
	var chips_w := CHIP_W * 3.0 + GAP * 2.0
	position = Vector2((ShipStatus.W - chips_w) * 0.5 - (BUTTON_W + GAP), -(CHIP_H + LIFT))
	button = UiKit.button("Wing", func() -> void: hud.wing_wheel_toggle(), CHIP_H)
	button.custom_minimum_size = Vector2(BUTTON_W, CHIP_H)
	button.size = Vector2(BUTTON_W, CHIP_H)
	button.position = Vector2.ZERO
	button.add_theme_font_size_override("font_size", TEXT_SIZE)
	button.tooltip_text = "Wing orders: click, then pick an order. Or hold X, or tap it with the mouse on an enemy, one of your big ships or empty space."
	for sb_name: String in ["normal", "hover", "pressed", "focus"]:
		var sb := button.get_theme_stylebox(sb_name)
		if sb is StyleBoxFlat:
			var flat := (sb as StyleBoxFlat).duplicate() as StyleBoxFlat
			flat.content_margin_left = 2.0
			flat.content_margin_right = 2.0
			flat.content_margin_top = 2.0
			flat.content_margin_bottom = 2.0
			button.add_theme_stylebox_override(sb_name, flat)
	add_child(button)
	visible = false


## The place of chip `i` (0 to 2) inside the strip (pixels).
func chip_rect(i: int) -> Rect2:
	return Rect2(BUTTON_W + GAP + float(i) * (CHIP_W + GAP), 0.0, CHIP_W, CHIP_H)


## Is wingman ship `s` on its way home to be repaired? Its brain says home, and it is there for its hull or because
## every engine is out. (The record says home alike for a dead leader and a stray, and `low_home` alone is true for a
## wingman an order keeps out too.)
static func flying_to_repair(s: Ship) -> bool:
	var b := s.controller as WingmanAI
	return b != null and b.mode == "home" and (b.low_home or (HurtRule.on(s) and HurtRule.engines_out(s)))


## Say each flight home of the player's wingmen once, with the switch aiw_wing on "home" for their team. Nothing while
## the player has no ship (one still on its way at the next launch is said then). A flight home also sounds once
## ("wing_repair"), however often it is said: at most one sound a refresh and one in SOUND_WINDOW match seconds, and none
## with the pop-ups (the end screen). Hud._refresh() calls it.
func watch_repairs() -> void:
	var w := hud.world
	var h := w.human
	if h == null or w.human_role != "pilot" or Game.variant_for(h.team, "aiw_wing") != "home":
		return
	if h.ship == null or not is_instance_valid(h.ship) or not h.ship.alive:
		return
	if h.ship.uid != _own_uid:
		_own_uid = h.ship.uid
		_said.clear()
	var lead := Squads.lead_record(w, h.team, h.slot)
	if lead == null:
		return
	var names := PackedStringArray()
	var unheard := false
	for rec: Squad in Squads.wing_records(w, lead.wing_id):
		var crew := Squads.crew_of(w, rec)
		if crew == null:
			_said.erase(rec.slot_index)
			continue
		# (A docked one is kept: it may come back repaired.)
		if crew.ship == null or not is_instance_valid(crew.ship) or not crew.ship.alive:
			continue
		var ship: Ship = crew.ship
		if flying_to_repair(ship):
			if _said.get(rec.slot_index, 0) != ship.uid:
				_said[rec.slot_index] = ship.uid
				names.append(Formations.short_hull(rec.hull_id))
			if not _sounded.has(ship.uid):
				_sounded[ship.uid] = true
				unheard = true
		else:
			# The same ship has turned round: its next flight home is a new one.
			_sounded.erase(ship.uid)
			if _said.get(rec.slot_index, 0) == ship.uid:
				_said.erase(rec.slot_index)
	if not names.is_empty():
		hud.toast(HOME % name_list(names))
	# (A match time earlier than the last sound is a new clock. A silent flight home does not start the window again.)
	if unheard and hud.end_screen == null and (w.time < _sounded_at or w.time - _sounded_at >= SOUND_WINDOW):
		_sounded_at = w.time
		Events.cue.emit(Sfx.WING_REPAIR, Vector2.ZERO)


## A wingman of the player's wing has launched: the short names of those whose flight home was said and who fly another
## ship now (they are back, repaired; those places are forgotten). In the first second of the player's own launch they are
## forgotten too but the answer is empty (they start with the player); one still on its way is kept, so it is not said
## twice. Empty, and all is forgotten, while the player has no ship, and always without the switch aiw_wing on "home".
func repaired_back() -> PackedStringArray:
	var w := hud.world
	var h := w.human
	var back := PackedStringArray()
	if Game.variant_for(h.team, "aiw_wing") != "home" or h.ship == null or not is_instance_valid(h.ship) or not h.ship.alive:
		_said.clear()
		return back
	var lead := Squads.lead_record(w, h.team, h.slot)
	for rec: Squad in Squads.wing_records(w, lead.wing_id):
		var crew := Squads.crew_of(w, rec)
		if not _said.has(rec.slot_index) or crew == null or crew.ship == null or not is_instance_valid(crew.ship) or not crew.ship.alive:
			continue
		if crew.ship.uid != _said[rec.slot_index]:
			_said.erase(rec.slot_index)
			back.append(Formations.short_hull(rec.hull_id))
	return back if w.time - h.ship.launched_at > 1.0 else PackedStringArray()


## Does some wingman of the wing of record `lead` carry out a standing attack? False only with the switch aiw_wing on
## "home" for the team while none of the wing's flying wingmen is doing anything but flying home. The strip's border and
## WingMarks' brackets show the attack only while this holds.
static func attack_carried(w: World, lead: Squad) -> bool:
	if Game.variant_for(lead.team, "aiw_wing") != "home":
		return true
	for rec: Squad in Squads.wing_records(w, lead.wing_id):
		var crew := Squads.crew_of(w, rec)
		if crew == null:
			continue
		var s: Variant = crew.ship
		if s == null or not is_instance_valid(s) or not (s as Ship).alive:
			continue
		var brain := (s as Ship).controller as WingmanAI
		if brain == null or brain.mode != "home":
			return true
	return false


## Look at the wing and redraw: shown only with a ship, a wing, no big panel open and no end screen.
func refresh() -> void:
	var w := hud.world
	var lead: Squad = null
	if w.human != null and w.human_role == "pilot" and w.human.ship != null and is_instance_valid(w.human.ship) and w.human.ship.alive:
		lead = Squads.lead_record(w, w.human.team, w.human.slot)
	if lead == null or hud.end_screen != null or hud._any_panel_open() or not Squads.wing_alive(w, lead.wing_id):
		visible = false
		return
	visible = true
	var kind := str(lead.order.get("kind", ""))
	marked = (kind == OrderKinds.ATTACK and attack_carried(w, lead)) or kind == OrderKinds.HOLD \
			or (kind == OrderKinds.GUARD and w.orders.unit_by_uid(int(lead.order.get("target", 0))) != null)
	for i in 3:
		chips[i] = {}
	for rec: Squad in Squads.wing_records(w, lead.wing_id):
		if rec.slot_index < 0 or rec.slot_index > 2:
			continue
		chips[rec.slot_index] = _chip_of(w, rec)
	queue_redraw()


## What chip shows for record `rec`: {} for a wingman that is gone, else its state, name, hull fraction,
## whether it is in its place, whether it has an open breach and whether it is flying home for repairs.
func _chip_of(w: World, rec: Squad) -> Dictionary:
	var crew := Squads.crew_of(w, rec)
	if crew == null:
		return {}
	var hull := 0.0
	var flying := false
	var leak := false
	var s: Variant = crew.ship
	if s != null and is_instance_valid(s) and (s as Ship).alive:
		hull = (s as Ship).hull_frac()
		flying = true
		leak = (s as Ship).air_crew != null and not (s as Ship).air_crew.open.is_empty()
	var state := "flying"
	if not flying:
		state = "docked"
	elif rec.state == Squads.STATE_HOME:
		state = "home"
	var repair := flying and Game.variant_for(rec.team, "aiw_wing") == "home" and flying_to_repair(s as Ship)
	return {"state": state, "name": Formations.short_hull(rec.hull_id), "hull": hull, "leak": leak, "repair": repair,
		"in_slot": bool(rec.engine.get("in_slot", false)) and not bool(rec.engine.get("catching", false))}


## Where the repair sign of chip `i` (0 to 2) lies inside the strip (pixels): the top right corner of the chip, away from
## the danger triangle at its left.
func repair_sign_rect(i: int) -> Rect2:
	var r := chip_rect(i)
	var centre := Vector2(r.end.x - SIGN_IN, r.position.y + SIGN_IN)
	return Rect2(centre - Vector2(SIGN_SIDE, SIGN_SIDE) * 0.5, Vector2(SIGN_SIDE, SIGN_SIDE))


## Start the confirm pulse (one pulse of PULSE_MS milliseconds; ignored when one ran less than PULSE_GAP_MS ago).
func confirm() -> void:
	var now := Time.get_ticks_msec()
	if now - _pulse_at < PULSE_GAP_MS:
		return
	_pulse_at = now


## Is the confirm pulse lit now?
func pulsing() -> bool:
	return Time.get_ticks_msec() - _pulse_at < PULSE_MS


## Every frame while the pulse runs, draw again (and once more when it ends).
func _process(_dt: float) -> void:
	if visible and Time.get_ticks_msec() - _pulse_at < PULSE_MS + 40:
		queue_redraw()


## Draw the three chips.
func _draw() -> void:
	var font := ThemeDB.fallback_font
	var lit := pulsing()
	for i in 3:
		var r := chip_rect(i)
		var chip: Dictionary = chips[i]
		draw_rect(r, Palette.PANEL)
		var border := Palette.ICE if lit else (UiKit.accent() if marked and not chip.is_empty() else Palette.LINE)
		draw_rect(r, border, false, 1.0)
		drawn[i] = {}
		if chip.is_empty():
			# A place with no wingman: a hollow chip with a dash.
			draw_string(font, r.position + Vector2(0.0, 18.0), "-", HORIZONTAL_ALIGNMENT_CENTER, CHIP_W, TEXT_SIZE, Palette.MIST)
			continue
		var repair := bool(chip.get("repair", false))
		var bright := str(chip["state"]) == "flying" and bool(chip["in_slot"]) and not repair
		var col := Palette.ICE if bright else Palette.MIST
		var hull := float(chip["hull"])
		var low := str(chip["state"]) != "docked" and hull < LOW_HULL
		var marked_chip := low or bool(chip.get("leak", false))
		# (The name stands in the middle, between the places of the triangle and of the repair sign.)
		draw_string(font, r.position + Vector2(0.0, 16.0), str(chip["name"]), HORIZONTAL_ALIGNMENT_CENTER, CHIP_W, TEXT_SIZE, col)
		var text_w := font.get_string_size(str(chip["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1.0, TEXT_SIZE).x
		drawn[i] = {"name_color": col, "name_rect": Rect2(r.position.x + (CHIP_W - text_w) * 0.5, r.position.y + 16.0 - font.get_ascent(TEXT_SIZE), text_w, font.get_height(TEXT_SIZE))}
		var bar_w := (CHIP_W - 6.0) * clampf(hull if str(chip["state"]) != "docked" else 1.0, 0.0, 1.0)
		var bar_col := Palette.DANGER if low else Palette.REPAIR
		if str(chip["state"]) == "docked":
			bar_col = Palette.LINE
		draw_rect(Rect2(r.position + Vector2(3.0, CHIP_H - 4.0), Vector2(bar_w, BAR_H)), bar_col)
		if marked_chip:
			Glyphs.danger(self, r.position + Vector2(9.0, 11.0), 10.0)
			var pts := Glyphs.triangle(r.position + Vector2(9.0, 11.0), 10.0)
			drawn[i]["danger_rect"] = Rect2(pts[0], Vector2.ZERO).expand(pts[1]).expand(pts[2]).grow(1.0)
		if repair:
			# The repair sign: a plus of two lines.
			var at := repair_sign_rect(i).get_center()
			draw_rect(Rect2(at - Vector2(SIGN_SIDE, SIGN_LINE) * 0.5, Vector2(SIGN_SIDE, SIGN_LINE)), Palette.REPAIR)
			draw_rect(Rect2(at - Vector2(SIGN_LINE, SIGN_SIDE) * 0.5, Vector2(SIGN_LINE, SIGN_SIDE)), Palette.REPAIR)
			drawn[i]["sign"] = repair_sign_rect(i)
