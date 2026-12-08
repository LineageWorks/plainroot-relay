extends SceneTree

const ChallengeStore = preload("res://challenge_store.gd")
const ProjectStore = preload("res://project_store.gd")
const Catalog = preload("res://scenarios.gd")
const CaseRunner = preload("res://case_runner.gd")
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
	var import_path := OS.get_environment("PLAINROOT_RELAY_SMOKE_IMPORT")
	if not import_path.is_empty():
		_solve_import(workbench, import_path)
		_check(workbench.picker.is_item_disabled(1), "import leaves a clean campaign untouched")
		if failures == 0:
			print("Plainroot Relay clean-profile challenge replay passed.")
		quit(1 if failures else 0)
		return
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
	_check(workbench.picker.is_item_disabled(1), "later scenarios are initially locked")
	var initial_tokens: Dictionary = workbench.theme_source.get_system_tokens(workbench.portal_dark)
	_check(workbench.backdrop.color == initial_tokens.surface, "uses the Plainroot system surface")
	_check(workbench.theme.get_color("font_color", "Label") == initial_tokens.on_surface,
		"uses the Plainroot system foreground")
	for viewport_size in [Vector2i(390, 844), Vector2i(768, 1024), Vector2i(1366, 768)]:
		root.size = viewport_size
		await process_frame
		_check(Vector2i(workbench.size) == viewport_size,
			"workbench uses the window size at %s" % viewport_size)
		_check(workbench.page.get_combined_minimum_size().x <= viewport_size.x,
			"workbench fits at %s" % viewport_size)
		_check(workbench.columns.vertical == (viewport_size.x < workbench.TWO_COLUMN_WIDTH),
			"workbench reflows at %s" % viewport_size)

	workbench._run_tests()
	_check(workbench.test_results.size() == 2, "one case for each switch position")
	_check(workbench.test_results[0].passed, "starter stays off with the switch open")
	_check(not workbench.test_results[1].passed, "starter cannot power the motor")
	_check(circuit.tick == 0 and not circuit.inputs.switch_closed, "tests preserve manual playback")

	root.size = Vector2i(1366, 768)
	await process_frame
	var supply: Button = workbench.cells[SUPPLY_EDIT]
	var return_trace: Button = workbench.cells[RETURN_EDIT]
	return_trace.grab_focus()
	var scroll := workbench.page.get_parent() as ScrollContainer
	_check(scroll.follow_focus, "workbench scroll follows keyboard focus")
	scroll.ensure_control_visible(supply)
	await process_frame
	var motion := InputEventMouseMotion.new()
	motion.position = supply.get_global_rect().get_center()
	root.push_input(motion, true)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = supply.get_global_rect().get_center()
	click.global_position = click.position
	click.pressed = true
	root.push_input(click, true)
	click.pressed = false
	root.push_input(click, true)
	_check(workbench.selected == SUPPLY_EDIT, "pointer selects a board tile")
	var supply_rotation: int = workbench.circuit.board[SUPPLY_EDIT][1]
	var rotate := InputEventKey.new()
	rotate.keycode = KEY_R
	rotate.pressed = true
	root.push_input(rotate, true)
	_check(workbench.circuit.board[SUPPLY_EDIT][1] == (supply_rotation + 1) % 4,
		"keyboard shortcut rotates the selected tile")
	workbench._set_input(true, "switch_closed")
	workbench._step_once()
	_check(not circuit.fan_running, "a broken return prevents motion")
	workbench._select(RETURN_EDIT)
	workbench._rotate()
	_check(circuit.fan_running, "a complete path drives the fan")
	workbench._run_tests()
	_check(workbench.test_results[0].passed and workbench.test_results[1].passed, "reference solution")
	_check(not workbench.picker.is_item_disabled(1), "Fan Bench completion unlocks Warm Workshop")
	_check(workbench._optional_target_met(), "two rotations meet the Fan Bench optional target")
	workbench._undo()
	_check(not circuit.fan_running and workbench.test_results.is_empty(), "undo discards stale results")
	workbench._rotate()

	workbench._reset_simulation()
	_check(circuit.tick == 0 and not circuit.fan_running, "reset restores initial simulation")
	workbench._set_input(true, "switch_closed")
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

	workbench._select(Catalog.BATTERY)
	workbench._edit([])
	_check(circuit.board.has(Catalog.BATTERY), "source placement is locked")
	var selection: Button = workbench.cells[SUPPLY_EDIT]
	return_trace.grab_focus()
	selection.grab_focus()
	_check(workbench.selected == SUPPLY_EDIT, "keyboard focus selects a tile")
	_check(not selection.focus_neighbor_left.is_empty(), "board uses directional focus")

	circuit.board[Vector2i(1, 1)] = ["elbow", 3]
	circuit.board[Vector2i(1, 2)] = ["straight", 1]
	circuit.board[Vector2i(1, 3)] = ["junction", 0]
	circuit.step()
	_check(circuit.fault == "short" and not circuit.fan_running, "a supply-to-return short stops the fan")
	_check(not CaseRunner.run(circuit.board, workbench.scenario.cases)[0].passed, "shorts fail even an off expectation")
	workbench._reset_board()
	_check(circuit.board == workbench.scenario.board, "board reset restores the scenario")
	_exercise_fan_chapter(workbench)
	_exercise_gate_chapter(workbench)
	_exercise_sorter_chapter(workbench)
	_exercise_assembly(workbench)
	_exercise_challenge(workbench)
	workbench.size = Vector2(390, 844)
	await process_frame
	var editor_width: float = workbench.page.get_combined_minimum_size().x
	_check(editor_width <= 390, "challenge editor fits at narrow width (needs %s px)" % editor_width)
	_solve_import(workbench, "user://fan.relay-challenge.json")
	_exercise_challenge_sequence(workbench)
	workbench._pick_scenario(1)
	workbench.free()
	var resumed := WORKBENCH.instantiate()
	root.add_child(resumed)
	_check(resumed.scenario.id == "warm-workshop", "campaign resumes the last scenario")
	_check(not resumed.picker.is_item_disabled(2), "completed chapter progress survives restart")
	resumed.free()
	if failures == 0:
		print("Plainroot Relay smoke passed (%s)." % locale)
	quit(1 if failures else 0)


