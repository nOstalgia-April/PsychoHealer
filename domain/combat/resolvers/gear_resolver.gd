extends UnitResolver
class_name GearResolver

@export var clockwise_self: bool = true

func resolve(unit: UnitCard) -> bool:
	if GameState == null or !GameState.test_mode:
		print("GearResolver")
	if !enabled:
		await _await_process_frame()
		return false
	
	# Action 1: Rotate self
	unit.rotate_numbers(clockwise_self)
	
	# Wait a frame to ensure logic updates
	await _await_process_frame()
	
	# Action 2: Rotate neighbors (opposite direction)
	# Reuse UnitCard's built-in method which handles neighbor lookup correctly
	unit._rotate_adjacent_units(!clockwise_self)
			
	await _await_process_frame()
	return true
