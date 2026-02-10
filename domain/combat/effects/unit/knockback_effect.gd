class_name KnockbackEffect
extends CombatEffect


func _init() -> void:
	persistent = true


func apply(context: Dictionary) -> void:
	super.apply(context)
	if unit == null:
		return
	BattleEventBus.damage_applied.connect(_on_damage_applied)
	unit.tree_exiting.connect(_on_unit_exiting)


func cleanup() -> void:
	if BattleEventBus.damage_applied.is_connected(_on_damage_applied):
		BattleEventBus.damage_applied.disconnect(_on_damage_applied)
	if unit != null and unit.tree_exiting.is_connected(_on_unit_exiting):
		unit.tree_exiting.disconnect(_on_unit_exiting)
	super.cleanup()


func _on_unit_exiting() -> void:
	cleanup()


# gdlint:disable=max-returns
func _on_damage_applied(
	attacker: Node, target: Node, dir: int, _value: int, _context: Dictionary
) -> void:
	if unit == null:
		return
	if _context.get("knockback_domino", false):
		return
	if _value <= 0:
		return
	if _context.get("damage_role", "primary") != "primary":
		return
	if attacker != unit and target != unit:
		return
	var attack_initiator: Node = _context.get("attack_initiator", null)
	var is_caused_by_unit: bool = attacker == unit and attack_initiator == unit
	var is_received_from_other: bool = (
		target == unit and attack_initiator != null and attack_initiator != unit
	)
	if !is_caused_by_unit and !is_received_from_other:
		return
	var pushed: UnitCard = target as UnitCard
	if pushed == null:
		return
	var knock_ctx: Dictionary = {"accepted": false}
	BattleEventBus.emit_signal("unit_knockback_requested", pushed, dir, knock_ctx)
# gdlint:enable=max-returns
