extends Node
## WHAT THIS IS: the check of part B of the ping marks: the seven ping sounds and the silence offset they need
## (SfxSynth.delayed, PingSounds, the twelve streams Sfx bakes), the cue detector that plays them and shows the refusal
## text (PingCues), and the dark edge tab for a ping that is off the screen (PingEdge). It proves the sound table (pitches,
## lengths, starts, the loudest being Danger, every cue done within 0.25 s, a quiet twin of each kind at half loudness), the
## baked samples (a real gap of silence between the notes of a two-note cue, a loud stretch inside every note), that the sounds
## that existed before are byte for byte the same, that Sfx plays the new cues with no gap between two plays, what the
## detector reports for a new ping, a merged repeat, an accepted order and a refusal, that a live ping sends one cue and a
## spectator's sends none, where the edge tab goes and that it is shown only for a live, not refused ping that is off the
## screen, and, by reading the code's text, that the tab carries no word and is never a triangle, that none of the new code
## draws where it should not or touches the simulation, and that the cue and the tab follow the viewing team.
##
## HOW IT WORKS: setup() takes the finished World and stops its clock; the first physics tick of this node runs every case
## once and quits (the live cases wait for whole frames, because the HUD's own parts run once a frame). The match's clock is
## moved by hand as tests/ping_marks_check.gd does it. Everything this job adds is reached by name through a loaded script, a
## method list, a constant map or has_method with callv, never by a typed call, so a tree that lacks a part fails by counted
## FAIL lines and never by a parse error. Every pass or fail goes through one helper, _check(). The sounds and the picture are
## not heard or seen here: the lead listens and looks.
##
## HOW TO RUN IT ("godot" is the Godot console program, started from the folder that holds remake/):
##   godot --headless --path remake --fixed-fps 60 -- --auto --role=admiral --bot=input --no-admiral-ai --force-hud --seed=7 --test=ping_marks_b_check
##
## HOW TO READ THE OUTPUT: one line per check, "PASS <label>" or "FAIL <label> <what is wrong>", then
## "ping_marks_b_check: N checks, M failures" and, when M is 0, "ping_marks_b_check: 0 failures".
##
## WHO USES IT: main.gd loads it for --test=ping_marks_b_check (it loads tests/<name>.gd, adds it after the World and the HUD
## and calls setup()). It only reads the game it runs in, apart from the pings it sends and the clock it moves.

## The script of the synthesizer (it gets the silence-offset function).
const SYNTH_PATH := "res://scripts/audio/sfx_synth.gd"
## The script of the sound table.
const SOUNDS_PATH := "res://scripts/data/ping_sounds.gd"
## The script of the cue detector.
const CUES_PATH := "res://scripts/ui/rts/ping_cues.gd"
## The script of the edge tab.
const EDGE_PATH := "res://scripts/ui/rts/ping_edge.gd"
## The script of the mark drawing (read for the fade strength).
const GLYPHS_PATH := "res://scripts/ui/rts/ping_glyphs.gd"
## The script of the sound player.
const SFX_PATH := "res://scripts/audio/sfx.gd"
## The script of the HUD (read as text only).
const HUD_PATH := "res://scripts/ui/hud.gd"
## Samples per second of every baked sound.
const RATE := 22050
## The five kinds of ping.
const KINDS := ["look", "attack", "defend", "retreat", "danger"]
## The seven cue ids the table must hold, in this order.
const IDS := ["look", "attack", "defend", "retreat", "danger", "accept", "refuse"]
## The layers of the cues whose design is fixed: pitch, length, wave, slide and start of each note, in time order.
const WANT := {
	"look": [{"hz": 1000.0, "dur": 0.06, "wave": "sine", "slide": 0.0, "at": 0.0}],
	"attack": [{"hz": 880.0, "dur": 0.05, "wave": "square", "slide": 0.0, "at": 0.0}, {"hz": 660.0, "dur": 0.05, "wave": "square", "slide": 0.0, "at": 0.08}],
	"defend": [{"hz": 360.0, "dur": 0.12, "wave": "triangle", "slide": 0.0, "at": 0.0}, {"hz": 360.0, "dur": 0.08, "wave": "triangle", "slide": 0.0, "at": 0.16}],
	"retreat": [{"hz": 700.0, "dur": 0.22, "wave": "sine", "slide": -350.0, "at": 0.0}],
	"danger": [{"hz": 600.0, "dur": 0.08, "wave": "saw", "slide": 0.0, "at": 0.0}, {"hz": 600.0, "dur": 0.08, "wave": "saw", "slide": 0.0, "at": 0.13}],
	"accept": [{"hz": 600.0, "dur": 0.12, "wave": "sine", "slide": 300.0, "at": 0.0}],
}
## The words that may not appear in the code of the edge tab (it carries no word, digit or letter).
const TEXT_CALLS := ["draw_string", "draw_char", "draw_multiline_string"]
## The words that may not appear in the code of the three new sources (they only read the book).
const SIM_CALLS := ["world.orders", ".submit(", "book.add(", "set_state(", "renew("]

## The running match (set by setup()).
var world: World
## True once the checks have run (they run once).
var _done := false
## How many checks have printed a line.
var _checks := 0
## How many of them failed.
var _fails := 0
## The scripts loaded so far: path -> Script, or null when the file is missing.
var _scripts := {}
## The names of the functions of each loaded script: path -> {name -> true}.
var _names := {}
## The names of the ping_ cues Events.cue sent while a live case ran.
var _seen: Array = []
## The time the check started (milliseconds), for the safety stop.
var _t0 := 0


## main.gd calls this once, right after the World is built. The match's own clock stops: the check takes the ticks.
func setup(w: World) -> void:
	world = w
	world.set_physics_process(false)
	_t0 = Time.get_ticks_msec()


## Godot calls this every tick. On the first one, run every case, print the result and quit.
func _physics_process(_dt: float) -> void:
	if world == null or _done:
		return
	_done = true
	_run()


