extends RefCounted
## Authored campaign data. Reference repairs belong to the test fixtures.

const BATTERY := Vector2i(0, 2)
const CONTROL := Vector2i(3, 1)
const LOAD := Vector2i(6, 2)
const TRACES := ["straight", "elbow", "junction"]


static func fan_chapter() -> Array[Dictionary]:
	var bench := {
		"id": "fan-bench",
		"title": "Fan Bench",
		"goal": "Complete the circuit so the fan runs only when the switch is closed.",
		"hint": "Close the switch and follow the supply path. Then check the return from the motor.",
		"board": _fan_board(),
		"locked": [BATTERY, CONTROL, LOAD],
		"parts": TRACES,
		"limits": {},
		"input": "switch_closed",
		"optional_repair": [Vector2i(2, 1), Vector2i(3, 3)],
		"cases": [
			_fan_case("Switch open", {"switch_closed": false}, false),
			_fan_case("Switch closed", {"switch_closed": true}, true),
		],
	}
	bench.board[CONTROL] = ["switch", 0]
	bench.board[Vector2i(2, 1)] = ["straight", 1]
	bench.board[Vector2i(3, 3)] = ["straight", 1]

	var workshop := {
		"id": "warm-workshop",
		"title": "Warm Workshop",
		"goal": "Connect the temperature sensor and comparator so the fan runs when the workshop is warm.",
		"hint": "Place the sensor and comparator in the signal row. Connect the sensor to the comparator and the comparator to the fan driver.",
		"board": _fan_board(),
		"locked": [],
		"parts": TRACES + ["temperature-sensor", "comparator"],
		"limits": {"temperature-sensor": 1, "comparator": 1},
		"input": "temperature",
		"optional_cases": [
			_fan_case("Workshop at 25", {"temperature": 25}, false),
			_fan_case("Workshop at 26", {"temperature": 26}, true),
		],
		"cases": [
			_fan_case("Workshop at 20", {"temperature": 20}, false),
			_fan_case("Workshop at 32", {"temperature": 32}, true),
			{
				"name": "Workshop cools down", "inputs": {"temperature": 32}, "timeout_ms": 200,
				"events": [{"time_ms": 100, "input": "temperature", "value": 20}],
				"assertions": [
					_at("fan_running", true, 80),
					{"kind": "never", "signal": "fan_running", "value": true,
						"from_ms": 100, "to_ms": 200},
				],
			},
		],
	}
	workshop.board[LOAD] = ["motor-driver", 0]
	workshop.board[Vector2i(5, 2)] = ["straight", 0]
	workshop.locked = workshop.board.keys()

	var backward := {
		"id": "backward-fan",
		"title": "Backward Fan",
		"goal": "Repair the fan circuit and keep the fan stopped when the battery is reversed.",
		"hint": "Check which way the diode conducts. A wire in its place would power the fan with either battery polarity.",
		"board": _fan_board(),
		"locked": [BATTERY, LOAD],
		"parts": TRACES + ["diode"],
		"limits": {"diode": 1},
		"input": "reversed",
		"optional_repair": [CONTROL],
		"cases": [
			_fan_case("Normal supply", {"reversed": false}, true),
			{
				"name": "Reversed supply", "inputs": {"reversed": true}, "timeout_ms": 100,
				"events": [],
				"assertions": [
					{"kind": "never", "signal": "fan_running", "value": true,
						"from_ms": 20, "to_ms": 100},
				],
			},
		],
	}
	backward.board[CONTROL] = ["diode", 2]
	for cell in backward.board:
		if cell.y == 3:
			backward.locked.append(cell)
	return [bench, workshop, backward]


static func _fan_board() -> Dictionary:
	return {
		BATTERY: ["battery", 0],
		LOAD: ["motor", 0],
		Vector2i(0, 1): ["elbow", 2],
		Vector2i(1, 1): ["straight", 0],
		Vector2i(2, 1): ["straight", 0],
		CONTROL: ["straight", 0],
		Vector2i(4, 1): ["straight", 0],
		Vector2i(5, 1): ["straight", 0],
		Vector2i(6, 1): ["elbow", 3],
		Vector2i(0, 3): ["elbow", 1],
		Vector2i(1, 3): ["straight", 0],
		Vector2i(2, 3): ["straight", 0],
		Vector2i(3, 3): ["straight", 0],
		Vector2i(4, 3): ["straight", 0],
		Vector2i(5, 3): ["straight", 0],
		Vector2i(6, 3): ["elbow", 0],
	}


static func _fan_case(label: String, inputs: Dictionary, expected: bool) -> Dictionary:
	return {"name": label, "inputs": inputs, "timeout_ms": 20, "events": [],
		"assertions": [_at("fan_running", expected, 20)]}


static func _at(signal_id: String, value: Variant, time_ms: int) -> Dictionary:
	return {"kind": "at", "signal": signal_id, "value": value, "time_ms": time_ms}


static func campaign() -> Array[Dictionary]:
	return fan_chapter() + _gate_chapter()


