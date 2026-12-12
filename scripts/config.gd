class_name ChoconesConfig
extends RefCounted

## Central configuration: open world, weapons, numeric abilities [1..5], health/healing,
## destructible/regenerating props, weather presets, and 3D vehicle layouts.

enum GameState { MENU, PLAYING, PAUSED, TRANSITION, OVER }
enum CameraMode { CHASE, HOOD, ARENA }
enum WeatherType { SUNNY, RAIN, STORM, SUNSET }

const ARENA_SIZE: float = 48.0
const ARENA_HALF: float = 24.0
const WORLD_HALF: float = 205.0
const TERRAIN_SIZE: int = 512
const COLLISION_LAYER_WORLD: int = 1 << 0
const COLLISION_LAYER_ENVIRONMENT: int = 1 << 1
const COLLISION_LAYER_PROJECTILE: int = 1 << 2
const COLLISION_MASK_VEHICLE: int = COLLISION_LAYER_WORLD | COLLISION_LAYER_ENVIRONMENT
const COLLISION_MASK_PROJECTILE: int = COLLISION_LAYER_PROJECTILE
const COLLISION_MASK_QUERY: int = COLLISION_LAYER_WORLD | COLLISION_LAYER_ENVIRONMENT | COLLISION_LAYER_PROJECTILE

const VEHICLE_LENGTH: float = 4.3
const VEHICLE_WIDTH: float = 2.0
const VEHICLE_HEIGHT: float = 1.4
const COMBAT_COLLISION_SCALE: float = 1.5
const ABILITY_MAX_RANGE: float = 20.0
const PROJECTILE_MAX_RANGE: float = WORLD_HALF * 2.0 * 1.41421356237

# Health & Damage
const PLAYER_MAX_HEALTH: float = 200.0
const ENEMY_BASE_HEALTH: float = 160.0
const STALL_THRESHOLD: float = 0.30
const AI_STALL_RESTART: float = 1.4
const RESIDUAL_FACTOR: float = 0.6
const DAMAGE_RADIUS: float = 2.0
const LOCAL_DAMAGE_FACTOR: float = 3.2
const HIT_COOLDOWN: float = 0.25
const DESTRUCTIBLE_HIT_COOLDOWN: float = 0.15
const DAMAGE_THRESHOLD: float = 6.0

const BOOST_RECHARGE: float = 12.0
const BOOST_DRAIN: float = 36.0
const ENERGY_RECHARGE: float = 8.0

# Firearms use the primary trigger; Ram and Flames remain primary ability variants.
const WEAPONS: Array[Dictionary] = [
	{
		"id": 0, "name": "Cañón de Plasma", "short": "PLASMA",
		"max_ammo": 12, "reload": 1.8, "cooldown": 0.35, "cost": 0.0,
		"damage": 9.0, "speed": 48.0, "range": PROJECTILE_MAX_RANGE, "range_life": 0.94,
		"pellets": 1, "spread": 0.0, "wall_mult": 1.5, "recoil": 0.5,
		"explosive": true, "explosion_radius": 2.8, "explosion_damage_scale": 0.35,
		"surface_radius": 2.2, "surface_depth": 0.14, "surface_rim": 0.05,
		"color": Color("#38bdf8"), "reticle": "plasma"
	},
	{
		"id": 1, "name": "Gatling", "short": "GATLING",
		"max_ammo": 45, "reload": 2.4, "cooldown": 0.12, "cost": 0.0,
		"damage": 3.0, "speed": 58.0, "range": PROJECTILE_MAX_RANGE, "range_life": 0.48,
		"pellets": 1, "spread": 0.0, "spread_growth": 0.0, "overheat_seconds": 4.0, "overheat_lockout": 1.6,
		"surface_radius": 1.4, "surface_depth": 0.08, "surface_rim": 0.02,
		"color": Color("#facc15"), "reticle": "gatling"
	},
	{
		"id": 2, "name": "Escopeta de Dispersión", "short": "ESCOPETA",
		"max_ammo": 6, "reload": 2.2, "cooldown": 1.1, "cost": 0.0,
		"damage": 5.0, "speed": 40.0, "range": PROJECTILE_MAX_RANGE, "range_life": 0.35,
		"pellets": 8, "spread": 0.218, "knockback": 12.0,
		"surface_radius": 1.5, "surface_depth": 0.09, "surface_rim": 0.02,
		"color": Color("#fb923c"), "reticle": "shotgun"
	},
	{
		"id": 3, "name": "Railgun", "short": "RAILGUN",
		"max_ammo": 4, "reload": 2.6, "cooldown": 1.6, "cost": 0.0,
		"damage": 38.0, "speed": 120.0, "range": PROJECTILE_MAX_RANGE, "range_life": 0.75,
		"pellets": 1, "spread": 0.0, "pierce_walls": 1, "charge": 0.4,
		"surface_radius": 2.8, "surface_depth": 0.34, "surface_rim": 0.08,
		"color": Color("#f43f5e"), "reticle": "railgun"
	},
	{
		"id": 4, "name": "Cohete de Impacto", "short": "COHETE",
		"max_ammo": 5, "reload": 2.8, "cooldown": 1.0, "cost": 0.0,
		"damage": 24.0, "speed": 34.0, "range": PROJECTILE_MAX_RANGE, "range_life": 1.65,
		"pellets": 1, "spread": 0.0, "knockback": 18.0,
		"explosive": true, "explosion_radius": 5.2, "explosion_damage_scale": 0.8,
		"surface_radius": 6.5, "surface_depth": 0.8, "surface_rim": 0.22,
		"color": Color("#fb4f1f"), "reticle": "rocket"
	},
]

