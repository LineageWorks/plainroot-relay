extends Control

const Circuit = preload("res://circuit.gd")
const PART_IDS := ["straight", "elbow", "junction", ""]
const TILE_SIZE := Vector2(58, 58)

var circuit := Circuit.new()
var history: Array[Dictionary] = []
var cells: Dictionary = {}
var sprites: Dictionary = {}
var marks: Dictionary = {}
var fixed_pads: Dictionary = {}
var textures: Dictionary = {}
var selected := Vector2i(2, 1)
var running := false
var light := false
var test_results: Array[Dictionary] = []
var columns: BoxContainer
var fan: TextureRect
var fan_label: Label
var selection_label: Label
var switch_control: CheckButton
var run_button: Button
var rotate_button: Button
var undo_button: Button
var results_label: Label
var theme_button: Button
var backdrop: ColorRect
var palette: Array[Button] = []


func _ready() -> void:
	backdrop = ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	backdrop.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(backdrop)

	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(scroll)
	var page := _margin(scroll, 24)
	page.size_flags_horizontal = SIZE_EXPAND_FILL
	var content := _stack(page, 18)

	var header := HBoxContainer.new()
	content.add_child(header)
	var heading := _label(header, tr("Plainroot Relay"), 32)
	heading.size_flags_horizontal = SIZE_EXPAND_FILL
	theme_button = _button(header, "", _toggle_theme)
	_label(content, tr("Fan Bench"), 24)
	_wrapped(content, tr("Complete the circuit so the fan runs only when the switch is closed."))

	columns = BoxContainer.new()
	columns.add_theme_constant_override("separation", 18)
	content.add_child(columns)
	_build_board_panel(_card(columns))
	_build_machine_panel(_card(columns))

	resized.connect(_arrange_panels)
	_arrange_panels()
	_apply_theme()
	_refresh()


func _arrange_panels() -> void:
	columns.vertical = size.x < 940


func _build_board_panel(panel: VBoxContainer) -> void:
	_label(panel, tr("Circuit board"), 23)
	_wrapped(panel, tr("Select a tile. Rotate it or choose a trace from the tray."))
	var grid := GridContainer.new()
	grid.columns = Circuit.SIZE.x
	grid.layout_direction = Control.LAYOUT_DIRECTION_LTR
	grid.size_flags_horizontal = SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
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
	var board_controls := _stack(panel, 8)
	var tray := HFlowContainer.new()
	board_controls.add_child(tray)
	for id in PART_IDS:
		palette.append(_button(tray, _part_name(id) if id != "" else tr("Clear tile"),
			func() -> void: _edit([id, 0] if id != "" else [])))
	var edits := HFlowContainer.new()
	panel.add_child(edits)
	rotate_button = _button(edits, tr("Rotate"), _rotate)
	undo_button = _button(edits, tr("Undo"), _undo)
	_button(edits, tr("Reset board"), func() -> void: _reset_board())
	_wrapped(panel, tr("Use Tab and the arrow keys to move. Press R to rotate or Ctrl+Z to undo."))


func _create_cell(grid: GridContainer, cell: Vector2i) -> void:
	var button := Button.new()
	button.custom_minimum_size = TILE_SIZE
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
	picture.pivot_offset = TILE_SIZE / 2.0 - Vector2(3, 3)
	button.add_child(picture)
	sprites[cell] = picture
	var mark := Label.new()
	mark.position = Vector2(5, 0)
	mark.mouse_filter = MOUSE_FILTER_IGNORE
	mark.add_theme_font_size_override("font_size", 17)
	mark.add_theme_constant_override("outline_size", 5)
	button.add_child(mark)
	marks[cell] = mark

	if Circuit.locked(cell):
		var pads := {}
		for side: int in Circuit.ports(circuit.board[cell]):
			var pad := ColorRect.new()
			pad.size = Vector2(8, 8)
			pad.position = (TILE_SIZE - pad.size) / 2.0 + Vector2(Circuit.DIRECTIONS[side]) * 24
			pad.mouse_filter = MOUSE_FILTER_IGNORE
			button.add_child(pad)
			pads[side] = pad
		fixed_pads[cell] = pads


