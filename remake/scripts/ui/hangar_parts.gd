class_name HangarParts
extends RefCounted
## WHAT THIS IS: the Parts tab of the hangar (its button reads "Parts"): one card
## per ship part (an add-on fitted to a hull, such as an extra gun), up to
## Fit.MODULE_SLOTS.size() (2) per ship. Seven of the eight old cards are shown dimmed
## with a note and cannot be bought (Parts.RETURNING); of the eight only Point defense
## is for sale, and the switch parts_wave adds ten more (below). It replaces the old Modules tab library.
##
## HOW IT WORKS: build() writes a note line, the core note line (CORE_NOTE, fixed words), one line per utility slot (its kind,
## its size and the fitted part; with parts_wave on, those lines in three columns), then a grid of cards, 2 per row, in Parts.ORDER
## (all eight). row_state() is the pure rule that decides one card (no hangar
## needed, so tests call it); refresh_card() writes it to the card 4 times a
## second. It looks at the hull for the next launch, or, while flying, at the ship
## being flown. row_state's answer is one of four states:
##   - "fitted": the part is on the ship (selected, green footer, "click to sell
##     for N"); selling gives back Rules.MODULE_TRADE_IN (40%), and with the switch
##     hangar_ledger on what the ledger says (all that was paid until the launch,
##     Rules.SELL_BACK of the price after). This holds even
##     for one of the seven dimmed parts: a ship that has one keeps it and may
##     sell it, but cannot buy it back;
##   - "returning": one of the seven dimmed parts that is not fitted: dim, the
##     footer is Parts.RETURNING_NOTE alone (no price);
##   - "blocked": why it does not fit this hull, "ship already has 2 parts", or
##     the price and the shortfall, or parts cannot be changed here;
##   - "open": the price (it depends on the ship's size), ready to buy.
## Parts can be changed docked, while waiting to respawn, and not in flight, not even inside one of
## our repair bays' range ("bay" mode reads as flying: the bay swap is gone); there the cards are blocked. A
## dim card is see-through and ignores clicks. Clicking a card buys or sells the
## part (toggle()); the shop refuses a dimmed part with Parts.RETURNING_REFUSAL,
## which shows as a toast. refresh_note() keeps the note and the slot lines up to date.
## This is a "static library": plain functions with no state of their own. As a
## part of Hangar it reads the panel's fields directly.
##
## THE SWITCH parts_wave (CS4a-S; off by default): when the shop says the wave is on for this pilot
## (PilotProfileShop.wave_on(): a person, with the switch on for the team), the grid also lists the ten
## parts of Parts.WAVE (18 cards, the tab scrolls), each with COMPUTER_LINE after its words; a filled
## core or a full utility slot shows the shop's sentence on the card; the utility lines list utility
## parts only, and four more lines follow them (engine, reactor, shield, armour: core_line()).
##
## THE SWITCH gun_parts (CS4a-G; off by default): when the shop says the paid guns are on for this pilot
## (PilotProfileShop.guns_on(): a person, with gun_parts and parts_wave both on for the team), the grid also lists the two guns of
## Parts.GUNS, each with COMPUTER_LINE after its words; one more line names the Scout's or Fighter's gun slot
## (gun_line()), and the utility lines list utility parts only, so a gun never shows as a utility part.
##
## WHO USES IT: Hangar._set_tab() calls build(), and Hangar._refresh() calls
## refresh_card() for every "part:" card and refresh_note() for the "note".
## Buying and selling go through PilotProfile.toggle_module() at the
## mothership, docked or waiting to respawn, never in a repair bay's range.


## The line under the note line of the Parts tab: it names the four core kinds that a ship holds one part of each.
const CORE_NOTE := "One part per core: engine, reactor, shield, armour."
## The words after the description of each of the ten new parts (Parts.WAVE), shown with the switch parts_wave on, and of
## the two paid guns (Parts.GUNS), shown with the switch gun_parts on: no computer pilot buys them yet.
const COMPUTER_LINE := " The computer does not use this yet."