func _exercise_fan_chapter(workbench: Control) -> void:
	workbench._pick_scenario(1)
	workbench._run_tests()
	_check(not workbench.test_results[1].passed, "Warm Workshop starter fails the warm case")
	var sensor := Vector2i(1, 2)
	var comparator := Vector2i(3, 2)
	workbench._select(sensor)
	workbench._edit(["temperature-sensor", 0])
	workbench._select(Vector2i(2, 2))
	workbench._edit(["temperature-sensor", 0])
	_check(not workbench.circuit.board.has(Vector2i(2, 2)), "part count is enforced")
	workbench._edit(["straight", 0])
	workbench._select(comparator)
	workbench._edit(["comparator", 0])
	workbench._select(Vector2i(4, 2))
	workbench._edit(["straight", 0])
	workbench._run_tests()
	for result: Dictionary in workbench.test_results:
		_check(result.passed, "working comparator passes %s" % result.name)
	_check(workbench._optional_target_met(), "comparator passes both threshold cases")
	workbench._set_input(32, "temperature")
	workbench._step_once()
	_check(workbench.circuit.fan_running, "manual temperature drives fan")
	workbench._set_input(20, "temperature")
	workbench._step_once()
	_check(not workbench.circuit.fan_running, "manual cooling stops fan")
	workbench._select(comparator)
	workbench._rotate()
	workbench._run_tests()
	_check(not workbench.test_results[1].passed, "rotating comparator disconnects the signal")
	workbench._undo()

	_check(not workbench.picker.is_item_disabled(2), "Warm Workshop unlocks Backward Fan")
	workbench._pick_scenario(2)
	workbench._run_tests()
	_check(not workbench.test_results[0].passed, "backward diode stops normal supply")
	workbench._select(Catalog.CONTROL)
	workbench._edit(["straight", 0])
	workbench._run_tests()
	_check(workbench.test_results[0].passed and not workbench.test_results[1].passed,
		"wire bypass fails reverse-polarity protection")
	workbench._edit(["diode", 0])
	workbench._run_tests()
	_check(workbench.test_results[0].passed and workbench.test_results[1].passed,
		"correct diode passes both cases")
	_check(workbench._optional_target_met(), "rotating only the diode meets the optional target")
	workbench._pick_scenario(1)
	_check(workbench.circuit.board[comparator] == ["comparator", 0], "returning restores edits")


