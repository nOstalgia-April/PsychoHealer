extends CombatEffect
class_name ChangeRevealedArtEffect


func apply(context: Dictionary) -> void:
	super.apply(context)
	if unit == null or unit.death_transform == null:
		return

	unit.art.texture = unit._card_art_revealed
