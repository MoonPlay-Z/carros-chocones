class_name AudioEngine
extends Node

## Procedural audio synthesizer for engine, impacts, explosions, skids, and UI chimes.
## Requires zero external audio assets.

const SAMPLE_RATE: int = 22050

var muted: bool = false

var _engine_player: AudioStreamPlayer
var _impact_player: AudioStreamPlayer
var _explode_player: AudioStreamPlayer
var _skid_player: AudioStreamPlayer
var _chime_player: AudioStreamPlayer

var _impact_wav: AudioStreamWAV
var _explode_wav: AudioStreamWAV
var _skid_wav: AudioStreamWAV
var _point_wav: AudioStreamWAV
var _round_wav: AudioStreamWAV
var _laser_wav: AudioStreamWAV
var _gatling_wav: AudioStreamWAV
var _shotgun_wav: AudioStreamWAV
var _railgun_wav: AudioStreamWAV
var _shield_wav: AudioStreamWAV
var _earth_wav: AudioStreamWAV
var _magic_wav: AudioStreamWAV
var _thunder_wav: AudioStreamWAV
var _prop_break_wav: AudioStreamWAV
var _skid_cooldown: float = 0.0


func _ready() -> void:
	_engine_player = AudioStreamPlayer.new()
	_engine_player.stream = _build_engine_loop()
	_engine_player.volume_db = -80.0
	add_child(_engine_player)

	_impact_wav = _build_impact_wav()
	_explode_wav = _build_explode_wav()
	_skid_wav = _build_skid_wav()
	_point_wav = _build_tone_wav(660.0, 880.0, 0.16, 0.35)
	_round_wav = _build_fanfare_wav()
	_laser_wav = _build_tone_wav(980.0, 290.0, 0.11, 0.28)
	_gatling_wav = _build_tone_wav(520.0, 180.0, 0.06, 0.24)
	_shotgun_wav = _build_impact_wav()
	_railgun_wav = _build_tone_wav(1600.0, 210.0, 0.22, 0.38)
	_shield_wav = _build_tone_wav(320.0, 740.0, 0.24, 0.32)
	_earth_wav = _build_earth_wav()
	_magic_wav = _build_tone_wav(440.0, 960.0, 0.22, 0.30)
	_thunder_wav = _build_thunder_wav()
	_prop_break_wav = _build_earth_wav()

	_impact_player = _make_sfx_player(_impact_wav, -4.0)
	_explode_player = _make_sfx_player(_explode_wav, -1.0)
	_skid_player = _make_sfx_player(_skid_wav, -10.0)
	_chime_player = _make_sfx_player(_point_wav, -5.0)


func _process(delta: float) -> void:
	_skid_cooldown = maxf(0.0, _skid_cooldown - delta)