## A safety stop: a check that is still waiting after 150 seconds of real time says so and quits.
func _process(_dt: float) -> void:
	if _done and Time.get_ticks_msec() - _t0 > 150000:
		print("ping_marks_b_check: timeout")
		get_tree().quit()


## Run every case, print the verdict and quit.
func _run() -> void:
	_b01()
	_b02()
	_b03()
	_b04()
	_b05()
	_b06()
	_b07()
	await _b08()
	_b09()
	await _b10()
	_b11()
	_b12()
	_b13()
	_b14()
	print("ping_marks_b_check: %d checks, %d failures" % [_checks, _fails])
	if _fails == 0:
		print("ping_marks_b_check: 0 failures")
	print("RESULT ping_marks_b_check %d failures, %d ms" % [_fails, Time.get_ticks_msec() - _t0])
	get_tree().quit()


## Print a PASS or FAIL line for the check `what` (`ok` = it passed), with a `detail`, and count the failure.
func _check(what: String, ok: bool, detail: String = "") -> void:
	_checks += 1
	print("%s %s %s" % ["PASS" if ok else "FAIL", what, detail if not ok else ""])
	if not ok:
		_fails += 1


# --- helpers: reach a thing by name, never by a typed call -----------------------------------

## The script at `path` (loaded once), or null when its file is not there.
func _script(path: String) -> Script:
	if _scripts.has(path):
		return _scripts[path] as Script
	var s: Script = null
	if ResourceLoader.exists(path):
		s = load(path) as Script
	_scripts[path] = s
	var names := {}
	if s != null:
		for m: Dictionary in s.get_script_method_list():
			names[str(m["name"])] = true
	_names[path] = names
	return s


## Does the script at `path` have a function called `fname`?
func _has_fn(path: String, fname: String) -> bool:
	if _script(path) == null:
		return false
	return (_names[path] as Dictionary).has(fname)


## Call the static function `fname` of the script at `path` with `args`; null when the script or the function is missing.
func _call(path: String, fname: String, args: Array) -> Variant:
	if not _has_fn(path, fname):
		return null
	return _script(path).callv(fname, args)


## The constants of the script at `path` ({} when it is missing).
func _consts(path: String) -> Dictionary:
	var s := _script(path)
	if s == null:
		return {}
	return s.get_script_constant_map()


## The text of the file at `path`, or "" when it is missing.
func _src(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	return FileAccess.get_file_as_string(path)


## The code of the file at `path`: its text without the lines that are only a comment. A missing or empty file gives ""
## (so every "is there" test is false for it, and a missing file is never read as code).
func _code(path: String) -> String:
	var text := _src(path)
	if text.is_empty():
		return ""
	var out := ""
	for line: String in text.split("\n"):
		if line.strip_edges().begins_with("#"):
			continue
		out += line + "\n"
	return out


## True when `a` and `b` differ by less than `eps`.
func _near(a: float, b: float, eps: float = 0.001) -> bool:
	return absf(a - b) < eps


## A whole number out of `v`, or `fallback` when `v` is not a number (so a missing thing never reads as a real 0).
func _int_of(v: Variant, fallback: int) -> int:
	if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
		return int(v)
	return fallback


## Take `ticks` whole ticks of the world.
func _step(ticks: int) -> void:
	for i in ticks:
		world._physics_process(1.0 / 60.0)


## Let `n` whole frames pass (the HUD's parts run once a frame).
func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## The HUD of the running match, or null.
func _hud() -> Node:
	return get_tree().root.find_child("Hud", true, false)


## The part `prop` of the HUD (its PingCues or PingEdge), or null when the HUD or the part is missing.
func _hud_part(prop: String) -> Object:
	var h := _hud()
	if h == null:
		return null
	var v: Variant = h.get(prop)
	if v is Object:
		return v as Object
	return null


## A Sfx the check makes itself the way tests/callout_check.gd does (the headless HUD run makes none).
func _make_sfx() -> Node:
	var sfx := Sfx.new()
	add_child(sfx)
	sfx.setup(world)
	return sfx


## The layers of a cue's table entry that are notes (not hiss), sorted by their start.
func _tones(layers: Variant) -> Array:
	var out: Array = []
	if layers is Array:
		for l: Variant in (layers as Array):
			if l is Dictionary and not (l as Dictionary).has("noise"):
				out.append(l)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.get("at", 0.0)) < float(b.get("at", 0.0)))
	return out


## The layers of a cue's table entry that are hiss.
func _hiss(layers: Variant) -> Array:
	var out: Array = []
	if layers is Array:
		for l: Variant in (layers as Array):
			if l is Dictionary and (l as Dictionary).has("noise"):
				out.append(l)
	return out


## The samples (-1..1) of a baked sound, or an empty list when it is not a sound.
func _samples(stream: Variant) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if not (stream is AudioStreamWAV):
		return out
	var data: PackedByteArray = (stream as AudioStreamWAV).data
	var n := int(data.size() * 0.5)
	out.resize(n)
	for i in n:
		out[i] = float(data.decode_s16(i * 2)) / 32767.0
	return out


## The biggest |sample| of `s` between `t0` and `t1` seconds (0 for an empty stretch).
func _peak_in(s: PackedFloat32Array, t0: float, t1: float) -> float:
	var a := maxi(0, int(t0 * RATE))
	var b := mini(s.size(), int(t1 * RATE))
	var best := 0.0
	for i in range(a, b):
		best = maxf(best, absf(s[i]))
	return best


## The sound `id` (soft or not) baked by PingSounds with a fresh generator seeded 1, or null.
func _bake(id: String, soft: bool) -> Variant:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	return _call(SOUNDS_PATH, "bake", [id, soft, rng])


## The names of the cues in `events` (what PingCues.events gave), as a list.
func _cue_names(events: Variant) -> Array:
	var out: Array = []
	if events is Array:
		for e: Variant in (events as Array):
			if e is Dictionary:
				out.append(str((e as Dictionary).get("cue", "")))
	return out


## The text of event `i` of `events` ("<none>" when there is no such event).
func _text_at(events: Variant, i: int) -> String:
	if events is Array and i < (events as Array).size() and (events as Array)[i] is Dictionary:
		return str(((events as Array)[i] as Dictionary).get("text", "<missing>"))
	return "<none>"


