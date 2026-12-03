extends VBoxContainer
## Author controls emit intent to the workbench. They never modify the private reference.

signal lock_requested
signal reference_requested
signal validate_requested
signal export_requested

const Store = preload("res://challenge_store.gd")
const Projects = preload("res://project_store.gd")

var draft: Dictionary
var events: Array = []
var checks: Array = []
var expected_exits: Array = []
var event_notes := PackedStringArray()
var check_notes := PackedStringArray()
var exit_notes := PackedStringArray()
var part_picker: OptionButton
var limit: SpinBox
var case_name: LineEdit
var timeout: SpinBox
var gate_position: SpinBox
var input_picker: OptionButton
var input_value: Control
var event_time: SpinBox
var signal_picker: OptionButton
var observation_value: Control
var check_kind: OptionButton
var from_ms: SpinBox
var to_ms: SpinBox
var parcel_picker: OptionButton
var chute_picker: OptionButton
var case_summary: Label
var builder_counts: Label
var builder_error: Label
var status: Label


func configure(challenge: Dictionary, part_name: Callable) -> void:
	draft = challenge
	if get_child_count() > 0:
		return
	add_theme_constant_override("separation", 10)
	_caption(self, tr("Challenge authoring"))
	var goal_field := _line(self, tr("Challenge goal"), draft.goal, 400)
	goal_field.text_changed.connect(func(value: String) -> void: draft.goal = value)
	var hint_field := _line(self, tr("Challenge hint"), draft.hint, 400)
	hint_field.text_changed.connect(func(value: String) -> void: draft.hint = value)
	var board_actions := _row()
	_action(board_actions, tr("Lock or unlock selected tile"), func() -> void: lock_requested.emit())
	_action(board_actions, tr("Use this board as reference"), func() -> void: reference_requested.emit())

	var limits := _row()
	var part_choices := {}
	for part: String in Projects.parts_for(draft.machine):
		part_choices[part] = part_name.call(part)
	part_picker = _options(limits, tr("Part to limit"), part_choices)
	limit = _number(limits, tr("Maximum editable parts"), 0, 35, 35)
	part_picker.item_selected.connect(_show_part_limit)
	_action(limits, tr("Set part limit"), _set_part_limit)

	_caption(self, tr("Test cases"))
	case_summary = _caption(self, "")
	var headings := _row()
	case_name = _line(headings, tr("Case name"), "", 80)
	timeout = _number(headings, tr("Timeout (ms)"), 20, Store.MAX_TIME, 400, 20)
	if draft.machine == "gate":
		gate_position = _number(headings, tr("Starting gate position"), 0, 100,
			draft.initial.get("gate_position", 100))
	_build_events()
	_build_observations()
	if draft.machine == "sorter":
		_build_sequence()
	builder_counts = _caption(self, "")
	builder_error = _caption(self, "")
	var case_actions := _row()
	_action(case_actions, tr("Add test case"), _add_case)
	_action(case_actions, tr("Remove last case"), _remove_case)
	var file_actions := _row()
	_action(file_actions, tr("Validate reference and starter"), func() -> void: validate_requested.emit())
	_action(file_actions, tr("Export challenge"), func() -> void: export_requested.emit())
	status = _caption(self, "")
	_refresh_builder()


func show_status(message: String) -> void:
	status.text = message
	status.visible = not message.is_empty()


func _build_events() -> void:
	var row := _row()
	var inputs := {}
	match draft.machine:
		"fan":
			inputs = {"switch_closed": tr("Close switch"), "temperature": tr("Workshop temperature"),
				"reversed": tr("Reverse battery")}
		"gate":
			inputs = {"open_button": tr("Hold open"), "close_button": tr("Hold close"),
				"obstacle": tr("Obstruction present")}
		"sorter":
			inputs = {"feed": tr("Feed parcel"), "belt_speed": tr("Belt speed")}
	input_picker = _options(row, tr("Machine input"), inputs)
	event_time = _number(row, tr("Time (ms)"), 0, Store.MAX_TIME, 20, 20)
	input_value = _make_value(row, _choice(input_picker))
	input_picker.item_selected.connect(func(_index: int) -> void:
		input_value = _replace_value(input_value, _choice(input_picker)))
	_action(row, tr("Add timed input"), _add_event)
	_action(row, tr("Remove last input"), func() -> void:
		if not events.is_empty():
			events.pop_back()
			event_notes.remove_at(event_notes.size() - 1)
			_refresh_builder())