## Which hull and parts the tab shows in mode `m`: the profile's (the next
## launch), or, in flight, the ship being flown. Returns [hull id, parts array].
static func _loadout(h: Hangar, m: String) -> Array:
	var p := h.profile
	var hull := p.hull_id
	var mods: Array = p.modules
	if (m == "bay" or m == "flying") and p.ship != null and is_instance_valid(p.ship):
		hull = p.ship.hull_id
		mods = p.ship.modules
	return [hull, mods]


## True when the switch hangar_ledger is on for pilot `p`'s team, as HumanCmd asks it.
static func _ledger_on(p: PilotProfile) -> bool:
	return Game.variant_for(p.team, "hangar_ledger") == "on"


## The lines of the utility slots of hull `hull` holding the parts `mods`: one
## per id of Fit.MODULE_SLOTS that the hull's "slots" data holds, in that order,
## written "<Kind> slot, size <n>: <part label or empty>". With no hull, none.
## The i-th part of mods fills the i-th utility line (purchase order); no build is made,
## so the lines do not depend on where Fit places a part. With `wave` (the switch parts_wave)
## only the utility parts of mods are counted, so a core part never fills a utility line. With `guns` (the switch
## gun_parts) the same, so a paid gun never does.
static func slot_lines(hull: String, mods: Array, wave: bool = false, guns: bool = false) -> Array:
	var out: Array = []
	if hull == "" or not Ships.HULLS.has(hull):
		return out
	var held: Array = mods
	if wave or guns:
		held = mods.filter(func(pid: Variant) -> bool: return Parts.ROWS.has(String(pid)) and String(Parts.ROWS[String(pid)]["kind"]) == "utility")
	# The label of utility line i comes from held[i], the i-th part in purchase order.
	for sid: String in Fit.MODULE_SLOTS:
		for s: Dictionary in Ships.HULLS[hull]["slots"]:
			if String(s["id"]) != sid:
				continue
			var label := "empty"
			var i: int = Fit.MODULE_SLOTS.find(sid)
			if i < held.size() and Parts.ROWS.has(String(held[i])):
				label = String(Parts.ROWS[String(held[i])]["label"])
			out.append("%s slot, size %d: %s" % [String(s["kind"]).capitalize(), int(s["size"]), label])
	return out


## The line of core slot `sid` ("engine", "reactor", "shield" or "armour": a core slot's id is its kind) of hull `hull`
## carrying `mods`: "<Kind> slot, size <n>: <label of the held part of that kind, or Standard>". "" when there is no hull
## or it has no such slot.
static func core_line(hull: String, mods: Array, sid: String) -> String:
	if hull == "" or not Ships.HULLS.has(hull):
		return ""
	for s: Dictionary in Ships.HULLS[hull]["slots"]:
		if String(s["id"]) != sid:
			continue
		var label := "Standard"
		for pid: Variant in mods:
			var key := String(pid)
			if Parts.ROWS.has(key) and String(Parts.ROWS[key]["kind"]) == sid:
				label = String(Parts.ROWS[key]["label"])
				break
		return "%s slot, size %d: %s" % [String(s["kind"]).capitalize(), int(s["size"]), label]
	return ""


## The line of the gun slot of hull `hull` carrying `mods`, on a hull that may carry a paid gun (the Scout and the Fighter):
## "Gun slot, size 1: <the held paid gun's label, else the stock gun's>". "" on any other hull.
static func gun_line(hull: String, mods: Array) -> String:
	if hull == "" or not Ships.HULLS.has(hull) or Parts.fit_blocker(Parts.GUNS[0], hull) != "":
		return ""
	for s: Dictionary in Ships.HULLS[hull]["slots"]:
		if String(s["kind"]) != "gun":
			continue
		var label := String(Weapons.WEAPONS[String(s["stock"])]["label"])
		for pid: Variant in mods:
			var key := String(pid)
			if Parts.GUNS.has(key):
				label = String(Parts.ROWS[key]["label"])
				break
		return "Gun slot, size %d: %s" % [int(s["size"]), label]
	return ""


