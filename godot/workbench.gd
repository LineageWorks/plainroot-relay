extends Control

const Circuit = preload("res://circuit.gd")
const Catalog = preload("res://scenarios.gd")
const CaseRunner = preload("res://case_runner.gd")
const ProjectStore = preload("res://project_store.gd")
const ChallengeStore = preload("res://challenge_store.gd")
const ChallengeEditor = preload("res://challenge_editor.gd")
const TILE_SIZE := 58.0
const TILE_GAP := 4
const TWO_COLUMN_WIDTH := 940
const GAME_ID := "relay"

var theme_source := PlainrootTheme.new()
var preferences := PlainrootGamePreferences.new()
var tokens: Dictionary
var portal_dark := true

var scenarios := Catalog.campaign()
var scenario: Dictionary
var scenario_index := 0
var progress: Dictionary
var defaults: Dictionary = {"last-scenario": ""}
var picker: OptionButton
var mode_picker: OptionButton
var assembly_controls: HFlowContainer
var challenge_controls: HFlowContainer
var challenge_mount: VBoxContainer
var challenge_editor: ChallengeEditor
var challenge_draft: Dictionary = {}
var challenge_attempt: Dictionary = {}
var assembly_templates := Catalog.assembly_templates()
var template_picker: OptionButton
var assembly_project: Dictionary = {}
var assembly_dirty := false
var file_dialog: FileDialog
var file_operation := ""
var file_status: Label
var discard_dialog: ConfirmationDialog
var discard_action: Callable
var progress_error := false
var circuit: Circuit
var saved_boards: Dictionary = {}
var history: Array[Dictionary] = []
var cells: Dictionary = {}
var sprites: Dictionary = {}
var marks: Dictionary = {}
var terminal_pads: Dictionary = {}
var textures: Dictionary = {}
var selected := Vector2i(2, 1)
var running := false
var test_results: Array[Dictionary] = []
var columns: BoxContainer
var fan: TextureRect
var fan_label: Label
var machine_name: Label
var machine_note: Label
var position_bar: ProgressBar
var timer_editor: HBoxContainer
var timer_duration: SpinBox
var parcels_on_preview: Dictionary = {}
var parcel_queue: Array[String] = []
var selection_label: Label
var input_panel: VBoxContainer
var goal_label: Label
var hint_label: Label
var hint_button: Button
var tray: HFlowContainer
var input_controls: Dictionary = {}
var run_button: Button
var verify_button: Button
var rotate_button: Button
var undo_button: Button
var results_label: Label
var page: MarginContainer
var backdrop: ColorRect
var palette: Array[Button] = []


func _ready() -> void:
	get_tree().auto_accept_quit = false
	backdrop = ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	backdrop.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(backdrop)

	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	scroll.follow_focus = true
	add_child(scroll)
	page = _margin(scroll, 0)
	page.size_flags_horizontal = SIZE_EXPAND_FILL
	var content := _stack(page, 18)

	_label(content, tr("Plainroot Relay"), 32)
	mode_picker = OptionButton.new()
	mode_picker.add_item(tr("Campaign"))
	mode_picker.add_item(tr("Free Assembly"))
	mode_picker.add_item(tr("Custom Challenges"))
	mode_picker.accessibility_name = tr("Play mode")
	mode_picker.custom_minimum_size.y = 44
	mode_picker.item_selected.connect(_change_mode)
	content.add_child(mode_picker)
	_build_assembly_controls(content)
	_build_challenge_controls(content)
	picker = OptionButton.new()
	picker.accessibility_name = tr("Scenario")
	picker.custom_minimum_size.y = 44
	for entry in scenarios:
		defaults[entry.id] = false
		picker.add_item(tr(entry.title))
	progress = preferences.read(GAME_ID, defaults)
	_refresh_scenario_picker()
	picker.item_selected.connect(_pick_scenario)
	content.add_child(picker)
	goal_label = _wrapped(content, "")
	hint_label = _wrapped(content, "")
	hint_label.hide()
	hint_button = _button(content, tr("Hint"), func() -> void: hint_label.visible = not hint_label.visible)

	columns = BoxContainer.new()
	columns.add_theme_constant_override("separation", 18)
	content.add_child(columns)
	_build_board_panel(_card(columns))
	_build_machine_panel(_card(columns))
	challenge_mount = _stack(content, 12)

	_setup_file_dialogs()
	resized.connect(_arrange_panels)
	var initial_scenario := 0
	for index in scenarios.size():
		if scenarios[index].id == progress["last-scenario"] and not picker.is_item_disabled(index):
			initial_scenario = index
			break
	picker.select(initial_scenario)
	_load_scenario(initial_scenario)
	theme_source.follow_system_theme()
	portal_dark = _system_prefers_dark()
	_apply_theme(theme_source.get_system_tokens(portal_dark))

	var poll := Timer.new()
	poll.wait_time = 0.25
	poll.timeout.connect(_check_system_theme)
	add_child(poll)
	poll.start()


func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_CLOSE_REQUEST or not is_node_ready():
		return
	var warnings := PackedStringArray()
	if assembly_dirty:
		warnings.append(tr("Discard the unsaved changes in this project?"))
	if challenge_draft.has("reference"):
		warnings.append(tr("Discard this challenge draft?"))
	if warnings.is_empty():
		get_tree().quit()
		return
	discard_action = get_tree().quit
	discard_dialog.dialog_text = "\n".join(warnings)
	discard_dialog.popup_centered()


