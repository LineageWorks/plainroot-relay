extends RefCounted

const Circuit = preload("res://circuit.gd")


static func run(board: Dictionary, cases: Array, scenario: Dictionary = {}) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	for test: Dictionary in cases:
		results.append(_run_case(board, test, scenario))
	return results


static func _run_case(board: Dictionary, test: Dictionary, scenario: Dictionary) -> Dictionary:
	var initial: Dictionary = scenario.get("initial", {}).duplicate()
	initial.merge(test.get("initial", {}), true)
	var trial := Circuit.new(board, scenario.get("machine", "fan"), initial)
	trial.inputs.merge(test.inputs, true)
	var result := {"name": test.name, "time_ms": 0, "passed": true, "fault": "",
		"signal": "", "expected": null, "actual": null}
	var reached: Dictionary = {}
	var event_index := 0
	for time_ms in range(0, int(test.timeout_ms) + 1, Circuit.TICK_MS):
		while event_index < test.events.size() and test.events[event_index].time_ms == time_ms:
			var event: Dictionary = test.events[event_index]
			trial.inputs[event.input] = event.value
			event_index += 1
		if time_ms > 0:
			trial.step()
		var observations := trial.observations()
		if trial.fault != "":
			result.merge({"passed": false, "time_ms": time_ms, "fault": trial.fault}, true)
			return result
		for index in test.assertions.size():
			var check: Dictionary = test.assertions[index]
			var actual: Variant = observations[check.signal]
			match check.kind:
				"at":
					if time_ms == check.time_ms and actual != check.value:
						return _fail(result, check, time_ms, check.value, actual)
				"never":
					if time_ms >= check.from_ms and time_ms <= check.to_ms and actual == check.value:
						return _fail(result, check, time_ms, check.value, actual)
				"sequence":
					var observed: Array = actual
					var expected: Array = check.value
					if observed.size() > expected.size() or observed != expected.slice(0, observed.size()):
						return _fail(result, check, time_ms, expected, observed)
					if time_ms == check.time_ms and observed != expected:
						return _fail(result, check, time_ms, expected, observed)
				"reaches":
					if time_ms >= check.get("from_ms", 0) and time_ms <= check.to_ms:
						if actual == check.value:
							reached[index] = true
						elif time_ms == check.to_ms and not reached.has(index):
							return _fail(result, check, time_ms, check.value, actual)
	return result


static func _fail(result: Dictionary, check: Dictionary, time_ms: int,
		expected: Variant, actual: Variant) -> Dictionary:
	result.merge({"passed": false, "time_ms": time_ms, "signal": check.signal,
		"expected": expected, "actual": actual, "kind": check.kind}, true)
	return result