# Ability [2]: Force-Field Shield
const SHIELD_COOLDOWN: float = 8.0
const SHIELD_DURATION: float = 6.0
const SHIELD_COST: float = 22.0
const SHIELD_HP: float = 40.0

# Ability [3]: Earth Element Wall
const EARTH_WALL_COOLDOWN: float = 9.0
const EARTH_WALL_DURATION: float = 8.0
const EARTH_WALL_COST: float = 20.0
const EARTH_WALL_HP: float = 60.0
const MAX_WALLS_PER_OWNER: int = 4

# Ability [4]: Arcane Magic Orb
const ARCANE_COOLDOWN: float = 7.0
const ARCANE_COST: float = 28.0
const ARCANE_DAMAGE: float = 55.0
const ARCANE_RADIUS: float = 7.0
const ARCANE_SPEED: float = 28.0
const ARCANE_TRAIL_SPACING: float = 7.0
const ARCANE_TRAIL_RADIUS: float = 4.4
const ARCANE_TRAIL_DEPTH: float = 0.65
const ARCANE_TRAIL_RIM: float = 0.12
const ELEMENTAL_ORB_SPEED: float = 34.0
const ELEMENTAL_ORB_DAMAGE: float = 19.0
const ELEMENTAL_ORB_RADIUS: float = 4.0
const ELEMENTAL_ORB_LIFETIME: float = 2.2
const SEISMIC_WAVE_RADIUS: float = 9.0
const SEISMIC_WAVE_DAMAGE: float = 16.0
const SEISMIC_WAVE_PUSH: float = 15.0
const HOLOGRAM_LIFETIME: float = 5.0
const HOLOGRAM_RADIUS: float = 8.0
const GRAVITY_TRAP_LIFETIME: float = 4.5
const GRAVITY_TRAP_RADIUS: float = 8.0
const GHOST_BOOST_DURATION: float = 0.65
const GHOST_BOOST_SPEED: float = 17.0
const FLAMES_DURATION: float = 3.0
const FLAMES_DAMAGE_RADIUS: float = 6.0
const FLAMES_DAMAGE_PER_SECOND: float = 14.0

# Ability [5]: Active Healing Channel
const HEAL_DURATION: float = 3.0
const HEAL_COOLDOWN: float = 12.0
const HEAL_AMOUNT: float = 30.0

