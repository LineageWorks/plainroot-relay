extends RefCounted
## The same fixed-step circuit powers manual play and scenario tests.

const Gate = preload("res://gate.gd")
const Sorter = preload("res://sorter.gd")

const SIZE := Vector2i(7, 5)
const TICK_MS := 20
const DIRECTIONS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
enum Side { NORTH, EAST, SOUTH, WEST }
enum Port { POWER, NUMBER, LOGIC }
const TRACE_PORTS := {
	"straight": [Side.WEST, Side.EAST],
	"elbow": [Side.WEST, Side.NORTH],
	"junction": [Side.WEST, Side.EAST, Side.NORTH],
}
const PART_PORTS := {
	"battery": {Side.NORTH: Port.POWER, Side.SOUTH: Port.POWER},
	"motor": {Side.NORTH: Port.POWER, Side.SOUTH: Port.POWER},
	"motor-driver": {Side.NORTH: Port.POWER, Side.SOUTH: Port.POWER, Side.WEST: Port.LOGIC},
	"switch": {Side.WEST: Port.POWER, Side.EAST: Port.POWER},
	"diode": {Side.WEST: Port.POWER, Side.EAST: Port.POWER},
	"comparator": {Side.WEST: Port.NUMBER, Side.EAST: Port.LOGIC},
	"temperature-sensor": {Side.EAST: Port.NUMBER},
	"open-button": {Side.EAST: Port.LOGIC},
	"close-button": {Side.EAST: Port.LOGIC},
	"open-limit": {Side.EAST: Port.LOGIC},
	"closed-limit": {Side.EAST: Port.LOGIC},
	"optical-sensor": {Side.EAST: Port.LOGIC},
	"inhibit": {Side.WEST: Port.LOGIC, Side.NORTH: Port.LOGIC, Side.EAST: Port.LOGIC},
	"latch": {Side.WEST: Port.LOGIC, Side.SOUTH: Port.LOGIC, Side.EAST: Port.LOGIC, Side.NORTH: Port.LOGIC},
	"any-command": {Side.WEST: Port.LOGIC, Side.SOUTH: Port.LOGIC, Side.EAST: Port.LOGIC},
	"gate-driver": {Side.NORTH: Port.LOGIC, Side.SOUTH: Port.LOGIC},
	"marker-sensor": {Side.EAST: Port.LOGIC},
	"arrival-sensor": {Side.EAST: Port.LOGIC},
	"hold-timer": {Side.WEST: Port.LOGIC, Side.NORTH: Port.LOGIC, Side.EAST: Port.LOGIC},
	"sorter-driver": {Side.WEST: Port.LOGIC},
}

var board: Dictionary
var machine: String
var initial: Dictionary
var gate := Gate.new()
var sorter := Sorter.new()
var inputs: Dictionary
var tick := 0
var fault := ""
var fan_running := false
var supply: Dictionary = {}
var return_path: Dictionary = {}
var signals: Dictionary = {}
var signal_domains: Dictionary = {}


func _init(starting_board: Dictionary = {}, machine_id: String = "fan", setup: Dictionary = {}) -> void:
	board = starting_board.duplicate()
	machine = machine_id
	initial = setup
	reset()


static func ports(tile: Array, domain: int = -1) -> Array:
	var rotated: Array = []
	if tile.is_empty():
		return rotated
	var id: String = tile[0]
	var rotation: int = tile[1]
	if TRACE_PORTS.has(id):
		for side: int in TRACE_PORTS[id]:
			rotated.append((side + rotation) % 4)
	elif PART_PORTS.has(id):
		for side: int in PART_PORTS[id]:
			if domain == -1 or PART_PORTS[id][side] == domain:
				rotated.append((side + rotation) % 4)
	return rotated


func reset() -> void:
	tick = 0
	inputs = {"switch_closed": false, "temperature": 20, "reversed": false}
	if machine == "gate":
		inputs = {"open_button": false, "close_button": false, "obstacle": false}
		gate.reset(initial)
	elif machine == "sorter":
		inputs = {"feed": "", "belt_speed": initial.get("belt_speed", 1)}
		sorter.reset()
	inputs.merge(initial.get("inputs", {}), true)
	fault = ""
	fan_running = false
	supply.clear()
	return_path.clear()
	signals.clear()
	signal_domains.clear()