## A ping object made up for the detector: number `id`, kind `what`, sent by seat `seat`, born on tick `born`.
func _ping(id: int, what: String, seat: int, born: int) -> Ping:
	var p := Ping.new()
	p.id = id
	p.what = what
	p.seat = seat
	p.born = born
	p.point = Vector2(100.0, 100.0)
	return p


## A PingCues made for the cases (never added to the scene), or null when the class is missing.
func _new_cues() -> Object:
	var s := _script(CUES_PATH)
	if s == null or not s.can_instantiate():
		return null
	return s.new() as Object


## One step of the edge walk the way hud_alarm.gd walks it: from the middle `centre` along the line to `at`, out to the
## rectangle `room` (half sizes).
func _walk(at: Vector2, centre: Vector2, room: Vector2) -> Vector2:
	var dir := (at - centre).normalized()
	var k := minf(room.x / maxf(absf(dir.x), 0.0001), room.y / maxf(absf(dir.y), 0.0001))
	return centre + dir * k


# --- B01: the silence offset ------------------------------------------------------------------

## B01 SfxSynth.delayed puts the given silence in front of a layer and leaves it alone for no delay.
func _b01() -> void:
	var layer := PackedFloat32Array()
	for i in 1000:
		layer.append(0.1 + float(i) * 0.0005)
	var lead := int(float(RATE) * 0.01)
	var shifted: Variant = _call(SYNTH_PATH, "delayed", [layer, 0.01])
	var ok := shifted is PackedFloat32Array
	var detail := "type %d, function there: %s" % [typeof(shifted), _has_fn(SYNTH_PATH, "delayed")]
	if ok:
		var s: PackedFloat32Array = shifted
		ok = s.size() == layer.size() + lead
		detail = "size %d, want %d" % [s.size(), layer.size() + lead]
		if ok:
			for i in lead:
				if s[i] != 0.0:
					ok = false
					detail = "sample %d is not silent" % i
					break
		if ok:
			for i in layer.size():
				if s[lead + i] != layer[i]:
					ok = false
					detail = "sample %d moved" % i
					break
	_check("B01 SfxSynth.delayed with 0.01 s puts int(22050 * 0.01) silent samples in front of the layer and keeps it whole", ok, detail)
	for d: float in [0.0, -0.5]:
		var same: Variant = _call(SYNTH_PATH, "delayed", [layer, d])
		var same_ok := same is PackedFloat32Array
		if same_ok:
			var t: PackedFloat32Array = same
			same_ok = t.size() == layer.size()
			if same_ok:
				for i in layer.size():
					if t[i] != layer[i]:
						same_ok = false
						break
		_check("B01 SfxSynth.delayed with delay %s returns the layer's content unchanged" % str(d), same_ok, "type %d" % typeof(same))


# --- B02: the table ----------------------------------------------------------------------------

## B02 the seven cue ids and the notes of each cue are the design's numbers.
func _b02() -> void:
	var c := _consts(SOUNDS_PATH)
	var ids: Variant = c.get("IDS", null)
	_check("B02 PingSounds.IDS is the seven ids", ids is Array and (ids as Array) == IDS, str(ids))
	var cues: Variant = c.get("CUES", null)
	var table: Dictionary = {}
	if cues is Dictionary:
		table = cues
	for id: String in WANT.keys():
		var want: Array = WANT[id]
		var tones := _tones(table.get(id, null))
		var ok := tones.size() == want.size()
		var detail := "%d notes, want %d" % [tones.size(), want.size()]
		if ok:
			for i in want.size():
				var w: Dictionary = want[i]
				var t: Dictionary = tones[i]
				var same := _near(float(t.get("hz", -1.0)), float(w["hz"])) and _near(float(t.get("dur", -1.0)), float(w["dur"])) and str(t.get("wave", "")) == str(w["wave"]) and _near(float(t.get("slide", 0.0)), float(w["slide"])) and _near(float(t.get("at", -1.0)), float(w["at"]))
				if not same:
					ok = false
					detail = "note %d is %s, want %s" % [i, str(t), str(w)]
					break
		if id == "danger" and ok:
			var hiss := _hiss(table.get(id, null))
			ok = hiss.size() == 1 and _near(float((hiss[0] as Dictionary).get("dur", -1.0)), 0.03)
			detail = "hiss layers: %s" % str(hiss)
		_check("B02 the %s cue has the design's notes" % id, ok, detail)
	var refuse := _tones(table.get("refuse", null))
	var refuse_ok := refuse.size() == 2
	var refuse_detail := "%d notes" % refuse.size()
	if refuse_ok:
		var first: Dictionary = refuse[0]
		var second: Dictionary = refuse[1]
		refuse_ok = str(first.get("wave", "")) == "square" and str(second.get("wave", "")) == "square" and _near(float(first.get("dur", -1.0)), 0.06) and _near(float(second.get("dur", -1.0)), 0.06) and not _near(float(first.get("hz", 220.0)), 220.0) and not _near(float(second.get("hz", 220.0)), 220.0) and float(second.get("at", 0.0)) >= float(first.get("at", 0.0)) + 0.06
		refuse_detail = "%s and %s" % [str(first), str(second)]
	_check("B02 the refuse cue is two square buzzes of 0.06 s with a gap between them and not at 220 Hz", refuse_ok, refuse_detail)


# --- B03: lengths and loudness -----------------------------------------------------------------

