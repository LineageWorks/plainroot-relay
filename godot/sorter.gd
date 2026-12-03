extends RefCounted
## Belt movement produces one ordered exit per parcel.

const DETECTOR := 4
const EXIT := 14

var parcels: Array[Dictionary] = []
var exits: Array[Dictionary] = []
var held := false
var marked_pulse := false
var any_pulse := false
var marked_present := false
var holds: Dictionary = {}
var pending_holds: Dictionary = {}
var next_id := 1


func reset() -> void:
	parcels.clear()
	exits.clear()
	held = false
	marked_pulse = false
	any_pulse = false
	marked_present = false
	holds.clear()
	pending_holds.clear()
	next_id = 1


func advance(feed: String, speed: int) -> void:
	if feed in ["A", "B"]:
		parcels.append({"id": next_id, "parcel": feed, "position": 0})
		next_id += 1

	marked_pulse = false
	any_pulse = false
	marked_present = false
	var on_belt: Array[Dictionary] = []
	for item in parcels:
		var before: int = item.position
		item.position += speed
		if before < DETECTOR and item.position >= DETECTOR:
			any_pulse = true
			marked_pulse = marked_pulse or item.parcel == "A"
		if item.position >= EXIT:
			exits.append({"id": item.id, "parcel": item.parcel,
				"chute": "upper" if held else "lower"})
		else:
			on_belt.append(item)
			marked_present = marked_present or (item.parcel == "A" and item.position >= DETECTOR)
	parcels = on_belt
	holds = pending_holds.duplicate()


func observations() -> Dictionary:
	return {"exits": exits.duplicate(), "centered": not held}