func _set_neighbor(button: Button, cell: Vector2i, side: Side) -> void:
	if cells.has(cell):
		button.set_focus_neighbor(side, button.get_path_to(cells[cell]))


func _build_machine_panel(panel: VBoxContainer) -> void:
	_label(panel, tr("Cooling fan"), 23)
	fan = TextureRect.new()
	fan.custom_minimum_size = Vector2(260, 146)
	fan.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fan.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	panel.add_child(fan)
	fan_label = _wrapped(panel, "")
	switch_control = CheckButton.new()
	switch_control.text = tr("Close switch")
	switch_control.toggled.connect(_set_switch)
	panel.add_child(switch_control)

	var playback := HFlowContainer.new()
	panel.add_child(playback)
	run_button = _button(playback, "", _toggle_run)
	_button(playback, tr("Step"), _step_once)
	_button(playback, tr("Reset simulation"), _reset_simulation)
	var verify := _button(panel, tr("Run tests"), _run_tests)
	verify.custom_minimum_size.y = 44
	results_label = _wrapped(panel, tr("Check the fan with the switch open and closed."))
	_wrapped(panel, tr("This model uses an ideal switch and motor. A motor needs a complete path to both battery terminals."))


func _physics_process(_delta: float) -> void:
	if running:
		var fan_before := circuit.fan_running
		var short_before := circuit.shorted
		circuit.step()
		if fan_before != circuit.fan_running or short_before != circuit.shorted:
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
	if not Circuit.locked(selected) and not tile.is_empty():
		_edit([tile[0], (int(tile[1]) + 1) % 4])


func _edit(tile: Array) -> void:
	if Circuit.locked(selected) or circuit.board.get(selected, []) == tile:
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
	if circuit.board != Circuit.starter_board():
		history.append(circuit.board)
		circuit.board = Circuit.starter_board()
		_board_changed()


func _board_changed() -> void:
	test_results.clear()
	_update_results()
	circuit.evaluate()
	_refresh()


func _set_switch(closed: bool) -> void:
	circuit.switch_closed = closed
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
	circuit.step()
	_refresh()


func _reset_simulation() -> void:
	running = false
	circuit.reset()
	switch_control.set_pressed_no_signal(false)
	_refresh()


func _run_tests() -> void:
	test_results = circuit.run_tests()
	_update_results()


func _update_results() -> void:
	if test_results.is_empty():
		results_label.text = tr("Check the fan with the switch open and closed.")
		return
	var lines := PackedStringArray()
	for result in test_results:
		var condition := tr("Switch closed") if result.switch else tr("Switch open")
		var outcome := tr("Pass") if result.passed else tr("Fail")
		var actual := _fan_state(result.actual)
		if result.shorted:
			actual = tr("Short circuit")
		lines.append(tr("%s — %s") % [condition, outcome])
		if not result.passed:
			lines.append(tr("At %d ms: expected %s, got %s.") %
				[result.time_ms, _fan_state(result.expected), actual])
	results_label.text = "\n".join(lines)


func _refresh() -> void:
	for cell: Vector2i in cells:
		_render_cell(cell)
	var id: String = circuit.board.get(selected, ["", 0])[0]
	selection_label.text = tr("Selected tile: %s") % _part_name(id)
	if Circuit.locked(selected):
		selection_label.text = tr("Fixed tile: %s") % _part_name(id)
	for button in palette:
		button.disabled = Circuit.locked(selected)
	rotate_button.disabled = Circuit.locked(selected) or id == ""
	undo_button.disabled = history.is_empty()
	fan.texture = _texture("fan-on" if circuit.fan_running else "fan-off")
	fan_label.text = tr("Short circuit") if circuit.shorted else _fan_state(circuit.fan_running)
	run_button.text = tr("Pause") if running else tr("Run")


