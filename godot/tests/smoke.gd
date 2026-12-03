extends SceneTree

const Circuit = preload("res://circuit.gd")
const WORKBENCH = preload("res://main.tscn")
const SUPPLY_EDIT := Vector2i(2, 1)
const RETURN_EDIT := Vector2i(3, 3)

var failures := 0


func _initialize() -> void:
	call_deferred("_exercise")


func _exercise() -> void:
	var workbench := WORKBENCH.instantiate()
	root.add_child(workbench)
	await process_frame
	var circuit = workbench.circuit
	var locale := TranslationServer.get_locale().get_slice("_", 0)
	var translated_names := {
		"de": "Lüfterprüfstand", "ru": "Стенд вентилятора",
		"ar": "منضدة اختبار المروحة", "he": "עמדת בדיקת המאוורר",
	}
	_check(workbench.tr("Fan Bench") == translated_names.get(locale, "Fan Bench"), "scenario catalog")
	_check(workbench.is_layout_rtl() == (locale in ["ar", "he"]), "locale layout direction")
	_check(workbench.fan.texture != null and workbench.cells.size() == 35, "workbench scene")
	_check(circuit.tick == 0 and not workbench.running, "starts paused")
	var initial_tokens: Dictionary = workbench.theme_source.get_system_tokens(workbench.portal_dark)
	_check(workbench.backdrop.color == initial_tokens.surface, "uses the Plainroot system surface")
	_check(workbench.theme.get_color("font_color", "Label") == initial_tokens.on_surface,
		"uses the Plainroot system foreground")
	for viewport_size in [Vector2(390, 844), Vector2(768, 1024), Vector2(1366, 768)]:
		workbench.size = viewport_size
		await process_frame
		_check(workbench.page.get_combined_minimum_size().x <= viewport_size.x,
			"workbench fits at %s" % viewport_size)
		_check(workbench.columns.vertical == (viewport_size.x < workbench.TWO_COLUMN_WIDTH),
			"workbench reflows at %s" % viewport_size)

	workbench._run_tests()
	_check(workbench.test_results.size() == 2, "one case for each switch position")
	_check(workbench.test_results[0].passed, "starter stays off with the switch open")
	_check(not workbench.test_results[1].passed, "starter cannot power the motor")
	_check(circuit.tick == 0 and not circuit.switch_closed, "tests preserve manual playback")

	workbench._select(SUPPLY_EDIT)
	workbench._rotate()
	workbench._set_switch(true)
	workbench._step_once()
	_check(not circuit.fan_running, "a broken return prevents motion")
	workbench._select(RETURN_EDIT)
	workbench._rotate()
	_check(circuit.fan_running, "a complete path drives the fan")
	workbench._run_tests()
	_check(workbench.test_results[0].passed and workbench.test_results[1].passed, "reference solution")
	workbench._undo()
	_check(not circuit.fan_running and workbench.test_results.is_empty(), "undo discards stale results")
	workbench._rotate()

	workbench._reset_simulation()
	_check(circuit.tick == 0 and not circuit.fan_running, "reset restores initial simulation")
	workbench._set_switch(true)
	workbench._step_once()
	_check(circuit.tick * Circuit.TICK_MS == 20 and circuit.fan_running, "fixed tick keeps the edited board")
	for dark in [false, true]:
		var variant: Dictionary = workbench.theme_source.get_tokens(dark)
		workbench._apply_theme(variant)
		var asset_theme := "dark" if dark else "light"
		_check(workbench.fan.texture.resource_path.ends_with(asset_theme + "/fan-on.png"),
			"matches artwork to Plainroot theme variant")
		_check(workbench.backdrop.color == variant.surface and circuit.fan_running,
			"theme updates preserve the running circuit")
		_check(workbench.theme.get_stylebox("normal", "FilledButton").bg_color == variant.primary,
			"primary action uses the Plainroot accent")

	workbench._select(Circuit.BATTERY)
	workbench._edit([])
	_check(circuit.board.has(Circuit.BATTERY), "source placement is locked")
	var selection: Button = workbench.cells[SUPPLY_EDIT]
	selection.grab_focus()
	_check(workbench.selected == SUPPLY_EDIT, "keyboard focus selects a tile")
	_check(not selection.focus_neighbor_left.is_empty(), "board uses directional focus")

	circuit.board[Vector2i(1, 1)] = ["elbow", 3]
	circuit.board[Vector2i(1, 2)] = ["straight", 1]
	circuit.board[Vector2i(1, 3)] = ["junction", 0]
	circuit.step()
	_check(circuit.shorted and not circuit.fan_running, "a supply-to-return short stops the fan")
	_check(not circuit.run_tests()[0].passed, "shorts fail even an off expectation")
	workbench._reset_board()
	_check(circuit.board == Circuit.starter_board(), "board reset restores the scenario")
	workbench.free()
	if failures == 0:
		print("Plainroot Relay smoke passed (%s)." % locale)
	quit(1 if failures else 0)


func _check(result: bool, description: String) -> void:
	if not result:
		printerr("Relay smoke: ", description)
		failures += 1