## B03 every cue is done within 0.25 s, Danger is the loudest, the quiet twin is half, the names.
func _b03() -> void:
	var c := _consts(SOUNDS_PATH)
	var cues: Variant = c.get("CUES", null)
	var table: Dictionary = {}
	if cues is Dictionary:
		table = cues
	var all_short := true
	var detail := ""
	var agree := true
	var agree_detail := ""
	var top := {}
	for id: String in IDS:
		var end: Variant = _call(SOUNDS_PATH, "end_of", [id])
		var e := float(end) if (typeof(end) == TYPE_FLOAT or typeof(end) == TYPE_INT) else 99.0
		if e > 0.25 + 0.000001:
			all_short = false
		detail += " %s=%.3f" % [id, e]
		var from_table := 0.0
		var peak := 0.0
		var layers: Variant = table.get(id, null)
		if layers is Array:
			for l: Variant in (layers as Array):
				if l is Dictionary:
					var d: Dictionary = l
					from_table = maxf(from_table, float(d.get("at", 0.0)) + float(d.get("dur", 0.0)))
					peak = maxf(peak, float(d.get("peak", 0.0)))
		top[id] = peak
		if not _near(e, from_table) or from_table <= 0.0:
			agree = false
			agree_detail += " %s end_of=%.3f table=%.3f" % [id, e, from_table]
	_check("B03 end_of is at most 0.25 s for all seven cues", all_short, detail)
	_check("B03 end_of is the end of the last layer of the table", agree, agree_detail)
	var end_defend: Variant = _call(SOUNDS_PATH, "end_of", ["defend"])
	_check("B03 the defend cue ends at 0.24 s", (typeof(end_defend) == TYPE_FLOAT or typeof(end_defend) == TYPE_INT) and _near(float(end_defend), 0.24), str(end_defend))
	var loudest := true
	var danger_peak := float(top.get("danger", 0.0))
	for id: String in IDS:
		if id != "danger" and float(top.get(id, 0.0)) >= danger_peak:
			loudest = false
	_check("B03 the highest peak of the table belongs to danger", loudest and danger_peak > 0.0, str(top))
	_check("B03 SOFT_GAIN is 0.5", c.has("SOFT_GAIN") and _near(float(c["SOFT_GAIN"]), 0.5, 0.0000001), str(c.get("SOFT_GAIN", null)))
	var names_ok := true
	var names_detail := ""
	for id: String in IDS:
		var loud: Variant = _call(SOUNDS_PATH, "cue_name", [id, false])
		var soft: Variant = _call(SOUNDS_PATH, "cue_name", [id, true])
		if str(loud) != "ping_" + id or str(soft) != "ping_" + id + "_soft":
			names_ok = false
			names_detail += " %s -> %s, %s" % [id, str(loud), str(soft)]
	_check("B03 cue_name gives ping_<id> and ping_<id>_soft", names_ok, names_detail)


# --- B04: baked samples ------------------------------------------------------------------------

## B04 the baked cues have a silent gap between their notes and a loud stretch in each note; the quiet twin is half.
func _b04() -> void:
	var c := _consts(SOUNDS_PATH)
	var cues: Variant = c.get("CUES", null)
	var table: Dictionary = {}
	if cues is Dictionary:
		table = cues
	# Each cue: the notes [start, end] and the stretch inside the gap [start, end] (the refuse cue's numbers come from the table).
	var shapes := {
		"attack": {"notes": [[0.0, 0.05], [0.08, 0.13]], "gap": [0.055, 0.075]},
		"defend": {"notes": [[0.0, 0.12], [0.16, 0.24]], "gap": [0.125, 0.155]},
		"danger": {"notes": [[0.0, 0.08], [0.13, 0.21]], "gap": [0.085, 0.125]},
	}
	var refuse := _tones(table.get("refuse", null))
	if refuse.size() == 2:
		var a: Dictionary = refuse[0]
		var b: Dictionary = refuse[1]
		var a0 := float(a.get("at", 0.0))
		var a1 := a0 + float(a.get("dur", 0.0))
		var b0 := float(b.get("at", 0.0))
		var b1 := b0 + float(b.get("dur", 0.0))
		shapes["refuse"] = {"notes": [[a0, a1], [b0, b1]], "gap": [a1 + 0.005, b0 - 0.005]}
	else:
		shapes["refuse"] = {"notes": [[0.0, 0.06], [0.1, 0.16]], "gap": [0.065, 0.095]}
	for id: String in ["attack", "defend", "danger", "refuse"]:
		var s := _samples(_bake(id, false))
		var shape: Dictionary = shapes[id]
		var gap: Array = shape["gap"]
		var quiet := _peak_in(s, float(gap[0]), float(gap[1]))
		_check("B04 the %s cue is silent across the middle of its gap" % id, s.size() > 0 and float(gap[1]) > float(gap[0]) and quiet < 0.0005, "%d samples, loudest in the gap %.5f" % [s.size(), quiet])
		var loud_ok := s.size() > 0
		var loud_detail := ""
		for n: Array in (shape["notes"] as Array):
			var p := _peak_in(s, float(n[0]), float(n[1]))
			if p <= 0.01:
				loud_ok = false
			loud_detail += " [%.2f-%.2f]=%.4f" % [float(n[0]), float(n[1]), p]
		_check("B04 the %s cue is loud inside each of its notes" % id, loud_ok, loud_detail)
	for id: String in KINDS:
		var loud_s := _samples(_bake(id, false))
		var soft_s := _samples(_bake(id, true))
		var loud_max := _peak_in(loud_s, 0.0, 1.0)
		var soft_max := _peak_in(soft_s, 0.0, 1.0)
		var ratio := soft_max / loud_max if loud_max > 0.0 else -1.0
		_check("B04 the quiet twin of %s is between 0.4 and 0.6 of its loudness" % id, ratio >= 0.4 and ratio <= 0.6, "ratio %.3f (%.4f of %.4f)" % [ratio, soft_max, loud_max])


# --- B05: the old sounds are unchanged ---------------------------------------------------------