func _build_observations() -> void:
	var row := _row()
	var signals := {}
	match draft.machine:
		"fan": signals = {"fan_running": tr("Fan running")}
		"gate":
			signals = {"gate_position": tr("Gate opening"), "drive_direction": tr("Drive direction"),
				"open_limit": tr("At open limit"), "closed_limit": tr("At closed limit"),
				"interlocked": tr("Both requests blocked")}
		"sorter": signals = {"centered": tr("Diverter centered")}
	signal_picker = _options(row, tr("Observation"), signals)
	check_kind = _options(row, tr("Check type"), {
		"at": tr("State at time"), "reaches": tr("Reaches state during window"),
		"never": tr("Never in state during window"),
	})
	from_ms = _number(row, tr("From (ms)"), 0, Store.MAX_TIME, 20, 20)
	to_ms = _number(row, tr("To (ms)"), 0, Store.MAX_TIME, 200, 20)
	to_ms.hide()
	check_kind.item_selected.connect(func(index: int) -> void: to_ms.visible = index != 0)
	observation_value = _make_value(row, _choice(signal_picker))
	signal_picker.item_selected.connect(func(_index: int) -> void:
		observation_value = _replace_value(observation_value, _choice(signal_picker)))
	_action(row, tr("Add assertion"), _add_check)
	_action(row, tr("Remove last assertion"), func() -> void:
		if not checks.is_empty():
			checks.pop_back()
			check_notes.remove_at(check_notes.size() - 1)
			_refresh_builder())


func _build_sequence() -> void:
	var row := _row()
	parcel_picker = _options(row, tr("Parcel"), {"A": "A", "B": "B"})
	chute_picker = _options(row, tr("Chute"), {"upper": tr("Upper chute"), "lower": tr("Lower chute")})
	_action(row, tr("Add expected exit"), func() -> void:
		if expected_exits.size() < Store.MAX_EVENTS:
			expected_exits.append({"id": expected_exits.size() + 1,
				"parcel": _choice(parcel_picker), "chute": _choice(chute_picker)})
			exit_notes.append(tr("Parcel %s → %s") % [_choice(parcel_picker), _selected_text(chute_picker)])
			_refresh_builder())
	_action(row, tr("Remove last exit"), func() -> void:
		if not expected_exits.is_empty():
			expected_exits.pop_back()
			exit_notes.remove_at(exit_notes.size() - 1)
			_refresh_builder())


func _set_part_limit() -> void:
	draft.limits[_choice(part_picker)] = int(limit.value)


func _show_part_limit(_index: int) -> void:
	limit.value = draft.limits.get(_choice(part_picker), 35)


func _add_event() -> void:
	if events.size() < Store.MAX_EVENTS:
		events.append({"time_ms": int(event_time.value), "input": _choice(input_picker),
			"value": _read_value(input_value)})
		event_notes.append(tr("%d ms · %s = %s") % [
			int(event_time.value), _selected_text(input_picker), _value_text(input_value)])
	_refresh_builder()


func _add_check() -> void:
	if checks.size() < Store.MAX_CHECKS:
		var kind: String = _choice(check_kind)
		var check := {"kind": kind, "signal": _choice(signal_picker), "value": _read_value(observation_value)}
		if kind == "at":
			check.time_ms = int(from_ms.value)
		else:
			check.from_ms = int(from_ms.value)
			check.to_ms = int(to_ms.value)
		checks.append(check)
		var observation := "%s = %s" % [_selected_text(signal_picker), _value_text(observation_value)]
		if kind == "at":
			check_notes.append(tr("%d ms · %s") % [check.time_ms, observation])
		else:
			check_notes.append(tr("%d–%d ms · %s · %s") % [
				check.from_ms, check.to_ms, _selected_text(check_kind), observation])
	_refresh_builder()


