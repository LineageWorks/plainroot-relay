extends RefCounted
## The shared file contains the playable starter and checks. Authors keep the reference in Free Assembly.

const Projects = preload("res://project_store.gd")
const Circuit = preload("res://circuit.gd")
const FORMAT := "plainroot-relay-challenge"
const MAX_CASES := 12
const MAX_EVENTS := 48
const MAX_CHECKS := 24
const MAX_TIME := 10000


static func save_challenge(path: String, draft: Dictionary) -> String:
	var locks: Array = []
	for cell: Vector2i in draft.locked:
		locks.append([cell.x, cell.y])
	var data := {"format": FORMAT, "version": Projects.VERSION, "id": draft.id,
		"machine": draft.machine, "board": Projects.encode_board(draft.board), "initial": draft.initial,
		"locked": locks, "limits": draft.limits, "goal": draft.goal, "hint": draft.hint, "cases": draft.cases}
	if _decode(data).is_empty():
		return "invalid"
	return Projects.write_document(path, data)


static func load_challenge(path: String) -> Dictionary:
	var document := Projects.read_document(path)
	if document.has("error"):
		return document
	var challenge := _decode(document.data)
	return {"error": "invalid"} if challenge.is_empty() else {"challenge": challenge}


static func validate_draft(draft: Dictionary) -> bool:
	return (_valid_text(draft.goal, 400, false) and _valid_text(draft.hint, 400, true)
		and _valid_limits(draft.limits, draft.machine)
		and not validate_cases(draft.cases, draft.machine).is_empty())


static func validates_reference(draft: Dictionary) -> bool:
	for cell in draft.locked:
		if not draft.board.has(cell) or draft.board[cell] != draft.reference.get(cell):
			return false
	return fits_limits(draft.reference, draft.locked, draft.limits)


static func fits_limits(board: Dictionary, locked: Array, limits: Dictionary) -> bool:
	var used := {}
	for cell in board:
		if cell in locked:
			continue
		var id: String = board[cell][0]
		used[id] = used.get(id, 0) + 1
		if used[id] > limits.get(id, Circuit.SIZE.x * Circuit.SIZE.y):
			return false
	return true


static func _decode(data: Dictionary) -> Dictionary:
	var machine: Variant = data.get("machine")
	if (data.get("format") != FORMAT or not Projects.valid_id(data.get("id"))
			or not machine is String or machine not in Projects.MACHINES):
		return {}
	var board: Variant = Projects.decode_board(data.get("board"), machine)
	var initial: Variant = Projects.decode_initial(data.get("initial"), machine)
	if board == null or initial == null:
		return {}
	if not _valid_text(data.get("goal"), 400, false) or not _valid_text(data.get("hint"), 400, true):
		return {}
	var locked: Array[Vector2i] = []
	var locks: Variant = data.get("locked")
	if not locks is Array or locks.size() > board.size():
		return {}
	for marker: Variant in locks:
		if (not marker is Array or marker.size() != 2 or not Projects.whole(marker[0], 0, Circuit.SIZE.x - 1)
				or not Projects.whole(marker[1], 0, Circuit.SIZE.y - 1)):
			return {}
		var cell := Vector2i(int(marker[0]), int(marker[1]))
		if cell in locked or not board.has(cell):
			return {}
		locked.append(cell)
	var limits: Variant = data.get("limits")
	if not _valid_limits(limits, machine) or not fits_limits(board, locked, limits):
		return {}
	var cases := validate_cases(data.get("cases"), machine)
	if cases.is_empty():
		return {}
	return {"id": data.id, "machine": machine, "board": board, "initial": initial,
		"locked": locked, "limits": limits, "goal": data.goal, "hint": data.hint, "cases": cases}