## B05 the six old sounds that draw random numbers are byte for byte what the tip's order and seed give.
func _b05() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var want := {}
	want["torp"] = SfxSynth.bake(0.24, [SfxSynth.tone(140.0, 0.22, "saw", 0.12, -60.0), SfxSynth.noise(0.12, 0.08, rng)])
	want["flak"] = SfxSynth.bake(0.1, [SfxSynth.noise(0.09, 0.12, rng), SfxSynth.tone(220.0, 0.08, "square", 0.06, -80.0)])
	want["shell"] = SfxSynth.bake(0.18, [SfxSynth.tone(110.0, 0.16, "saw", 0.12, -40.0), SfxSynth.noise(0.1, 0.1, rng)])
	want["hit"] = SfxSynth.bake(0.06, [SfxSynth.noise(0.05, 0.1, rng)])
	want["boom"] = SfxSynth.bake(0.32, [SfxSynth.noise(0.28, 0.2, rng), SfxSynth.tone(90.0, 0.3, "sine", 0.16, -40.0)])
	want["bump"] = SfxSynth.bake(0.1, [SfxSynth.noise(0.08, 0.14, rng), SfxSynth.tone(70.0, 0.08, "sine", 0.1, 0.0)])
	var sfx := _make_sfx()
	var streams: Variant = sfx.get("_streams")
	var same := streams is Dictionary
	var detail := "no _streams"
	if same:
		detail = ""
		for k: String in want.keys():
			var got: Variant = (streams as Dictionary).get(k, null)
			if not (got is AudioStreamWAV) or (got as AudioStreamWAV).data != (want[k] as AudioStreamWAV).data:
				same = false
				detail += " " + k
	_check("B05 the six old hiss sounds are byte for byte unchanged (torp flak shell hit boom bump)", same, "differs:" + detail)
	sfx.free()


# --- B06: Sfx and the new streams --------------------------------------------------------------

## How many voices of `sfx` hold stream `stream` (0 when there is no stream).
func _voices_with(sfx: Node, stream: Variant) -> int:
	if not (stream is AudioStream):
		return 0
	var players: Variant = sfx.get("_players")
	var n := 0
	if players is Array:
		for p: Variant in (players as Array):
			if p is AudioStreamPlayer and (p as AudioStreamPlayer).stream == stream:
				n += 1
	return n


## B06 Sfx holds the twelve new streams, plays a ping cue on a voice, plays the same cue twice at once, ignores unknown
## names and gives no ping cue a minimum gap.
func _b06() -> void:
	var sfx := _make_sfx()
	var sv: Variant = sfx.get("_streams")
	var streams: Dictionary = {}
	if sv is Dictionary:
		streams = sv
	var missing := ""
	for id: String in IDS:
		if not streams.has("ping_" + id):
			missing += " ping_" + id
	for id: String in KINDS:
		if not streams.has("ping_" + id + "_soft"):
			missing += " ping_" + id + "_soft"
	_check("B06 Sfx holds the 12 new streams (seven names and five soft ones)", missing == "", "missing:" + missing)
	var attack: Variant = streams.get("ping_attack", null)
	var before := _voices_with(sfx, attack)
	sfx.call("_on_cue", "ping_attack", Vector2.ZERO)
	var once := _voices_with(sfx, attack)
	_check("B06 _on_cue(ping_attack) puts the stream on a voice", before == 0 and once == 1, "before %d, after %d" % [before, once])
	sfx.call("_on_cue", "ping_attack", Vector2.ZERO)
	var twice := _voices_with(sfx, attack)
	_check("B06 the same ping cue sent twice at once plays twice (no gap)", twice == 2, "voices %d" % twice)
	var next_before: Variant = sfx.get("_next")
	sfx.call("_on_cue", "ping_zzz_not_a_cue", Vector2.ZERO)
	var next_after: Variant = sfx.get("_next")
	_check("B06 an unknown cue name is still ignored", next_before == next_after and _voices_with(sfx, attack) == 2, "%s -> %s" % [str(next_before), str(next_after)])
	var gap_keys := ""
	for k: Variant in Sfx.MIN_GAP.keys():
		if str(k).begins_with("ping_"):
			gap_keys += " " + str(k)
	_check("B06 Sfx.MIN_GAP has no key starting ping_", gap_keys == "", gap_keys)
	sfx.free()


# --- B07: the detector -------------------------------------------------------------------------

