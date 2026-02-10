extends CombatEffect
class_name TransformEffect

const EffectRunnerScript = preload("res://domain/combat/effects/effect_runner.gd")


func apply(context: Dictionary) -> void:
	super.apply(context)
	if unit == null or unit.death_transform == null:
		return

	var new_data: EnemyData = unit.death_transform
	# Apply new data (true = is_enemy)
	unit.apply_enemy_data(new_data, unit.is_enemy)

	# If the new form has an effect (e.g. entrance effect or immediate trigger), apply it.
	var next_effect: Script = unit.reveal_effect_script
	if next_effect != null:
		var follow_context: Dictionary = context.duplicate(true)
		follow_context["source_unit"] = unit
		await EffectRunnerScript.apply(next_effect, follow_context)
