class_name PoolPanel
extends RefCounted
## WHAT THIS IS: the part of the ship readout that shows the energy pools of a ship with the rule variant energy_pools "on": the
## main pool's bar and, under it, one cell each for guns, shields and engines with its name, its priority marks and its pool. It
## stands where the energy bar and the four routing buttons stand without pools. All sizes here are DRAFT.
##
## HOW IT WORKS: only static functions. The rectangles are in the readout's own pixels. A cell's name carries the key that picks
## it; three small triangles show its priority (filled for each point, outlines for the rest); the picked system's cell has a 2
## pixel frame in the interface's highlight colour, only while a human flies the ship. An empty pool shows the danger sign and the
## word "empty" (ShipStatus keeps it up for HOLD_SECS, so a dry pool does not blink). Every fill is amber: amber means energy.
## In a Vent the main bar says at its right end how long it still runs. The part of the shields' pool that blocked hits
## locked comes in from the right end of its bar in Palette.VEIL with a 1 pixel line at its edge; an empty shields' pool with
## something locked says "locked".
## At the right end of the main bar's row stands the overcharge button, filled while a system is overcharged. That
## system's name is followed by two small chevrons, and the 3 pixel strip under the name shows its pool against 200% (a
## full strip is 200%), for as long as it holds more than 100%; its number then reads past its size.
##
## WHO USES IT: ShipStatus draws with it and asks it for the clickable parts and the hovers; ShipRing asks which system is
## picked and whether one is empty; tests/pools2_check.gd reads its sizes and words.

## The main pool's bar.
const MAIN := Rect2(140.0, 37.0, 206.0, 13.0)
## The overcharge button, right of the main bar, and the size of its word.
const OVER := Rect2(350.0, 37.0, 70.0, 13.0)
const OVER_SIZE := 9
## The two chevrons after an overcharged system's name: the size of both together, and how far they stand off the name.
const CHEVRONS := Vector2(9.0, 5.0)
const CHEVRON_GAP := 2.0
## What overcharge does to each system, for the button's hover.
const OVER_DOES := ["faster fire", "faster refill", "more push, same top speed"]
## The cells: their top, their height (all there is above the ability line), the gap between two, and their width.
const CELL_Y := 52.0
const CELL_H := 30.0
const GAP := 3.0
const CELL_W := (280.0 - 2.0 * GAP) / 3.0
## Under a cell's name a strip is kept empty: where it starts, from the cell's top, and how tall it is.
const STRIP_Y := 13.0
const STRIP_H := 3.0
## A cell's bar: where it starts, from the cell's top, how tall it is and how far it stays inside the cell's sides.
const BAR_Y := 16.0
const BAR_H := 12.0
const BAR_INSET := 2.0
## The space before a text, and the size of every text here.
const PAD := 4.0
const TEXT_SIZE := 10
## A name's baseline, from the cell's top.
const NAME_BASE := 11.0
## A priority mark: an upward triangle this wide and tall, one every MARK_STEP, the last ending MARK_RIGHT inside the cell,
## its top MARK_TOP below the cell's.
const MARK_W := 6.0
const MARK_H := 5.0
const MARK_STEP := 8.0
const MARK_RIGHT := 5.0
const MARK_TOP := 5.0
## The side of the danger sign of an empty pool.
const SIGN_SIDE := 10.0
## How long (seconds of match time) a pool's empty mark stays after it was last empty.
const HOLD_SECS := 0.5
## The systems' names, in the order of EnergyPoolRules.GUNS, SHIELDS, ENGINES.
const NAMES := ["Guns", "Shields", "Engines"]
## The word an empty pool shows in place of its number, and the one it shows while part of it is locked.
const EMPTY_WORD := "empty"
## The guns' word while their pool holds a point or more but less than a shot (DRAFT).
const LOW_WORD := "low"
const LOCKED_WORD := "locked"
## The width of the box, at the right end of the main bar, that the words of a running Vent stand in.
const VENT_W := 86.0
## The key actions that pick the three systems.
const PICK_ACTIONS := ["energy_weapons", "energy_shields", "energy_thrusters"]
## What an empty pool does, for the hovers.
const EMPTY_DOES := ["guns fire slower", "shields refill slower", "no boost, and you fly slower"]