## The answer for one card: part `id` on hull `hull` carrying `mods`, in mode
## `mode` (Hangar.mode), with `credits` to spend; `free` is true for a pilot who
## pays nothing. Pure: it reads data and changes nothing. Returns {"state":
## "fitted" | "returning" | "blocked" | "open", "dim": bool (the card is
## see-through and ignores clicks), "foot": the footer text, "reason": why not
## ("" when it fits or is fitted), "delta": the part's stats (not printed),
## "price": the list price, "pay": what this pilot pays}. The size rule ("Corvettes and larger only") is asked of Fit.validate (_fit_reason); the held part, the two-part cap, the mode and the credits stay rules of this function.
## With `wave` (the switch parts_wave) the ten of Parts.WAVE are for sale, and a filled core or a full utility slot blocks
## the card with the shop's sentence (PilotProfileShop.core_blocker_for and utility_blocker_for).
## `sell_value` is what a sale of a fitted part gives back when the caller knows it (the ledger's answer, with the switch
## hangar_ledger on); -1 means the shop's trade-in share of the price. With `guns` (the switch gun_parts) the two of
## Parts.GUNS are for sale, and a held gun blocks the other one with the shop's sentence (gun_blocker_for).
## `owned` is null with the switch kept_parts off; with it on, the ids the pilot owns for this hull's size: a fitted card
## then says it can be taken off, and an owned one that is not fitted can be put on free (or says why not).
static func row_state(hull: String, mods: Array, id: String, mode: String, credits: float, free: bool, wave: bool = false, sell_value: int = -1, guns: bool = false, owned: Variant = null) -> Dictionary:
	var price := Parts.price_for(id, hull)
	var pay := 0.0 if free else price
	var out := {"state": "open", "dim": false, "foot": "", "reason": "", "delta": Parts.ROWS[id]["stats"], "price": price, "pay": pay}
	var installed := mods.has(id)
	var editable := mode == "dock" or mode == "dead"
	var kept := owned != null
	var mine := kept and (owned as Array).has(id)
	# Fitted: kept and sellable where parts can be changed, whether or not it is
	# still for sale.
	if installed:
		out["state"] = "fitted"
		out["foot"] = "Installed"
		if editable:
			var back := sell_value if sell_value >= 0 else int(floorf(price * Rules.MODULE_TRADE_IN))
			## DRAFT: the words of a kept part.
			out["foot"] = "Installed  ·  click to take off" if kept else "Installed  ·  click to sell for %d" % back
		out["dim"] = not editable
		return out
	# One of the seven dimmed parts: the note alone, no price.
	if not mine and not Parts.for_sale_to(id, wave, guns):
		out["state"] = "returning"
		out["dim"] = true
		out["foot"] = Parts.RETURNING_NOTE
		out["reason"] = Parts.RETURNING_NOTE
		return out
	# For sale: a "blocker" is a reason it can't be fitted ("" = none).
	var blocked := not editable
	var foot := ""
	var core := PilotProfileShop.core_blocker_for(hull, mods, id, kept) if wave else ""
	var fit := _fit_reason(hull, id)
	var utility := PilotProfileShop.utility_blocker_for(hull, mods, id, kept) if wave or mine else ""
	if utility != "" and PilotProfileShop.count_speaks(hull, mods):
		utility = ""
	var gun := PilotProfileShop.gun_blocker_for(mods, id, kept) if guns or mine else ""
	if core != "" or fit != "" or utility != "" or gun != "":
		# The shop's order: the core rule, then the size rule, then the utility slot, then the one gun.
		foot = core if core != "" else (fit if fit != "" else (utility if utility != "" else gun))
		out["reason"] = foot
		blocked = true
	elif mine and mods.size() >= Modules.MAX_PER_SHIP:
		foot = "Ships hold %d parts; take one off first" % Modules.MAX_PER_SHIP
		out["reason"] = foot
		blocked = true
	elif mine:
		foot = "Owned  ·  click to fit, free" if editable else "Owned"
	elif mods.size() >= Modules.MAX_PER_SHIP:
		foot = "%d credits  ·  ship already has %d parts" % [int(pay), Modules.MAX_PER_SHIP]
		blocked = true
	else:
		# The price (0 for an unlocked pilot), plus the shortfall if we can't pay.
		foot = "%d credits" % int(pay)
		if credits < pay:
			foot += "  ·  %d short" % int(ceil(pay - credits))
			blocked = true
	if mine and String(out["reason"]) != "":
		foot = "Owned  ·  " + String(out["reason"])
	out["state"] = "blocked" if blocked else "open"
	out["dim"] = blocked
	out["foot"] = foot
	return out