func _make_sfx_player(stream: AudioStreamWAV, vol_db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = vol_db
	add_child(p)
	return p


func toggle_mute() -> bool:
	muted = not muted
	if muted and _engine_player.playing:
		_engine_player.volume_db = -80.0
	return muted


func update_engine(speed: float, boosting: bool, active: bool) -> void:
	if muted or not active:
		if _engine_player.playing:
			_engine_player.volume_db = -80.0
		return
	if not _engine_player.playing:
		_engine_player.play()
	var norm_speed: float = clampf(speed / 24.0, 0.0, 1.35)
	var target_pitch: float = 0.72 + norm_speed * 1.15 + (0.28 if boosting else 0.0)
	_engine_player.pitch_scale = lerpf(_engine_player.pitch_scale, target_pitch, 0.15)
	var target_db: float = -16.0 + norm_speed * 6.0 + (2.0 if boosting else 0.0)
	_engine_player.volume_db = lerpf(_engine_player.volume_db, target_db, 0.2)


func play_impact(intensity: float) -> void:
	if muted:
		return
	var k: float = clampf(intensity, 0.1, 1.0)
	_impact_player.pitch_scale = randf_range(0.85, 1.18)
	_impact_player.volume_db = linear_to_db(0.25 + 0.65 * k)
	_impact_player.play()


func play_explode() -> void:
	if muted:
		return
	_explode_player.pitch_scale = randf_range(0.9, 1.08)
	_explode_player.play()


func play_skid() -> void:
	if muted or _skid_cooldown > 0.0:
		return
	_skid_cooldown = 0.16
	_skid_player.pitch_scale = randf_range(0.92, 1.12)
	_skid_player.play()


func play_point() -> void:
	if muted:
		return
	_chime_player.stream = _point_wav
	_chime_player.pitch_scale = 1.0
	_chime_player.play()


func play_round_clear() -> void:
	if muted:
		return
	_chime_player.stream = _round_wav
	_chime_player.pitch_scale = 1.0
	_chime_player.play()


func play_weapon(weapon_idx: int) -> void:
	if muted:
		return
	match weapon_idx:
		1:
			_chime_player.stream = _gatling_wav
			_chime_player.pitch_scale = randf_range(0.92, 1.12)
			_chime_player.play()
		2:
			_impact_player.stream = _shotgun_wav
			_impact_player.pitch_scale = randf_range(0.75, 0.92)
			_impact_player.volume_db = -1.0
			_impact_player.play()
		3:
			_chime_player.stream = _railgun_wav
			_chime_player.pitch_scale = randf_range(0.96, 1.04)
			_chime_player.play()
		_:
			_chime_player.stream = _laser_wav
			_chime_player.pitch_scale = randf_range(0.95, 1.08)
			_chime_player.play()


func play_thunder() -> void:
	if muted:
		return
	_explode_player.stream = _thunder_wav
	_explode_player.pitch_scale = randf_range(0.85, 1.05)
	_explode_player.play()
	_explode_player.stream = _explode_wav


func play_prop_break() -> void:
	if muted:
		return
	_impact_player.stream = _prop_break_wav
	_impact_player.pitch_scale = randf_range(0.85, 1.15)
	_impact_player.volume_db = -3.0
	_impact_player.play()
	_impact_player.stream = _impact_wav


func play_laser() -> void:
	if muted:
		return
	_chime_player.stream = _laser_wav
	_chime_player.pitch_scale = randf_range(0.95, 1.08)
	_chime_player.play()


func play_shield() -> void:
	if muted:
		return
	_chime_player.stream = _shield_wav
	_chime_player.pitch_scale = 1.0
	_chime_player.play()


func play_earth() -> void:
	if muted:
		return
	_impact_player.stream = _earth_wav
	_impact_player.pitch_scale = randf_range(0.88, 1.05)
	_impact_player.volume_db = -2.0
	_impact_player.play()
	_impact_player.stream = _impact_wav


func play_magic() -> void:
	if muted:
		return
	_chime_player.stream = _magic_wav
	_chime_player.pitch_scale = randf_range(0.95, 1.08)
	_chime_player.play()


func _make_wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		var v: int = int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		bytes.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav


func _build_engine_loop() -> AudioStreamWAV:
	# Seamless 0.25s periodic engine rumble (fundamental 55Hz + harmonics)
	var freq: float = 56.0
	var cycles: int = 14
	var length: int = int(round((float(cycles) / freq) * SAMPLE_RATE))
	var buf := PackedFloat32Array()
	buf.resize(length)
	for i in length:
		var t: float = float(i) / float(SAMPLE_RATE)
		var ph: float = TAU * freq * t
		var s: float = 0.55 * sin(ph) + 0.28 * sin(ph * 2.0) + 0.14 * sin(ph * 3.0) + 0.08 * sin(ph * 4.0)
		buf[i] = s * 0.45
	return _make_wav(buf, true)


func _build_impact_wav() -> AudioStreamWAV:
	var length: int = int(0.18 * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(length)
	var lp: float = 0.0
	for i in length:
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = exp(-t * 24.0)
		var thump: float = sin(TAU * (110.0 * exp(-t * 10.0)) * t)
		var noise: float = randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.35)
		buf[i] = (thump * 0.6 + lp * 0.55) * env * 0.8
	return _make_wav(buf)


func _build_explode_wav() -> AudioStreamWAV:
	var length: int = int(0.65 * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(length)
	var lp: float = 0.0
	for i in length:
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = exp(-t * 5.2)
		var sub: float = sin(TAU * (68.0 * exp(-t * 3.5)) * t)
		var noise: float = randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.18)
		buf[i] = (sub * 0.55 + lp * 0.75) * env * 0.85
	return _make_wav(buf)


func _build_skid_wav() -> AudioStreamWAV:
	var length: int = int(0.16 * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(length)
	for i in length:
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = sin(PI * (float(i) / float(length)))
		var squeal: float = sin(TAU * 920.0 * t + 1.5 * sin(TAU * 42.0 * t)) * 0.22
		var hiss: float = randf_range(-0.35, 0.35)
		buf[i] = (squeal + hiss) * env * 0.6
	return _make_wav(buf)


func _build_tone_wav(f0: float, f1: float, dur: float, amp: float) -> AudioStreamWAV:
	var length: int = int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(length)
	for i in length:
		var u: float = float(i) / float(length)
		var t: float = float(i) / float(SAMPLE_RATE)
		var f: float = lerpf(f0, f1, u)
		var env: float = (1.0 - u) * minf(1.0, u * 12.0)
		buf[i] = sin(TAU * f * t) * env * amp
	return _make_wav(buf)


func _build_thunder_wav() -> AudioStreamWAV:
	var length: int = int(1.1 * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(length)
	var lp: float = 0.0
	for i in length:
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = exp(-t * 2.4) * (0.7 + 0.3 * sin(t * 18.0))
		var rumble: float = sin(TAU * 42.0 * t) * 0.45
		var n: float = randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.12)
		buf[i] = (rumble + lp * 0.75) * env * 0.85
	return _make_wav(buf)


func _build_earth_wav() -> AudioStreamWAV:
	var length: int = int(0.32 * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(length)
	var lp: float = 0.0
	for i in length:
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = exp(-t * 7.5)
		var rumble: float = sin(TAU * (85.0 - t * 90.0) * t)
		var grit: float = randf_range(-1.0, 1.0)
		lp = lerpf(lp, grit, 0.22)
		buf[i] = (rumble * 0.65 + lp * 0.55) * env * 0.85
	return _make_wav(buf)


func _build_fanfare_wav() -> AudioStreamWAV:
	var notes: Array[float] = [523.25, 659.25, 783.99, 1046.5]
	var note_dur: float = 0.095
	var total: int = int(notes.size() * note_dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(total)
	for i in total:
		var t: float = float(i) / float(SAMPLE_RATE)
		var ni: int = mini(int(t / note_dur), notes.size() - 1)
		var local_t: float = t - float(ni) * note_dur
		var env: float = exp(-local_t * 8.0)
		buf[i] = (sin(TAU * notes[ni] * t) + 0.3 * sin(TAU * notes[ni] * 2.0 * t)) * env * 0.32
	return _make_wav(buf)
