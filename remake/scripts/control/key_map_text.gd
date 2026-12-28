class_name KeyMapText
extends RefCounted
## WHAT THIS IS: the words about keys that other screens print, made from the key list so
## they follow every change: the table of the "Keys" page of the help, and the one-line
## key reminder at the bottom left of the HUD.
##
## HOW IT WORKS: help_table() turns the rows of one mode into display rows (name, first
## key, second key, and for a row that does not work, "unavailable"). help_text()
## writes every mode (five, the "wheel" mode's build strip digits included) as plain text; the test builds it twice to prove it does not
## depend on anything but the list. key_line() fills a template with the first key of each
## action: with the standard keys the three lines (Admiral, pilot, spectator) read exactly
## as the hand-written reminders did. Lines are kept until KeyMap.version changes, because
## the HUD asks ten times a second.
## A hint on the screen names only a key that does what it says right now: the Admiral's command card takes some of
## the same keys, so does() answers what a key press does in the live state and key_for() gives a key that does an
## action ("" when none does).
##
## WHO USES IT: KeyMap forwards help_table() and key_line(); HelpPanel draws the table; HudSlots
## shows the key line; Hud, SeatBar, HudBanner and HudDeathCard ask key_for(); tests/key_map_check.gd.

## The reminder pieces of a seat: [action, words]. The key comes first: "Tab Admiral board".
const ADMIRAL_PIECES := [["admiral_board", "Admiral board"], ["hangar", "hangar"], ["center_camera", "camera"], ["center_on_ship", "center camera (hold to follow)"]]
## The pilot's reminder pieces (see ADMIRAL_PIECES); the last one, the scoreboard, is
## written "hold Tab scores".
const PILOT_PIECES := [["hangar", "hangar"], ["dock", "dock/launch"], ["use_kit", "repair kit"], ["center_on_ship", "center camera (hold to follow)"], ["admiral_board", "hold %s scores"]]
## The pieces every seat ends with.
const COMMON_PIECES := [["help", "help"], ["pause", "pause"], ["note", "note"]]

## The lines made so far, by seat, and the key map version they were made for.
static var _lines := {}
static var _lines_version := -1


## The mode in which action `action` lives for the live keys: "shared" or "flying".
static func _mode_of(action: String) -> String:
	return "shared" if not KeyMap.row("shared", action).is_empty() else "flying"


## The first key of action `action` as screens show it, or "none" when it is unbound.
static func key_of(action: String) -> String:
	var k := KeyMap.first_key(_mode_of(action), action)
	return k if k != "" else "none"


## One piece of a reminder: "<key> <words>", or "hold <key> scores" for the scoreboard.
static func _piece(p: Array, key: String) -> String:
	if String(p[1]).contains("%s"):
		return String(p[1]) % key
	return "%s %s" % [key, p[1]]


## _piece() for the screen: a line never breaks between the key and the word beside it.
static func _joined(p: Array, key: String) -> String:
	if String(p[1]).contains("%s"):
		return String(p[1]).replace(" %s ", "\u00a0%s\u00a0") % key
	return "%s\u00a0%s" % [key, p[1]]


## The key reminder for seat `role` ("admiral", "pilot" or "spectator"). Without `hud`, the first key of each action;
## with it, a key that does the action in the live state (key_for()), a piece with none left out, and the key joined to
## its first word by a space that does not break (it is for the screen).
static func key_line(role: String, hud: Hud = null) -> String:
	if _lines_version != KeyMap.version:
		_lines.clear()
		_lines_version = KeyMap.version
	var list: Array = ADMIRAL_PIECES if role == "admiral" else (PILOT_PIECES if role == "pilot" else [])
	var pieces := PackedStringArray()
	if hud != null:
		_look(hud)
		if not _found.has("line " + role):
			for p: Array in list + COMMON_PIECES:
				var k := key_for(String(p[0]), hud)
				if k != "":
					pieces.append(_joined(p, k))
			_found["line " + role] = " · ".join(pieces)
		return _found["line " + role]
	if _lines.has(role):
		return _lines[role]
	for p: Array in list + COMMON_PIECES:
		pieces.append(_piece(p, key_of(String(p[0]))))
	var line := " · ".join(pieces)
	_lines[role] = line
	return line