# Map Destructibles & Regeneration
const TREE_HP: float = 80.0
const ROCK_HP: float = 130.0
const BUSH_HP: float = 45.0
const LAMP_HP: float = 55.0
const PROP_REGEN_TIME: float = 20.0
const TERRAIN_REGEN_TIME: float = 18.0
const MINE_ARM_DELAY: float = 0.65
const MINE_LIFETIME: float = 24.0
const MINE_TRIGGER_RADIUS: float = 3.2
const MINE_DAMAGE: float = 34.0
const MINE_BLAST_RADIUS: float = 5.0

# Skill progression: kills grant XP; each level strengthens abilities and
# shortens their cooldowns (capped so it stays balanced).
const XP_PER_KILL: int = 45
const XP_PER_LEVEL: int = 120
const MAX_SKILL_LEVEL: int = 10
const ABILITY_POWER_PER_LEVEL: float = 0.12
const COOLDOWN_REDUCTION_PER_LEVEL: float = 0.055
const SKILL_HEAL_ON_LEVEL: float = 0.18

const WEATHER_NAMES: Array[String] = ["SOLEADO", "LLUVIA", "TORMENTA", "ATARDECER"]
const WEATHER_CYCLE_TIME: float = 48.0

const CAR_MODELS: Array[Dictionary] = [
	{"id": 0, "name": "Deportivo GT", "path": "res://assets/models/cars1.glb"},
	{"id": 1, "name": "Walker Mech", "path": "res://assets/models/cars2.glb"},
	{"id": 2, "name": "Oruga 4x4", "path": "res://assets/models/cars3.glb"},
	{"id": 3, "name": "Camión Blindado", "path": "res://assets/models/cars4.glb"},
	{"id": 4, "name": "Tanque Mini", "path": "res://assets/models/cars5.glb"},
	{"id": 5, "name": "Ambulance", "path": "res://assets/models/kenney/ambulance.glb"},
	{"id": 6, "name": "Delivery", "path": "res://assets/models/kenney/delivery.glb"},
	{"id": 7, "name": "Delivery Flat", "path": "res://assets/models/kenney/delivery-flat.glb"},
	{"id": 8, "name": "Firetruck", "path": "res://assets/models/kenney/firetruck.glb"},
	{"id": 9, "name": "Garbage Truck", "path": "res://assets/models/kenney/garbage-truck.glb"},
	{"id": 10, "name": "Hatchback Sports", "path": "res://assets/models/kenney/hatchback-sports.glb"},
	{"id": 11, "name": "Kart Oobi", "path": "res://assets/models/kenney/kart-oobi.glb"},
	{"id": 12, "name": "Kart Oodi", "path": "res://assets/models/kenney/kart-oodi.glb"},
	{"id": 13, "name": "Kart Ooli", "path": "res://assets/models/kenney/kart-ooli.glb"},
	{"id": 14, "name": "Kart Oozi", "path": "res://assets/models/kenney/kart-oozi.glb"},
	{"id": 15, "name": "Police", "path": "res://assets/models/kenney/police.glb"},
	{"id": 16, "name": "Race", "path": "res://assets/models/kenney/race.glb"},
	{"id": 17, "name": "Race Future", "path": "res://assets/models/kenney/race-future.glb"},
	{"id": 18, "name": "Sedan", "path": "res://assets/models/kenney/sedan.glb"},
	{"id": 19, "name": "Sedan Sports", "path": "res://assets/models/kenney/sedan-sports.glb"},
	{"id": 20, "name": "SUV", "path": "res://assets/models/kenney/suv.glb"},
	{"id": 21, "name": "SUV Luxury", "path": "res://assets/models/kenney/suv-luxury.glb"},
	{"id": 22, "name": "Taxi", "path": "res://assets/models/kenney/taxi.glb"},
	{"id": 23, "name": "Tractor", "path": "res://assets/models/kenney/tractor.glb"},
	{"id": 24, "name": "Tractor Police", "path": "res://assets/models/kenney/tractor-police.glb"},
	{"id": 25, "name": "Tractor Shovel", "path": "res://assets/models/kenney/tractor-shovel.glb"},
	{"id": 26, "name": "Truck", "path": "res://assets/models/kenney/truck.glb"},
	{"id": 27, "name": "Truck Flat", "path": "res://assets/models/kenney/truck-flat.glb"},
	{"id": 28, "name": "Van", "path": "res://assets/models/kenney/van.glb"},
]

