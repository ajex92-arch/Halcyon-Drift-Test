class_name HoldKey
extends RefCounted
## WHAT THIS IS: the hold key for shortcuts. Shift is the drift in flight, so the shortcuts that asked for Shift can ask
## for another key instead: the one a word names (the launch option --shortcut-hold=<word>; the default is
## KeyMapData.SHORTCUT_HOLD, "off"). With "off" every function here answers as the game did without it.
##
## HOW IT WORKS: with a word on, the hold key stands where Shift stood and Shift counts for nothing in a shortcut. Rows,
## stored keys and the clash check keep the text "Shift+X", which then means the hold key and X: a screen that reads a
## key passes the event through read(), which answers with shift_pressed = "is the hold key down?"; a click asks
## shift_of() and a poll asks shift_held(). The flying keys the pilot's code polls (POLLED) cannot see the hold key, so a
## "Shift+..." key of theirs has no InputMap event then (tapped_only(), KeyMap.apply_to_input_map()) and HudInput taps the
## action instead (polled_action()). "Down" is the key's physical state; a window that loses focus lets the key go
## (let_go(), from Game). Boost and drift stay on the real Shift, and so do the rows of REAL_SHIFT, whose keys the game
## reads as they are. The mouse's middle and side buttons are read like keys.
##
## WHO USES IT: Game (the option, the lost focus), KeyMap, KeyCodes.display(), the screens that read a Shift key or click
## (HudInput, ControlsCapture, AlertFeed, PracticePanel, CommandCard, OrderWheel, ArmyCard, ArmyCards, CommandOverlay,
## OrderLines), the texts that name it, CameraRig (the zoom keys) and tests/shiftkeys_check.gd.

## The words that are built: the key's code, its name as a binding, how screens write it, and speed keys of its own (the
## key left of 1 is the speed key itself, so under it the speeds move to Minus and Equal).
const WORDS := {
	"grave": {"code": KEY_QUOTELEFT, "key": "QuoteLeft", "tag": "`", "speed": {"slow_motion": "Shift+Minus", "fast_motion": "Shift+Equal"}},
	# Built after the designer picks the key, not before:
	#   "alt"   LEFT Alt only (the right one, AltGr included, stays a plain Alt), tag "Alt", speeds as with "off"; with it
	#           held read() also clears alt_pressed, alt_of() answers false and no group key adds.
	#   "caps"  Caps Lock, tag "Caps", speeds as with "off".
	#   "grave_all", "alt_all", "caps_all"  the same keys, and the map's selection clicks move to them too.
}
## The flying actions the pilot's code polls, so no screen ever sees their key press.
const POLLED := ["shield_front", "shield_rear", "shield_left", "shield_right", "energy_weapons", "energy_shields",
	"energy_thrusters", "energy_balanced", "use_kit", "assist_toggle", "vent", "dock", "pool_up", "pool_down"]

## The actions the game reads as they are (held through the InputMap, or read straight), so no screen can put the hold
## key in Shift's place for them: on their rows "Shift+X" stays the real Shift.
const REAL_SHIFT := ["thrust_forward", "thrust_back", "strafe_left", "strafe_right", "boost", "zoom_in", "zoom_out",
	"center_on_ship", "camera_up", "camera_down", "camera_left", "camera_right", "toggle_fullscreen", "debug_launch"]
## The mouse buttons a row can hold as its key (the middle one and the two side ones).
const MOUSE_KEYS := [MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2]

## The word in force: "off" or a key of WORDS.
static var word := "off"
## The row of WORDS for it, {} when off.
static var _row := {}


## Put word `w` in force and make the key rows again. An unknown word warns and is "off".
static func set_word(w: String) -> void:
	var to := w
	if to != "off" and not WORDS.has(to):
		push_warning("--shortcut-hold: unknown value \"%s\", the shortcuts stay on Shift (off or %s)" % [w, ", ".join(PackedStringArray(WORDS.keys()))])
		to = "off"
	if to == word:
		return
	word = to
	_row = WORDS.get(to, {})
	KeyMap.rebuild_rows()


## Is a hold key in force?
static func on() -> bool:
	return not _row.is_empty()


## Is the hold key down now? False with "off".
static func held() -> bool:
	return on() and Input.is_physical_key_pressed(int(_row["code"]) as Key)