# --- what a key does right now ----------------------------------------------------------------

## The answers for the live state, and that state as one text (see _look()).
static var _found := {}
static var _found_in := ""


## Forget the answers when the state they were worked out for is gone: a key change, another seat, the Admiral docked
## or out (with the command view up or not), another card page, a big panel opened or closed, a death's watch.
static func _look(hud: Hud) -> void:
	var view := hud.command_view
	var now := "%d|%d|%s|%s|%s" % [KeyMap.version, hud.get_instance_id(), hud.world.human_role, view.key_state() if view != null else "", hud.death_card != null and hud.death_card.watch_allowed()]
	if now != _found_in:
		_found_in = now
		_found.clear()


## What key press `ev` does in the live state of `hud`: the action it gives, "watch" for a dead pilot's watch of a
## teammate, the key row of a card cell of the Admiral's own, "" for nothing a hint can name. In HudInput.handle()'s
## order: the note, pause and board keys, then the command card where CommandView.key() would take the press, then the
## Admiral's selection and alert keys (a player can put a flight key such as Hangar on one), then the rest. (The hangar
## cell's row and the hangar action share the name "hangar".)
static func does(hud: Hud, ev: InputEvent) -> String:
	for a: String in ["note", "pause", "admiral_board"]:
		if ev.is_action(a):
			return a
	var cell := hud.command_view.card_action(ev) if hud.command_view != null else ""
	if cell != "":
		return cell
	if hud.command_view != null and hud.command_view.taken_first(ev):
		return ""
	# A polled "Shift+..." key on the hold key has no InputMap event; HudInput taps it (HoldKey.polled_action()).
	var tapped := HoldKey.polled_action(ev as InputEventKey) if ev is InputEventKey else ""
	if tapped != "":
		return tapped
	for a: String in ["hangar", "help", "center_camera", "dock", "use_kit", "wheel", "center_on_ship"]:
		if ev.is_action(a):
			return "watch" if a == "center_camera" and hud.death_card != null and hud.death_card.watch_allowed() else a
	return ""


## The first key that does `action` right now, as screens show it ("" when none does): the action's own keys first, so
## a hint reads as it always did while that key works; then the keys of the card's row of that name (the B layout's F12).
static func key_for(action: String, hud: Hud) -> String:
	_look(hud)
	if not _found.has(action):
		var of := "center_camera" if action == "watch" else action
		var found := ""
		for text: String in KeyMap.effective_keys(_mode_of(of), of) + KeyMap.effective_keys("home", of):
			var ev := KeyCodes.make_event(text)
			if found == "" and ev != null and does(hud, ev) == action:
				found = KeyCodes.display(text)
		_found[action] = found
	return _found[action]


## The rows of `mode` for the Keys page: [{label, key1, key2, more, comes, live, note}], keys in
## the short form, `more` any keys after the first two, `comes` "unavailable" on a row that is not
## live yet or does nothing (idle).
static func help_table(mode: String) -> Array:
	var out := []
	for r: Dictionary in KeyMap.visible_rows(mode):
		var k := KeyMap.slot_keys(mode, String(r["id"]))
		var more := PackedStringArray()
		for i in range(2, k.size()):
			more.append(KeyCodes.display(String(k[i])))
		var live := KeyMap.is_live(r)
		out.append({
			"label": String(r["label"]), "key1": KeyCodes.display(String(k[0])), "key2": KeyCodes.display(String(k[1])),
			"more": ", ".join(more), "live": live,
			"comes": "" if live and not bool(r["idle"]) else "unavailable",
			"note": String(r["note"]),
		})
	return out


## The whole Keys page as plain text, one block per mode: "== Home ==" and a line per row.
## The test builds it twice (and after a reset) and compares.
static func help_text() -> String:
	var lines := PackedStringArray()
	for m: String in KeyMapData.MODES:
		lines.append("== %s ==" % KeyMapData.MODE_LABELS[m])
		for t: Dictionary in help_table(m):
			lines.append("%s | %s | %s | %s | %s" % [t["label"], t["key1"], t["key2"], t["more"], t["comes"]])
	return "\n".join(lines)
