extends Node
## WHAT THIS IS: the check of the four drawings of the Light and the Heavy Bomber (hull ids bomber_light and bomber_heavy), one for
## each team, and of the small table rows that go with them. It prints "bomberart1_check: FAIL <what>" for each difference, then
## counts, the two bombers' damage-model parts, and last "bomberart1_check: N failures".
##
## HOW IT WORKS: it builds the normal match and freezes it, but it reads and changes no match state: it reads data tables and the
## prepared drawings (AurelianPaint, CinderPaint). The raw tables are read first, through each script's constant map, so a missing row
## is a FAIL line and never a script error (the painters hand back the Fighter for an id they do not know, which would pass many of
## the tests here). EXPECTED_CHECKS is the number of checks one run must make: (a) 4 + (b) 4 + (c) 4 + (d) 2 + (e) 4 + (f) 18 +
## (g) 6 + (h) 7 = 49. A different count is itself a failure. The expected numbers are typed here as the check's answer.
## (a) each team has its own drawing of each bomber, not the Fighter's; (b) the attach points; (c) the Aurelian Heavy Bomber has a
## mount socket at each of its two turret guns, its cockpit glass behind the front one and its pad u1 behind the tail one;
## (d) the Heavy Bomber's turret size, and none for the Light; (e) each drawing's box
## (tail end, nose end, half-width); (f) the outlines and plates can be filled, the point and plate counts, the Vhorr simple outline
## by its points, the flame points and the plain outlines; (g) the plain outline, the army-card tag and the icon shape; (h) the guns
## and the engine lights sit inside the outline.
## The PARTS lines print what the damage model gives each bomber, so that two runs (before and after a drawing) can be compared.
##
## HOW TO RUN IT ("godot" is the Godot console program, started from the folder that holds remake/):
##   godot --headless --path remake -- --auto --all-ai --no-pilots --no-jungle --no-admiral-ai --test=bomberart1_check
##
## WHO USES IT: main.gd loads it for --test=bomberart1_check; a check list may run it. It only reads data: the match stands still.

