class_name RewardCardOfferService
extends RefCounted


func build_offer_from_repo(
	repo: CardDataRepo,
	offer_count: int = 3,
	unique_within_offer: bool = true,
	exclude_keys: Array[String] = [],
	rng: RandomNumberGenerator = null
) -> Array[String]:
	if repo == null:
		return []
	var pool_keys: Array[String] = []
	var exclude_set: Dictionary = {}
	for key in exclude_keys:
		exclude_set[str(key)] = true
	for key_variant in repo.get_all().keys():
		var key := str(key_variant)
		if key == "":
			continue
		if exclude_set.has(key):
			continue
		pool_keys.append(key)
	return build_offer_keys(pool_keys, offer_count, unique_within_offer, rng)


func build_offer_keys(
	pool_keys: Array[String],
	offer_count: int = 3,
	unique_within_offer: bool = true,
	rng: RandomNumberGenerator = null
) -> Array[String]:
	if offer_count <= 0:
		return []
	var keys: Array[String] = []
	for key in pool_keys:
		var normalized := str(key)
		if normalized == "":
			continue
		keys.append(normalized)
	if unique_within_offer:
		keys = _unique_keys(keys)
	if keys.is_empty():
		return []
	var local_rng := rng
	if local_rng == null:
		local_rng = RandomNumberGenerator.new()
		local_rng.randomize()
	_shuffle_keys(keys, local_rng)
	var result: Array[String] = []
	var count: int = mini(offer_count, keys.size())
	for i in range(count):
		result.append(keys[i])
	return result


func _unique_keys(keys: Array[String]) -> Array[String]:
	var seen: Dictionary = {}
	var unique: Array[String] = []
	for key in keys:
		if seen.has(key):
			continue
		seen[key] = true
		unique.append(key)
	return unique


func _shuffle_keys(keys: Array[String], rng: RandomNumberGenerator) -> void:
	for i in range(keys.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var temp := keys[i]
		keys[i] = keys[j]
		keys[j] = temp
