extends RefCounted
## Fan Bench's ideal switch and motor share the same step in play and tests.

const SIZE := Vector2i(7, 5)
const TICK_MS := 20
const BATTERY := Vector2i(0, 2)
const SWITCH := Vector2i(3, 1)
const MOTOR := Vector2i(6, 2)
const DIRECTIONS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
enum Side { NORTH, EAST, SOUTH, WEST }
const TRACE_PORTS := {
	"straight": [Side.WEST, Side.EAST],
	"elbow": [Side.WEST, Side.NORTH],
	"junction": [Side.WEST, Side.EAST, Side.NORTH],
}

var board: Dictionary
var tick := 0
var switch_closed := false
var shorted := false
var fan_running := false
var supply: Dictionary = {}
var return_path: Dictionary = {}


func _init() -> void:
	board = starter_board()


static func starter_board() -> Dictionary:
	return {
		BATTERY: ["battery", 0],
		SWITCH: ["switch", 0],
		MOTOR: ["motor", 0],
		Vector2i(0, 1): ["elbow", 2],
		Vector2i(1, 1): ["straight", 0],
		Vector2i(2, 1): ["straight", 1],
		Vector2i(4, 1): ["straight", 0],
		Vector2i(5, 1): ["straight", 0],
		Vector2i(6, 1): ["elbow", 3],
		Vector2i(0, 3): ["elbow", 1],
		Vector2i(1, 3): ["straight", 0],
		Vector2i(2, 3): ["straight", 0],
		Vector2i(3, 3): ["straight", 1],
		Vector2i(4, 3): ["straight", 0],
		Vector2i(5, 3): ["straight", 0],
		Vector2i(6, 3): ["elbow", 0],
	}


static func ports(tile: Array) -> Array:
	if tile.is_empty():
		return []
	match tile[0]:
		"battery", "motor":
			return [Side.NORTH, Side.SOUTH]
		"switch":
			return [Side.WEST, Side.EAST]
	var rotated: Array = []
	for side in TRACE_PORTS[tile[0]]:
		rotated.append((side + int(tile[1])) % DIRECTIONS.size())
	return rotated


static func locked(cell: Vector2i) -> bool:
	return cell == BATTERY or cell == SWITCH or cell == MOTOR


func reset() -> void:
	tick = 0
	switch_closed = false
	shorted = false
	fan_running = false
	supply.clear()
	return_path.clear()


func step() -> void:
	tick += 1
	evaluate()


func evaluate() -> void:
	var positive := terminal(BATTERY, Side.NORTH)
	var negative := terminal(BATTERY, Side.SOUTH)
	supply = _connected_to(positive)
	return_path = _connected_to(negative)
	shorted = supply.has(negative)
	fan_running = not shorted and supply.has(terminal(MOTOR, Side.NORTH)) 		and return_path.has(terminal(MOTOR, Side.SOUTH))


func run_tests() -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	var trial = get_script().new()
	trial.board = board
	for closed in [false, true]:
		trial.reset()
		trial.switch_closed = closed
		trial.step()
		results.append({
			"switch": closed,
			"expected": closed,
			"actual": trial.fan_running,
			"shorted": trial.shorted,
			"time_ms": trial.tick * TICK_MS,
			"passed": not trial.shorted and trial.fan_running == closed,
		})
	return results


static func terminal(cell: Vector2i, side: int) -> Vector3i:
	return Vector3i(cell.x, cell.y, side)


func _connected_to(start: Vector3i) -> Dictionary:
	var visited := {start: true}
	var queue: Array[Vector3i] = [start]
	while not queue.is_empty():
		var pin: Vector3i = queue.pop_back()
		var cell := Vector2i(pin.x, pin.y)
		var adjacent: Vector2i = cell + DIRECTIONS[pin.z]
		var opposite := (pin.z + 2) % DIRECTIONS.size()
		if opposite in ports(board.get(adjacent, [])):
			_visit(terminal(adjacent, opposite), visited, queue)
		var tile: Array = board[cell]
		if TRACE_PORTS.has(tile[0]) or (tile[0] == "switch" and switch_closed):
			for side in ports(tile):
				_visit(terminal(cell, side), visited, queue)
	return visited


static func _visit(pin: Vector3i, visited: Dictionary, queue: Array[Vector3i]) -> void:
	if not visited.has(pin):
		visited[pin] = true
		queue.append(pin)