func _arrange_panels() -> void:
	columns.vertical = size.x < TWO_COLUMN_WIDTH
	var compact := size.x < 580
	var card_inset: float = tokens.space_3
	var page_inset: float = tokens.space_3 if compact else tokens.space_6
	for side in ["top", "bottom", "left", "right"]:
		page.add_theme_constant_override("margin_" + side, roundi(page_inset))
	var available := size.x - 2.0 * (page_inset + card_inset) - (Circuit.SIZE.x - 1) * TILE_GAP - 16.0
	var tile_side := clampf(floorf(available / Circuit.SIZE.x), 40.0, TILE_SIZE)
	for button: Button in cells.values():
		button.custom_minimum_size = Vector2(tile_side, tile_side)


func _build_board_panel(panel: VBoxContainer) -> void:
	_label(panel, tr("Circuit board"), 23)
	_wrapped(panel, tr("Select a tile. Rotate it or choose a trace from the tray."))
	var grid := GridContainer.new()
	grid.columns = Circuit.SIZE.x
	grid.layout_direction = Control.LAYOUT_DIRECTION_LTR
	grid.size_flags_horizontal = SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", TILE_GAP)
	grid.add_theme_constant_override("v_separation", TILE_GAP)
	panel.add_child(grid)
	for row in Circuit.SIZE.y:
		for column in Circuit.SIZE.x:
			_create_cell(grid, Vector2i(column, row))

	for cell: Vector2i in cells:
		var button: Button = cells[cell]
		_set_neighbor(button, cell + Vector2i.LEFT, SIDE_LEFT)
		_set_neighbor(button, cell + Vector2i.RIGHT, SIDE_RIGHT)
		_set_neighbor(button, cell + Vector2i.UP, SIDE_TOP)
		_set_neighbor(button, cell + Vector2i.DOWN, SIDE_BOTTOM)

	selection_label = _wrapped(panel, "")
	timer_editor = HBoxContainer.new()
	panel.add_child(timer_editor)
	var timer_caption := _label(timer_editor, tr("Hold duration (ms)"), 16)
	timer_caption.size_flags_horizontal = SIZE_EXPAND_FILL
	timer_duration = SpinBox.new()
	timer_duration.min_value = Circuit.TICK_MS
	timer_duration.max_value = 600
	timer_duration.step = Circuit.TICK_MS
	timer_duration.get_line_edit().accessibility_name = timer_caption.text
	timer_duration.value_changed.connect(_set_hold_duration)
	timer_editor.add_child(timer_duration)
	tray = HFlowContainer.new()
	panel.add_child(tray)
	var edits := HFlowContainer.new()
	panel.add_child(edits)
	rotate_button = _button(edits, tr("Rotate"), _rotate)
	undo_button = _button(edits, tr("Undo"), _undo)
	_button(edits, tr("Reset board"), func() -> void: _reset_board())
	_wrapped(panel, tr("Use Tab and the arrow keys to move. Press R to rotate or Ctrl+Z to undo."))


func _create_cell(grid: GridContainer, cell: Vector2i) -> void:
	var button := Button.new()
	button.custom_minimum_size = Vector2(TILE_SIZE, TILE_SIZE)
	button.theme_type_variation = &"CircuitTile"
	grid.add_child(button)
	cells[cell] = button
	button.pressed.connect(_select.bind(cell))
	button.focus_entered.connect(_select.bind(cell))
	var picture := TextureRect.new()
	picture.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	picture.offset_left = 3
	picture.offset_top = 3
	picture.offset_right = -3
	picture.offset_bottom = -3
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = MOUSE_FILTER_IGNORE
	picture.resized.connect(func() -> void: picture.pivot_offset = picture.size / 2.0)
	button.add_child(picture)
	sprites[cell] = picture
	var mark := Label.new()
	mark.position = Vector2(5, 0)
	mark.mouse_filter = MOUSE_FILTER_IGNORE
	mark.add_theme_font_size_override("font_size", 17)
	mark.add_theme_constant_override("outline_size", 5)
	button.add_child(mark)
	marks[cell] = mark

	var pads := {}
	for side in Circuit.DIRECTIONS.size():
		var pad := ColorRect.new()
		pad.mouse_filter = MOUSE_FILTER_IGNORE
		button.add_child(pad)
		var direction := Vector2(Circuit.DIRECTIONS[side])
		var anchor := (direction + Vector2.ONE) / 2.0
		pad.anchor_left = anchor.x
		pad.anchor_right = anchor.x
		pad.anchor_top = anchor.y
		pad.anchor_bottom = anchor.y
		var center := -direction * 5.0
		pad.offset_left = center.x - 4.0
		pad.offset_right = center.x + 4.0
		pad.offset_top = center.y - 4.0
		pad.offset_bottom = center.y + 4.0
		pads[side] = pad
	terminal_pads[cell] = pads


func _set_neighbor(button: Button, cell: Vector2i, side: Side) -> void:
	if cells.has(cell):
		button.set_focus_neighbor(side, button.get_path_to(cells[cell]))


func _build_machine_panel(panel: VBoxContainer) -> void:
	machine_name = _label(panel, "", 23)
	fan = TextureRect.new()
	fan.custom_minimum_size = Vector2(260, 146)
	fan.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fan.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	panel.add_child(fan)
	fan.resized.connect(_render_parcels)
	fan_label = _wrapped(panel, "")
	position_bar = ProgressBar.new()
	position_bar.accessibility_name = tr("Gate opening")
	panel.add_child(position_bar)
	input_panel = _stack(panel, 4)

	var playback := HFlowContainer.new()
	panel.add_child(playback)
	run_button = _button(playback, "", _toggle_run)
	_button(playback, tr("Step"), _step_once)
	_button(playback, tr("Reset simulation"), _reset_simulation)
	verify_button = _button(panel, tr("Run tests"), _run_tests)
	verify_button.theme_type_variation = &"FilledButton"
	results_label = _wrapped(panel, "")
	machine_note = _wrapped(panel, "")


