extends Control

const Circuit = preload("res://circuit.gd")
const PART_IDS := ["straight", "elbow", "junction", ""]
const TILE_SIZE := 58.0
const TILE_GAP := 4
const TWO_COLUMN_WIDTH := 940

var theme_source := PlainrootTheme.new()
var tokens: Dictionary
var portal_dark := true

var circuit := Circuit.new()
var history: Array[Dictionary] = []
var cells: Dictionary = {}
var sprites: Dictionary = {}
var marks: Dictionary = {}
var fixed_pads: Dictionary = {}
var textures: Dictionary = {}
var selected := Vector2i(2, 1)
var running := false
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
var page: MarginContainer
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
	page = _margin(scroll, 0)
	page.size_flags_horizontal = SIZE_EXPAND_FILL
	var content := _stack(page, 18)

	_label(content, tr("Plainroot Relay"), 32)
	_label(content, tr("Fan Bench"), 24)
	_wrapped(content, tr("Complete the circuit so the fan runs only when the switch is closed."))

	columns = BoxContainer.new()
	columns.add_theme_constant_override("separation", 18)
	content.add_child(columns)
	_build_board_panel(_card(columns))
	_build_machine_panel(_card(columns))

	resized.connect(_arrange_panels)
	theme_source.follow_system_theme()
	portal_dark = _system_prefers_dark()
	_apply_theme(theme_source.get_system_tokens(portal_dark))

	var poll := Timer.new()
	poll.wait_time = 0.25
	poll.timeout.connect(_check_system_theme)
	add_child(poll)
	poll.start()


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

	if Circuit.locked(cell):
		var pads := {}
		for side: int in Circuit.ports(circuit.board[cell]):
			var pad := ColorRect.new()
			pad.size = Vector2(8, 8)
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
	verify.theme_type_variation = &"FilledButton"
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
	fan_label.add_theme_color_override("font_color", tokens.error if circuit.shorted else tokens.on_surface)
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
			pad.color = tokens.primary if powered else tokens.outline
	var button: Button = cells[cell]
	var tooltip := _part_name(id)
	if live:
		tooltip = tr("%s, powered") % tooltip
	button.tooltip_text = tooltip
	button.accessibility_name = tr("Row %d, column %d: %s") % [cell.y + 1, cell.x + 1, tooltip]
	button.theme_type_variation = &"SelectedCircuitTile" if cell == selected else &"CircuitTile"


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
