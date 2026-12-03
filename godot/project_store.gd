extends RefCounted
## Versioned local projects. Read the file as bounded data and validate before applying it.

const Circuit = preload("res://circuit.gd")
const FORMAT := "plainroot-relay-project"
const VERSION := 1
const MAX_BYTES := 64 * 1024
const MACHINES := ["fan", "gate", "sorter"]


static func new_project(machine: String, board: Dictionary, initial: Dictionary) -> Dictionary:
	return {"id": Crypto.new().generate_random_bytes(16).hex_encode(), "machine": machine,
		"board": board.duplicate(true), "initial": initial.duplicate(true)}


static func save_project(path: String, project: Dictionary, as_copy: bool = false) -> String:
	var id: String = project.id
	if as_copy:
		id = Crypto.new().generate_random_bytes(16).hex_encode()
	var encoded := {"format": FORMAT, "version": VERSION, "id": id,
		"machine": project.machine, "initial": project.initial, "board": encode_board(project.board)}
	if encoded.board.size() != project.board.size() or _decode_project(encoded).is_empty():
		return "invalid"
	var problem := write_document(path, encoded)
	if problem.is_empty():
		project.id = id
	return problem


static func load_project(path: String) -> Dictionary:
	var document := read_document(path)
	if document.has("error"):
		return document
	var project := _decode_project(document.data)
	return {"error": "invalid"} if project.is_empty() else {"project": project}


static func encode_board(board: Dictionary) -> Array:
	var tiles := []
	for row in Circuit.SIZE.y:
		for column in Circuit.SIZE.x:
			var cell := Vector2i(column, row)
			if board.has(cell):
				var tile: Array = board[cell]
				var entry := {"column": column, "row": row, "part": tile[0], "rotation": tile[1]}
				if tile.size() == 3:
					entry.duration_ms = tile[2]
				tiles.append(entry)
	return tiles


static func decode_board(tiles: Variant, machine: String) -> Variant:
	if not tiles is Array or tiles.size() > Circuit.SIZE.x * Circuit.SIZE.y:
		return null
	var board := {}
	for tile: Variant in tiles:
		if not tile is Dictionary or not whole(tile.get("column"), 0, Circuit.SIZE.x - 1) 				or not whole(tile.get("row"), 0, Circuit.SIZE.y - 1):
			return null
		var cell := Vector2i(int(tile.column), int(tile.row))
		var part: Variant = tile.get("part")
		if board.has(cell) or not part is String or part not in parts_for(machine) 				or not whole(tile.get("rotation"), 0, 3):
			return null
		var placement := [part, int(tile.rotation)]
		if part == "hold-timer":
			var duration: Variant = tile.get("duration_ms")
			if not whole(duration, Circuit.TICK_MS, 600) or int(duration) % Circuit.TICK_MS != 0:
				return null
			placement.append(int(duration))
		elif tile.has("duration_ms"):
			return null
		board[cell] = placement
	return board


static func parts_for(machine: String) -> Array:
	var parts := Circuit.TRACE_PORTS.keys()
	match machine:
		"fan":
			return parts + ["battery", "switch", "diode", "motor", "temperature-sensor",
				"comparator", "motor-driver"]
		"gate":
			return parts + ["open-button", "close-button", "open-limit", "closed-limit",
				"optical-sensor", "inhibit", "latch", "any-command", "gate-driver"]
		"sorter":
			return parts + ["marker-sensor", "arrival-sensor", "hold-timer", "sorter-driver"]
		_:
			return []


static func decode_initial(initial: Variant, machine: String) -> Variant:
	if not initial is Dictionary:
		return null
	var result := {}
	for key in initial:
		var value: Variant = initial[key]
		match key:
			"gate_position":
				if machine != "gate" or not whole(value, 0, 100):
					return null
				result[key] = int(value)
			"maintained_marker":
				if machine != "sorter" or not value is bool:
					return null
				result[key] = value
			"inputs":
				if not value is Dictionary:
					return null
				var inputs := {}
				for input_id in value:
					if not valid_input(machine, input_id, value[input_id]) or input_id == "feed":
						return null
					inputs[input_id] = value[input_id]
				result.inputs = inputs
			_:
				return null
	return result


static func valid_input(machine: String, id: String, value: Variant) -> bool:
	match machine:
		"fan":
			if id == "temperature":
				return whole(value, 0, 60)
			return id in ["switch_closed", "reversed"] and value is bool
		"gate":
			return id in ["open_button", "close_button", "obstacle"] and value is bool
		"sorter":
			if id == "feed":
				return value is String and value in ["A", "B"]
			return id == "belt_speed" and whole(value, 1, 2)
	return false


static func whole(value: Variant, lower: int, upper: int) -> bool:
	if not (value is int or value is float):
		return false
	var numeric := float(value)
	return is_finite(numeric) and numeric == floorf(numeric) and numeric >= lower and numeric <= upper


static func valid_id(id: Variant) -> bool:
	if not id is String or id.length() != 32:
		return false
	for character in id:
		if not character in "0123456789abcdef":
			return false
	return true


static func read_document(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"error": "read"}
	var length := file.get_length()
	if length > MAX_BYTES:
		return {"error": "large"}
	var json := JSON.new()
	if json.parse(file.get_buffer(length).get_string_from_utf8()) != OK:
		return {"error": "invalid"}
	var data: Variant = json.data
	if not data is Dictionary:
		return {"error": "invalid"}
	if not data.has("version") or not whole(data.version, VERSION, VERSION):
		return {"error": "version"}
	return {"data": data}


static func write_document(path: String, data: Dictionary) -> String:
	var bytes := JSON.stringify(data, "\t", true).to_utf8_buffer()
	if bytes.size() > MAX_BYTES:
		return "large"
	var destination := ProjectSettings.globalize_path(path)
	var temporary := destination + "." + Crypto.new().generate_random_bytes(8).hex_encode() + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return "write"
	var written := file.store_buffer(bytes)
	file.flush()
	var status := file.get_error()
	file.close()
	if not written or status != OK or DirAccess.rename_absolute(temporary, destination) != OK:
		DirAccess.remove_absolute(temporary)
		return "write"
	return ""


static func _decode_project(data: Dictionary) -> Dictionary:
	var id: Variant = data.get("id")
	var machine: Variant = data.get("machine")
	if data.get("format") != FORMAT or not whole(data.get("version"), VERSION, VERSION) 			or not valid_id(id) or not machine is String or machine not in MACHINES:
		return {}
	var board: Variant = decode_board(data.get("board"), machine)
	var initial: Variant = decode_initial(data.get("initial"), machine)
	if board == null or initial == null:
		return {}
	return {"id": id, "machine": machine, "board": board, "initial": initial}
