extends RefCounted
class_name CombatEffect

var persistent: bool = false
var unit: UnitCard = null


func apply(context: Dictionary) -> void:
	var candidate: Variant = context.get("source_unit", null)
	if candidate is UnitCard:
		unit = candidate


func cleanup() -> void:
	unit = null