## How screens write the key that does Shift's work in a shortcut.
static func tag() -> String:
	return str(_row.get("tag", "Shift"))


## `text` with the word "Shift" written as the hold key's name (unchanged with "off").
static func words(text: String) -> String:
	return text.replace("Shift", tag()) if on() else text


## The binding text of the hold key alone ("" with "off"): a row's key of that text is not in force.
static func bare_key() -> String:
	return str(_row.get("key", ""))


## Is key text `text` one that is not in force: the hold key alone, or with Shift (which it would be read as while the
## ship drifts)?
static func dead_key(text: String) -> bool:
	return on() and (text == bare_key() or text == "Shift+" + bare_key())


## The word's own default key for shared row `id`, "" for none.
static func speed_key(id: String) -> String:
	return str((_row.get("speed", {}) as Dictionary).get(id, ""))


## The place on the keyboard of key event `k` (its code when it names no place).
static func _code_of(k: InputEventKey) -> int:
	return int(k.physical_keycode) if int(k.physical_keycode) != 0 else int(k.keycode)


## Is `k` an event of the hold key itself?
static func is_hold_key(k: InputEventKey) -> bool:
	return on() and _code_of(k) == int(_row["code"])


## Event `event` as a shortcut reads it: a key, or a mouse button a row can hold (MOUSE_KEYS), gets shift_pressed =
## held(), so a real Shift (the drift) does not count. With "off", for anything else, for the hold key itself and for a
## lone Shift it is the event as it is.
static func read(event: InputEvent) -> InputEvent:
	if not on():
		return event
	if event is InputEventKey:
		var k := event as InputEventKey
		if is_hold_key(k) or _code_of(k) == KEY_SHIFT:
			return event
	elif not (event is InputEventMouseButton and MOUSE_KEYS.has((event as InputEventMouseButton).button_index)):
		return event
	var out := event.duplicate() as InputEventWithModifiers
	out.shift_pressed = held()
	return out


## Does a press (`pressed`) or release of a row's key have to match its modifiers exactly? A press does. With a hold key
## a release does not: what is held by then must not leave a wheel open or a press half done.
static func exact(pressed: bool) -> bool:
	return pressed or not on()


## Does click `event` ask what a Shift click asks?
static func shift_of(event: InputEventWithModifiers) -> bool:
	return held() if on() else event.shift_pressed


## Does click `event` ask what an Alt click asks?
static func alt_of(event: InputEventWithModifiers) -> bool:
	return event.alt_pressed


## For a poll: is the key that does Shift's work in a shortcut down?
static func shift_held() -> bool:
	return held() if on() else Input.is_key_pressed(KEY_SHIFT)


## The game lost focus, so the hold key's release may never come: send one.
static func let_go() -> void:
	if not held():
		return
	var up := InputEventKey.new()
	up.physical_keycode = int(_row["code"]) as Key
	up.keycode = int(_row["code"]) as Key
	up.pressed = false
	Input.parse_input_event(up)


## Does the row of action `action` keep the real Shift (REAL_SHIFT)?
static func real_action(action: String) -> bool:
	return REAL_SHIFT.has(action)


## Is key text `text` the key of such a row now? Screens then write its Shift as "Shift".
static func real_text(text: String) -> bool:
	for action: String in REAL_SHIFT:
		for mode: String in ["shared", "flying", "home"]:
			if KeyMap.effective_keys(mode, action).has(text):
				return true
	return false


## Is key text `text` of action `action` one no InputMap event can answer (a polled action on the hold key)?
static func tapped_only(action: String, text: String) -> bool:
	if not on() or not POLLED.has(action):
		return false
	var p := KeyCodes.parse(text)
	return bool(p["ok"]) and not bool(p["mouse"]) and bool(p["shift"])


## The polled action whose hold key combination key press `k` (already through read()) is, "" for none.
static func polled_action(k: InputEventKey) -> String:
	if not on() or not k.shift_pressed:
		return ""
	for action: String in POLLED:
		for text: String in KeyMap.effective_keys("flying", action):
			if tapped_only(action, text) and KeyCodes.make_event(text).is_match(k, true):
				return action
	return ""


## Are the zoom keys left alone now? Yes while a hold key with speed keys of its own (on the zoom keys) is down.
static func skips_zoom() -> bool:
	return held() and not (_row.get("speed", {}) as Dictionary).is_empty()
