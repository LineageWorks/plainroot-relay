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
