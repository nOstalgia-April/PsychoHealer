extends CombatEffect
class_name RotateEffect


func apply(context: Dictionary) -> void:
	super.apply(context)
	if unit == null:
		return
	unit.rotate_numbers(true)
	unit._rotate_adjacent_units(false)
