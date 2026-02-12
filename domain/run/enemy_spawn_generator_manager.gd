class_name EnemySpawnGeneratorManager
extends RefCounted

const DefaultSpawnGeneratorScript = preload(
	"res://domain/run/spawn_generators/default_spawn_generator.gd"
)
const SmallMonsterSpawnGeneratorScript = preload(
	"res://domain/run/spawn_generators/small_monster_spawn_generator.gd"
)
const RockSpawnGeneratorScript = preload(
	"res://domain/run/spawn_generators/rock_spawn_generator.gd"
)
const ChestSpawnGeneratorScript = preload(
	"res://domain/run/spawn_generators/chest_spawn_generator.gd"
)
const DEFAULT_KEY := "__default__"

var _generators: Dictionary = {}


func _init() -> void:
	register_generator(DEFAULT_KEY, DefaultSpawnGeneratorScript.new())
	register_generator("小怪", SmallMonsterSpawnGeneratorScript.new())
	register_generator("石头", RockSpawnGeneratorScript.new())
	register_generator("宝箱_Upgrade", ChestSpawnGeneratorScript.new())
	register_generator("宝箱_Grow", ChestSpawnGeneratorScript.new())
	register_generator("宝箱_Extent", ChestSpawnGeneratorScript.new())


func register_generator(generator_key: String, generator: RefCounted) -> void:
	var key: String = str(generator_key).strip_edges()
	if key == "" or generator == null:
		return
	_generators[key] = generator


func generate_stats(
	spawn_kind: int, enemy_key: String, generator_key: String, rng: RandomNumberGenerator
) -> Dictionary:
	var key: String = str(generator_key).strip_edges()
	if key == "":
		key = str(enemy_key).strip_edges()
	var generator: RefCounted = _generators.get(key, null) as RefCounted
	if generator == null:
		generator = _generators.get(DEFAULT_KEY, null) as RefCounted
	if generator == null or !generator.has_method("generate"):
		return {}
	var raw: Variant = generator.call("generate", spawn_kind, enemy_key, rng)
	if raw is Dictionary:
		return raw as Dictionary
	return {}