## B07 what PingCues.events reports for made-up pings.
func _b07() -> void:
	var cue_of_ok := true
	var cue_of_detail := ""
	for k: String in KINDS:
		var loud: Variant = _call(CUES_PATH, "cue_of", [k, false])
		var soft: Variant = _call(CUES_PATH, "cue_of", [k, true])
		if str(loud) != "ping_" + k or str(soft) != "ping_" + k + "_soft":
			cue_of_ok = false
			cue_of_detail += " %s -> %s, %s" % [k, str(loud), str(soft)]
	_check("B07 cue_of gives ping_<kind> and ping_<kind>_soft", cue_of_ok, cue_of_detail)
	var det := _new_cues()
	if det == null:
		_check("B07 PingCues can be made", false, "no PingCues script")
		return
	# After remember() a re-scan returns nothing.
	var known: Array = [_ping(1, "look", 3, 10)]
	det.callv("remember", [known])
	var quiet: Variant = det.callv("events", [known, 3])
	_check("B07 after remember() a re-scan returns nothing", quiet is Array and (quiet as Array).is_empty(), str(quiet))
	det.free()
	# A new ping of each kind gives its own cue; a merged repeat gives the soft cue once.
	for k: String in KINDS:
		var d1 := _new_cues()
		d1.callv("remember", [[]])
		var fresh: Array = [_ping(11, k, 3, 100)]
		var ev: Variant = d1.callv("events", [fresh, 3])
		_check("B07 a new %s ping gives ping_%s with no text" % [k, k], _cue_names(ev) == ["ping_" + k] and _text_at(ev, 0) == "", str(ev))
		d1.free()
		var d2 := _new_cues()
		var p := _ping(12, k, 3, 100)
		var list: Array = [p]
		d2.callv("remember", [list])
		p.born = 160
		var merged: Variant = d2.callv("events", [list, 3])
		var again: Variant = d2.callv("events", [list, 3])
		_check("B07 a merged repeat of %s gives ping_%s_soft once and then nothing" % [k, k], _cue_names(merged) == ["ping_" + k + "_soft"] and again is Array and (again as Array).is_empty(), "%s then %s" % [str(merged), str(again)])
		d2.free()
	# An accepted order gives the accept cue once.
	var d3 := _new_cues()
	var order := _ping(21, "attack", 5, 100)
	order.to = 2
	var order_list: Array = [order]
	d3.callv("remember", [order_list])
	order.state = "accepted"
	var acc: Variant = d3.callv("events", [order_list, 5])
	var acc_again: Variant = d3.callv("events", [order_list, 5])
	_check("B07 a ping turned accepted gives ping_accept once", _cue_names(acc) == ["ping_accept"] and acc_again is Array and (acc_again as Array).is_empty(), "%s then %s" % [str(acc), str(acc_again)])
	d3.free()
	# A refusal: the sender gets the text, another seat only the tone, an empty reason no text.
	var cases := [
		{"label": "the sender's own ping with a reason", "seat": 3, "me": 3, "reason": "Too far: pilot 3", "text": "Too far: pilot 3"},
		{"label": "another seat's ping with a reason", "seat": 5, "me": 3, "reason": "Too far: pilot 3", "text": ""},
		{"label": "the sender's own ping with an empty reason", "seat": 3, "me": 3, "reason": "", "text": ""},
	]
	for cs: Dictionary in cases:
		var d4 := _new_cues()
		var pr := _ping(31, "attack", int(cs["seat"]), 100)
		pr.to = 2
		var pr_list: Array = [pr]
		d4.callv("remember", [pr_list])
		pr.state = "refused"
		pr.reason = str(cs["reason"])
		var refused: Variant = d4.callv("events", [pr_list, int(cs["me"])])
		_check("B07 a refusal of %s gives ping_refuse and the text %s" % [str(cs["label"]), str(cs["text"])], _cue_names(refused) == ["ping_refuse"] and _text_at(refused, 0) == str(cs["text"]), str(refused))
		d4.free()
	# An answer that lands in the same frame as the ping (first seen already answered, or renewed and answered at once)
	# still gives the kind's cue and then the answer's cue, with the refusal text rule.
	var same_frame := [
		{"label": "a ping first seen already refused (the sender's own, with a reason)", "renewed": false, "state": "refused", "reason": "Too far: pilot 3", "want": ["ping_attack", "ping_refuse"], "text": "Too far: pilot 3"},
		{"label": "a ping first seen already refused (another seat's)", "renewed": false, "state": "refused", "reason": "Too far: pilot 3", "want": ["ping_attack", "ping_refuse"], "text": ""},
		{"label": "a ping first seen already accepted", "renewed": false, "state": "accepted", "reason": "", "want": ["ping_attack", "ping_accept"], "text": ""},
		{"label": "a merged repeat refused in the same frame", "renewed": true, "state": "refused", "reason": "Retreating: pilot 3", "want": ["ping_attack_soft", "ping_refuse"], "text": "Retreating: pilot 3"},
		{"label": "a merged repeat accepted in the same frame", "renewed": true, "state": "accepted", "reason": "", "want": ["ping_attack_soft", "ping_accept"], "text": ""},
	]
	for sf: Dictionary in same_frame:
		var d7 := _new_cues()
		var q := _ping(71, "attack", 3 if str(sf["label"]).contains("own") or bool(sf["renewed"]) else 5, 100)
		q.to = 2
		var q_list: Array = [q]
		if bool(sf["renewed"]):
			d7.callv("remember", [q_list])
			q.born = 160
		else:
			d7.callv("remember", [[]])
		q.state = str(sf["state"])
		q.reason = str(sf["reason"])
		var answered: Variant = d7.callv("events", [q_list, 3])
		var answered_again: Variant = d7.callv("events", [q_list, 3])
		_check("B07 %s gives the kind's cue and then the answer's cue (text %s)" % [str(sf["label"]), str(sf["text"])], _cue_names(answered) == sf["want"] and _text_at(answered, 1) == str(sf["text"]) and answered_again is Array and (answered_again as Array).is_empty(), "%s then %s" % [str(answered), str(answered_again)])
		d7.free()
	# Danger is never limited: three in one scan give three cues.
	var d5 := _new_cues()
	d5.callv("remember", [[]])
	var dangers: Array = [_ping(41, "danger", 1, 100), _ping(42, "danger", 2, 100), _ping(43, "danger", 3, 100)]
	var many: Variant = d5.callv("events", [dangers, 9])
	_check("B07 three Danger pings born in one scan give three ping_danger cues", _cue_names(many) == ["ping_danger", "ping_danger", "ping_danger"], str(many))
	d5.free()
	# A ping that left the list drops out of what the detector remembers.
	var d6 := _new_cues()
	var gone: Array = [_ping(51, "look", 3, 100)]
	d6.callv("remember", [gone])
	var held := _int_of(d6.callv("remembered_count", []) if d6.has_method("remembered_count") else null, -1)
	d6.callv("events", [[], 3])
	var left := _int_of(d6.callv("remembered_count", []) if d6.has_method("remembered_count") else null, -1)
	_check("B07 a ping that is no longer in the list drops out of what the detector remembers", held == 1 and left == 0, "held %d, left %d" % [held, left])
	d6.free()


# --- B08: live ---------------------------------------------------------------------------------

## Count the ping cues Events.cue sends while a live case runs.
func _on_cue(cue_name: String, _pos: Vector2) -> void:
	if cue_name.begins_with("ping_"):
		_seen.append(cue_name)


