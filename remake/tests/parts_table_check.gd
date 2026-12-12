extends Node
## WHAT THIS IS: the parity check of the parts table (Parts) against the module list (Modules): the
## eight rows, the price multipliers and the two rules (price on a hull, fit on a hull) must give
## the same answers in both. It prints a "FAIL" line for each difference, then
## "parts_table_check: N checks, K failures" (and, only when K is 0, "parts_table_check: 0 failures").
##
## HOW IT WORKS: it builds the normal match and freezes it, but it reads and changes no match
## state: it is pure data. It compares the two id lists, the number of rows, then for each id the
## seven fields (label, price, blurb, stats, min_size, adds_mount, grants_boost; a field both rows
## lack counts as equal), then the two multiplier lists, then for each id on each hull of Ships.ORDER
## the price and the fit answer. The price check compares the raw base prices as well, so a change
## of less than one credit shows. EXPECTED_CHECKS is the number of checks the run must make: 1 (the
## id lists) + 2 (the row counts) + 8 ids x 7 fields + 1 (the multipliers) + 8 ids x 10 hulls x 2
## (price, fit) = 220. A different count is itself a failure, so a check that quietly stops
## running cannot pass.
##
## HOW TO RUN IT ("godot" is the Godot console program, started from the folder that holds remake/):
##   godot --headless --path remake -- --auto --all-ai --no-pilots --no-jungle --no-admiral-ai --test=parts_table_check
##
## WHO USES IT: main.gd loads it for --test=parts_table_check; a check list may run it. It only
## reads two data tables: the match stands still.

## The fields of a row that must agree.
const FIELDS := ["label", "price", "blurb", "stats", "min_size", "adds_mount", "grants_boost"]
## How many checks one run must make (counted from this file: 1 + 2 + 8 x 7 + 1 + 8 x 10 x 2).
const EXPECTED_CHECKS := 220

## The running match (set by setup()).
var world: World
## How many checks were made.
var checks := 0
## How many went wrong.
var failures := 0


## main.gd calls this once, right after the World is built. Freeze the match and start the run
## on the next frame.
func setup(w: World) -> void:
	world = w
	world.set_physics_process(false)
	_run.call_deferred()


## Count one check and say what went wrong when `ok` is false.
func _expect(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("parts_table_check: FAIL %s" % what)


## Run every group, print the verdict and quit.
func _run() -> void:
	for _i in 5:
		await get_tree().process_frame
	# (a) and (b): the id lists and the row counts.
	_expect(Parts.ORDER == Modules.ORDER, "ORDER differs from the module list")
	_expect(Parts.ORDER.size() == 8, "ORDER has %d entries, wanted 8" % Parts.ORDER.size())
	_expect(Parts.ROWS.size() == 9, "ROWS has %d keys, wanted nine (the eight of ORDER and standard)" % Parts.ROWS.size())
	# (c): every field of every row.
	for id: String in Parts.ORDER:
		var pr: Dictionary = Parts.ROWS[id]
		var mr: Dictionary = Modules.MODULES[id]
		for f: String in FIELDS:
			var has_p := pr.has(f)
			var has_m := mr.has(f)
			_expect(has_p == has_m and (not has_p or pr[f] == mr[f]), "row %s %s" % [id, f])
	# (d): the price multipliers.
	_expect(Parts.PRICE_MUL == Modules.PRICE_MUL, "PRICE_MUL differs from the module list")
	# (e): the price and the fit answer of every part on every hull.
	for id: String in Parts.ORDER:
		for hull: String in Ships.ORDER:
			_expect(Parts.price_for(id, hull) == Modules.price_for(id, hull), "price_for %s %s" % [id, hull])
			_expect(Parts.fit_blocker(id, hull) == Modules.fit_blocker(id, hull), "fit_blocker %s %s" % [id, hull])
	if checks != EXPECTED_CHECKS:
		failures += 1
		print("parts_table_check: FAIL check count %d, expected %d" % [checks, EXPECTED_CHECKS])
	print("parts_table_check: %d checks, %d failures" % [checks, failures])
	if failures == 0:
		print("parts_table_check: 0 failures")
	get_tree().quit()
