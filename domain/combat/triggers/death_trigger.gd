extends RevealTrigger
class_name DeathTrigger


func _bind() -> void:
	# DeathTrigger does not respond to user input
	pass


func on_death(context: Dictionary = {}) -> bool:
	if unit == null:
		return false
	if unit.is_revealed():
		return false
	var death_context: Dictionary = context.duplicate(true)
	death_context["reveal_to"] = true
	unit.set_reveal_state(death_context)
	return true