## The two hulls under check.
const NEW_IDS := ["bomber_light", "bomber_heavy"]
## The two teams, in the order of the checks.
const TEAMS := ["aurelian", "vhorr"]
## The script that holds each team's tables HULLS and ATTACH.
const SCRIPT_PATHS := {"aurelian": "res://scripts/data/aurelian_shapes.gd", "vhorr": "res://scripts/data/cinder_shapes.gd"}
## How many checks one run must make (counted in the header).
const EXPECTED_CHECKS := 49
## The Aurelian Heavy Bomber's cockpit glass (the core's mark): 4.8 behind the page's place, so the front turret socket does not cover it.
const HEAVY_GLASS := [Vector2(3.2, 0), Vector2(1.7, 1.1), Vector2(-1.3, 1.4), Vector2(-2, 0), Vector2(-1.3, -1.4), Vector2(1.7, -1.1)]
## Where its pad u1 stands: the place the page drew the tail socket (behind today's tail socket).
const HEAVY_U1 := Vector2(-11.6, 0)
## Every attach point, team -> hull -> slot id -> point (design units).
const ATTACH := {
	"aurelian": {
		"bomber_light": {
			"m1": Vector2(18, 0), "engine": Vector2(-12, 2.4), "util1": Vector2(0, 0), "util2": Vector2(0, 0), "reactor": Vector2(0, 0),
			"shield": Vector2(0, 0), "armour": Vector2(0, 0), "active": Vector2(0, 0),
		},
		"bomber_heavy": {
			"m1": Vector2(18, 0), "m2": Vector2(-8.4, 0), "m3": Vector2(4.8, 0), "engine": Vector2(-14, 4.5), "util1": Vector2(0, 0),
			"reactor": Vector2(0, 0), "shield": Vector2(0, 0), "armour": Vector2(0, 0), "active": Vector2(0, 0),
		},
	},
	"vhorr": {
		"bomber_light": {
			"m1": Vector2(18, 0), "engine": Vector2(-10.3, 1.3), "util1": Vector2(0, 0), "util2": Vector2(0, 0), "reactor": Vector2(0, 0),
			"shield": Vector2(0, 0), "armour": Vector2(0, 0), "active": Vector2(0, 0),
		},
		"bomber_heavy": {
			"m1": Vector2(18, 0), "m2": Vector2(-8.4, 0), "m3": Vector2(4.8, 0), "engine": Vector2(-16.2, 1.8), "util1": Vector2(0, 0),
			"reactor": Vector2(0, 0), "shield": Vector2(0, 0), "armour": Vector2(0, 0), "active": Vector2(0, 0),
		},
	},
}
## Each drawing's box, team -> hull -> (smallest x, largest x, half-width), in design units.
const BOXES := {
	"aurelian": {"bomber_light": Vector3(-12.0, 19.0, 7.2), "bomber_heavy": Vector3(-14.0, 18.6, 6.7)},
	"vhorr": {"bomber_light": Vector3(-15.0, 18.0, 6.0), "bomber_heavy": Vector3(-17.0, 17.5, 7.0)},
}
## How far (design units) a box edge may be from the expected one.
const BOX_SLACK := 0.05
## The flame points of the four drawings.
const JETS := {
	"aurelian": {"bomber_light": [Vector2(-11.4, 0), Vector2(-12, 2.4)], "bomber_heavy": [Vector2(-14, 0), Vector2(-3.5, 4.5)]},
	"vhorr": {"bomber_light": [Vector2(-13, 0), Vector2(0, 5.5)], "bomber_heavy": [Vector2(-17, 0), Vector2(-1, 6)]},
}
## The plain outlines (HullTables.OUTLINES).
const PLAIN := {
	"bomber_light": [Vector2(19, 0), Vector2(-9, 7.2), Vector2(-12, 0), Vector2(-9, -7.2)],
	"bomber_heavy": [Vector2(18.6, 0), Vector2(5, 6.7), Vector2(-14, 5.4), Vector2(-14, -5.4), Vector2(5, -6.7)],
}
## The Vhorr point and plate counts: the whole outline, the whole simple outline, the plates.
const VHORR_COUNTS := {"bomber_light": [26, 16, 3], "bomber_heavy": [36, 18, 11]}
## The Vhorr simple outline's first, second and widest (largest y) point: the Fighter's simple outline has 16 points too.
const VHORR_LO := {
	"bomber_light": [Vector2(12, 0), Vector2(18, 1.9), Vector2(1, 6)],
	"bomber_heavy": [Vector2(11.5, 0), Vector2(17.5, 3), Vector2(-16, 7)],
}
## The most points an Aurelian merged outline may have (GalleryAurelian's cap), and its simple copy.
const AUREL_MAX_OUTLINE := 90
const AUREL_MAX_LO := 40  # the simple copy's cap
## The most points a Vhorr outline may have.
const VHORR_MAX_SIL := 40
## The army-card tag and the icon shape of both bombers: the Medium Bomber's own.
const TAG := "BMB"
const ICON := "bowtie"  # the icon's shape name
## The turret size of the Heavy Bomber (design units of the hull per turret unit).
const HEAVY_TU := 1.3
## How far (design units) a socket may be from its gun, a simple-outline point from the edge, and an engine light outside the edge.
const SOCKET_SLACK := 0.3
const LO_SLACK := 0.1  # a simple-outline point from the outline's edge
const LIGHT_SLACK := 0.05  # an engine light outside the outline's edge

## The running match (set by setup()).
var world: World
## How many checks were made.
var checks := 0
## How many went wrong.
var failures := 0
## team -> the script's table HULLS ({} when the script has none).
var _hulls := {}
## team -> the script's table ATTACH ({} when the script has none).
var _attach := {}


## main.gd calls this once, right after the World is built. Freeze the match and start the run on the next frame.
func setup(w: World) -> void:
	world = w
	world.set_physics_process(false)
	_run.call_deferred()


