class_name WeaponCatalog
extends RefCounted
## Catálogo oficial de armas, raridades e consumíveis do Neo Royale (Battle Royale).

const RARITIES: Dictionary = {
	"comum": {
		"id": "comum",
		"name": "Comum",
		"hex": "#CBD5E1",
		"color": Color("#CBD5E1"),
		"mult": 1.00,
		"tier": 0,
		"weight": 44,
	},
	"raro": {
		"id": "raro",
		"name": "Raro",
		"hex": "#38BDF8",
		"color": Color("#38BDF8"),
		"mult": 1.12,
		"tier": 1,
		"weight": 30,
	},
	"epico": {
		"id": "epico",
		"name": "Épico",
		"hex": "#A855F7",
		"color": Color("#A855F7"),
		"mult": 1.24,
		"tier": 2,
		"weight": 18,
	},
	"lendario": {
		"id": "lendario",
		"name": "Lendário",
		"hex": "#FBBF24",
		"color": Color("#FBBF24"),
		"mult": 1.38,
		"tier": 3,
		"weight": 8,
	},
}

const RARITY_ORDER: Array[String] = ["comum", "raro", "epico", "lendario"]

const WEAPONS: Dictionary = {
	"ar_neo": {
		"id": "ar_neo",
		"name": "AR-24 Neo",
		"category": "Rifle de Assalto",
		"auto": true,
		"fire_rate": 0.11,
		"mag": 30,
		"reserve": 120,
		"reload": 1.8,
		"base_dmg": 24.0,
		"pellets": 1,
		"spread": 0.012,
		"headshot_mult": 1.65,
		"ads_fov": 54.0,
		"range": 140.0,
		"model": "res://assets/weapons/ar_neo.glb",
		"sfx": "gun_ar",
		"tracer_color": Color("#38BDF8"),
	},
	"smg_viper": {
		"id": "smg_viper",
		"name": "Viper-9",
		"category": "SMG",
		"auto": true,
		"fire_rate": 0.075,
		"mag": 32,
		"reserve": 160,
		"reload": 1.45,
		"base_dmg": 17.0,
		"pellets": 1,
		"spread": 0.022,
		"headshot_mult": 1.50,
		"ads_fov": 58.0,
		"range": 75.0,
		"model": "res://assets/weapons/smg_viper.glb",
		"sfx": "gun_smg",
		"tracer_color": Color("#46F4EA"),
	},
	"shotgun_titan": {
		"id": "shotgun_titan",
		"name": "Titan-12",
		"category": "Escopeta",
		"auto": false,
		"fire_rate": 0.78,
		"mag": 8,
		"reserve": 32,
		"reload": 2.2,
		"base_dmg": 16.0,
		"pellets": 6,
		"spread": 0.052,
		"headshot_mult": 1.50,
		"ads_fov": 60.0,
		"range": 38.0,
		"model": "res://assets/weapons/shotgun_titan.glb",
		"sfx": "gun_shotgun",
		"tracer_color": Color("#FBBF24"),
	},
	"sniper_nova": {
		"id": "sniper_nova",
		"name": "Nova-X",
		"category": "Sniper",
		"auto": false,
		"fire_rate": 1.15,
		"mag": 5,
		"reserve": 20,
		"reload": 2.4,
		"base_dmg": 78.0,
		"pellets": 1,
		"spread": 0.002,
		"headshot_mult": 2.0,
		"ads_fov": 35.0,
		"range": 260.0,
		"model": "res://assets/weapons/sniper_nova.glb",
		"sfx": "gun_sniper",
		"tracer_color": Color("#F472B6"),
	},
	"pistol_pulse": {
		"id": "pistol_pulse",
		"name": "Pulse-P1",
		"category": "Pistola",
		"auto": false,
		"fire_rate": 0.24,
		"mag": 15,
		"reserve": 75,
		"reload": 1.2,
		"base_dmg": 20.0,
		"pellets": 1,
		"spread": 0.015,
		"headshot_mult": 1.60,
		"ads_fov": 58.0,
		"range": 65.0,
		"model": "res://assets/weapons/pistol_pulse.glb",
		"sfx": "gun_pistol",
		"tracer_color": Color("#A7F3D0"),
	},
}

const WEAPON_IDS: Array[String] = [
	"ar_neo",
	"smg_viper",
	"shotgun_titan",
	"sniper_nova",
	"pistol_pulse",
]