## "" when part id, fitted alone on hull hull, passes the size rule of the one validity check (Fit.validate); else the text the
## card shows for it (Parts.fit_blocker's, word for word). The decision is validate's: its error too_small_hull or wrong_hull on the build that
## holds only this part. The part is asked alone on purpose: with the held parts in the build a part that finds no free slot gets
## no size error, and the card's words would change. Only the errors list is read: a warning (no_gun) never dims a card. Pure.
static func _fit_reason(hull: String, id: String) -> String:
	var errs: Array = Fit.validate(Fit.build_from_modules(hull, [id]))["errors"]
	for e: Dictionary in errs:
		if String(e["code"]) == "too_small_hull" or String(e["code"]) == "wrong_hull":
			return Parts.fit_blocker(id, hull)
	return ""


## True when hull `hull` carries no part of `mods` and there is no part for sale that fits it: the note then says so.
## `wave`: the switch parts_wave, so the ten of Parts.WAVE count too. `guns`: the switch gun_parts, so the two guns do.
static func nothing_to_fit(hull: String, mods: Array, wave: bool = false, guns: bool = false) -> bool:
	for id: String in Parts.shop_order(wave, guns):
		if mods.has(id) or (Parts.for_sale_to(id, wave, guns) and _fit_reason(hull, id) == ""):
			return false
	return true


## Build the Parts tab's cards on hangar `h` (see HOW IT WORKS).
static func build(h: Hangar) -> void:
	var w := h._card_width(2)
	# Step 1: the note line, as wide as the tab (refresh_note fills it).
	var note := UiKit.label("", 13, Palette.MIST, true)
	UiKit.pin_width(note, h._card_width(1))
	h._content.add_child(note)
	h._cards["note"] = note
	# Step 1b: the core note line: fixed words, so nothing refreshes it (the hangar's refresh skips what is not a card).
	var core_note := UiKit.label(CORE_NOTE, 13, Palette.MIST, true)
	UiKit.pin_width(core_note, h._card_width(1))
	h._content.add_child(core_note)
	h._cards["core_note"] = core_note
	# Step 2: one line per utility slot (refresh_note fills them). With the wave on, these, the core lines and the gun line
	# stand in a grid of three columns, so that the first card is in sight when the tab opens.
	var wave := h.profile.shop.wave_on()
	var slots: Control = h._grid(3) if wave else h._content
	var slot_w := h._card_width(3 if wave else 1)
	for sid: String in Fit.MODULE_SLOTS:
		var line := UiKit.label("", 13, Palette.MIST, true)
		UiKit.pin_width(line, slot_w)
		slots.add_child(line)
		h._cards["slot:" + sid] = line
	if wave:
		for sid: String in PilotProfileShop.CORE_KINDS:
			var core := UiKit.label("", 13, Palette.MIST, true)
			UiKit.pin_width(core, slot_w)
			slots.add_child(core)
			h._cards["slot:" + sid] = core
	var guns := h.profile.shop.guns_on()
	if guns:
		var gun := UiKit.label("", 13, Palette.MIST, true)
		UiKit.pin_width(gun, slot_w)
		slots.add_child(gun)
		h._cards["slot:gun"] = gun
	# Step 3: one card per part, all eight (with the wave on, the ten after them; with the guns on, the two after those), 2 per row.
	var g := h._grid(2)
	for id: String in Parts.shop_order(wave, guns):
		var d: Dictionary = Parts.ROWS[id]
		var pid := id
		var words := String(d["blurb"])
		# With energy pools a reactor part sizes all four: the gear cards' words (HangarGear.blurb()).
		if KeyMap.pools:
			words = words.replace("energy pool", "all energy pools")
		if (wave and Parts.WAVE.has(id)) or Parts.GUNS.has(id):
			words += COMPUTER_LINE
		h._make_card(g, "part:" + id, String(d["label"]), words, w, func() -> void: toggle(h, pid))