func step() -> void:
	tick += 1
	evaluate()
	if fault.is_empty():
		match machine:
			"gate":
				gate.advance()
			"sorter":
				sorter.advance(inputs.feed, inputs.belt_speed)
				inputs.feed = ""


func observations() -> Dictionary:
	match machine:
		"gate": return gate.observations()
		"sorter": return sorter.observations()
		_: return {"fan_running": fan_running}


func evaluate() -> void:
	fan_running = false
	fault = ""
	supply.clear()
	return_path.clear()
	signals.clear()
	signal_domains.clear()
	if machine == "gate":
		_evaluate_gate()
		return
	if machine == "sorter":
		_evaluate_sorter()
		return
	var sources: Array[Vector2i] = _parts("battery")
	var drives: Array[Vector2i] = _parts("motor") + _parts("motor-driver")
	if sources.size() != 1 or drives.size() != 1:
		return

	var source := sources[0]
	var drive := drives[0]
	var reversed: bool = inputs.reversed
	var positive := _pin(source, Side.SOUTH if reversed else Side.NORTH)
	var negative := _pin(source, Side.NORTH if reversed else Side.SOUTH)
	supply = _connected_to(positive, Port.POWER)
	return_path = _connected_to(negative, Port.POWER, true)
	if supply.has(negative):
		fault = "short"
		return

	_evaluate_temperature()
	if fault != "":
		return
	var drive_north := _pin(drive, Side.NORTH)
	var drive_south := _pin(drive, Side.SOUTH)
	if board[drive][0] == "motor-driver":
		fan_running = supply.has(drive_north) and return_path.has(drive_south) 			and signals.get(_pin(drive, Side.WEST), false) == true
	else:
		fan_running = (supply.has(drive_north) and return_path.has(drive_south)) 			or (supply.has(drive_south) and return_path.has(drive_north))


func _evaluate_temperature() -> void:
	for cell in _parts("temperature-sensor"):
		_write_signal(_pin(cell, Side.EAST), Port.NUMBER, inputs.temperature)
	for cell in _parts("comparator"):
		var temperature: Variant = signals.get(_pin(cell, Side.WEST))
		if temperature != null:
			_write_signal(_pin(cell, Side.EAST), Port.LOGIC, int(temperature) >= 26)


func _write_signal(pin: Vector3i, domain: int, value: Variant) -> void:
	for terminal_id: Vector3i in _connected_to(pin, domain):
		var has_power := supply.has(terminal_id) or return_path.has(terminal_id)
		var conflicting_signal: bool = signals.has(terminal_id) and (
			signals[terminal_id] != value or signal_domains[terminal_id] != domain)
		if has_power or conflicting_signal:
			fault = "signal_conflict"
			fan_running = false
			return
		signals[terminal_id] = value
		signal_domains[terminal_id] = domain


func _evaluate_gate() -> void:
	gate.command(false, false)
	var source_values := {
		"open-button": inputs.open_button, "close-button": inputs.close_button,
		"optical-sensor": inputs.obstacle, "open-limit": gate.position == Gate.OPEN,
		"closed-limit": gate.position == Gate.CLOSED,
	}
	for id in source_values:
		for cell in _parts(id):
			_write_signal(_pin(cell, Side.EAST), Port.LOGIC, source_values[id])

	var sources := signals.duplicate()
	var source_domains := signal_domains.duplicate()
	var latches := _parts("latch")
	_settle_gate_signals(sources, source_domains, latches, gate.latches)
	if not fault.is_empty():
		return

	gate.pending_latches.clear()
	for cell in latches:
		gate.pending_latches[cell] = gate.next_latch(cell,
			signals.get(_pin(cell, Side.WEST), false), signals.get(_pin(cell, Side.SOUTH), false))
	if gate.pending_latches != gate.latches:
		_settle_gate_signals(sources, source_domains, latches, gate.pending_latches)
	if not fault.is_empty():
		return

	var drives := _parts("gate-driver")
	if drives.size() == 1:
		var drive := drives[0]
		gate.command(signals.get(_pin(drive, Side.NORTH), false),
			signals.get(_pin(drive, Side.SOUTH), false))