func _build_assembly_controls(content: Container) -> void:
	assembly_controls = HFlowContainer.new()
	content.add_child(assembly_controls)
	template_picker = OptionButton.new()
	template_picker.accessibility_name = tr("Project template")
	template_picker.custom_minimum_size.y = 44
	for template in assembly_templates:
		template_picker.add_item(tr(template.name))
	assembly_controls.add_child(template_picker)
	_button(assembly_controls, tr("New project"), _confirm_new_project)
	_button(assembly_controls, tr("Open project"), func() -> void: _confirm_open_project())
	_button(assembly_controls, tr("Save project"), _choose_file.bind("save"))
	_button(assembly_controls, tr("Save copy"), _choose_file.bind("copy"))
	_button(assembly_controls, tr("Use current state for reset"), _capture_initial)
	file_status = _wrapped(content, "")
	file_status.hide()


func _build_challenge_controls(content: Container) -> void:
	challenge_controls = HFlowContainer.new()
	content.add_child(challenge_controls)
	_button(challenge_controls, tr("Create from Free Assembly"), _confirm_new_challenge)
	_button(challenge_controls, tr("Open challenge"), _choose_file.bind("open-challenge"))


func _confirm_new_challenge() -> void:
	_confirm_replace_challenge(_new_challenge)


func _confirm_replace_challenge(action: Callable) -> void:
	if challenge_draft.has("reference"):
		discard_action = action
		discard_dialog.dialog_text = tr("Discard this challenge draft?")
		discard_dialog.popup_centered()
	else:
		action.call()


func _new_challenge() -> void:
	if assembly_project.is_empty():
		_show_file_status(tr("Create or open a Free Assembly project first."))
		return
	var source := ProjectStore.new_project(assembly_project.machine,
		assembly_project.board, assembly_project.initial)
	source.reference = source.board.duplicate(true)
	source.locked = []
	source.limits = {}
	source.goal = ""
	source.hint = ""
	source.cases = []
	_open_challenge(source)
	_show_file_status(tr("Reference captured. Edit the starter board, then add a goal and checks."))


func _open_challenge(document: Dictionary) -> void:
	if challenge_editor != null:
		challenge_mount.remove_child(challenge_editor)
		challenge_editor.queue_free()
		challenge_editor = null
	challenge_draft = document
	challenge_attempt = document.board.duplicate(true)
	mode_picker.select(2)
	_load_challenge()


func _load_challenge() -> void:
	if challenge_draft.is_empty():
		_load_workbench({"id": "", "mode": "challenge-lobby", "input": "manual", "goal": "",
			"hint": "", "machine": "fan", "locked": [], "parts": [], "limits": {},
			"cases": [], "board": {}, "initial": {}}, {})
		_show_file_status(tr("Create a challenge from Free Assembly or open a challenge file."))
		return
	var authoring := challenge_draft.has("reference")
	var parts := ProjectStore.parts_for(challenge_draft.machine)
	if not authoring:
		parts = parts.filter(func(part: String) -> bool: return challenge_draft.limits.get(part, 35) > 0)
	_load_workbench({
		"id": challenge_draft.id, "mode": "challenge-author" if authoring else "challenge-play",
		"machine": challenge_draft.machine, "input": "manual", "goal": challenge_draft.goal,
		"hint": challenge_draft.hint, "locked": challenge_draft.locked, "parts": parts,
		"limits": {} if authoring else challenge_draft.limits,
		"cases": [] if authoring else challenge_draft.cases,
		"board": challenge_draft.board.duplicate(true), "initial": challenge_draft.initial,
	}, challenge_draft.board if authoring else challenge_attempt)
	if authoring and challenge_editor == null:
		challenge_editor = ChallengeEditor.new()
		challenge_mount.add_child(challenge_editor)
		challenge_editor.configure(challenge_draft, _part_name)
		challenge_editor.lock_requested.connect(_toggle_challenge_lock)
		challenge_editor.reference_requested.connect(_capture_reference)
		challenge_editor.validate_requested.connect(_validate_challenge_draft)
		challenge_editor.export_requested.connect(_export_challenge)


func _toggle_challenge_lock() -> void:
	if not circuit.board.has(selected):
		_show_file_status(tr("Select a placed part to change its lock."))
		return
	if selected in challenge_draft.locked:
		challenge_draft.locked.erase(selected)
	else:
		challenge_draft.locked.append(selected)
		scenario.board[selected] = circuit.board[selected].duplicate()
	history.clear()
	_refresh()


func _capture_reference() -> void:
	challenge_draft.reference = circuit.board.duplicate(true)
	_show_file_status(tr("The current board is now the private reference."))


func _validate_challenge_draft() -> bool:
	if not ChallengeStore.validate_draft(challenge_draft):
		_show_file_status(tr("Add a goal and at least one valid test case."))
		return false
	if not ChallengeStore.validates_reference(challenge_draft):
		_show_file_status(tr("The reference must respect the starter locks and part limits."))
		return false
	if not ChallengeStore.fits_limits(circuit.board, challenge_draft.locked, challenge_draft.limits):
		_show_file_status(tr("The starter exceeds an editable part limit."))
		return false
	var checks := ChallengeStore.validate_cases(challenge_draft.cases, challenge_draft.machine)
	var reference := CaseRunner.run(challenge_draft.reference, checks, challenge_draft)
	if not _passed(reference):
		_show_file_status(tr("The reference circuit failed: %s") % _name_of_failure(reference))
		return false
	var starter := CaseRunner.run(circuit.board, checks, challenge_draft)
	_show_file_status(tr("The reference passes, but the starter already passes every test.")
		if _passed(starter) else tr("The reference passes. The starter needs a repair."))
	return true


func _name_of_failure(results: Array[Dictionary]) -> String:
	for result in results:
		if not result.passed:
			return result.name
	return ""


func _export_challenge() -> void:
	if _validate_challenge_draft():
		_choose_file("export-challenge")