## Write the footer of card `c` for part `id` on hangar `h` in mode `m`
## (Hangar.mode) (see HOW IT WORKS).
static func refresh_card(h: Hangar, c: CardButton, id: String, m: String) -> void:
	var p := h.profile
	var lo := _loadout(h, m)
	var hull: String = lo[0]
	var mods: Array = lo[1]
	if hull == "":
		c.foot.text = "Pick a ship first"
		c.foot.visible = true
		c.set_state(true, false)
		_sale_button(h, c, id, {})
		return
	# With the ledger in the hangar the card says what HumanCmd would give back for this part now.
	var sell := -1
	if mods.has(id) and _ledger_on(p):
		sell = p.ledger.part_sell_value(id, p.pay_price(Parts.price_for(id, hull)))
	var owned: Variant = KeptParts.owned(p, hull).keys() if KeptParts.holds(p) else null
	# An owned part is sold by its own button, where parts can be changed; a click on the card never sells it.
	_sale_button(h, c, id, KeptParts.owned(p, hull).get(id, {}) if m == "dock" or m == "dead" else {})
	var r := row_state(hull, mods, id, m, p.credits, UnlockAll.is_unlocked(p), p.shop.wave_on(), sell, p.shop.guns_on(), owned)
	var state: String = r["state"]
	c.foot.text = String(r["foot"])
	c.foot.visible = true
	var col := UiKit.accent()
	if state == "fitted":
		col = Palette.REPAIR
	elif state == "blocked" or state == "returning":
		col = Palette.MIST
	c.foot.add_theme_color_override("font_color", col)
	c.set_state(bool(r["dim"]), state == "fitted", 0.55)


## The sell button of card `c` (in its `extra` column, made the first time it is needed): shown with the price while
## `part` (the card's part as KeptParts.owned gives it) is not empty.
static func _sale_button(h: Hangar, c: CardButton, id: String, part: Dictionary) -> void:
	var b := c.extra.get_node_or_null("Sell") as Button
	if b == null:
		if part.is_empty():
			return
		b = UiKit.button("", func() -> void: sell_owned(h, id), 24.0)
		b.name = "Sell"
		c.extra.add_child(b)
		# The button works on a dim card too, so it must not look switched off there.
		c.keep_extra_solid()
	b.visible = not part.is_empty()
	if b.visible:
		## DRAFT.
		UiKit.set_text(b, "Sell for %d" % Ledger.refund(int(part["paid"]), bool(part["flown"])))


## A card's sell button was pressed: sell owned part `id` through HumanCmd. A refusal shows as a toast.
static func sell_owned(h: Hangar, id: String) -> void:
	var err := HumanCmd.run(h.world, "sell_part", [id])
	if err != "":
		Events.toast.emit(err)
	else:
		Events.cue.emit("buy", Vector2.ZERO)
	h._refresh()


## With no hull and kept_parts on: each owned part by ship size, "" when `p` owns none.
static func _owned_words(p: PilotProfile) -> String:
	var said := PackedStringArray()
	for size: int in HangarShips.CLASS_HEADINGS.size():
		var names := PackedStringArray()
		for id: String in (p.kept.get(size, {}) as Dictionary).get("owned", {}):
			names.append(String(Parts.ROWS[id]["label"]))
		if not names.is_empty():
			said.append("%s: %s" % [HangarShips.CLASS_HEADINGS[size], ", ".join(names)])
	return "; ".join(said)


