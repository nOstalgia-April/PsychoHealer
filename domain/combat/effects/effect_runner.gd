extends Node
class_name EffectRunner


static func apply(effect_script: Script, context: Dictionary) -> void:
	if effect_script == null:
		return
	var effect_instance: Variant = effect_script.new()
	var effect: CombatEffect = effect_instance as CombatEffect
	if effect == null:
		return
	await effect.apply(context)
	if effect.persistent:
		var source_unit: UnitCard = context.get("source_unit", null) as UnitCard
		if source_unit != null and is_instance_valid(source_unit):
			var effect_key := _get_effect_key(effect_script)
			source_unit._register_effect(effect_key, effect)


static func _get_effect_key(effect_script: Script) -> String:
	if effect_script == null:
		return ""
	var path: String = ""
	if "resource_path" in effect_script:
		path = str(effect_script.resource_path)
	if path == "":
		path = str(effect_script)
	return path