func _exercise_gate_chapter(workbench: Control) -> void:
	_check(not workbench.picker.is_item_disabled(3), "fan chapter unlocks Gate Jog")
	workbench._pick_scenario(3)
	workbench._run_tests()
	_check(not workbench._passed(workbench.test_results), "Gate Jog starter fails")
	workbench._select(Vector2i(1, 1))
	workbench._edit(["straight", 0])
	workbench._select(Vector2i(1, 3))
	workbench._edit(["straight", 0])
	workbench._run_tests()
	_check(not workbench.test_results[0].passed, "open circuit must stop at the open limit")
	workbench._select(Vector2i(2, 0))
	workbench._edit(["elbow", 3])
	workbench._run_tests()
	_check(workbench._passed(workbench.test_results), "Gate Jog passes both directions and interlock")
	_check(workbench._optional_target_met(), "Gate Jog uses only the three missing traces")
	workbench._set_input(true, "close_button")
	workbench._step_once()
	_check(workbench.position_bar.visible and workbench.position_bar.value == 49, "one step moves visible gate")
	workbench._reset_simulation()
	_check(workbench.position_bar.value == 50, "gate reset restores the starting position")

	workbench._pick_scenario(4)
	workbench._run_tests()
	_check(not workbench.test_results[1].passed, "Clear Doorway starter closes while blocked")
	workbench._select(Vector2i(4, 3))
	workbench._edit(["inhibit", 0])
	workbench._run_tests()
	_check(workbench._passed(workbench.test_results), "Clear Doorway passes blocked, clear, and open cases")

	workbench._pick_scenario(5)
	workbench._run_tests()
	_check(workbench.test_results[0].passed and not workbench.test_results[1].passed,
		"Reopen starter closes normally but does not reopen")
	workbench._select(Vector2i(4, 2))
	workbench._rotate()
	workbench._run_tests()
	_check(workbench._passed(workbench.test_results), "Reopen also passes the obstruction case")
	_check(workbench._optional_target_met(), "Reopen retains its request when the obstruction clears")


func _exercise_sorter_chapter(workbench: Control) -> void:
	_check(not workbench.picker.is_item_disabled(6), "gate chapter unlocks First Parcel")
	workbench._pick_scenario(6)
	workbench._run_tests()
	_check(not workbench.test_results[0].passed, "First Parcel starter sends A to the wrong chute")
	workbench._select(Vector2i(1, 2))
	workbench._edit(["straight", 0])
	workbench._run_tests()
	_check(workbench._passed(workbench.test_results), "First Parcel passes both routes")
	workbench._queue_parcel("A")
	workbench._step_once()
	_check(workbench.circuit.sorter.parcels.size() == 1 and workbench.parcels_on_preview.size() == 1,
		"manual feed shows parcel on belt")
	for index in 13:
		workbench._step_once()
	_check(workbench.circuit.sorter.exits[0].chute == "upper", "manual delivery follows the diverter")
	workbench._reset_simulation()
	_check(workbench.circuit.sorter.exits.is_empty() and workbench.parcels_on_preview.is_empty(),
		"reset clears parcels and exits")

	workbench._pick_scenario(7)
	workbench._run_tests()
	_check(not workbench.test_results[0].passed, "Hold the Diverter starter loses the pulse")
	workbench._select(Vector2i(3, 2))
	workbench._edit(["hold-timer", 0, 120])
	workbench._run_tests()
	_check(not workbench.test_results[0].passed and workbench.test_results[2].passed,
		"too short a timer passes only the fast marked case")
	workbench._set_hold_duration(220)
	workbench._run_tests()
	_check(workbench._passed(workbench.test_results), "timer holds at both speeds")
	_check(workbench._optional_target_met(), "hold is within the optional duration")

	workbench._pick_scenario(8)
	workbench._run_tests()
	_check(not workbench.test_results[0].passed and workbench.test_results[1].passed,
		"early reset breaks the overlapping slow queue")
	workbench._select(Vector2i(3, 1))
	workbench._edit([])
	workbench._run_tests()
	_check(workbench._passed(workbench.test_results), "Mixed Queue sorts each parcel and centers")
	_check(workbench._optional_target_met(), "repair changes only the reset branch")