func _setup_file_dialogs() -> void:
	file_dialog = FileDialog.new()
	file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.use_native_dialog = true
	file_dialog.file_selected.connect(_file_selected)
	add_child(file_dialog)
	discard_dialog = ConfirmationDialog.new()
	discard_dialog.confirmed.connect(func() -> void: discard_action.call())
	add_child(discard_dialog)


func _change_mode(index: int) -> void:
	_show_file_status("")
	if index == 0:
		_load_scenario(scenario_index)
	elif index == 2:
		_load_challenge()
	elif assembly_project.is_empty():
		_new_project(0)
	else:
		_open_assembly(assembly_project)


func _is_campaign() -> bool:
	return scenario.get("mode", "campaign") == "campaign"


func _confirm_new_project() -> void:
	_confirm_replace(_new_project.bind(template_picker.selected))


func _confirm_open_project() -> void:
	_confirm_replace(_choose_file.bind("open"))


func _confirm_replace(action: Callable) -> void:
	if assembly_dirty:
		discard_action = action
		discard_dialog.dialog_text = tr("Discard the unsaved changes in this project?")
		discard_dialog.popup_centered()
	else:
		action.call()


func _new_project(index: int) -> void:
	var template: Dictionary = assembly_templates[index]
	assembly_dirty = false
	_open_assembly(ProjectStore.new_project(template.machine, template.board, template.initial))
	_show_file_status("")


func _open_assembly(project: Dictionary) -> void:
	assembly_project = project
	mode_picker.select(1)
	_load_workbench({
		"id": project.id, "mode": "assembly", "machine": project.machine, "input": "manual",
		"goal": "Build a circuit and try the machine with your own inputs.",
		"hint": "Use the tray to place machine parts, then connect their matching ports.",
		"locked": [], "parts": ProjectStore.parts_for(project.machine), "limits": {},
		"cases": [], "board": project.board.duplicate(true), "initial": project.initial,
	}, project.board)
	assembly_project.board = circuit.board


func _choose_file(operation: String) -> void:
	file_operation = operation
	var challenge_file := operation in ["open-challenge", "export-challenge"]
	var folder := "user://challenges" if challenge_file else "user://projects"
	var directory := ProjectSettings.globalize_path(folder)
	DirAccess.make_dir_recursive_absolute(directory)
	file_dialog.current_dir = directory
	var filter := "*.relay-challenge.json ; " + tr("Relay challenge") if challenge_file else "*.relay.json ; " + tr("Relay project")
	file_dialog.filters = PackedStringArray([filter])
	var opening := operation in ["open", "open-challenge"]
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE if opening else FileDialog.FILE_MODE_SAVE_FILE
	file_dialog.current_file = "" if opening else ("challenge.relay-challenge.json" if challenge_file else "project.relay.json")
	file_dialog.popup_centered_ratio(0.65)


func _file_selected(path: String) -> void:
	if file_operation == "open-challenge":
		var imported := ChallengeStore.load_challenge(path)
		if imported.has("challenge"):
			_confirm_replace_challenge(func() -> void:
				_open_challenge(imported.challenge)
				_show_file_status(tr("Challenge opened.")))
		else:
			_show_file_status(_file_error(imported.error))
		return
	if file_operation == "export-challenge":
		if not path.ends_with(".relay-challenge.json"):
			_show_file_status(tr("Use a .relay-challenge.json file name."))
			return
		if _validate_challenge_draft():
			var problem := ChallengeStore.save_challenge(path, challenge_draft)
			_show_file_status(tr("Challenge exported.") if problem.is_empty() else _file_error(problem))
		return
	if file_operation == "open":
		var result := ProjectStore.load_project(path)
		if result.has("error"):
			_show_file_status(_file_error(result.error))
			return
		assembly_dirty = false
		_open_assembly(result.project)
		_show_file_status(tr("Project opened."))
		return
	if not path.ends_with(".relay.json"):
		_show_file_status(tr("Use a .relay.json file name."))
		return
	var error := ProjectStore.save_project(path, assembly_project, file_operation == "copy")
	if error.is_empty():
		assembly_dirty = false
		scenario.board = circuit.board.duplicate(true)
		_show_file_status(tr("Project saved."))
	else:
		_show_file_status(_file_error(error))


func _capture_initial() -> void:
	var initial: Dictionary = scenario.initial.duplicate(true)
	initial.inputs = circuit.inputs.duplicate()
	initial.inputs.erase("feed")
	if circuit.machine == "gate":
		initial.gate_position = circuit.gate.position
	scenario.initial = initial
	circuit.initial = initial
	assembly_project.initial = initial
	assembly_dirty = true
	_show_file_status(tr("Reset will return to the current machine inputs and starting position."))


func _show_file_status(message: String) -> void:
	if challenge_editor != null:
		challenge_editor.show_status(message)
	file_status.text = message
	file_status.visible = not message.is_empty()


func _file_error(code: String) -> String:
	match code:
		"read": return tr("Could not read the selected file.")
		"write": return tr("Could not save the selected file.")
		"large": return tr("The file is too large.")
		"version": return tr("This Relay file version is unsupported.")
		_: return tr("The selected file is invalid for this Relay mode.")


func _refresh_scenario_picker() -> void:
	var unlocked := true
	for index in scenarios.size():
		picker.set_item_disabled(index, not unlocked)
		unlocked = unlocked and progress[scenarios[index].id]


func _pick_scenario(index: int) -> void:
	_load_scenario(index)
	_save_progress(false)
	_update_results()


func _save_progress(completed: bool) -> void:
	var previous := preferences.read(GAME_ID, defaults)
	for entry in scenarios:
		progress[entry.id] = progress[entry.id] or previous[entry.id]
	if completed:
		progress[scenario.id] = true
	progress["last-scenario"] = scenario.id
	progress_error = not preferences.write(GAME_ID, progress)
	_refresh_scenario_picker()