## Write hangar `h`'s note line `note` for mode `m`, and the slot lines: "Pick a
## ship first" while there is no hull and we are not flying; otherwise the part
## rules (2 per ship, lost with the ship, sold back for 40%, or with the switch
## hangar_ledger on for all that was paid until the launch and for half after).
## With the switch kept_parts on the rules say the parts stay the pilot's, and
## with no hull the note lists the owned parts.
static func refresh_note(h: Hangar, note: Label, m: String) -> void:
	var lo := _loadout(h, m)
	var lo_hull: String = lo[0]
	var lo_mods: Array = lo[1]
	var wave := h.profile.shop.wave_on()
	var guns := h.profile.shop.guns_on()
	var kept := KeptParts.holds(h.profile)
	if h.profile.hull_id == "" and m != "flying" and m != "bay":
		var mine := _owned_words(h.profile) if kept else ""
		note.text = "Pick a ship first; parts are fitted to it. Prices scale with ship size."
		if mine != "":
			## DRAFT.
			note.text = "Owned: %s. The ones you last used come back if the ship can carry them." % mine
	elif lo_hull != "" and nothing_to_fit(lo_hull, lo_mods, wave, guns):
		note.text = "No parts for this ship right now."
	elif kept:
		## DRAFT.
		note.text = "Up to %d parts per ship. A part you buy stays yours for every ship of this size. Selling gives all you paid until you launch with it, %d%% after. Prices scale with ship size." % [Modules.MAX_PER_SHIP, roundi(Rules.SELL_BACK * 100.0)]
	else:
		var sold := " Click an installed part to sell it for 40%."
		if _ledger_on(h.profile):
			## DRAFT: the words until the user has seen them.
			sold = " Click an installed part to sell it: full price until you launch, %d%% after." % roundi(Rules.SELL_BACK * 100.0)
		if m != "dock" and m != "dead":
			sold = ""
		note.text = "Up to %d parts per ship. They are lost if your ship is destroyed.%s Prices scale with ship size." % [Fit.MODULE_SLOTS.size(), sold]
	var lines := slot_lines(lo_hull, lo_mods, wave, guns)
	# The gun line exists only on a tab built with the guns on; it follows each buy and sale.
	if h._cards.has("slot:gun"):
		var gl: Label = h._cards["slot:gun"]
		gl.text = gun_line(lo_hull, lo_mods)
		gl.visible = gl.text != ""
	for i in Fit.MODULE_SLOTS.size():
		var key: String = "slot:" + String(Fit.MODULE_SLOTS[i])
		if not h._cards.has(key):
			continue
		var l: Label = h._cards[key]
		l.visible = i < lines.size()
		l.text = String(lines[i]) if i < lines.size() else ""
	# The core lines exist only on a tab built with the wave on; they follow each buy and sale.
	for sid: String in PilotProfileShop.CORE_KINDS:
		var key := "slot:" + sid
		if not h._cards.has(key):
			continue
		var l: Label = h._cards[key]
		l.text = core_line(lo_hull, lo_mods, sid)
		l.visible = l.text != ""


## A part card was clicked: buy part `id`, or sell it if it is fitted.
## Docked or waiting to respawn this goes through PilotProfile.toggle_module
## (the next launch's ship); anywhere else, a repair bay's range included (the
## bay swap is gone), it is refused. A refusal shows as a toast (a short message on
## screen); success plays the "buy" sound (Events.cue). Then refresh.
## With the switch kept_parts on the click takes a fitted part off and puts an
## owned one on, free; it never sells (sell_owned() does).
static func toggle(h: Hangar, id: String) -> void:
	var m := h.mode()
	var err := ""
	if m == "dock" or m == "dead":
		err = HumanCmd.run(h.world, "toggle_module", [id])
	else:
		err = "Dock to change parts"
	if err != "":
		Events.toast.emit(err)
	else:
		Events.cue.emit("buy", Vector2.ZERO)
	h._refresh()