## Count one check and say what went wrong when `ok` is false.
func _expect(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("bomberart1_check: FAIL %s" % what)


## Run every case, print the verdict and quit.
func _run() -> void:
	for _i in 5:
		await get_tree().process_frame
	for team: String in TEAMS:
		var consts: Dictionary = (load(str(SCRIPT_PATHS[team])) as Script).get_script_constant_map()
		_hulls[team] = consts.get("HULLS", {})
		_attach[team] = consts.get("ATTACH", {})
	_case_own_rows()
	_case_attach()
	_case_sockets()
	_case_turret_size()
	_case_boxes()
	_case_aurelian_shapes()
	_case_vhorr_shapes()
	_case_jets_and_outlines()
	_case_table_rows()
	_case_inside()
	_print_parts()
	if checks != EXPECTED_CHECKS:
		failures += 1
		print("bomberart1_check: FAIL check count %d, expected %d" % [checks, EXPECTED_CHECKS])
	print("bomberart1_check: made %d checks" % checks)
	print("bomberart1_check: %d failures" % failures)
	get_tree().quit()


## Does `team` have its own drawing of `hid` in its raw table.
func _has(team: String, hid: String) -> bool:
	return (_hulls[team] as Dictionary).has(hid)


## The prepared outline of `team`'s drawing of `hid` (only called when the raw row exists).
func _sil(team: String, hid: String) -> PackedVector2Array:
	if team == "aurelian":
		return AurelianPaint.hull(hid)["sil"]
	return CinderPaint.hull(hid)["sil"]


## Is `p` inside polygon `poly`, or at most `slack` from its edge.
func _inside(p: Vector2, poly: PackedVector2Array, slack: float) -> bool:
	return Geometry2D.is_point_in_polygon(p, poly) or _edge_distance(p, poly) <= slack


## How far `p` is from the nearest edge of polygon `poly`.
func _edge_distance(p: Vector2, poly: PackedVector2Array) -> float:
	var best := INF
	for i in poly.size():
		var near := Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])
		best = minf(best, near.distance_to(p))
	return best


## Can polygon `pts` be filled.
func _fills(pts: Array) -> bool:
	return not Geometry2D.triangulate_polygon(PackedVector2Array(pts)).is_empty()


## Case (a): each team has its own drawing of each bomber, not the Fighter's.
func _case_own_rows() -> void:
	for team: String in TEAMS:
		var tab: Dictionary = _hulls[team]
		for hid: String in NEW_IDS:
			_expect(tab.has(hid) and tab[hid] != tab.get("fighter"), "(a) %s %s has no drawing of its own" % [team, hid])


## Case (b): the attach points, each within 0.01.
func _case_attach() -> void:
	for team: String in TEAMS:
		for hid: String in NEW_IDS:
			var have: Dictionary = (_attach[team] as Dictionary).get(hid, {})
			var want: Dictionary = ATTACH[team][hid]
			var bad: Array[String] = []
			for id: String in want:
				var got: Variant = have.get(id, null)
				if not (got is Vector2 and (got as Vector2).distance_to(want[id] as Vector2) <= 0.01):
					bad.append("%s is %s, want %s" % [id, str(got), str(want[id])])
			if have.size() != want.size():
				bad.append("%d points, want %d" % [have.size(), want.size()])
			_expect(bad.is_empty(), "(b) %s %s attach points: %s" % [team, hid, "; ".join(PackedStringArray(bad))])


## Case (c): the Aurelian Heavy Bomber has a mount socket at each of its turret guns (the slots m2 and m3), its cockpit glass is moved
## behind the front one and its pad u1 stands where the page drew the tail socket.
func _case_sockets() -> void:
	var def: Dictionary = Ships.HULLS["bomber_heavy"]
	var u := float(def["length"]) / 36.0
	var mounts: Array = def["mounts"]
	for i in [1, 2]:
		var at: Vector2 = (mounts[i]["off"] as Vector2) / u
		var near := INF
		if _has("aurelian", "bomber_heavy"):
			for sk: Dictionary in AurelianPaint.mount_sockets("bomber_heavy"):
				near = minf(near, (sk["at"] as Vector2).distance_to(at))
		_expect(near <= SOCKET_SLACK, "(c) aurelian bomber_heavy: no mount socket at gun m%d's place %s (nearest %.3f)" % [i + 1, str(at), near])
	var glass: Array = []
	var pad: Variant = null
	if _has("aurelian", "bomber_heavy"):
		for pc: Dictionary in (_hulls["aurelian"] as Dictionary)["bomber_heavy"]["pieces"]:
			if String(pc["id"]) == "u1":
				pad = pc["attach"]
			if String(pc["id"]) != "core":
				continue
			for mk: Dictionary in pc.get("marks", []):
				if String(mk["kind"]) == "glass":
					glass = mk["pts"]
	_expect(_same_points(glass, HEAVY_GLASS), "(c) aurelian bomber_heavy: the cockpit glass is %s, want %s" % [str(glass), str(HEAVY_GLASS)])
	_expect(pad is Vector2 and (pad as Vector2).distance_to(HEAVY_U1) <= 0.001, "(c) aurelian bomber_heavy: u1's attach is %s, want %s" % [str(pad), str(HEAVY_U1)])