const MODEL_LAYOUTS: Array[Dictionary] = [
	{"wx": 0.96, "wfz": -1.32, "wrz": 1.32, "wy": 0.34, "wr": 0.34, "hl": Vector3(0.68, 0.56, -2.08), "tl": Vector3(0.68, 0.62, 2.08), "roof_y": 1.24, "hood_y": 0.80},
	{"wx": 0.82, "wfz": -0.62, "wrz": 0.62, "wy": 0.32, "wr": 0.32, "hl": Vector3(0.55, 1.55, -0.92), "tl": Vector3(0.55, 1.55, 0.88), "roof_y": 2.48, "hood_y": 1.45},
	{"wx": 1.12, "wfz": -1.28, "wrz": 1.28, "wy": 0.42, "wr": 0.42, "hl": Vector3(0.76, 0.95, -2.06), "tl": Vector3(0.76, 0.98, 2.04), "roof_y": 1.76, "hood_y": 1.15},
	{"wx": 0.88, "wfz": -1.35, "wrz": 1.25, "wy": 0.40, "wr": 0.40, "hl": Vector3(0.65, 0.78, -2.08), "tl": Vector3(0.68, 0.85, 2.10), "roof_y": 2.68, "hood_y": 1.35},
	{"wx": 0.82, "wfz": -0.82, "wrz": 0.82, "wy": 0.38, "wr": 0.38, "hl": Vector3(0.52, 1.05, -1.32), "tl": Vector3(0.56, 1.05, 1.30), "roof_y": 2.60, "hood_y": 1.25}
]

static func get_model_layout(idx: int) -> Dictionary:
	if idx >= 0 and idx < MODEL_LAYOUTS.size():
		return MODEL_LAYOUTS[idx]
	var is_kart: bool = idx >= 11 and idx <= 14
	if is_kart:
		return {
			"wx": 0.78, "wfz": -0.78, "wrz": 0.78, "wy": 0.30, "wr": 0.30,
			"hl": Vector3(0.45, 0.45, -1.15), "tl": Vector3(0.45, 0.48, 1.15),
			"roof_y": 1.35, "hood_y": 0.70, "kenney": true, "scale": 1.65
		}
	return {
		"wx": 0.92, "wfz": -1.25, "wrz": 1.25, "wy": 0.38, "wr": 0.38,
		"hl": Vector3(0.58, 0.65, -1.95), "tl": Vector3(0.58, 0.68, 1.95),
		"roof_y": 1.75, "hood_y": 1.05, "kenney": true, "scale": 1.35
	}
const DIFFICULTIES: Dictionary = {
	"normal": {"label": "Normal", "toughness": 1.0, "speed": 1.0},
	"hard": {"label": "Difícil", "toughness": 1.35, "speed": 1.12},
}

const ENEMY_PRESETS: Array[Dictionary] = [
	{"id": "cobalt", "color": Color("#1E88E5"), "mass": 980.0, "max_speed": 19.5, "toughness": 1.10},
	{"id": "verde", "color": Color("#43A047"), "mass": 1040.0, "max_speed": 19.5, "toughness": 1.12},
	{"id": "naranja", "color": Color("#FB8C00"), "mass": 920.0, "max_speed": 20.0, "toughness": 1.08},
	{"id": "purpura", "color": Color("#8E24AA"), "mass": 1100.0, "max_speed": 19.0, "toughness": 1.18},
	{"id": "cian", "color": Color("#00BCD4"), "mass": 950.0, "max_speed": 20.2, "toughness": 1.06},
]

# Selectable drivers. Their bonuses are applied on top of the chosen car.
const CHARACTERS: Array[Dictionary] = [
	{"id": 0, "name": "Rayo", "color": Color("#38bdf8"), "health": 1.00, "speed": 1.00, "power": 1.00, "energy": 1.00, "desc": "Equilibrado"},
	{"id": 1, "name": "Bruta", "color": Color("#f43f5e"), "health": 1.25, "speed": 0.92, "power": 1.10, "energy": 0.95, "desc": "Más blindaje y poder"},
	{"id": 2, "name": "Zorro", "color": Color("#fbbf24"), "health": 0.85, "speed": 1.18, "power": 0.95, "energy": 1.20, "desc": "Rápida y recarga más"},
	{"id": 3, "name": "Sombra", "color": Color("#a78bfa"), "health": 0.95, "speed": 1.05, "power": 1.20, "energy": 0.90, "desc": "Habilidades potentes"},
]

