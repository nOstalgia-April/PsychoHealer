extends CombatEffect
class_name ChargeEffect

const AdjacentAttackResolverScript = preload(
	"res://domain/combat/resolvers/adjacent_attack_resolver.gd"
)


func apply(context: Dictionary) -> void:
	super.apply(context)
	if unit == null:
		return
	unit.attacks_left = 0
	var resolver: AdjacentAttackResolver = AdjacentAttackResolverScript.new()
	resolver.advantage = true
	await resolver.resolve(unit)
	await unit.get_tree().process_frame