func _add_case() -> void:
	if draft.cases.size() >= Store.MAX_CASES:
		builder_error.text = tr("The challenge has reached its case limit.")
		return
	var label := case_name.text.strip_edges()
	if label.is_empty():
		label = tr("Case %d") % (draft.cases.size() + 1)
	var assertions := checks.duplicate()
	if not expected_exits.is_empty():
		assertions.append({"kind": "sequence", "signal": "exits",
			"time_ms": int(timeout.value), "value": expected_exits.duplicate(true)})
	var initial := {}
	if gate_position != null:
		initial.gate_position = int(gate_position.value)
	var test := {"name": label, "timeout_ms": int(timeout.value), "initial": initial,
		"events": events.duplicate(true), "inputs": {}, "assertions": assertions}
	var validated := Store.validate_cases([test], draft.machine)
	if validated.is_empty():
		builder_error.text = tr("Add an expectation and keep each input and check within the timeout.")
		return
	draft.cases.append(validated[0])
	case_name.clear()
	events.clear()
	checks.clear()
	expected_exits.clear()
	event_notes.clear()
	check_notes.clear()
	exit_notes.clear()
	_refresh_builder()


func _remove_case() -> void:
	if not draft.cases.is_empty():
		draft.cases.pop_back()
	_refresh_builder()


func _refresh_builder() -> void:
	var names := PackedStringArray()
	for test: Dictionary in draft.cases:
		names.append(test.name)
	case_summary.text = tr("No cases yet") if names.is_empty() else "\n".join(names)
	builder_counts.text = "\n".join(event_notes + check_notes + exit_notes)
	builder_counts.visible = not builder_counts.text.is_empty()
	builder_error.text = ""


func _replace_value(field: Control, id: String) -> Control:
	var parent := field.get_parent() as Container
	var index := field.get_index()
	parent.remove_child(field)
	field.queue_free()
	var replacement := _make_value(parent, id)
	parent.move_child(replacement, index)
	return replacement


func _make_value(parent: Container, id: String) -> Control:
	match id:
		"temperature": return _number(parent, tr("Value"), 0, 60, 20)
		"gate_position": return _number(parent, tr("Value"), 0, 100, 50)
		"feed": return _options(parent, tr("Value"), {"A": "A", "B": "B"})
		"belt_speed": return _options(parent, tr("Value"), {1: tr("Slow"), 2: tr("Fast")})
		"drive_direction":
			return _options(parent, tr("Value"), {0: tr("Gate stopped"), -1: tr("Closing"), 1: tr("Opening")})
		_:
			return _options(parent, tr("Value"), {false: tr("Off"), true: tr("On")})


func _read_value(field: Control) -> Variant:
	if field is SpinBox:
		return int(field.value)
	return _choice(field as OptionButton)


func _choice(field: OptionButton) -> Variant:
	return field.get_item_metadata(field.selected)


func _selected_text(field: OptionButton) -> String:
	return field.get_item_text(field.selected)


func _value_text(field: Control) -> String:
	if field is SpinBox:
		return str(int(field.value))
	return _selected_text(field as OptionButton)


func _row() -> HFlowContainer:
	var row := HFlowContainer.new()
	add_child(row)
	return row


func _caption(parent: Container, message: String) -> Label:
	var label := Label.new()
	label.text = message
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


func _line(parent: Container, label: String, value: String, limit_chars: int) -> LineEdit:
	var field := LineEdit.new()
	field.accessibility_name = label
	field.placeholder_text = label
	field.text = value
	field.max_length = limit_chars
	field.custom_minimum_size = Vector2(220, 40)
	field.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(field)
	return field


func _number(parent: Container, label: String, minimum: int, maximum: int, value: int,
		step: int = 1) -> SpinBox:
	var field := SpinBox.new()
	field.get_line_edit().accessibility_name = label
	field.prefix = label
	field.min_value = minimum
	field.max_value = maximum
	field.step = step
	field.value = value
	field.custom_minimum_size.y = 40
	parent.add_child(field)
	return field


func _options(parent: Container, label: String, values: Dictionary) -> OptionButton:
	var field := OptionButton.new()
	field.accessibility_name = label
	field.custom_minimum_size.y = 40
	for id in values:
		field.add_item(values[id])
		field.set_item_metadata(field.item_count - 1, id)
	field.select(0)
	parent.add_child(field)
	return field


func _action(parent: Container, label: String, action: Callable) -> void:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size.y = 44
	button.pressed.connect(action)
	parent.add_child(button)