# Modular ability catalogue. slot: 0 = primary, 1 = tactical, 2 = ultimate.
# kind is the dispatch key used by AbilitySystem. All values are balanceable here.
const ABILITIES: Array[Dictionary] = [
	# --- Primary (offensive) ---
	{"id": "plasma", "name": "Cañón Plasma", "slot": 0, "cat": "Armas", "kind": "plasma", "cd": 0.0, "cost": 0.0, "color": Color("#38bdf8"), "desc": "Dispara el arma seleccionada."},
	{"id": "ram", "name": "Ariete Hidráulico", "slot": 0, "cat": "Armas", "kind": "ram", "cd": 5.0, "cost": 12.0, "color": Color("#f97316"), "desc": "+40% velocidad 1.5s; próximo choque es crítico y lanza al rival."},
	{"id": "harpoon", "name": "Arpón de Cadena", "slot": 0, "cat": "Armas", "kind": "harpoon", "cd": 7.0, "cost": 16.0, "color": Color("#94a3b8"), "desc": "Atrae al rival al punto medio para forzar un choque frontal."},
	{"id": "flames", "name": "Lanzallamas Lateral", "slot": 0, "cat": "Armas", "kind": "flames", "cd": 6.0, "cost": 18.0, "color": Color("#fb923c"), "desc": "Fuego por los escapes durante 3s; daña a quien te flanquee."},
	{"id": "mine", "name": "Mina de Proximidad", "slot": 0, "cat": "Armas", "kind": "mine", "cd": 8.0, "cost": 14.0, "color": Color("#a3e635"), "desc": "Arma una mina tras el carro; detona al acercarse un rival."},
	{"id": "elemental_orb", "name": "Orbe Elemental", "slot": 0, "cat": "Armas", "kind": "elemental_orb", "cd": 6.0, "cost": 18.0, "color": Color("#38e8c6"), "desc": "Proyectil energético dirigido que estalla al impactar."},

	# --- Secondary (tactical / control) ---
	{"id": "magnet", "name": "Parachoques Magnético", "slot": 1, "cat": "Escudos", "kind": "magnet", "cd": 10.0, "cost": 20.0, "color": Color("#38bdf8"), "desc": "Aura que repele con fuerza a quien te toque (3s)."},
	{"id": "absorb", "name": "Cúpula de Absorción", "slot": 1, "cat": "Escudos", "kind": "absorb", "cd": 12.0, "cost": 22.0, "color": Color("#4cc9f0"), "desc": "Absorbe 2 impactos; al romperse aturde a los cercanos."},
	{"id": "thorns", "name": "Espinas de Chatarra", "slot": 1, "cat": "Escudos", "kind": "thorns", "cd": 12.0, "cost": 20.0, "color": Color("#e2e8f0"), "desc": "Devuelve el 100% del daño de impacto al atacante (4s)."},
	{"id": "mirror", "name": "Espejo Arcano", "slot": 1, "cat": "Escudos", "kind": "mirror", "cd": 14.0, "cost": 24.0, "color": Color("#c084fc"), "desc": "Refleja proyectiles mágicos a quien los disparó (4s)."},
	{"id": "wall", "name": "Muro de Contención", "slot": 1, "cat": "Invocaciones", "kind": "wall", "cd": 5.0, "cost": 20.0, "color": Color("#fbbf24"), "desc": "Levanta 6 segmentos destructibles detrás de ti."},
	{"id": "ramp", "name": "Rampa de Salto", "slot": 1, "cat": "Invocaciones", "kind": "ramp", "cd": 10.0, "cost": 16.0, "color": Color("#facc15"), "desc": "Salta sobre el rival o lanza al aire a quien te persiga."},
	{"id": "turret", "name": "Torreta Automática", "slot": 1, "cat": "Invocaciones", "kind": "turret", "cd": 15.0, "cost": 26.0, "color": Color("#22d3ee"), "desc": "Dron que ralentiza carros en su radio durante 10s."},
	{"id": "decoys", "name": "Drones Señuelo", "slot": 1, "cat": "Invocaciones", "kind": "decoys", "cd": 16.0, "cost": 24.0, "color": Color("#f0abfc"), "desc": "2 hologramas que confunden el apuntado y explotan en humo."},
	{"id": "holographic_bait", "name": "Cebo Holográfico", "slot": 1, "cat": "Control", "kind": "holographic_bait", "cd": 12.0, "cost": 18.0, "color": Color("#e879f9"), "desc": "Proyecta un señuelo que desorienta a los rivales cercanos."},
	{"id": "gravity_trap", "name": "Trampa Gravitatoria", "slot": 1, "cat": "Control", "kind": "gravity_trap", "cd": 14.0, "cost": 22.0, "color": Color("#818cf8"), "desc": "Campo breve que atrae y ralentiza vehículos enemigos."},

	# --- Ultimate (elemental avatar states, charge-based) ---
	{"id": "fire_comet", "name": "Cometa de Choque", "slot": 2, "cat": "Fuego", "kind": "fire_comet", "cd": 0.0, "cost": 0.0, "color": Color("#ef4444"), "desc": "+40% velocidad 8s; al chocar, explosión que empuja a todos."},
	{"id": "ice_wave", "name": "Ola de Marea", "slot": 2, "cat": "Agua/Hielo", "kind": "ice_wave", "cd": 0.0, "cost": 0.0, "color": Color("#60a5fa"), "desc": "Congela el suelo: los rivales derrapan, tú mantienes agarre."},
	{"id": "tectonic", "name": "Falla Tectónica", "slot": 2, "cat": "Tierra", "kind": "tectonic", "cd": 0.0, "cost": 0.0, "color": Color("#d97706"), "desc": "Pilares de roca que lanzan al aire y bloquean 8s."},
	{"id": "tornado", "name": "Tornado Central", "slot": 2, "cat": "Aire", "kind": "tornado", "cd": 0.0, "cost": 0.0, "color": Color("#a7f3d0"), "desc": "Remolino que succiona y lanza carros en random."},
	{"id": "blink", "name": "Teletransporte Corto", "slot": 2, "cat": "Magia", "kind": "blink", "cd": 0.0, "cost": 0.0, "color": Color("#a78bfa"), "desc": "Avanza 10m atravesando muros y coches."},
	{"id": "inverse_gravity", "name": "Gravedad Inversa", "slot": 2, "cat": "Magia", "kind": "inverse_gravity", "cd": 0.0, "cost": 0.0, "color": Color("#67e8f9"), "desc": "Los coches en la zona flotan 2s y pierden el control."},
	{"id": "shrink", "name": "Maleficio de Tamaño", "slot": 2, "cat": "Magia", "kind": "shrink", "cd": 0.0, "cost": 0.0, "color": Color("#f9a8d4"), "desc": "Reduce masa y tamaño del objetivo 6s: sale volando."},
	{"id": "swap", "name": "Intercambio Espacial", "slot": 2, "cat": "Magia", "kind": "swap", "cd": 0.0, "cost": 0.0, "color": Color("#818cf8"), "desc": "Intercambia posiciones con el coche que tengas en la mira."},
	{"id": "fire", "name": "Propulsión Ígnea", "slot": 2, "cat": "Fuego", "kind": "fire", "cd": 0.0, "cost": 0.0, "color": Color("#ef4444"), "desc": "Rastro de fuego: quema a los coches que lo cruzan (5s)."},
	{"id": "ice", "name": "Pista Congelada", "slot": 2, "cat": "Agua/Hielo", "kind": "ice", "cd": 0.0, "cost": 0.0, "color": Color("#7dd3fc"), "desc": "Congela el suelo cercano: rivales derrapan, tú mantienes agarre (6s)."},
	{"id": "armour", "name": "Armadura de Roca", "slot": 2, "cat": "Tierra", "kind": "armour", "cd": 0.0, "cost": 0.0, "color": Color("#a8a29e"), "desc": "Masa x2, velocidad -15%, inmune al aturdimiento y al empuje (8s)."},
	{"id": "air", "name": "Torbellino Evasivo", "slot": 2, "cat": "Aire", "kind": "air", "cd": 0.0, "cost": 0.0, "color": Color("#a7f3d0"), "desc": "Remolino que desvía proyectiles y gira 360° (5s)."},
	{"id": "seismic_wave", "name": "Onda Sísmica", "slot": 2, "cat": "Tierra", "kind": "seismic_wave", "cd": 0.0, "cost": 0.0, "color": Color("#f59e0b"), "desc": "Expande una onda que daña y empuja rivales en un área."},
	{"id": "ghost_boost", "name": "Impulso Fantasma", "slot": 2, "cat": "Aire", "kind": "ghost_boost", "cd": 0.0, "cost": 0.0, "color": Color("#67e8f9"), "desc": "Acelerón breve con estela y daño recibido reducido."},
]