func _load_scenario(index: int) -> void:
	scenario_index = index
	var next: Dictionary = scenarios[index]
	_load_workbench(next, saved_boards.get(next.id, next.board))


func _load_workbench(next: Dictionary, board: Dictionary) -> void:
	if not scenario.is_empty() and _is_campaign():
		saved_boards[scenario.id] = circuit.board
	scenario = next
	circuit = Circuit.new(board, scenario.get("machine", "fan"), scenario.get("initial", {}))
	running = false
	history.clear()
	test_results.clear()
	parcel_queue.clear()
	var authored: bool = scenario.get("mode") in ["challenge-play", "challenge-author"]
	goal_label.text = scenario.goal if authored else tr(scenario.goal)
	hint_label.text = scenario.hint if authored else tr(scenario.hint)
	hint_label.hide()
	picker.visible = _is_campaign()
	assembly_controls.visible = scenario.get("mode") == "assembly"
	challenge_controls.visible = mode_picker.selected == 2
	challenge_mount.visible = scenario.get("mode") == "challenge-author"
	columns.visible = scenario.get("mode") != "challenge-lobby"
	hint_button.visible = not scenario.hint.is_empty()
	verify_button.visible = not scenario.cases.is_empty()

	_clear_children(tray)
	palette.clear()
	for id: String in scenario.parts:
		var tile := [id, 0, 120] if id == "hold-timer" else [id, 0]
		palette.append(_button(tray, _part_name(id), _edit.bind(tile)))
	palette.append(_button(tray, tr("Clear tile"), _edit.bind([])))
	_clear_children(input_panel)
	input_controls.clear()
	var is_gate := circuit.machine == "gate"
	var is_sorter := circuit.machine == "sorter"
	position_bar.visible = is_gate
	if is_gate:
		machine_name.text = tr("Sliding gate")
		machine_note.text = tr("The gate driver stops if it receives both directions at once.")
		_input_toggle("open_button", tr("Hold open"))
		_input_toggle("close_button", tr("Hold close"))
		if scenario.get("obstruction", false) or not _is_campaign():
			_input_toggle("obstacle", tr("Obstruction present"))
	elif is_sorter:
		machine_name.text = tr("Parcel sorter")
		machine_note.text = tr("The belt advances on each step. The center position sends parcels to the lower chute.")
		var feed := HFlowContainer.new()
		input_panel.add_child(feed)
		_button(feed, tr("Feed parcel A"), _queue_parcel.bind("A"))
		_button(feed, tr("Feed parcel B"), _queue_parcel.bind("B"))
		_input_toggle("fast_belt", tr("Fast belt"))
	else:
		machine_name.text = tr("Cooling fan")
		machine_note.text = tr("A motor needs a complete path to both battery terminals.")
	if not is_gate and not is_sorter and (scenario.input == "temperature" or not _is_campaign()):
		var row := HBoxContainer.new()
		input_panel.add_child(row)
		var caption := _label(row, tr("Workshop temperature"), 16)
		caption.size_flags_horizontal = SIZE_EXPAND_FILL
		var temperature := SpinBox.new()
		temperature.min_value = 0
		temperature.max_value = 60
		temperature.value = circuit.inputs.temperature
		temperature.get_line_edit().accessibility_name = caption.text
		temperature.value_changed.connect(_set_input.bind("temperature"))
		row.add_child(temperature)
		input_controls["temperature"] = temperature
		if not _is_campaign():
			_input_toggle("switch_closed", tr("Close switch"))
			_input_toggle("reversed", tr("Reverse battery"))
	elif not is_gate and not is_sorter:
		_input_toggle(scenario.input,
			tr("Reverse battery") if scenario.input == "reversed" else tr("Close switch"))
	_update_results()
	if not tokens.is_empty():
		_refresh()


func _input_toggle(id: String, label: String) -> void:
	var toggle := CheckButton.new()
	toggle.text = label
	toggle.set_pressed_no_signal(circuit.inputs.belt_speed == 2 if id == "fast_belt" else circuit.inputs[id])
	toggle.toggled.connect(_set_input.bind(id))
	input_panel.add_child(toggle)
	input_controls[id] = toggle


