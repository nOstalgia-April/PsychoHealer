extends RevealTrigger
class_name OnPlaceRevealTrigger


func _bind() -> void:
	pass


func on_placed(context: Dictionary = {}) -> void:
	if !unit.is_enemy and unit.turn_manager != null and !unit.turn_manager.use_reveal():
		return
	await unit.reveal(context)