# Ready-made 3-slot builds from the design document.
const BUILDS: Array[Dictionary] = [
	{"id": 0, "name": "Equilibrado", "desc": "Plasma + Escudo + Cometa", "abilities": ["plasma", "absorb", "fire_comet"]},
	{"id": 1, "name": "Tanque Inamovible", "desc": "Espinas + Muro + Armadura de roca", "abilities": ["thorns", "wall", "armour"]},
	{"id": 2, "name": "Asesino Veloz", "desc": "Ariete + Teletransporte + Cometa", "abilities": ["ram", "blink", "fire_comet"]},
	{"id": 3, "name": "Controlador de Arena", "desc": "Rampa + Pista Congelada + Ola de Marea", "abilities": ["ramp", "ice", "ice_wave"]},
	{"id": 4, "name": "Arquitecto Arcano", "desc": "Espejo + Torreta + Tornado", "abilities": ["plasma", "mirror", "tornado"]},
	{"id": 5, "name": "Demoliciones", "desc": "Mina + Torreta + Falla Tectónica", "abilities": ["mine", "turret", "tectonic"]},
	{"id": 6, "name": "Explorador", "desc": "Arpón + Magnetismo + Intercambio", "abilities": ["harpoon", "magnet", "swap"]},
	{"id": 7, "name": "Incendiario", "desc": "Llamas + Torreta + Propulsión ígnea", "abilities": ["flames", "turret", "fire"]},
	{"id": 8, "name": "Control Gravitatorio", "desc": "Mina + Absorción + Gravedad inversa", "abilities": ["mine", "absorb", "inverse_gravity"]},
	{"id": 9, "name": "Cazador", "desc": "Ariete + Señuelos + Maldición de tamaño", "abilities": ["ram", "decoys", "shrink"]},
	{"id": 10, "name": "Intercambiador", "desc": "Plasma + Muro + Teletransporte corto", "abilities": ["plasma", "wall", "blink"]},
	{"id": 11, "name": "Vórtice", "desc": "Rampa + Espejo + Torbellino evasivo", "abilities": ["ramp", "mirror", "air"]},
	{"id": 12, "name": "Anomalía Elemental", "desc": "Orbe Elemental + Trampa Gravitatoria + Onda Sísmica", "abilities": ["elemental_orb", "gravity_trap", "seismic_wave"]},
	{"id": 13, "name": "Finta Espectral", "desc": "Ariete + Cebo Holográfico + Impulso Fantasma", "abilities": ["ram", "holographic_bait", "ghost_boost"]},
]