func _exercise_assembly(workbench: Control) -> void:
	workbench._new_project(0)
	_check(workbench.circuit.board.is_empty(), "blank Free Assembly board")
	workbench._new_project(1)
	workbench._set_input(true, "switch_closed")
	workbench._step_once()
	_check(workbench.circuit.fan_running, "fan template is functional")
	workbench._capture_initial()
	_check(not auto_accept_quit, "workbench handles window close requests")
	workbench.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	_check(workbench.discard_dialog.visible, "closing prompts for unsaved Free Assembly edits")
	workbench.discard_dialog.get_cancel_button().pressed.emit()
	workbench.discard_dialog.hide()
	_check(workbench.assembly_dirty and workbench.circuit.fan_running, "cancel preserves the active project")
	var project: Dictionary = workbench.assembly_project
	var path := "user://fan-project.relay.json"
	var copy_path := "user://fan-copy.relay.json"
	var old_id: String = project.id
	_check(ProjectStore.save_project(path, project).is_empty(), "project saved")
	var reopened := ProjectStore.load_project(path)
	_check(reopened.has("project"), "valid project reopened")
	if reopened.has("project"):
		_check(reopened.project.board == project.board and reopened.project.id == old_id,
			"project preserves the board and identity")
		workbench._open_assembly(reopened.project)
		workbench._step_once()
		_check(workbench.circuit.fan_running, "saved inputs replay with identical output")
	_check(ProjectStore.save_project(copy_path, project, true).is_empty(), "duplicate project saved")
	_check(project.id != old_id, "duplicate has a new identity")
	_check(ProjectStore.load_project(path).get("project", {}).get("id") == old_id,
		"duplicate preserves the original")
	var invalid_path := "user://invalid.relay.json"
	var invalid := FileAccess.open(invalid_path, FileAccess.WRITE)
	invalid.store_string('{"format":"plainroot-relay-project","version":8}')
	invalid.close()
	_check(ProjectStore.load_project(invalid_path).error == "version", "unknown versions fail")
	invalid = FileAccess.open(invalid_path, FileAccess.WRITE)
	invalid.store_string("x".repeat(ProjectStore.MAX_BYTES + 1))
	invalid.close()
	_check(ProjectStore.load_project(invalid_path).error == "large", "oversized projects fail")
	var saved_text := FileAccess.get_file_as_string(path)
	var invalid_data: Dictionary = JSON.parse_string(saved_text)
	invalid_data.board[0].part = "unknown"
	_check(ProjectStore.write_document(invalid_path, invalid_data).is_empty(), "invalid fixture written")
	_check(ProjectStore.load_project(invalid_path).error == "invalid", "unknown parts fail")
	_check(FileAccess.get_file_as_string(path) == saved_text, "failed loads preserve saved files")


func _exercise_challenge(workbench: Control) -> void:
	workbench._new_project(1)
	workbench._new_challenge()
	var draft: Dictionary = workbench.challenge_draft
	workbench.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	_check(workbench.discard_dialog.visible, "closing prompts for an active challenge draft")
	workbench.discard_dialog.get_cancel_button().pressed.emit()
	workbench.discard_dialog.hide()
	_check(workbench.challenge_draft.has("reference"), "cancel preserves the challenge reference")
	draft.goal = "Repair the fan circuit."
	draft.hint = "Look at the supply trace."
	draft.limits.straight = 8
	workbench._select(Catalog.BATTERY)
	workbench._toggle_challenge_lock()
	workbench._select(Vector2i(1, 1))
	workbench._toggle_challenge_lock()
	workbench._select(SUPPLY_EDIT)
	var solution: Array = draft.reference[SUPPLY_EDIT]
	_check(solution == ["straight", 0], "reference starts with a horizontal supply trace")
	workbench._edit([])

	var form = workbench.challenge_editor
	form.case_name.text = "Close switch"
	form.input_value.select(1)
	form._add_event()
	form.observation_value.select(1)
	form._add_check()
	form._add_case()
	form.case_name.text = "Open switch"
	form.observation_value.select(0)
	form._add_check()
	form._add_case()
	_check(draft.cases.size() == 2, "author form creates two timed cases")
	_check(workbench._validate_challenge_draft(), "working reference validates against the authored cases")
	_check(form.status.text == workbench.tr("The reference passes. The starter needs a repair."),
		"author can see the starter needs repair")
	draft.limits.straight = 0
	_check(not workbench._validate_challenge_draft(), "a reference that exceeds a part cap cannot be exported")
	draft.limits.straight = 8

	var path := "user://fan.relay-challenge.json"
	workbench.file_operation = "export-challenge"
	workbench._file_selected(path)
	var saved := ProjectStore.read_document(path)
	_check(saved.has("data") and not saved.data.has("reference"), "export includes only the playable challenge")
	if not saved.has("data"):
		return
	var external_path := OS.get_environment("PLAINROOT_RELAY_SMOKE_EXPORT")
	if not external_path.is_empty():
		_check(ChallengeStore.save_challenge(external_path, draft).is_empty(), "wrote cross-profile challenge")

	var invalid_path := "user://invalid.relay-challenge.json"
	var invalid: Dictionary = saved.data.duplicate(true)
	invalid.cases[0].events[0].time_ms = 21
	_check(ProjectStore.write_document(invalid_path, invalid).is_empty(), "wrote invalid timing fixture")
	_check(ChallengeStore.load_challenge(invalid_path).get("error") == "invalid", "rejects off-tick events")
	invalid = saved.data.duplicate(true)
	invalid.cases[0].events.append(invalid.cases[0].events[0])
	_check(ProjectStore.write_document(invalid_path, invalid).is_empty(), "wrote duplicate input fixture")
	_check(ChallengeStore.load_challenge(invalid_path).get("error") == "invalid", "rejects conflicting timed inputs")
	invalid = saved.data.duplicate(true)
	invalid.locked.append([SUPPLY_EDIT.x, SUPPLY_EDIT.y])
	_check(ProjectStore.write_document(invalid_path, invalid).is_empty(), "wrote missing lock fixture")
	_check(ChallengeStore.load_challenge(invalid_path).get("error") == "invalid", "rejects a lock on an empty tile")
	invalid = saved.data.duplicate(true)
	invalid.cases[0].assertions[0].signal = "invalid signal"
	_check(ProjectStore.write_document(invalid_path, invalid).is_empty(), "wrote unknown signal fixture")
	_check(ChallengeStore.load_challenge(invalid_path).get("error") == "invalid", "rejects unknown observations")
	invalid = saved.data.duplicate(true)
	invalid.version = 2
	_check(ProjectStore.write_document(invalid_path, invalid).is_empty(), "wrote unsupported version fixture")
	_check(ChallengeStore.load_challenge(invalid_path).get("error") == "version", "rejects unsupported challenge versions")
	var file := FileAccess.open(invalid_path, FileAccess.WRITE)
	file.store_string('{"format":"plainroot-relay-challenge",')
	file.close()
	_check(ChallengeStore.load_challenge(invalid_path).get("error") == "invalid", "rejects truncated challenges")
	file = FileAccess.open(invalid_path, FileAccess.WRITE)
	file.store_string("x".repeat(ProjectStore.MAX_BYTES + 1))
	file.close()
	_check(ChallengeStore.load_challenge(invalid_path).get("error") == "large", "rejects oversized challenges")


