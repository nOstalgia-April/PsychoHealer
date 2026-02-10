extends CombatEffect
class_name HealSelfEffect


func apply(context: Dictionary) -> void:
	super.apply(context)
	if unit == null:
		return
	unit.heal_full()