func _render_cell(cell: Vector2i) -> void:
	var tile: Array = circuit.board.get(cell, [])
	var id: String = tile[0] if not tile.is_empty() else ""
	var live := false
	for side: int in Circuit.ports(tile):
		if circuit.supply.has(Circuit.terminal(cell, side)):
			live = true
			break
	var asset := "board-cell"
	if Circuit.TRACE_PORTS.has(id):
		asset = "trace-%s-%s" % [id, "live" if live else "idle"]
	elif id != "":
		asset = "part-" + id
	var sprite: TextureRect = sprites[cell]
	sprite.texture = _texture(asset)
	sprite.rotation = float(tile[1]) * PI / 2.0 if not tile.is_empty() else 0.0
	sprite.modulate = Color.WHITE if cell == selected else Color(0.88, 0.88, 0.88)
	var mark: Label = marks[cell]
	mark.text = "±" if id == "battery" else ("•" if live else "")
	if fixed_pads.has(cell):
		var pads: Dictionary = fixed_pads[cell]
		for side: int in pads:
			var pad: ColorRect = pads[side]
			var powered := circuit.supply.has(Circuit.terminal(cell, side))
			if powered:
				pad.color = Color("#14704c") if light else Color("#a4e9b1")
			else:
				pad.color = Color("#8a5437") if light else Color("#dba975")
	var button: Button = cells[cell]
	var tooltip := _part_name(id)
	if live:
		tooltip = tr("%s, powered") % tooltip
	button.tooltip_text = tooltip
	button.accessibility_name = tr("Row %d, column %d: %s") % [cell.y + 1, cell.x + 1, tooltip]
	button.add_theme_stylebox_override("normal", _style(Color.TRANSPARENT,
		Color("#7bcc9d") if cell == selected else Color.TRANSPARENT, 2))


func _toggle_theme() -> void:
	light = not light
	_apply_theme()
	_refresh()


func _apply_theme() -> void:
	var base := Color("#ece8dc") if light else Color("#141e1b")
	var surface := Color("#f9f5e9") if light else Color("#1e2b27")
	var text := Color("#172f27") if light else Color("#f3edda")
	var border := Color("#aea899") if light else Color("#445b53")
	var accent := Color("#14704c") if light else Color("#a4e9b1")
	backdrop.color = base
	var ui := Theme.new()
	ui.default_font_size = 17
	ui.set_color("font_color", "Label", text)
	for widget in ["Button", "CheckButton"]:
		ui.set_color("font_color", widget, text)
		ui.set_color("font_hover_color", widget, accent)
		ui.set_color("font_focus_color", widget, text)
		ui.set_color("font_pressed_color", widget, accent)
		ui.set_stylebox("normal", widget, _style(base, border))
		ui.set_stylebox("hover", widget, _style(surface, accent))
		ui.set_stylebox("pressed", widget, _style(base, accent))
		ui.set_stylebox("focus", widget, _style(Color.TRANSPARENT, accent, 2))
	ui.set_stylebox("panel", "PanelContainer", _style(surface, border))
	theme = ui
	theme_button.text = tr("Dark theme") if light else tr("Light theme")


func _texture(asset: String) -> Texture2D:
	var path := "res://assets/%s/%s.png" % ["light" if light else "dark", asset]
	if not textures.has(path):
		textures[path] = load(path)
	return textures[path]


func _part_name(id: String) -> String:
	match id:
		"battery": return tr("Battery")
		"switch": return tr("Switch")
		"motor": return tr("Motor")
		"straight": return tr("Straight trace")
		"elbow": return tr("Elbow trace")
		"junction": return tr("Junction")
		_: return tr("Empty tile")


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
	button.custom_minimum_size.y = 36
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
	return _stack(_margin(panel, 16), 12)


func _margin(parent: Container, pixels: int) -> MarginContainer:
	var margin := MarginContainer.new()
	for side in ["top", "bottom", "left", "right"]:
		margin.add_theme_constant_override("margin_" + side, pixels)
	parent.add_child(margin)
	return margin


func _style(fill: Color, border: Color, width: int = 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(7)
	style.content_margin_left = 10
	style.content_margin_right = 10
	return style