const ULTIMATE_CHARGE_MAX: float = 100.0
const ULTIMATE_CHARGE_MIN: float = 50.0

# Fixed map bases / spawn points. Bases are far apart so nobody spawns on top of anyone.
const BASES: Array[Dictionary] = [
	{"id": 0, "name": "BASE NORTE", "pos": Vector2(0.0, -118.0), "color": Color("#38bdf8")},
	{"id": 1, "name": "BASE ESTE", "pos": Vector2(118.0, 0.0), "color": Color("#f43f5e")},
	{"id": 2, "name": "BASE SUR", "pos": Vector2(0.0, 118.0), "color": Color("#fbbf24")},
	{"id": 3, "name": "BASE OESTE", "pos": Vector2(-118.0, 0.0), "color": Color("#a78bfa")},
]
const MIN_SPAWN_DISTANCE: float = 20.0
const AI_TARGET_REFRESH: float = 0.35
const AI_AGGRO_TIME: float = 6.0

const ZONES: Array[Dictionary] = [
	{"type": "water", "pos": Vector2(12.0, -10.0), "r": 4.8},
	{"type": "water", "pos": Vector2(-14.0, 12.0), "r": 3.8},
	{"type": "hole", "pos": Vector2(7.0, 13.0), "r": 1.9},
	{"type": "hole", "pos": Vector2(-10.0, -11.5), "r": 1.7},
]

