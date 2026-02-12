class_name EnemyTypeEnum
extends RefCounted

enum Type {
	SMALL_MONSTER,
	ROCK,
	GEAR,
	SPEAR,
	SPIDER,
	SPIDER_EGG_SMALL,
	OCTOPUS,
	OFFICE_WORKER,
	OFFICE_WORKER_PHASE2,
	SELF,
	SELF_2,
	SELF_3,
	GEAR_REVEALED,
}

const TYPE_TO_KEY := {
	Type.SMALL_MONSTER: "小怪",
	Type.ROCK: "石头",
	Type.GEAR: "齿轮",
	Type.SPEAR: "长矛",
	Type.SPIDER: "蜘蛛",
	Type.SPIDER_EGG_SMALL: "蜘蛛卵_小怪",
	Type.OCTOPUS: "章鱼",
	Type.OFFICE_WORKER: "社畜",
	Type.OFFICE_WORKER_PHASE2: "社畜二阶段",
	Type.SELF: "Self",
	Type.SELF_2: "Self_2",
	Type.SELF_3: "Self_3",
	Type.GEAR_REVEALED: "Gear_Revealed",
}

const KEY_TO_TYPE := {
	"小怪": Type.SMALL_MONSTER,
	"石头": Type.ROCK,
	"齿轮": Type.GEAR,
	"长矛": Type.SPEAR,
	"蜘蛛": Type.SPIDER,
	"蜘蛛卵_小怪": Type.SPIDER_EGG_SMALL,
	"章鱼": Type.OCTOPUS,
	"社畜": Type.OFFICE_WORKER,
	"社畜二阶段": Type.OFFICE_WORKER_PHASE2,
	"Self": Type.SELF,
	"Self_2": Type.SELF_2,
	"Self_3": Type.SELF_3,
	"Gear_Revealed": Type.GEAR_REVEALED,
}


static func is_valid(type_id: int) -> bool:
	return TYPE_TO_KEY.has(type_id)


static func to_key(type_id: int) -> String:
	return str(TYPE_TO_KEY.get(type_id, ""))


static func from_key(key: String) -> int:
	var normalized := str(key).strip_edges()
	return int(KEY_TO_TYPE.get(normalized, -1))