static func validate_cases(cases: Variant, machine: String) -> Array:
	if not cases is Array or cases.is_empty() or cases.size() > MAX_CASES:
		return []
	var normalized: Array = []
	for test: Variant in cases:
		if (not test is Dictionary or not _valid_text(test.get("name"), 80, false)
				or not _time(test.get("timeout_ms"), MAX_TIME) or int(test.timeout_ms) < Circuit.TICK_MS):
			return []
		var timeout := int(test.timeout_ms)
		var initial: Variant = Projects.decode_initial(test.get("initial", {}), machine)
		if initial == null:
			return []
		var inputs: Variant = test.get("inputs", {})
		if not inputs is Dictionary:
			return []
		var normalized_inputs := {}
		for input in inputs:
			if not Projects.valid_input(machine, input, inputs[input]) or input == "feed":
				return []
			normalized_inputs[input] = int(inputs[input]) if inputs[input] is float else inputs[input]
		var events: Variant = test.get("events")
		if not events is Array or events.size() > MAX_EVENTS:
			return []
		var event_keys := {}
		var sorted: Array = []
		for event: Variant in events:
			if (not event is Dictionary or not _time(event.get("time_ms"), timeout)
					or not event.get("input") is String
					or not Projects.valid_input(machine, event.input, event.get("value"))):
				return []
			var key := "%s@%d" % [event.input, int(event.time_ms)]
			if event_keys.has(key):
				return []
			event_keys[key] = true
			sorted.append({"time_ms": int(event.time_ms), "input": event.input,
				"value": int(event.value) if event.value is float else event.value})
		var checks: Variant = test.get("assertions")
		if not checks is Array or checks.is_empty() or checks.size() > MAX_CHECKS:
			return []
		var assertions: Array = []
		for check: Variant in checks:
			if not _valid_check(check, machine, timeout):
				return []
			assertions.append(_normalized_check(check))
		sorted.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
			return left.time_ms < right.time_ms)
		normalized.append({"name": test.name, "timeout_ms": timeout, "initial": initial,
			"inputs": normalized_inputs, "events": sorted, "assertions": assertions})
	return normalized


static func _normalized_check(check: Dictionary) -> Dictionary:
	var value: Variant = check.value
	if check.signal == "exits":
		value = []
		for entry: Dictionary in check.value:
			value.append({"id": int(entry.id), "parcel": entry.parcel, "chute": entry.chute})
	elif value is float:
		value = int(value)
	var result := {"kind": check.kind, "signal": check.signal, "value": value}
	if check.kind in ["at", "sequence"]:
		result.time_ms = int(check.time_ms)
	else:
		result.from_ms = int(check.from_ms)
		result.to_ms = int(check.to_ms)
	return result


static func _valid_check(check: Variant, machine: String, timeout: int) -> bool:
	if (not check is Dictionary or not check.get("signal") is String
			or not _valid_observation(machine, check.signal, check.get("value"))):
		return false
	if check.signal == "exits":
		return check.get("kind") == "sequence" and _time(check.get("time_ms"), timeout)
	match check.get("kind"):
		"at":
			return _time(check.get("time_ms"), timeout)
		"never", "reaches":
			return (_time(check.get("from_ms"), timeout) and _time(check.get("to_ms"), timeout)
				and check.from_ms <= check.to_ms)
	return false


static func _valid_observation(machine: String, id: String, value: Variant) -> bool:
	match machine:
		"fan":
			return id == "fan_running" and value is bool
		"gate":
			if id == "gate_position":
				return Projects.whole(value, 0, 100)
			if id == "drive_direction":
				return Projects.whole(value, -1, 1)
			return id in ["open_limit", "closed_limit", "interlocked"] and value is bool
		"sorter":
			if id == "centered":
				return value is bool
			if id != "exits" or not value is Array or value.size() > MAX_EVENTS:
				return false
			var recorded := {}
			for entry: Variant in value:
				if (not entry is Dictionary or entry.size() != 3 or not Projects.whole(entry.get("id"), 1, MAX_EVENTS)
						or entry.get("parcel") not in ["A", "B"] or entry.get("chute") not in ["upper", "lower"]):
					return false
				if recorded.has(int(entry.id)):
					return false
				recorded[int(entry.id)] = true
			return true
	return false


static func _valid_limits(limits: Variant, machine: String) -> bool:
	if not limits is Dictionary:
		return false
	for part in limits:
		if part not in Projects.parts_for(machine) or not Projects.whole(limits[part], 0, Circuit.SIZE.x * Circuit.SIZE.y):
			return false
	return true


static func _time(value: Variant, limit: int) -> bool:
	return Projects.whole(value, 0, limit) and int(value) % Circuit.TICK_MS == 0


static func _valid_text(value: Variant, max_length: int, allow_empty: bool) -> bool:
	return (value is String and value.length() <= max_length
		and (allow_empty or not value.strip_edges().is_empty()))