func _settle_gate_signals(sources: Dictionary, source_domains: Dictionary,
		latches: Array[Vector2i], latch_values: Dictionary) -> void:
	if not fault.is_empty():
		return
	signals = sources.duplicate()
	signal_domains = source_domains.duplicate()
	for cell in latches:
		var command: int = latch_values.get(cell, 0)
		_write_signal(_pin(cell, Side.EAST), Port.LOGIC, command == -1)
		_write_signal(_pin(cell, Side.NORTH), Port.LOGIC, command == 1)
	if not fault.is_empty():
		return

	var steady_sources := signals.duplicate()
	var steady_domains := signal_domains.duplicate()
	var contacts := _parts("inhibit")
	var mergers := _parts("any-command")
	for iteration in board.size() + 1:
		var previous := signals
		signals = steady_sources.duplicate()
		signal_domains = steady_domains.duplicate()
		for cell in contacts:
			var requested: bool = previous.get(_pin(cell, Side.WEST), false)
			var inhibited: bool = previous.get(_pin(cell, Side.NORTH), false)
			_write_signal(_pin(cell, Side.EAST), Port.LOGIC, requested and not inhibited)
		for cell in mergers:
			var requested: bool = previous.get(_pin(cell, Side.WEST), false)
			var alternate: bool = previous.get(_pin(cell, Side.SOUTH), false)
			_write_signal(_pin(cell, Side.EAST), Port.LOGIC, requested or alternate)
		if not fault.is_empty() or previous == signals:
			return
	fault = "signal_conflict"


func _evaluate_sorter() -> void:
	sorter.held = false
	var marker: bool = sorter.marked_present if initial.get("maintained_marker", false) else sorter.marked_pulse
	for cell in _parts("marker-sensor"):
		_write_signal(_pin(cell, Side.EAST), Port.LOGIC, marker)
	for cell in _parts("arrival-sensor"):
		_write_signal(_pin(cell, Side.EAST), Port.LOGIC, sorter.any_pulse)
	sorter.pending_holds.clear()
	for cell in _parts("hold-timer"):
		var until: int = sorter.holds.get(cell, 0)
		if signals.get(_pin(cell, Side.WEST), false):
			var milliseconds: int = board[cell][2]
			until = tick + ceili(float(milliseconds) / TICK_MS)
		elif signals.get(_pin(cell, Side.NORTH), false):
			until = tick
		sorter.pending_holds[cell] = until
		_write_signal(_pin(cell, Side.EAST), Port.LOGIC, tick < until)
	var drives := _parts("sorter-driver")
	if drives.size() == 1 and fault.is_empty():
		sorter.held = signals.get(_pin(drives[0], Side.WEST), false)


func _parts(kind: String) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for cell: Vector2i in board:
		if board[cell][0] == kind:
			found.append(cell)
	return found


static func terminal(cell: Vector2i, side: int) -> Vector3i:
	return Vector3i(cell.x, cell.y, side)


func _pin(cell: Vector2i, side: int) -> Vector3i:
	return terminal(cell, (side + int(board[cell][1])) % 4)


func _connected_to(start: Vector3i, domain: int, upstream: bool = false) -> Dictionary:
	var visited := {start: true}
	var queue: Array[Vector3i] = [start]
	while not queue.is_empty():
		var pin: Vector3i = queue.pop_back()
		var cell := Vector2i(pin.x, pin.y)
		var adjacent: Vector2i = cell + DIRECTIONS[pin.z]
		var opposite := (pin.z + 2) % 4
		if opposite in ports(board.get(adjacent, []), domain):
			_visit(terminal(adjacent, opposite), visited, queue)
		var tile: Array = board[cell]
		if TRACE_PORTS.has(tile[0]) or (tile[0] == "switch" and inputs.switch_closed):
			for side in ports(tile, domain):
				_visit(terminal(cell, side), visited, queue)
		elif tile[0] == "diode":
			var entry := _pin(cell, Side.EAST if upstream else Side.WEST)
			if pin == entry:
				_visit(_pin(cell, Side.WEST if upstream else Side.EAST), visited, queue)
	return visited


static func _visit(pin: Vector3i, visited: Dictionary, queue: Array[Vector3i]) -> void:
	if not visited.has(pin):
		visited[pin] = true
		queue.append(pin)