func _solve_import(workbench: Control, path: String) -> void:
	var imported := ChallengeStore.load_challenge(path)
	_check(imported.has("challenge"), "imported the exported challenge")
	if not imported.has("challenge"):
		return
	workbench._open_challenge(imported.challenge)
	_check(workbench.scenario.mode == "challenge-play", "import opens a playable challenge")
	workbench._run_tests()
	_check(not workbench._passed(workbench.test_results), "imported starter still fails")
	workbench._select(Catalog.BATTERY)
	workbench._edit([])
	_check(workbench.circuit.board.has(Catalog.BATTERY), "import preserves board locks")
	workbench._select(SUPPLY_EDIT)
	workbench._edit(["straight", 0])
	var empty := Vector2i(0, 0)
	workbench._select(empty)
	workbench._edit(["straight", 0])
	_check(not workbench.circuit.board.has(empty), "import enforces the editable part limit")
	workbench._run_tests()
	_check(workbench._passed(workbench.test_results), "independent repair passes imported tests")
	workbench._reset_board()
	workbench._run_tests()
	_check(not workbench._passed(workbench.test_results), "challenge can be replayed")


func _exercise_challenge_sequence(workbench: Control) -> void:
	workbench._new_project(3)
	workbench._new_challenge()
	var draft: Dictionary = workbench.challenge_draft
	draft.goal = "Track the marked parcel."
	workbench.challenge_editor._add_event()
	workbench.challenge_editor.expected_exits.append({"id": 1, "parcel": "A", "chute": "upper"})
	workbench.challenge_editor._add_case()
	var path := "user://sorter.relay-challenge.json"
	_check(ChallengeStore.save_challenge(path, draft).is_empty(), "exported sorter exit sequence")
	var imported := ChallengeStore.load_challenge(path)
	_check(imported.has("challenge"), "imported sorter exit sequence")
	if imported.has("challenge"):
		var data: Dictionary = imported.challenge
		_check(workbench._passed(CaseRunner.run(data.board, data.cases, data)),
			"round-trip exit sequence keeps exact parcel identity and timing")


func _check(result: bool, description: String) -> void:
	if not result:
		printerr("Relay smoke: ", description)
		failures += 1