## B08 a live ping sends one ping_look for the viewing team; the same kind of new ping sends none and shows no tab for a
## spectator; nothing bursts when the viewer comes back.
func _b08() -> void:
	var cues := _hud_part("ping_cues")
	var edge := _hud_part("ping_edge")
	_check("B08 the HUD holds a PingCues as ping_cues", cues != null, "no ping_cues on the HUD")
	var team := world.human_team
	var saved := world.viewer_team
	var centre := world.camera.global_position if world.camera != null else Vector2.ZERO
	var far := centre + Vector2(12000.0, 0.0)
	_seen.clear()
	Events.cue.connect(_on_cue)
	world.viewer_team = team
	await _frames(2)
	var why := PingOrders.send_ping(world, "look", centre)
	_step(2)
	await _frames(2)
	_check("B08 a plain ping sent and carried out makes Events.cue send ping_look once", why == "" and _seen == ["ping_look"], "sent: '%s', cues: %s" % [why, str(_seen)])
	# A spectator: a new far ping of another kind sends no cue and shows no tab.
	world.viewer_team = -1
	world.tick_count += 301
	var why2 := PingOrders.send_ping(world, "attack", far)
	_step(2)
	await _frames(2)
	var tabs := _int_of(edge.get("drawn_tabs") if edge != null else null, -1)
	_check("B08 with the viewer team -1 the same new ping sends no cue and shows no tab", why2 == "" and _seen == ["ping_look"] and tabs == 0, "sent: '%s', cues: %s, tabs: %d" % [why2, str(_seen), tabs])
	# Back on the human's team: no burst for the ping made meanwhile, and its tab shows.
	world.viewer_team = team
	await _frames(2)
	var tabs_back := _int_of(edge.get("drawn_tabs") if edge != null else null, -1)
	_check("B08 back on the human's team the ping made meanwhile plays no cue and shows its tab", _seen == ["ping_look"] and tabs_back == 1, "cues: %s, tabs: %d" % [str(_seen), tabs_back])
	Events.cue.disconnect(_on_cue)
	world.viewer_team = saved


# --- B09: the layout ---------------------------------------------------------------------------

## B09 PingEdge.layout makes one tab on the edge walk for each entry that is off the screen.
func _b09() -> void:
	var centre := Vector2(640.0, 360.0)
	var room := Vector2(610.0, 330.0)
	var inside: Variant = _call(EDGE_PATH, "layout", [[{"at": Vector2(100.0, 100.0), "kind": "look", "alpha": 1.0}], centre, room])
	_check("B09 an entry inside the screen gives no tab", inside is Array and (inside as Array).is_empty(), str(inside))
	var out_at := Vector2(2000.0, 100.0)
	var one: Variant = _call(EDGE_PATH, "layout", [[{"at": out_at, "kind": "attack", "alpha": 0.8}], centre, room])
	var one_ok := one is Array and (one as Array).size() == 1
	var one_detail := str(one)
	if one_ok:
		var t: Dictionary = (one as Array)[0]
		var dir: Vector2 = t.get("dir", Vector2.ZERO)
		one_ok = (t.get("at", Vector2.ZERO) as Vector2).distance_to(_walk(out_at, centre, room)) < 0.01 and _near(dir.length(), 1.0) and dir.distance_to((out_at - centre).normalized()) < 0.001 and str(t.get("kind", "")) == "attack" and _near(float(t.get("alpha", -1.0)), 0.8)
		one_detail = str(t)
	_check("B09 an entry outside gives one tab on the walk, with its direction (length 1), kind and strength", one_ok, one_detail)
	var six_in: Array = []
	var spots: Array[Vector2] = [Vector2(2000.0, 360.0), Vector2(-900.0, 360.0), Vector2(640.0, 2000.0), Vector2(640.0, -900.0), Vector2(2000.0, 2000.0), Vector2(-500.0, -500.0)]
	for i in spots.size():
		six_in.append({"at": spots[i], "kind": KINDS[i % KINDS.size()], "alpha": 0.5 + 0.05 * float(i)})
	var six: Variant = _call(EDGE_PATH, "layout", [six_in, centre, room])
	var six_ok := six is Array and (six as Array).size() == 6
	var six_detail := str(six)
	if six_ok:
		for i in 6:
			var t6: Dictionary = (six as Array)[i]
			if (t6.get("at", Vector2.ZERO) as Vector2).distance_to(_walk(spots[i], centre, room)) >= 0.01 or str(t6.get("kind", "")) != KINDS[i % KINDS.size()]:
				six_ok = false
				six_detail = "tab %d: %s" % [i, str(t6)]
				break
	_check("B09 six entries outside give six tabs (no cap), each on its own walk", six_ok, six_detail)
	var middle: Variant = _call(EDGE_PATH, "layout", [[{"at": centre, "kind": "look", "alpha": 1.0}], centre, room])
	_check("B09 an entry exactly on the centre gives no tab", middle is Array and (middle as Array).is_empty(), str(middle))


# --- B10: the tab's list -----------------------------------------------------------------------

## The tabs the edge node's last draw made (-1 when it has no count).
func _tabs(edge: Object) -> int:
	return _int_of(edge.get("drawn_tabs") if edge != null else null, -1)