## The cell of system `i`.
static func cell_rect(i: int) -> Rect2:
	return Rect2(MAIN.position.x + float(i) * (CELL_W + GAP), CELL_Y, CELL_W, CELL_H)


## The strip of cell `i` that is kept empty.
static func strip_rect(i: int) -> Rect2:
	var c := cell_rect(i)
	return Rect2(c.position.x, c.position.y + STRIP_Y, c.size.x, STRIP_H)


## The bar of cell `i`.
static func bar_rect(i: int) -> Rect2:
	var c := cell_rect(i)
	return Rect2(c.position.x + BAR_INSET, c.position.y + BAR_Y, c.size.x - 2.0 * BAR_INSET, BAR_H)


## The room the three priority marks of cell `i` take.
static func marks_rect(i: int) -> Rect2:
	var c := cell_rect(i)
	var w := 2.0 * MARK_STEP + MARK_W
	return Rect2(c.end.x - MARK_RIGHT - w, c.position.y + MARK_TOP, w, MARK_H)


## The middle of the danger sign of an empty cell `i`: at the left end of its bar, so low that its top stays out of the strip.
static func sign_centre(i: int) -> Vector2:
	var b := bar_rect(i)
	return Vector2(b.position.x + 8.0, b.position.y + 7.5)


## Where the chevrons of cell `i` stand: after its name as `font` writes it.
static func chevrons_rect(i: int, font: Font) -> Rect2:
	var c := cell_rect(i)
	var name_w := font.get_string_size(name_text(i), HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x
	return Rect2(Vector2(c.position.x + PAD + name_w + CHEVRON_GAP, c.position.y + MARK_TOP), CHEVRONS)


## The word on the overcharge button, with its key as it is bound now.
static func over_text() -> String:
	var key := KeyMapText.key_of("energy_balanced")
	return "Overcharge (%s)" % key if key != "none" else "Overcharge"


## The part under point `p`: "pool_0" to "pool_2" for a whole cell, "pool_main" for the main bar (hover only),
## "overcharge" for its button or "".
static func part_at(p: Vector2) -> String:
	if OVER.has_point(p):
		return "overcharge"
	for i in 3:
		if cell_rect(i).has_point(p):
			return "pool_%d" % i
	return "pool_main" if MAIN.has_point(p) else ""


## The system picked by whoever flies ship `s`: Guns when no human's controller flies it (the deputy, a computer).
static func pick_of(s: Ship) -> int:
	return maxi(frame_pick(s), 0)


## The system whose cell wears the frame: the pick of the human who flies `s`, or -1 (no frame) when none does.
static func frame_pick(s: Ship) -> int:
	if s.controller is PlayerController:
		return (s.controller as PlayerController).energy_pick
	return -1


## Is system `i` of `s` empty now? Guns: they cannot pay (ShipRing.energy_empty()). Shields: under 1 point. Engines: under
## 1 point, or weakened after they ran short.
static func empty_now(s: Ship, i: int) -> bool:
	match i:
		EnergyPoolRules.GUNS:
			return ShipRing.energy_empty(s)
		EnergyPoolRules.SHIELDS:
			return s.pools.shields.mp < 1000
	return s.pools.engines.mp < 1000 or s.pools.thrust_share() < 1000


## Is the main pool under 1 point? (No sign for it: the systems may still work.)
static func main_empty(s: Ship) -> bool:
	return s.pools.main.mp < 1000


## The words of the main bar.
static func main_text(s: Ship) -> String:
	if main_empty(s):
		return "Main empty"
	@warning_ignore("integer_division")
	return "Main %d / %d" % [s.pools.main.mp / 1000, s.pools.main.cap_mp / 1000]


## The name line of cell `i`: the key that picks it (left out when its name is longer than 2 letters) and the system.
static func name_text(i: int) -> String:
	var key := KeyMapText.key_of(PICK_ACTIONS[i])
	return "%s %s" % [key, NAMES[i]] if key.length() <= 2 else String(NAMES[i])


## The number in the bar of cell `i`, in whole points.
static func cell_text(s: Ship, i: int) -> String:
	var c: PoolCell = s.pools.cells[i]
	@warning_ignore("integer_division")
	return "%d / %d" % [c.mp / 1000, c.cap_mp / 1000]


## The words for a running Vent, with the seconds until the main pool is full; "" when none runs.
static func vent_text(s: Ship) -> String:
	if not s.pools.venting:
		return ""
	return "Venting %.1f s" % ((s.pools.main.cap_mp - s.pools.main.mp) / maxf(1.0, s.pools.reactor_ms * EnergyPoolRules.VENT_PM / 1000.0))


## Where those words stand, right-aligned.
static func vent_box() -> Rect2:
	return Rect2(MAIN.end.x - VENT_W - PAD, MAIN.position.y, VENT_W, MAIN.size.y)


## The word cell `i` of `s` shows while its empty mark is up.
static func cell_word(s: Ship, i: int) -> String:
	if i == EnergyPoolRules.SHIELDS and s.pools.shields.lock_mp > 0:
		return LOCKED_WORD
	return LOW_WORD if i == EnergyPoolRules.GUNS and s.pools.guns.mp >= 1000 else EMPTY_WORD


## The hover of part `part` (see part_at()) on ship `s`.
static func tooltip(s: Ship, part: String) -> String:
	if part == "pool_main":
		var not_fed := " Venting: pools not fed." if s.pools.venting else ""
		return "The main pool. The reactor fills it, and it feeds guns, shields and engines." + not_fed
	if part == "overcharge":
		var pick := pick_of(s)
		if s.pools.over == pick:
			return "Overcharge is on: %s. Click to stop." % String(NAMES[pick]).to_lower()
		if s.pools.over >= 0:
			return "Overcharge is on: %s. Click to move it to %s." % [String(NAMES[s.pools.over]).to_lower(), String(NAMES[pick]).to_lower()]
		var bound := KeyMapText.key_of("energy_balanced")
		return "Overcharge %s%s: fills their pool up to 200%%. Up to 50%% %s, but it leaks energy all the time. One system at a time." % [
			String(NAMES[pick]).to_lower(), " (%s)" % bound if bound != "none" else "", OVER_DOES[pick]]
	var i := int(part.substr(5))
	var more := ""
	if i == EnergyPoolRules.SHIELDS:
		if s.pools.shields.lock_mp >= 1000:
			@warning_ignore("integer_division")
			more = " %d locked by shield hits." % (s.pools.shields.lock_mp / 1000)
		if s.pools.dark_left > 0:
			more += " Shields offline: a hit needed more than the pool held."
	# The keys as they are now; one that is bound to nothing is left out.
	var words := PackedStringArray()
	for pair: Array in [[PICK_ACTIONS[i], "picks"], ["pool_up", "raises"], ["pool_down", "lowers"]]:
		var key := KeyMapText.key_of(String(pair[0]))
		if key != "none":
			words.append("%s %s" % [key, pair[1]])
	var keys := "" if words.is_empty() else " %s: %s." % ["Key" if words.size() == 1 else "Keys", ", ".join(words)]
	return "%s: priority %d of %d. Click to raise, right-click to lower.%s When empty, %s.%s" % [NAMES[i], s.pools.prio[i],
		EnergyPoolRules.MAX_PRIORITY, keys, EMPTY_DOES[i], more]


## Draw the pools of ship `s` on `ci` with `font`. `empty` says for each system whether its empty mark is up.
static func draw(ci: CanvasItem, font: Font, s: Ship, empty: Array) -> void:
	var main := s.pools.main
	ci.draw_rect(MAIN, Palette.INK)
	ci.draw_rect(Rect2(MAIN.position, Vector2(MAIN.size.x * main.fraction(), MAIN.size.y)), Palette.AMBER)
	ci.draw_rect(MAIN, Palette.LINE, false, 1.0)
	_text(ci, font, MAIN.position + Vector2(PAD, 10.0), main_text(s), Palette.ICE)
	var venting := vent_text(s)
	if venting != "":
		var box := vent_box()
		ci.draw_string(font, box.position + Vector2(1.0, 11.0), venting, HORIZONTAL_ALIGNMENT_RIGHT, box.size.x, TEXT_SIZE, Palette.VOID)
		ci.draw_string(font, box.position + Vector2(0.0, 10.0), venting, HORIZONTAL_ALIGNMENT_RIGHT, box.size.x, TEXT_SIZE, Palette.ICE)
	var over := s.pools.over
	ci.draw_rect(OVER, Palette.AMBER if over >= 0 else Palette.INK)
	ci.draw_rect(OVER, Palette.LINE, false, 1.0)
	ci.draw_string(font, OVER.position + Vector2(0.0, 10.0), over_text(), HORIZONTAL_ALIGNMENT_CENTER, OVER.size.x, OVER_SIZE, Palette.INK if over >= 0 else Palette.ICE)
	var picked := frame_pick(s)
	for i in 3:
		var c := cell_rect(i)
		var col: Color = Palette.ICE if i == picked else Palette.MIST
		if i == picked:
			ci.draw_rect(c.grow(-1.0), UiKit.accent(), false, 2.0)
		else:
			ci.draw_rect(c.grow(-0.5), Palette.LINE, false, 1.0)
		_text(ci, font, c.position + Vector2(PAD, NAME_BASE), name_text(i), col)
		var at := marks_rect(i).position
		for k in EnergyPoolRules.MAX_PRIORITY:
			var left := at + Vector2(float(k) * MARK_STEP, MARK_H)
			var mark := PackedVector2Array([left, left + Vector2(MARK_W * 0.5, -MARK_H), left + Vector2(MARK_W, 0.0)])
			if k < s.pools.prio[i]:
				ci.draw_colored_polygon(mark, col)
			else:
				mark.append(left)
				ci.draw_polyline(mark, col, 1.0)
		var bar := bar_rect(i)
		var pool: PoolCell = s.pools.cells[i]
		if i == over:
			var chevrons := chevrons_rect(i, font)
			for k in 2:
				var tip := chevrons.position + Vector2(float(k) * 5.0, 0.0)
				ci.draw_polyline(PackedVector2Array([tip, tip + Vector2(4.0, CHEVRONS.y * 0.5), tip + Vector2(0.0, CHEVRONS.y)]), Palette.AMBER, 1.0)
		if i == over or pool.mp > pool.cap_mp:
			var strip := strip_rect(i)
			ci.draw_rect(strip, Palette.INK)
			ci.draw_rect(Rect2(strip.position, Vector2(strip.size.x * clampf(float(pool.mp) / (2.0 * pool.cap_mp), 0.0, 1.0), strip.size.y)), Palette.AMBER)
		ci.draw_rect(bar, Palette.INK)
		ci.draw_rect(Rect2(bar.position, Vector2(bar.size.x * minf(1.0, pool.fraction()), bar.size.y)), Palette.AMBER)
		if pool.lock_mp > 0:
			var held := bar.size.x * minf(1.0, float(pool.lock_mp) / float(pool.cap_mp))
			ci.draw_rect(Rect2(bar.end.x - held, bar.position.y, held, bar.size.y), Palette.VEIL)
			ci.draw_line(Vector2(bar.end.x - held, bar.position.y), Vector2(bar.end.x - held, bar.end.y), Palette.ICE, 1.0)
		ci.draw_rect(bar, Palette.LINE, false, 1.0)
		if bool(empty[i]):
			Glyphs.danger(ci, sign_centre(i), SIGN_SIDE)
			_text(ci, font, bar.position + Vector2(16.0, 10.0), cell_word(s, i), Palette.ICE)
		else:
			_text(ci, font, bar.position + Vector2(PAD, 10.0), cell_text(s, i), Palette.ICE)


## A text with its dark copy one pixel down-right, so it reads on top of a bar.
static func _text(ci: CanvasItem, font: Font, at: Vector2, t: String, col: Color) -> void:
	ci.draw_string(font, at + Vector2(1.0, 1.0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, Palette.VOID)
	ci.draw_string(font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, col)