## Case (d): the Heavy Bomber's turret size; the Light Bomber has no turret and no row.
func _case_turret_size() -> void:
	var tu: float = float(TurretShapes.HULL_TU.get("bomber_heavy", 0.0))
	_expect(is_equal_approx(tu, HEAVY_TU), "(d) HULL_TU bomber_heavy is %s, want %s" % [str(tu), str(HEAVY_TU)])
	_expect(not TurretShapes.HULL_TU.has("bomber_light"), "(d) HULL_TU holds a row for bomber_light, which has no turret")


## Case (e): the box of each drawing.
func _case_boxes() -> void:
	for team: String in TEAMS:
		for hid: String in NEW_IDS:
			var want: Vector3 = BOXES[team][hid]
			var x_min := INF
			var x_max := -INF
			var hw := 0.0
			if _has(team, hid):
				for p: Vector2 in _sil(team, hid):
					x_min = minf(x_min, p.x)
					x_max = maxf(x_max, p.x)
					hw = maxf(hw, absf(p.y))
			var ok := absf(x_min - want.x) <= BOX_SLACK and absf(x_max - want.y) <= BOX_SLACK and absf(hw - want.z) <= BOX_SLACK
			_expect(ok, "(e) %s %s box is x %.3f to %.3f, half-width %.3f; want %.2f to %.2f, %.2f" % [team, hid, x_min, x_max, hw, want.x, want.y, want.z])


## Case (f), the Aurelian half: the merged outline, its simple copy, and every new piece and mark by itself.
func _case_aurelian_shapes() -> void:
	var medium: Dictionary = AurelianPaint.hull("bomber")
	print("bomberart1_check: COUNT aurelian bomber (medium): outline %d, lo %d, pieces %d" % [(medium["sil"] as PackedVector2Array).size(), (medium["lo"] as PackedVector2Array).size(), (medium["pieces"] as Array).size()])
	for hid: String in NEW_IDS:
		var whole := false
		var lo_ok := false
		var said := "no row"
		var bad: Array[String] = []
		if _has("aurelian", hid):
			var rec: Dictionary = AurelianPaint.hull(hid)
			var sil: PackedVector2Array = rec["sil"]
			var lo: PackedVector2Array = rec["lo"]
			var box_lo := Vector2(INF, INF)
			var box_hi := Vector2(-INF, -INF)
			for pc: Dictionary in rec["pieces"]:
				for p: Vector2 in pc["pts"]:
					box_lo = box_lo.min(p)
					box_hi = box_hi.max(p)
			var sil_lo := Vector2(INF, INF)
			var sil_hi := Vector2(-INF, -INF)
			for p: Vector2 in sil:
				sil_lo = sil_lo.min(p)
				sil_hi = sil_hi.max(p)
			whole = sil.size() <= AUREL_MAX_OUTLINE and _fills(Array(sil)) and (box_lo - sil_lo).length() < 0.05 and (box_hi - sil_hi).length() < 0.05
			said = "%d points, pieces reach %s to %s, outline %s to %s" % [sil.size(), str(box_lo), str(box_hi), str(sil_lo), str(sil_hi)]
			lo_ok = lo.size() <= AUREL_MAX_LO and _fills(Array(lo))
			print("bomberart1_check: COUNT aurelian %s: outline %d, lo %d, pieces %d" % [hid, sil.size(), lo.size(), (rec["pieces"] as Array).size()])
			for pc: Dictionary in (_hulls["aurelian"] as Dictionary)[hid]["pieces"]:
				if not _fills(pc["pts"]):
					bad.append("piece %s" % pc["id"])
				for mk: Dictionary in pc.get("marks", []):
					if String(mk["kind"]) != "line" and not _fills(mk["pts"]):
						bad.append("piece %s mark %s" % [pc["id"], mk["kind"]])
		else:
			bad.append("no row")
		_expect(whole, "(f) aurelian %s: not one fillable outline of at most %d points reaching as far as the pieces: %s" % [hid, AUREL_MAX_OUTLINE, said])
		_expect(lo_ok, "(f) aurelian %s: the simple outline is over %d points or cannot be filled" % [hid, AUREL_MAX_LO])
		_expect(bad.is_empty(), "(f) aurelian %s: cannot be filled by itself: %s" % [hid, ", ".join(PackedStringArray(bad))])