const CONSUMABLES: Dictionary = {
	"medkit": {
		"id": "medkit",
		"name": "Kit Médico",
		"hp_gain": 60,
		"shield_gain": 0,
		"hex": "#10B981",
		"color": Color("#10B981"),
		"max_stack": 3,
	},
	"mini_shield": {
		"id": "mini_shield",
		"name": "Mini Escudo",
		"hp_gain": 0,
		"shield_gain": 25,
		"hex": "#38BDF8",
		"color": Color("#38BDF8"),
		"max_stack": 4,
	},
	"shield_vest": {
		"id": "shield_vest",
		"name": "Colete Tático",
		"hp_gain": 0,
		"shield_gain": 50,
		"hex": "#06B6D4",
		"color": Color("#06B6D4"),
		"max_stack": 2,
	},
}

const CONSUMABLE_IDS: Array[String] = ["medkit", "mini_shield", "shield_vest"]


static func get_weapon(weapon_id: String) -> Dictionary:
	if WEAPONS.has(weapon_id):
		return (WEAPONS[weapon_id] as Dictionary).duplicate(true)
	return (WEAPONS["ar_neo"] as Dictionary).duplicate(true)


static func get_rarity(rarity_id: String) -> Dictionary:
	if RARITIES.has(rarity_id):
		return (RARITIES[rarity_id] as Dictionary).duplicate(true)
	return (RARITIES["comum"] as Dictionary).duplicate(true)


static func get_consumable(consumable_id: String) -> Dictionary:
	if CONSUMABLES.has(consumable_id):
		return (CONSUMABLES[consumable_id] as Dictionary).duplicate(true)
	return (CONSUMABLES["medkit"] as Dictionary).duplicate(true)


static func create_weapon_instance(weapon_id: String, rarity_id: String = "comum") -> Dictionary:
	var w := get_weapon(weapon_id)
	var r := get_rarity(rarity_id)
	var mult: float = float(r.get("mult", 1.0))
	var dmg: float = round(float(w.get("base_dmg", 20.0)) * mult)
	var mag_sz: int = int(w.get("mag", 30))
	return {
		"kind": "weapon",
		"id": str(w["id"]),
		"name": str(w["name"]),
		"category": str(w["category"]),
		"rarity": str(r["id"]),
		"rarity_name": str(r["name"]),
		"rarity_hex": str(r["hex"]),
		"rarity_color": r["color"],
		"rarity_tier": int(r["tier"]),
		"auto": bool(w["auto"]),
		"fire_rate": float(w["fire_rate"]),
		"mag": mag_sz,
		"ammo": mag_sz,
		"reserve": int(w["reserve"]),
		"reload": float(w["reload"]),
		"damage": dmg,
		"pellets": int(w["pellets"]),
		"spread": float(w["spread"]),
		"headshot_mult": float(w["headshot_mult"]),
		"ads_fov": float(w["ads_fov"]),
		"range": float(w["range"]),
		"model": str(w["model"]),
		"sfx": str(w["sfx"]),
		"tracer_color": w["tracer_color"],
	}


static func create_consumable_instance(consumable_id: String, count: int = 1) -> Dictionary:
	var c := get_consumable(consumable_id)
	var max_s: int = int(c.get("max_stack", 3))
	return {
		"kind": "consumable",
		"id": str(c["id"]),
		"name": str(c["name"]),
		"hp_gain": int(c["hp_gain"]),
		"shield_gain": int(c["shield_gain"]),
		"hex": str(c["hex"]),
		"color": c["color"],
		"count": clampi(count, 1, max_s),
		"max_stack": max_s,
	}


static func roll_random_rarity(rng: RandomNumberGenerator, min_tier: int = 0) -> String:
	var total_w := 0
	var pool: Array[Dictionary] = []
	for rid in RARITY_ORDER:
		var r: Dictionary = RARITIES[rid]
		if int(r["tier"]) >= min_tier:
			pool.append(r)
			total_w += int(r["weight"])
	if pool.is_empty():
		return "epico"
	var roll := rng.randi_range(1, maxi(1, total_w))
	var acc := 0
	for r in pool:
		acc += int(r["weight"])
		if roll <= acc:
			return str(r["id"])
	return str(pool[0]["id"])


static func roll_random_weapon_id(rng: RandomNumberGenerator) -> String:
	var weights: Array[int] = [30, 26, 18, 12, 14]
	var roll := rng.randi_range(1, 100)
	var acc := 0
	for i in range(WEAPON_IDS.size()):
		acc += weights[i]
		if roll <= acc:
			return WEAPON_IDS[i]
	return "ar_neo"


static func roll_random_consumable_id(rng: RandomNumberGenerator) -> String:
	var r := rng.randf()
	if r < 0.38:
		return "medkit"
	elif r < 0.74:
		return "mini_shield"
	return "shield_vest"