const PART_DEFS: Array[Dictionary] = [
	{"n": "Chasis", "pos": Vector3(0.0, 0.5, 0.0), "size": Vector3(1.5, 0.4, 3.0), "hp": 180.0, "hidden": true, "structural": true, "wheel": false, "col": Color(0.15, 0.16, 0.18)},
	{"n": "Motor", "pos": Vector3(0.0, 0.65, -1.2), "size": Vector3(1.4, 0.6, 1.0), "hp": 150.0, "hidden": true, "structural": false, "wheel": false, "col": Color(0.25, 0.25, 0.28)},
	{"n": "Capó", "pos": Vector3(0.0, 0.95, -1.45), "size": Vector3(1.1, 0.12, 0.85), "hp": 55.0, "hidden": false, "structural": false, "wheel": false, "col": Color(-1, -1, -1)},
	{"n": "Parachoques", "pos": Vector3(0.0, 0.48, -2.12), "size": Vector3(1.75, 0.24, 0.22), "hp": 65.0, "hidden": false, "structural": false, "wheel": false, "col": Color(0.82, 0.84, 0.86)},
	{"n": "Puerta Izq", "pos": Vector3(-0.96, 0.72, 0.0), "size": Vector3(0.12, 0.42, 1.5), "hp": 50.0, "hidden": false, "structural": false, "wheel": false, "col": Color(-1, -1, -1)},
	{"n": "Puerta Der", "pos": Vector3(0.96, 0.72, 0.0), "size": Vector3(0.12, 0.42, 1.5), "hp": 50.0, "hidden": false, "structural": false, "wheel": false, "col": Color(-1, -1, -1)},
	{"n": "Techo", "pos": Vector3(0.0, 1.38, 0.15), "size": Vector3(1.15, 0.12, 1.15), "hp": 70.0, "hidden": false, "structural": false, "wheel": false, "col": Color(-1, -1, -1)},
	{"n": "Maletero", "pos": Vector3(0.0, 0.92, 1.85), "size": Vector3(1.45, 0.14, 0.42), "hp": 55.0, "hidden": false, "structural": false, "wheel": false, "col": Color(-1, -1, -1)},
	{"n": "Rueda FI", "pos": Vector3(-0.96, 0.34, -1.32), "size": Vector3(0.28, 0.68, 0.68), "hp": 45.0, "hidden": false, "structural": false, "wheel": true, "col": Color(0.10, 0.10, 0.12)},
	{"n": "Rueda FD", "pos": Vector3(0.96, 0.34, -1.32), "size": Vector3(0.28, 0.68, 0.68), "hp": 45.0, "hidden": false, "structural": false, "wheel": true, "col": Color(0.10, 0.10, 0.12)},
	{"n": "Rueda TI", "pos": Vector3(-0.96, 0.34, 1.32), "size": Vector3(0.28, 0.68, 0.68), "hp": 45.0, "hidden": false, "structural": false, "wheel": true, "col": Color(0.10, 0.10, 0.12)},
	{"n": "Rueda TD", "pos": Vector3(0.96, 0.34, 1.32), "size": Vector3(0.28, 0.68, 0.68), "hp": 45.0, "hidden": false, "structural": false, "wheel": true, "col": Color(0.10, 0.10, 0.12)},
]
