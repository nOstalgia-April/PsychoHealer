extends CombatEffect
class_name HealAdjacentEffect


func apply(context: Dictionary) -> void:
	super.apply(context)
	if unit == null:
		return
	unit.heal_adjacent_units()
