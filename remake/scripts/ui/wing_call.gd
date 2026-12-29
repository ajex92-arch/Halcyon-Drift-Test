class_name WingCall
extends Control
## WHAT THIS IS: the in-flight call control of the wing shop: one small "Call" button in the wing strip's line, which
## opens one button for each hull a pilot may have as a wingman (Squads.WING_HULLS). A press on one of those calls that
## wingman out from the mothership (the command call_wing) for its price and the premium.
##
## HOW IT WORKS: it is a child of the ship readout (ShipStatus), so it moves and hides with it. It takes no mouse itself:
## only a button that is drawn does, so a press anywhere else goes to the guns and the aim holds over drawn buttons only
## (Hud._pointer_on_buttons()). The HUD's ten-times-a-second refresh calls refresh(): the "Call" button shows only while
## the wing_shop switch is on for the pilot's team, the human flies the pilot's seat (not the Admiral's, not an escape
## Scout), a place in the wing is empty and no big panel is open. The four buttons stand above the strip, two by two and as
## wide as the readout (clear of the minimap); they are closed again by a call, by a second press on "Call", by Esc
## (HudInput) and whenever the control hides. A button that cannot call now is dim and says why, in the command's own
## words (Squads.call_blocker()). A call goes through HumanCmd.run(), the door a recording replays, and only when a click
## would count (HudInput.held()). No key is bound.
##
## WHO USES IT: Hud.setup() makes it and Hud._refresh() refreshes it; HudInput closes it on Esc; HudLayout reads height()
## to lift the pop-up hint above it. tests/wing_callout_check.gd checks it.

## Space between two buttons (pixels).
const GAP := 6.0
## Hull buttons in one line.
const COLUMNS := 2
## Width of one hull button (pixels): the two of a line and the gap between fill the readout.
const BUTTON_W := (ShipStatus.W - GAP) / 2.0
## The least height of one hull button (pixels): the call line and one line of a reason.
const BUTTON_H := 38.0
## Width of the "Call" button (pixels).
const TOGGLE_W := 48.0
## The text size of a hull button (pixels).
const TEXT_SIZE := 12

## The HUD this belongs to.
var hud: Hud
## The "Call" button, in the wing strip's line.
var toggle: Button
## The block of hull buttons, shown while open.
var grid: GridContainer
## hull id -> its button.
var buttons := {}


## Called by Hud.setup(): remember the HUD and make the buttons.
func setup(h: Hud) -> void:
	hud = h
	name = "WingCall"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# "Call" stands right of the strip's third chip (WingStrip.setup() centres the chips over the readout).
	toggle = UiKit.button("Call", func() -> void: flip(), WingStrip.CHIP_H)
	toggle.custom_minimum_size = Vector2(TOGGLE_W, WingStrip.CHIP_H)
	toggle.add_theme_font_size_override("font_size", WingStrip.TEXT_SIZE)
	for sb_name: String in ["normal", "hover", "pressed", "focus"]:
		var sb := toggle.get_theme_stylebox(sb_name)
		if sb is StyleBoxFlat:
			var flat := (sb as StyleBoxFlat).duplicate() as StyleBoxFlat
			flat.content_margin_left = 2.0
			flat.content_margin_right = 2.0
			flat.content_margin_top = 2.0
			flat.content_margin_bottom = 2.0
			toggle.add_theme_stylebox_override(sb_name, flat)
	var strip_right := (ShipStatus.W + WingStrip.CHIP_W * 3.0 + WingStrip.GAP * 2.0) * 0.5
	toggle.position = Vector2(strip_right + GAP, -(WingStrip.CHIP_H + WingStrip.LIFT))
	toggle.size = Vector2(TOGGLE_W, WingStrip.CHIP_H)
	toggle.set_meta("toggle", true)
	add_child(toggle)
	grid = GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", int(GAP))
	grid.add_theme_constant_override("v_separation", int(GAP))
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.visible = false
	add_child(grid)
	for hull: String in Squads.WING_HULLS:
		var hid := hull
		var b := UiKit.button("", func() -> void: call_out(hid), BUTTON_H)
		b.custom_minimum_size = Vector2(BUTTON_W, BUTTON_H)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.add_theme_font_size_override("font_size", TEXT_SIZE)
		b.set_meta("hull", hull)
		grid.add_child(b)
		buttons[hull] = b
	visible = false


## Are the hull buttons showing?
func is_open() -> bool:
	return visible and grid.visible


## Put the hull buttons away.
func close() -> void:
	grid.visible = false


## A press on "Call": open the hull buttons, or put them away. Nothing while a click does not count (HudInput.held()).
func flip() -> void:
	if hud.router.held():
		return
	grid.visible = not grid.visible
	refresh()


## How far above the readout's top edge the control reaches now (pixels).
func height() -> float:
	var strip := WingStrip.CHIP_H + WingStrip.LIFT
	return strip + GAP + grid.size.y if grid.visible else strip


## Show or hide the control and, while open, write each button.
func refresh() -> void:
	var w := hud.world
	var p := w.human
	var on := p != null and w.human_role == "pilot" and Squads.shop_on(p.team) and p.state == "flying" and p.ship != null and is_instance_valid(p.ship) and p.ship.alive and not p.ship.escape_craft and not hud._any_panel_open()
	if on:
		on = Squads.wingmen_of(w, p).size() < Squads.wing_slots(w, p)
	visible = on
	if not on:
		close()
		return
	if not grid.visible:
		return
	for hull: String in buttons:
		var b: Button = buttons[hull]
		var why := Squads.call_blocker(w, p, hull)
		var price := "%d + %d" % [Squads.wing_price(p, hull), Squads.call_price(p, hull) - Squads.wing_price(p, hull)]
		var text := "Call %s  ·  %s" % [Formations.short_hull(hull), price]
		if why != "":
			text += "\n" + why
		UiKit.set_text(b, text)
		b.tooltip_text = why
		b.disabled = why != ""
	# The block's bottom edge stays above the strip, whatever height its buttons have now.
	grid.size = grid.get_combined_minimum_size()
	grid.position = Vector2((ShipStatus.W - grid.size.x) * 0.5, -(WingStrip.CHIP_H + WingStrip.LIFT + GAP + grid.size.y))


## A hull button was pressed: call that wingman, when a click counts now. "En route" or the refusal shows as a pop-up,
## and a call closes the block.
func call_out(hull: String) -> void:
	if hud.router.held():
		return
	var err := HumanCmd.run(hud.world, "call_wing", [hull])
	if err != "":
		Events.toast.emit(err)
	else:
		Events.toast.emit(Squads.TEXT_CALL_SENT)
		Events.cue.emit("buy", Vector2.ZERO)
		close()
	refresh()
