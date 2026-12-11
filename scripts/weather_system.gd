class_name WeatherSystem
extends Node3D

## Dynamic atmosphere & weather system (Sunny, Rain, Storm with lightning, Sunset Fog).
## Uses one lightweight MultiMeshInstance3D rain pool around the camera for 0-bloat performance.

const RAIN_DROPS: int = 240
const RAIN_BOX: Vector3 = Vector3(44.0, 22.0, 44.0)

var current_weather: int = ChoconesConfig.WeatherType.SUNNY
var traction_multiplier: float = 1.0
var wind_strength: float = 0.45
var cycle_timer: float = 0.0
var auto_cycle: bool = true

var _env: Environment = null
var _sky_mat: ProceduralSkyMaterial = null
var _sun: DirectionalLight3D = null
var _audio: AudioEngine = null

var _rain_mmi: MultiMeshInstance3D
var _rain_mm: MultiMesh
var _rain_pos: PackedVector3Array
var _rain_intensity: float = 0.0
var _lightning_timer: float = 6.0
var _lightning_flash: float = 0.0

var _presets: Dictionary = {
	ChoconesConfig.WeatherType.SUNNY: {
		"sky_top": Color(0.14, 0.42, 0.78),
		"sky_hor": Color(0.56, 0.76, 0.90),
		"fog_col": Color(0.58, 0.74, 0.86),
		"fog_den": 0.0024,
		"sun_col": Color(1.0, 0.96, 0.88),
		"sun_en": 1.65,
		"amb_en": 0.85,
		"rain": 0.0,
		"traction": 1.0,
		"wind": 0.45,
	},
	ChoconesConfig.WeatherType.RAIN: {
		"sky_top": Color(0.16, 0.22, 0.30),
		"sky_hor": Color(0.36, 0.44, 0.52),
		"fog_col": Color(0.38, 0.46, 0.54),
		"fog_den": 0.0062,
		"sun_col": Color(0.74, 0.82, 0.92),
		"sun_en": 0.95,
		"amb_en": 0.65,
		"rain": 0.75,
		"traction": 0.82,
		"wind": 1.05,
	},
	ChoconesConfig.WeatherType.STORM: {
		"sky_top": Color(0.06, 0.09, 0.14),
		"sky_hor": Color(0.18, 0.22, 0.28),
		"fog_col": Color(0.18, 0.22, 0.28),
		"fog_den": 0.0105,
		"sun_col": Color(0.58, 0.66, 0.80),
		"sun_en": 0.55,
		"amb_en": 0.45,
		"rain": 1.0,
		"traction": 0.72,
		"wind": 1.65,
	},
	ChoconesConfig.WeatherType.SUNSET: {
		"sky_top": Color(0.18, 0.18, 0.38),
		"sky_hor": Color(0.92, 0.52, 0.28),
		"fog_col": Color(0.84, 0.54, 0.36),
		"fog_den": 0.0052,
		"sun_col": Color(1.0, 0.68, 0.40),
		"sun_en": 1.35,
		"amb_en": 0.72,
		"rain": 0.0,
		"traction": 0.96,
		"wind": 0.70,
	},
}


func setup(world_env: WorldEnvironment, sun_light: DirectionalLight3D, audio_eng: AudioEngine) -> void:
	_sun = sun_light
	_audio = audio_eng
	if world_env != null and world_env.environment != null:
		_env = world_env.environment
		if _env.sky != null and _env.sky.sky_material is ProceduralSkyMaterial:
			_sky_mat = _env.sky.sky_material as ProceduralSkyMaterial
	_build_rain_pool()


func _build_rain_pool() -> void:
	_rain_pos.resize(RAIN_DROPS)
	for i in RAIN_DROPS:
		_rain_pos[i] = Vector3(
			randf_range(-RAIN_BOX.x * 0.5, RAIN_BOX.x * 0.5),
			randf_range(0.0, RAIN_BOX.y),
			randf_range(-RAIN_BOX.z * 0.5, RAIN_BOX.z * 0.5)
		)

	var drop_mesh := BoxMesh.new()
	drop_mesh.size = Vector3(0.035, 0.85, 0.035)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.72, 0.86, 1.0, 0.55)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	drop_mesh.material = mat

	_rain_mm = MultiMesh.new()
	_rain_mm.transform_format = MultiMesh.TRANSFORM_3D
	_rain_mm.mesh = drop_mesh
	_rain_mm.instance_count = RAIN_DROPS

	_rain_mmi = MultiMeshInstance3D.new()
	_rain_mmi.multimesh = _rain_mm
	_rain_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain_mmi.extra_cull_margin = 100.0
	_rain_mmi.visible = false
	add_child(_rain_mmi)