static func _gate_chapter() -> Array[Dictionary]:
	var fixed := _gate_board()
	var jog := _gate_scenario("gate-jog", "Gate Jog",
		"Move the gate in both directions and make it stop at each end.",
		"Follow each button to the driver. Connect the open-limit sensor to the open-side contact.",
		fixed.duplicate(), 50, [
			_gate_case("Open to the limit", {"open_button": true}, [
				_reaches("open_limit", true, 1020),
				_at("drive_direction", 0, 1040),
				_at("drive_direction", 0, 1240),
			], 1240),
			_gate_case("Close to the limit", {"close_button": true}, [
				_reaches("closed_limit", true, 1020),
				_at("drive_direction", 0, 1040),
				_at("drive_direction", 0, 1240),
			], 1240),
			_gate_case("Both directions requested", {"open_button": true, "close_button": true}, [
				_at("interlocked", true, 20),
				_at("gate_position", 50, 1240),
			], 1240),
		])
	jog.optional_edits = [Vector2i(1, 1), Vector2i(1, 3), Vector2i(2, 0)]
	for cell in jog.optional_edits:
		jog.board.erase(cell)
	jog.locked = jog.board.keys()

	var doorway := _gate_scenario("clear-doorway", "Clear Doorway",
		"Close the gate when the doorway is clear. Ignore close requests while it is blocked.",
		"Put a cut-off contact in the close path. Connect the optical sensor to its upper port.",
		fixed.duplicate(), 100, [
			_gate_case("Clear close", {"close_button": true}, [
				_reaches("closed_limit", true, 2020), _at("drive_direction", 0, 2040),
			], 2400),
			_gate_case("Blocked close", {"close_button": true, "obstacle": true}, [
				_never("drive_direction", -1, 20, 2400), _at("gate_position", 100, 2400),
			], 2400),
			_gate_case("Open with obstruction", {"open_button": true, "obstacle": true}, [
				_reaches("open_limit", true, 1020), _at("drive_direction", 0, 1040),
			], 1240, [], {"gate_position": 50}),
		])
	doorway.board[Vector2i(4, 2)] = ["optical-sensor", 1]
	doorway.locked = doorway.board.keys()
	doorway.locked.erase(Vector2i(4, 3))
	doorway.parts = TRACES + ["inhibit"]
	doorway.optional_edits = [Vector2i(4, 3)]
	doorway.obstruction = true

	var pulse := [_event(100, "close_button", true), _event(200, "close_button", false)]
	var blocked := pulse + [_event(700, "obstacle", true)]
	var reopen_checks := [
		_at("drive_direction", -1, 680),
		_never("drive_direction", -1, 800, 3400),
		_reaches("open_limit", true, 3200, 720),
		_at("drive_direction", 0, 3400),
	]
	var reopen := _gate_scenario("reopen", "Reopen",
		"Close the gate when clear. If an obstacle appears during closing, reopen the gate.",
		"Observe the reopen signal at the relay. Follow it upward to the open-command combiner.",
		fixed.duplicate(), 100, [
			_gate_case("Clear close", {}, [_reaches("closed_limit", true, 3200)], 3600, pulse),
			_gate_case("Obstacle during closure", {}, reopen_checks, 3600, blocked),
		])
	reopen.board[Vector2i(4, 4)] = ["optical-sensor", 3]
	reopen.board[Vector2i(4, 3)] = ["latch", 0]
	reopen.board[Vector2i(4, 2)] = ["straight", 0]
	reopen.board[Vector2i(4, 1)] = ["any-command", 0]
	reopen.locked = reopen.board.keys()
	reopen.locked.erase(Vector2i(4, 2))
	reopen.obstruction = true
	reopen.optional_cases = [
		_gate_case("Obstacle clears before the gate opens", {}, reopen_checks, 3600,
			blocked + [_event(760, "obstacle", false)]),
	]
	return [jog, doorway, reopen]


static func _gate_board() -> Dictionary:
	return {
		Vector2i(6, 2): ["gate-driver", 0],
		Vector2i(0, 0): ["open-limit", 0],
		Vector2i(1, 0): ["straight", 0],
		Vector2i(2, 0): ["elbow", 3],
		Vector2i(0, 1): ["open-button", 0],
		Vector2i(1, 1): ["straight", 0],
		Vector2i(2, 1): ["inhibit", 0],
		Vector2i(3, 1): ["straight", 0],
		Vector2i(4, 1): ["straight", 0],
		Vector2i(5, 1): ["straight", 0],
		Vector2i(6, 1): ["elbow", 3],
		Vector2i(2, 2): ["closed-limit", 1],
		Vector2i(0, 3): ["close-button", 0],
		Vector2i(1, 3): ["straight", 0],
		Vector2i(2, 3): ["inhibit", 0],
		Vector2i(3, 3): ["straight", 0],
		Vector2i(4, 3): ["straight", 0],
		Vector2i(5, 3): ["straight", 0],
		Vector2i(6, 3): ["elbow", 0],
	}


static func _gate_scenario(id: String, title: String, goal: String, hint: String,
		board: Dictionary, position: int, cases: Array) -> Dictionary:
	return {"id": id, "title": title, "goal": goal, "hint": hint, "board": board,
		"machine": "gate", "initial": {"gate_position": position}, "locked": [],
		"parts": TRACES, "limits": {}, "cases": cases}


static func _gate_case(label: String, inputs: Dictionary, assertions: Array, timeout_ms: int,
		events: Array = [], initial: Dictionary = {}) -> Dictionary:
	return {"name": label, "inputs": inputs, "timeout_ms": timeout_ms,
		"events": events, "assertions": assertions, "initial": initial}


static func _event(time_ms: int, input: String, value: Variant) -> Dictionary:
	return {"time_ms": time_ms, "input": input, "value": value}


static func _reaches(signal_id: String, value: Variant, by_ms: int, from_ms: int = 20) -> Dictionary:
	return {"kind": "reaches", "signal": signal_id, "value": value,
		"from_ms": from_ms, "to_ms": by_ms}


static func _never(signal_id: String, value: Variant, from_ms: int, to_ms: int) -> Dictionary:
	return {"kind": "never", "signal": signal_id, "value": value,
		"from_ms": from_ms, "to_ms": to_ms}
