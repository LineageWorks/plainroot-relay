extends RefCounted
## Fixed-step motion and the retained state of the gate's latching relay.

const OPEN := 100
const CLOSED := 0

var position: int
var direction := 0
var interlocked := false
var latches: Dictionary = {}
var pending_latches: Dictionary = {}


func reset(initial: Dictionary) -> void:
	position = initial.get("gate_position", OPEN)
	direction = 0
	interlocked = false
	latches.clear()
	pending_latches.clear()


func next_latch(cell: Vector2i, close_pressed: bool, blocked: bool) -> int:
	var previous: int = latches.get(cell, 0)
	if previous == 1:
		return 0 if position == OPEN else 1
	if previous == -1 and blocked:
		return 1
	if position == CLOSED or blocked:
		return 0
	return -1 if close_pressed or previous == -1 else 0


func command(open_requested: bool, close_requested: bool) -> void:
	interlocked = open_requested and close_requested
	direction = int(open_requested) - int(close_requested)


func advance() -> void:
	position = clampi(position + direction, CLOSED, OPEN)
	latches = pending_latches.duplicate()


func observations() -> Dictionary:
	return {
		"gate_position": position,
		"open_limit": position == OPEN,
		"closed_limit": position == CLOSED,
		"drive_direction": direction,
		"interlocked": interlocked,
	}