func cycle_weather() -> int:
	current_weather = (current_weather + 1) % ChoconesConfig.WEATHER_NAMES.size()
	cycle_timer = 0.0
	return current_weather


func get_weather_name() -> String:
	return ChoconesConfig.WEATHER_NAMES[clampi(current_weather, 0, ChoconesConfig.WEATHER_NAMES.size() - 1)]


func update_weather(dt: float, cam_pos: Vector3, playing: bool) -> void:
	if auto_cycle and playing:
		cycle_timer += dt
		if cycle_timer >= ChoconesConfig.WEATHER_CYCLE_TIME:
			cycle_weather()

	var p: Dictionary = _presets[current_weather]
	var blend: float = minf(1.0, dt * 1.4)

	traction_multiplier = lerpf(traction_multiplier, float(p["traction"]), blend)
	wind_strength = lerpf(wind_strength, float(p["wind"]), blend)
	_rain_intensity = lerpf(_rain_intensity, float(p["rain"]), blend)

	if _sky_mat != null:
		_sky_mat.sky_top_color = _sky_mat.sky_top_color.lerp(p["sky_top"], blend)
		_sky_mat.sky_horizon_color = _sky_mat.sky_horizon_color.lerp(p["sky_hor"], blend)
	if _env != null:
		_env.fog_light_color = _env.fog_light_color.lerp(p["fog_col"], blend)
		_env.fog_density = lerpf(_env.fog_density, float(p["fog_den"]), blend)
		_env.ambient_light_energy = lerpf(_env.ambient_light_energy, float(p["amb_en"]), blend)

	# Lightning & thunder in STORM
	if current_weather == ChoconesConfig.WeatherType.STORM:
		_lightning_timer -= dt
		if _lightning_timer <= 0.0:
			_lightning_timer = randf_range(5.0, 11.0)
			_lightning_flash = 3.2
			if _audio != null and playing:
				_audio.play_thunder()
	_lightning_flash = maxf(0.0, _lightning_flash - dt * 10.0)

	if _sun != null:
		_sun.light_color = _sun.light_color.lerp(p["sun_col"], blend)
		var target_en: float = float(p["sun_en"]) + _lightning_flash
		_sun.light_energy = lerpf(_sun.light_energy, target_en, minf(1.0, dt * 8.0))

	# Rain particles around camera
	if _rain_mmi != null:
		var show_rain: bool = _rain_intensity > 0.05
		_rain_mmi.visible = show_rain
		if show_rain:
			var active_drops: int = int(float(RAIN_DROPS) * clampf(_rain_intensity, 0.0, 1.0))
			var hidden_xf := Transform3D(Basis().scaled(Vector3.ZERO), Vector3(0.0, -500.0, 0.0))
			var tilt := Basis.from_euler(Vector3(0.08, 0.0, -0.06))
			for i in RAIN_DROPS:
				if i >= active_drops:
					_rain_mm.set_instance_transform(i, hidden_xf)
					continue
				_rain_pos[i].y -= 28.0 * dt
				_rain_pos[i].x -= 1.8 * dt
				if _rain_pos[i].y < -2.0:
					_rain_pos[i].y = RAIN_BOX.y
					_rain_pos[i].x = randf_range(-RAIN_BOX.x * 0.5, RAIN_BOX.x * 0.5)
					_rain_pos[i].z = randf_range(-RAIN_BOX.z * 0.5, RAIN_BOX.z * 0.5)
				var world_p := Vector3(cam_pos.x + _rain_pos[i].x, maxf(0.5, cam_pos.y - 6.0) + _rain_pos[i].y, cam_pos.z + _rain_pos[i].z)
				_rain_mm.set_instance_transform(i, Transform3D(tilt, world_p))
