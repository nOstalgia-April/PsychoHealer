extends Node
class_name RevealTriggerRegistry

const _TRIGGERS: Dictionary = {
	"input": preload("res://domain/combat/triggers/reveal_trigger.gd"),
	"on_place": preload("res://domain/combat/triggers/on_place_trigger.gd"),
	"on_place_effect": preload("res://domain/combat/triggers/on_place_effect_trigger.gd"),
	"none": preload("res://domain/combat/triggers/null_reveal_trigger.gd"),
	"death": preload("res://domain/combat/triggers/death_trigger.gd"),
	"turn_start": preload("res://domain/combat/triggers/turn_start_trigger.gd"),
	"parity_change": preload("res://domain/combat/triggers/parity_change_trigger.gd"),
	"on_any_zero": preload("res://domain/combat/triggers/on_any_zero_trigger.gd")
}


static func create(trigger_id: String) -> RevealTrigger:
	var resolved_id: String = trigger_id
	if resolved_id == "":
		resolved_id = "none"
	var script: Script = _TRIGGERS.get(resolved_id, null)
	if script == null:
		script = _TRIGGERS.get("none")
	return script.new()