## B10 a live far ping gives one tab (at the strength of its age), a refused order and a ping in view give none.
func _b10() -> void:
	var edge := _hud_part("ping_edge")
	_check("B10 the HUD holds a PingEdge as ping_edge", edge != null, "no ping_edge on the HUD")
	var team := world.human_team
	var saved := world.viewer_team
	world.viewer_team = team
	world.tick_count += 1300
	var centre := world.camera.global_position if world.camera != null else Vector2.ZERO
	var far := centre + Vector2(12000.0, 0.0)
	await _frames(2)
	var xf := get_viewport().get_canvas_transform()
	var screen := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	_check("B10 setup: the far point is off the screen and the camera's own point is on it", not screen.has_point(xf * far) and screen.has_point(xf * centre), "far %s, near %s, screen %s" % [str(xf * far), str(xf * centre), str(screen)])
	var why := PingOrders.send_ping(world, "look", far)
	_step(2)
	await _frames(2)
	_check("B10 a live plain ping far outside the view gives one tab", why == "" and _tabs(edge) == 1, "sent '%s', tabs %d" % [why, _tabs(edge)])
	# The strength passed for a ping 1,100 ticks old is the fade strength of that age.
	var book := world.pings[team] as PingBook
	var mine: Ping = null
	if book != null:
		var live: Array[Ping] = book.live(world.tick_count)
		if not live.is_empty():
			mine = live[live.size() - 1]
	var old_ok := false
	var old_detail := "no live ping"
	if mine != null:
		world.tick_count = mine.born + 1100
		var list: Variant = _call(EDGE_PATH, "entries", [world, team, Transform2D.IDENTITY])
		var want: Variant = _call(GLYPHS_PATH, "fade_alpha", [1100])
		old_ok = list is Array and (list as Array).size() == 1 and (typeof(want) == TYPE_FLOAT)
		old_detail = "entries %s, fade_alpha(1100) %s" % [str(list), str(want)]
		if old_ok:
			var e: Dictionary = (list as Array)[0]
			old_ok = _near(float(e.get("alpha", -1.0)), float(want), 0.0001) and str(e.get("kind", "")) == "look" and (e.get("at", Vector2.ZERO) as Vector2).distance_to(Vector2(Order.point(far))) < 0.01
	_check("B10 the strength the list passes for a ping 1,100 ticks old is PingGlyphs.fade_alpha(1100)", old_ok, old_detail)
	await _frames(2)
	_check("B10 a ping 1,100 ticks old still gives its one tab", _tabs(edge) == 1, "tabs %d" % _tabs(edge))
	# A refused order gives no tab.
	if mine != null and book != null:
		book.set_state(mine.id, PingData.STATE_REFUSED, "")
	await _frames(2)
	_check("B10 a refused order gives no tab", mine != null and _tabs(edge) == 0, "tabs %d" % _tabs(edge))
	# A live ping in view gives no tab.
	world.tick_count += 400
	var why2 := PingOrders.send_ping(world, "look", centre)
	_step(2)
	await _frames(2)
	_check("B10 a live ping in view gives no tab", why2 == "" and _tabs(edge) == 0, "sent '%s', tabs %d" % [why2, _tabs(edge)])
	world.viewer_team = saved


# --- B11 to B14: the code's text ---------------------------------------------------------------

## B11 what the code of each new source may and may not hold (each file is read non-empty first).
func _b11() -> void:
	var edge := _code(EDGE_PATH)
	var cues := _code(CUES_PATH)
	var sounds := _code(SOUNDS_PATH)
	var hud := _code(HUD_PATH)
	_check("B11 ping_edge.gd is there", not edge.is_empty(), EDGE_PATH)
	var words := ""
	for w: String in TEXT_CALLS:
		if edge.contains(w):
			words += " " + w
	_check("B11 ping_edge.gd draws no text (none of draw_string, draw_char, draw_multiline_string, nor their outline forms)", not edge.is_empty() and words == "", "found:" + words)
	_check("B11 ping_edge.gd draws the glyph with PingGlyphs.draw_mark(", edge.contains("PingGlyphs.draw_mark("), "no call")
	_check("B11 ping_cues.gd is there", not cues.is_empty(), CUES_PATH)
	_check("B11 ping_sounds.gd is there", not sounds.is_empty(), SOUNDS_PATH)
	_check("B11 ping_cues.gd and ping_sounds.gd draw nothing", not cues.is_empty() and not sounds.is_empty() and not cues.contains("draw_") and not sounds.contains("draw_"), "a draw_ call")
	_check("B11 hud.gd makes the two parts (PingEdge.new() and PingCues.new())", not hud.is_empty() and hud.contains("PingEdge.new()") and hud.contains("PingCues.new()"), "missing")
	_check("B11 ping_cues.gd shows the text with hud.toast( and sends the cue with Events.cue.emit(", cues.contains("hud.toast(") and cues.contains("Events.cue.emit("), "missing")
	var says := ""
	for path: String in [SYNTH_PATH, SFX_PATH, SOUNDS_PATH, CUES_PATH, EDGE_PATH, HUD_PATH]:
		if _code(path).contains("CalloutData.say"):
			says += " " + path
	_check("B11 no file of this part calls CalloutData.say", says == "" and not cues.is_empty() and not edge.is_empty() and not sounds.is_empty(), "found in:" + says)


## B12 the tab is never a triangle: its body has four points and its polygon call is fed by tab_points.
func _b12() -> void:
	var dirs: Array[Vector2] = [Vector2(1.0, 0.0), Vector2(0.0, 1.0), Vector2(-1.0, 0.0), Vector2(0.0, -1.0), Vector2(0.6, 0.8), Vector2(-0.7071, 0.7071)]
	var four := true
	var detail := ""
	for d: Vector2 in dirs:
		var pts: Variant = _call(EDGE_PATH, "tab_points", [Vector2(300.0, 200.0), d])
		if not (pts is PackedVector2Array) or (pts as PackedVector2Array).size() != 4:
			four = false
			detail += " %s -> %s" % [str(d), str(pts)]
	_check("B12 tab_points returns exactly 4 points for any direction", four, detail)
	var edge := _code(EDGE_PATH)
	var polygons := 0
	var loose := ""
	var rects := 0
	for line: String in edge.split("\n"):
		if line.contains("draw_colored_polygon(") or line.contains("draw_polygon("):
			polygons += 1
			if not line.contains("tab_points("):
				loose += " [" + line.strip_edges() + "]"
		if line.contains("draw_rect("):
			rects += 1
	_check("B12 every polygon call in ping_edge.gd is fed by tab_points( on the same line, and there is a polygon or rect call", not edge.is_empty() and loose == "" and (polygons + rects) > 0, "loose:%s, polygons %d, rects %d" % [loose, polygons, rects])


## B13 no simulation code: the three new sources only read the book.
func _b13() -> void:
	for path: String in [CUES_PATH, EDGE_PATH, SOUNDS_PATH]:
		var code := _code(path)
		var found := ""
		for w: String in SIM_CALLS:
			if code.contains(w):
				found += " " + w
		_check("B13 %s is there and holds no simulation call" % path.get_file(), not code.is_empty() and found == "", "found:" + found)


## B14 the cue and the tab follow the viewing team (viewer_team >= 0).
func _b14() -> void:
	for path: String in [CUES_PATH, EDGE_PATH]:
		var code := _code(path)
		_check("B14 %s follows viewer_team >= 0" % path.get_file(), not code.is_empty() and (code.contains("viewer_team >= 0") or code.contains("viewer_team < 0")), "no guard on the viewing team")