## Case (f), the Vhorr half: the counts, what can be filled, and the simple outline by its points.
func _case_vhorr_shapes() -> void:
	var medium: Dictionary = (_hulls["vhorr"] as Dictionary)["bomber"]
	print("bomberart1_check: COUNT vhorr bomber (medium): sil %d, lo %d, plates %d, vein lines %d" % [(medium["sil"] as Array).size(), (medium["lo"] as Array).size(), (medium["parts"] as Array).size(), (medium["veins"] as Array).size()])
	for hid: String in NEW_IDS:
		var counts_ok := false
		var counts_said := "no row"
		var bad: Array[String] = []
		var lo_bad: Array[String] = []
		if _has("vhorr", hid):
			var raw: Dictionary = (_hulls["vhorr"] as Dictionary)[hid]
			var sil: Array = raw["sil"]
			var lo: Array = raw["lo"]
			var parts: Array = raw["parts"]
			var veins: Array = raw["veins"]
			var want: Array = VHORR_COUNTS[hid]
			counts_said = "sil %d, lo %d, plates %d, vein lines %d" % [sil.size(), lo.size(), parts.size(), veins.size()]
			print("bomberart1_check: COUNT vhorr %s: %s" % [hid, counts_said])
			counts_ok = sil.size() <= VHORR_MAX_SIL and sil.size() == int(want[0]) and lo.size() == int(want[1]) and parts.size() == int(want[2]) and veins.size() == 1
			if not _fills(sil):
				bad.append("sil")
			if not _fills(lo):
				bad.append("lo")
			for i in parts.size():
				if not _fills(parts[i]["pts"]):
					bad.append("plate %d" % i)
			var pts: Array = VHORR_LO[hid]
			var widest := Vector2.ZERO
			for p: Vector2 in lo:
				if p.y > widest.y:
					widest = p
				var off := _edge_distance(p, PackedVector2Array(sil))
				if off > LO_SLACK:
					lo_bad.append("%s is %.3f from the outline's edge" % [str(p), off])
			if lo.size() < 2 or (lo[0] as Vector2).distance_to(pts[0]) > 0.001 or (lo[1] as Vector2).distance_to(pts[1]) > 0.001 or widest.distance_to(pts[2]) > 0.001:
				lo_bad.append("first %s, second %s, widest %s; want %s, %s, %s" % [str(lo[0]), str(lo[1]), str(widest), str(pts[0]), str(pts[1]), str(pts[2])])
		else:
			bad.append("no row")
			lo_bad.append("no row")
		_expect(counts_ok, "(f) vhorr %s: counts %s, want sil %d, lo %d, plates %d, vein lines 1" % [hid, counts_said, int(VHORR_COUNTS[hid][0]), int(VHORR_COUNTS[hid][1]), int(VHORR_COUNTS[hid][2])])
		_expect(bad.is_empty(), "(f) vhorr %s: cannot be filled: %s" % [hid, ", ".join(PackedStringArray(bad))])
		_expect(lo_bad.is_empty(), "(f) vhorr %s simple outline: %s" % [hid, "; ".join(PackedStringArray(lo_bad))])