func _clear_children(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


func _physics_process(_delta: float) -> void:
	if running:
		var before := circuit.observations()
		var fault_before := circuit.fault
		_step_circuit()
		if before != circuit.observations() or fault_before != circuit.fault or circuit.machine == "sorter":
			_refresh()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.ctrl_pressed and event.keycode == KEY_Z:
			_undo()
		elif event.keycode == KEY_R and not event.ctrl_pressed:
			_rotate()
		else:
			return
		get_viewport().set_input_as_handled()


func _select(cell: Vector2i) -> void:
	selected = cell
	_refresh()


func _rotate() -> void:
	var tile: Array = circuit.board.get(selected, [])
	if selected not in scenario.locked and not tile.is_empty():
		var rotated := tile.duplicate()
		rotated[1] = (int(tile[1]) + 1) % 4
		_edit(rotated)


func _edit(tile: Array) -> void:
	if selected in scenario.locked or circuit.board.get(selected, []) == tile:
		return
	if not tile.is_empty() and not _part_available(tile[0]):
		return
	history.append(circuit.board.duplicate())
	if tile.is_empty():
		circuit.board.erase(selected)
	else:
		circuit.board[selected] = tile
	_board_changed()


func _undo() -> void:
	if not history.is_empty():
		circuit.board = history.pop_back()
		_board_changed()


func _reset_board() -> void:
	if circuit.board != scenario.board:
		history.append(circuit.board)
		circuit.board = scenario.board.duplicate()
		_board_changed()


func _board_changed() -> void:
	if scenario.get("mode") == "assembly":
		assembly_project.board = circuit.board
		assembly_dirty = true
	elif scenario.get("mode") == "challenge-author":
		challenge_draft.board = circuit.board
	elif scenario.get("mode") == "challenge-play":
		challenge_attempt = circuit.board
	test_results.clear()
	_update_results()
	circuit.evaluate()
	_refresh()


func _set_hold_duration(value: float) -> void:
	var tile: Array = circuit.board.get(selected, [])
	if not tile.is_empty() and tile[0] == "hold-timer":
		_edit([tile[0], tile[1], int(value)])


func _queue_parcel(kind: String) -> void:
	parcel_queue.append(kind)


func _step_circuit() -> void:
	if circuit.machine == "sorter" and circuit.inputs.feed == "" and not parcel_queue.is_empty():
		circuit.inputs.feed = parcel_queue.pop_front()
	circuit.step()


func _set_input(value: Variant, id: String) -> void:
	if id == "fast_belt":
		circuit.inputs.belt_speed = 2 if value else 1
	else:
		circuit.inputs[id] = value
	if running:
		circuit.evaluate()
	_refresh()


func _toggle_run() -> void:
	running = not running
	if running:
		circuit.evaluate()
	_refresh()


func _step_once() -> void:
	running = false
	_step_circuit()
	_refresh()


func _reset_simulation() -> void:
	running = false
	circuit.reset()
	parcel_queue.clear()
	for id in input_controls:
		var control: Control = input_controls[id]
		if control is SpinBox:
			control.set_value_no_signal(circuit.inputs[id])
		else:
			control.set_pressed_no_signal(circuit.inputs.belt_speed == 2 if id == "fast_belt" else circuit.inputs[id])
	_refresh()


func _run_tests() -> void:
	test_results = CaseRunner.run(circuit.board, scenario.cases, scenario)
	if _is_campaign() and _passed(test_results):
		_save_progress(true)
	_update_results()


func _update_results() -> void:
	var lines := PackedStringArray()
	if test_results.is_empty() and not scenario.cases.is_empty():
		lines.append(tr("Run the scenario tests to check your circuit."))
	for result in test_results:
		var outcome := tr("Pass") if result.passed else tr("Fail")
		var label: String = tr(result.name) if _is_campaign() else result.name
		lines.append(tr("%s — %s") % [label, outcome])
		if result.fault != "":
			lines.append(tr("At %d ms: %s.") % [result.time_ms, _fault_name(result.fault)])
		elif not result.passed:
			var actual := _observation_text(result.signal, result.actual)
			if result.kind == "never":
				lines.append(tr("At %d ms: unexpected state %s.") % [result.time_ms, actual])
			else:
				lines.append(tr("At %d ms: expected %s, got %s.") %
					[result.time_ms, _observation_text(result.signal, result.expected), actual])
	if _passed(test_results):
		lines.append(tr("Scenario complete"))
		if _optional_target_met():
			lines.append(tr("Optional target met"))
		if _is_campaign() and scenario_index + 1 < scenarios.size():
			lines.append(tr("The next scenario is available in the scenario list."))
	if progress_error:
		lines.append(tr("Campaign progress could not be saved."))
	results_label.text = "\n".join(lines)


func _passed(results: Array[Dictionary]) -> bool:
	if results.is_empty():
		return false
	for result in results:
		if not result.passed:
			return false
	return true


func _optional_target_met() -> bool:
	if scenario.has("optional_cases"):
		return _passed(CaseRunner.run(circuit.board, scenario.optional_cases, scenario))
	if scenario.has("optional_max_hold"):
		for tile: Array in circuit.board.values():
			if tile[0] == "hold-timer":
				return int(tile[2]) <= int(scenario.optional_max_hold)
		return false
	if scenario.has("optional_edits"):
		for cell in circuit.board.keys() + scenario.board.keys():
			if cell not in scenario.optional_edits and circuit.board.get(cell) != scenario.board.get(cell):
				return false
		return true
	if not scenario.has("optional_repair") or circuit.board.size() != scenario.board.size():
		return false
	for cell in scenario.board:
		if not circuit.board.has(cell):
			return false
		if cell in scenario.optional_repair:
			if circuit.board[cell][0] != scenario.board[cell][0]:
				return false
		elif circuit.board[cell] != scenario.board[cell]:
			return false
	return true


func _refresh() -> void:
	for cell: Vector2i in cells:
		_render_cell(cell)
	var id: String = circuit.board.get(selected, ["", 0])[0]
	selection_label.text = tr("Selected tile: %s") % _part_name(id)
	if selected in scenario.locked:
		selection_label.text = tr("Fixed tile: %s") % _part_name(id)
	for index in palette.size():
		palette[index].disabled = selected in scenario.locked or (
			index < scenario.parts.size() and not _part_available(scenario.parts[index]))
	rotate_button.disabled = selected in scenario.locked or id == ""
	undo_button.disabled = history.is_empty()
	timer_editor.visible = id == "hold-timer"
	if timer_editor.visible:
		timer_duration.editable = selected not in scenario.locked
		timer_duration.set_value_no_signal(circuit.board[selected][2])
	var state := ""
	if circuit.machine == "gate":
		var position: int = circuit.gate.position
		var asset := "gate-open" if position == 100 else ("gate-closed" if position == 0 else "gate-mid")
		fan.texture = _texture(asset)
		position_bar.value = position
		state = _observation_text("drive_direction", circuit.gate.direction)
		if circuit.gate.interlocked:
			state = tr("Both requests blocked")
	elif circuit.machine == "sorter":
		fan.texture = _texture("sorter-left" if circuit.sorter.held else "sorter-center")
		state = tr("Upper chute selected") if circuit.sorter.held else tr("Diverter centered")
		if not circuit.sorter.exits.is_empty():
			state += "\n" + _observation_text("exits", circuit.sorter.exits)
	else:
		fan.texture = _texture("fan-on" if circuit.fan_running else "fan-off")
		state = _fan_state(circuit.fan_running)
	fan_label.text = _fault_name(circuit.fault) if circuit.fault != "" else state
	fan_label.add_theme_color_override("font_color",
		tokens.error if circuit.fault != "" else tokens.on_surface)
	run_button.text = tr("Pause") if running else tr("Run")
	_render_parcels()


func _render_parcels() -> void:
	if circuit == null or tokens.is_empty():
		return
	var active_ids := {}
	if circuit.machine == "sorter":
		var image_width := minf(fan.size.x, fan.size.y * 2.0)
		var image_scale := image_width / 320.0
		var origin := (fan.size - Vector2(image_width, image_width * 0.5)) * 0.5
		for item: Dictionary in circuit.sorter.parcels:
			active_ids[item.id] = true
			if not parcels_on_preview.has(item.id):
				var sprite := TextureRect.new()
				sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				sprite.mouse_filter = MOUSE_FILTER_IGNORE
				fan.add_child(sprite)
				parcels_on_preview[item.id] = sprite
			var parcel: TextureRect = parcels_on_preview[item.id]
			parcel.texture = _texture("parcel-a" if item.parcel == "A" else "parcel-b")
			parcel.size = Vector2(26, 26) * image_scale
			parcel.position = origin + Vector2(27 + int(item.position) * 11, 86) * image_scale - parcel.size * 0.5
	for id in parcels_on_preview.keys():
		if not active_ids.has(id):
			parcels_on_preview[id].queue_free()
			parcels_on_preview.erase(id)


func _render_cell(cell: Vector2i) -> void:
	var tile: Array = circuit.board.get(cell, [])
	var id: String = tile[0] if not tile.is_empty() else ""
	var live := false
	for side: int in Circuit.ports(tile):
		if _energized(Circuit.terminal(cell, side)):
			live = true
			break
	var asset := "board-cell"
	if Circuit.TRACE_PORTS.has(id):
		asset = "trace-%s-%s" % [id, "live" if live else "idle"]
	elif id != "":
		var part_art := {
			"open-button": "switch", "close-button": "switch", "open-limit": "limit-switch",
			"closed-limit": "limit-switch", "inhibit": "relay", "latch": "relay",
			"any-command": "comparator", "gate-driver": "motor-driver",
			"marker-sensor": "optical-sensor", "arrival-sensor": "optical-sensor",
			"hold-timer": "capacitor", "sorter-driver": "solenoid",
		}
		asset = "part-" + part_art.get(id, id)
	var sprite: TextureRect = sprites[cell]
	sprite.texture = _texture(asset)
	sprite.rotation = float(tile[1]) * PI / 2.0 if not tile.is_empty() else 0.0
	sprite.modulate = Color.WHITE if cell == selected else Color(0.88, 0.88, 0.88)
	var mark: Label = marks[cell]
	mark.text = "±" if id == "battery" else ("•" if live else "")
	var pads: Dictionary = terminal_pads[cell]
	var ports := Circuit.ports(tile) if Circuit.PART_PORTS.has(id) else []
	for side: int in pads:
		var pad: ColorRect = pads[side]
		pad.visible = side in ports
		var pin := Circuit.terminal(cell, side)
		pad.color = tokens.primary if _energized(pin) else tokens.outline
	var button: Button = cells[cell]
	var tooltip := _part_name(id)
	if live:
		tooltip = tr("%s, powered") % tooltip
	button.tooltip_text = tooltip
	button.accessibility_name = tr("Row %d, column %d: %s") % [cell.y + 1, cell.x + 1, tooltip]
	button.theme_type_variation = &"SelectedCircuitTile" if cell == selected else &"CircuitTile"


func _energized(pin: Vector3i) -> bool:
	var signal_value: Variant = circuit.signals.get(pin)
	return circuit.supply.has(pin) or (signal_value != null and
		(typeof(signal_value) != TYPE_BOOL or signal_value == true))


func _part_available(id: String) -> bool:
	if not scenario.limits.has(id) or circuit.board.get(selected, ["", 0])[0] == id:
		return true
	var used := 0
	for cell: Vector2i in circuit.board:
		if circuit.board[cell][0] == id and cell not in scenario.locked:
			used += 1
	return used < scenario.limits[id]


func _fault_name(id: String) -> String:
	return tr("Conflicting signals") if id == "signal_conflict" else tr("Short circuit")


func _system_prefers_dark() -> bool:
	return not DisplayServer.is_dark_mode_supported() or DisplayServer.is_dark_mode()


func _check_system_theme() -> void:
	var dark := _system_prefers_dark()
	if theme_source.dispatch_system_theme() or dark != portal_dark:
		portal_dark = dark
		_apply_theme(theme_source.get_system_tokens(dark))


func _apply_theme(next_tokens: Dictionary) -> void:
	tokens = next_tokens
	backdrop.color = tokens.surface
	var ui := Theme.new()
	ui.default_font_size = 17
	ui.set_color("font_color", "Label", tokens.on_surface)
	ui.set_type_variation(&"FilledButton", &"Button")
	_button_styles(ui, &"Button", tokens.surface_container_high, tokens.on_surface)
	_button_styles(ui, &"CheckButton", tokens.surface_container_high, tokens.on_surface)
	_button_styles(ui, &"FilledButton", tokens.primary, tokens.on_primary)
	ui.set_stylebox("normal", "LineEdit",
		_style(tokens.surface_container_high, tokens.outline_variant, 8, tokens.space_3))
	ui.set_stylebox("focus", "LineEdit", _style(Color.TRANSPARENT, tokens.primary, 8, 0, 2))
	ui.set_color("font_color", "LineEdit", tokens.on_surface)
	ui.set_color("font_placeholder_color", "LineEdit", tokens.on_surface.lerp(tokens.surface, 0.30))
	ui.set_color("caret_color", "LineEdit", tokens.on_surface)
	ui.set_stylebox("panel", "PanelContainer",
		_style(tokens.surface_container, tokens.outline_variant, 16, tokens.space_3))
	ui.set_type_variation(&"CircuitTile", &"Button")
	ui.set_type_variation(&"SelectedCircuitTile", &"CircuitTile")
	ui.set_stylebox("normal", &"CircuitTile", _style(Color.TRANSPARENT, tokens.outline_variant, 7, 0))
	ui.set_stylebox("normal", &"SelectedCircuitTile", _style(Color.TRANSPARENT, tokens.primary, 7, 0, 2))
	ui.set_stylebox("hover", &"CircuitTile", _style(tokens.surface_container_high, tokens.outline, 7, 0))
	ui.set_stylebox("pressed", &"CircuitTile", _style(tokens.surface_container, tokens.primary, 7, 0, 2))
	ui.set_stylebox("focus", &"CircuitTile", _style(Color.TRANSPARENT, tokens.on_surface, 7, 0, 2))
	theme = ui
	_arrange_panels()
	_refresh()


func _button_styles(ui: Theme, kind: StringName, fill: Color, text: Color) -> void:
	var normal := _style(fill, Color.TRANSPARENT, 22, tokens.space_3, 0)
	var hover := _style(fill.lerp(text, 0.08), Color.TRANSPARENT, 22, tokens.space_3, 0)
	var pressed := _style(fill.lerp(text, 0.12), Color.TRANSPARENT, 22, tokens.space_3, 0)
	var disabled := _style(tokens.surface_container, Color.TRANSPARENT, 22, tokens.space_3, 0)
	var states := {"normal": normal, "hover": hover, "pressed": pressed,
		"hover_pressed": pressed, "disabled": disabled}
	for state in states:
		ui.set_stylebox(state, kind, states[state])
		ui.set_stylebox(state + "_mirrored", kind, states[state])
	ui.set_stylebox("focus", kind, _style(Color.TRANSPARENT, text, 22, 0, 2))
	for state in ["font_color", "font_hover_color", "font_focus_color",
			"font_pressed_color", "font_hover_pressed_color"]:
		ui.set_color(state, kind, text)
	ui.set_color("font_disabled_color", kind,
		tokens.on_surface.lerp(tokens.surface_container, 0.62))


func _texture(asset: String) -> Texture2D:
	var path := "res://assets/%s/%s.png" % ["dark" if tokens.dark else "light", asset]
	if not textures.has(path):
		textures[path] = load(path)
	return textures[path]


func _part_name(id: String) -> String:
	match id:
		"battery": return tr("Battery")
		"switch": return tr("Switch")
		"motor": return tr("Motor")
		"motor-driver": return tr("Fan driver")
		"temperature-sensor": return tr("Temperature sensor")
		"comparator": return tr("Comparator")
		"diode": return tr("Diode")
		"open-button": return tr("Open command")
		"close-button": return tr("Close command")
		"open-limit": return tr("Open-limit sensor")
		"closed-limit": return tr("Closed-limit sensor")
		"optical-sensor": return tr("Optical sensor")
		"inhibit": return tr("Cut-off contact")
		"latch": return tr("Reopen relay")
		"any-command": return tr("Open-command combiner")
		"gate-driver": return tr("Gate driver")
		"marker-sensor": return tr("Marker sensor")
		"arrival-sensor": return tr("Arrival sensor")
		"hold-timer": return tr("Hold timer")
		"sorter-driver": return tr("Diverter driver")
		"straight": return tr("Straight trace")
		"elbow": return tr("Elbow trace")
		"junction": return tr("Junction")
		_: return tr("Empty tile")


func _observation_text(signal_id: String, value: Variant) -> String:
	match signal_id:
		"fan_running":
			return _fan_state(value)
		"drive_direction":
			if value < 0:
				return tr("Closing")
			if value > 0:
				return tr("Opening")
			return tr("Gate stopped")
		"open_limit":
			return tr("At open limit") if value else tr("Away from open limit")
		"closed_limit":
			return tr("At closed limit") if value else tr("Away from closed limit")
		"centered":
			return tr("Diverter centered") if value else tr("Upper chute selected")
		"exits":
			var exits := PackedStringArray()
			for item: Dictionary in value:
				exits.append(tr("Parcel %s to upper chute") % item.parcel if item.chute == "upper"
					else tr("Parcel %s to lower chute") % item.parcel)
			return "\n".join(exits) if not exits.is_empty() else tr("No parcel exits")
		"interlocked":
			return tr("Both requests blocked") if value else tr("Directions available")
		_:
			return str(value)


func _fan_state(on: bool) -> String:
	return tr("Fan running") if on else tr("Fan stopped")


func _label(parent: Container, value: String, font_size: int) -> Label:
	var caption := Label.new()
	caption.text = value
	caption.add_theme_font_size_override("font_size", font_size)
	parent.add_child(caption)
	return caption


func _wrapped(parent: Container, value: String) -> Label:
	var caption := _label(parent, value, 16)
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return caption


func _button(parent: Container, value: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size.y = 44
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _stack(parent: Container, gap: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", gap)
	parent.add_child(box)
	return box


func _card(parent: Container) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(panel)
	return _stack(panel, 12)


func _margin(parent: Container, pixels: int) -> MarginContainer:
	var margin := MarginContainer.new()
	for side in ["top", "bottom", "left", "right"]:
		margin.add_theme_constant_override("margin_" + side, pixels)
	parent.add_child(margin)
	return margin


func _style(fill: Color, border: Color, radius: int, padding: float, width: int = 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(radius)
	style.content_margin_left = padding
	style.content_margin_right = padding
	style.content_margin_top = padding * 0.5
	style.content_margin_bottom = padding * 0.5
	return style