## Case (f), the flame points of the four drawings and the two plain outlines, exactly as given.
func _case_jets_and_outlines() -> void:
	for team: String in TEAMS:
		for hid: String in NEW_IDS:
			var got: Array = []
			if _has(team, hid):
				got = (_hulls[team] as Dictionary)[hid].get("jet", [])
			_expect(_same_points(got, JETS[team][hid]), "(f) %s %s jet is %s, want %s" % [team, hid, str(got), str(JETS[team][hid])])
	for hid: String in NEW_IDS:
		var row: Array = HullTables.OUTLINES.get(hid, [])
		_expect(_same_points(row, PLAIN[hid]), "(f) OUTLINES %s is %s, want %s" % [hid, str(row), str(PLAIN[hid])])


## Are the two point lists equal, point by point.
func _same_points(got: Array, want: Array) -> bool:
	if got.size() != want.size():
		return false
	for i in want.size():
		if (got[i] as Vector2).distance_to(want[i] as Vector2) > 0.001:
			return false
	return true


## Case (g): the three table rows of each bomber.
func _case_table_rows() -> void:
	for hid: String in NEW_IDS:
		_expect(HullTables.OUTLINES.has(hid), "(g) OUTLINES has no row for %s" % hid)
		_expect(str(HullTables.TAGS.get(hid, "")) == TAG, "(g) TAGS %s is '%s', want '%s'" % [hid, str(HullTables.TAGS.get(hid, "")), TAG])
		_expect(str(HullTables.ICON_SHAPES.get(hid, "")) == ICON, "(g) ICON_SHAPES %s is '%s', want '%s'" % [hid, str(HullTables.ICON_SHAPES.get(hid, "")), ICON])


## Case (h): every Aurelian gun and the Vhorr Heavy Bomber's two turret guns inside the outline (the Vhorr torpedo mounts sit ahead of
## the jaws and are left out), and every engine light inside it or on its edge.
func _case_inside() -> void:
	for hid: String in NEW_IDS:
		_expect_guns("aurelian", hid, false)
	_expect_guns("vhorr", "bomber_heavy", true)
	for team: String in TEAMS:
		for hid: String in NEW_IDS:
			var bad: Array[String] = []
			if _has(team, hid):
				var lights: Array = AurelianPaint.nozzles(hid) if team == "aurelian" else CinderPaint.hull(hid)["glow"]
				var sil := _sil(team, hid)
				for l: Vector3 in lights:
					if not _inside(Vector2(l.x, l.y), sil, LIGHT_SLACK):
						bad.append(str(Vector2(l.x, l.y)))
				if lights.is_empty():
					bad.append("no light")
			else:
				bad.append("no row")
			_expect(bad.is_empty(), "(h) %s %s: engine lights outside the outline: %s" % [team, hid, ", ".join(PackedStringArray(bad))])


## One check of case (h): the guns of `hid` (only the turning ones when `turrets_only`) are inside `team`'s outline.
func _expect_guns(team: String, hid: String, turrets_only: bool) -> void:
	var bad: Array[String] = []
	if _has(team, hid):
		var def: Dictionary = Ships.HULLS[hid]
		var u := float(def["length"]) / 36.0
		var sil := _sil(team, hid)
		for m: Dictionary in def["mounts"]:
			if turrets_only and String(m["type"]) == "fixed":
				continue
			var at: Vector2 = (m["off"] as Vector2) / u
			if not Geometry2D.is_point_in_polygon(at, sil):
				bad.append("%s at %s" % [m["w"], str(at)])
	else:
		bad.append("no row")
	_expect(bad.is_empty(), "(h) %s %s: guns outside the outline: %s" % [team, hid, ", ".join(PackedStringArray(bad))])


## The damage model's part list of each bomber (no check: two runs' lines are compared).
func _print_parts() -> void:
	for hid: String in NEW_IDS:
		var def: Dictionary = Ships.get_def(hid)
		var armour := ArmourSections.make(def, float(def["hull"]))
		for row: Dictionary in ShipParts.build(hid, armour, ShipParts.PART_R_LIGHT, true):
			print("bomberart1_check: PARTS %s %s" % [hid, str(row)])
