extends Node

const MIX_RATE: int = 22050
const POOL_SIZE: int = 10
const MIN_RETRIGGER_MSEC: int = 22
## Looping is set in each file's import settings.
const MUSIC_FILES: Dictionary = {
	"title": "res://assets/audio/music/Bombomb - Title Screen.ogg",
	"stages": "res://assets/audio/music/Bombomb - Stages.ogg",
	"endless": "res://assets/audio/music/Bombomb - Endless Stage.ogg",
	"level_complete": "res://assets/audio/music/Bombomb - Level Complete.mp3",
	"game_over": "res://assets/audio/music/Bombomb - Game Over.mp3",
	"intro_wake": "res://assets/intro/intro_wake.ogg",
	"outro_start": "res://assets/outro/outro_start.ogg",
}
## Per-sound volume that evens out how loud the sources are, so music and
## effects sit together. Measured result: looping music -14 LUFS, one-shot
## tracks -13, effects about -13 to -15, menu clicks -17, and pickups -19 to
## -20 (they are bright and frequent, so they stand out more than they measure).
const MUSIC_VOLUME_DB: Dictionary = {
	"title": -9.1,
	"stages": -8.0,
	"endless": -7.8,
	"level_complete": -7.4,
	"game_over": -7.3,
	"intro_wake": 0.0,
	"outro_start": 0.0,
}
const CLIP_VOLUME_DB: Dictionary = {
	"explosion": 1.5,
	"zombie_hit": -3.0,
	"boss_telegraph": -4.5,
	"level_up": -8.5,
	"portal_unlock": -7.0,
	"unlock": -1.5,
	"bill_gain": -6.0,
	"shop_buy": -7.0,
	"coin_pickup": -9.5,
	"powerup": -10.0,
	"ui_click": -5.0,
}
## Little tunes that would clash with a jingle, so the jingle replaces them.
const TUNES_MUTED_BY_JINGLE: Array[String] = ["bill_gain"]

var _clips: Dictionary = {}
var _last_play_msec: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _pool_cursor: int = 0
var _bgm_player: AudioStreamPlayer = null
var _jingle_player: AudioStreamPlayer = null
var _music_track: String = ""
var _music_fade: Tween = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_player_pool()
	_generate_all_clips()
	_setup_music()


func has_clip(clip_name: String) -> bool:
	return _clips.has(clip_name)


func get_clip_names() -> Array[String]:
	var names: Array[String] = []
	for k in _clips.keys():
		names.append(str(k))
	return names


func play(clip_name: String, volume_db_offset: float = 0.0, pitch_scale: float = 1.0) -> void:
	if not _clips.has(clip_name):
		return
	if _jingle_player.playing and clip_name in TUNES_MUTED_BY_JINGLE:
		return

	var now_msec: int = Time.get_ticks_msec()
	var prev_msec: int = int(_last_play_msec.get(clip_name, -9999))
	if now_msec - prev_msec < MIN_RETRIGGER_MSEC:
		return
	_last_play_msec[clip_name] = now_msec

	var stream := _clips[clip_name] as AudioStreamWAV
	if stream == null or _pool.is_empty():
		return

	var chosen: AudioStreamPlayer = null
	for p in _pool:
		if not p.playing:
			chosen = p
			break
	if chosen == null:
		chosen = _pool[_pool_cursor % _pool.size()]
		_pool_cursor = (_pool_cursor + 1) % _pool.size()

	chosen.stream = stream
	chosen.bus = "SFX" if AudioServer.get_bus_index("SFX") != -1 else "Master"
	chosen.volume_db = volume_db_offset + float(CLIP_VOLUME_DB.get(clip_name, 0.0))
	chosen.pitch_scale = clampf(pitch_scale, 0.4, 2.5)
	chosen.play()


## Starts a looping track. Does nothing if it is already the current track, so
## the music carries on between stages. While a jingle is playing, the track
## waits for it to finish.
func play_music(track: String) -> void:
	if _music_track == track:
		return
	_music_track = track
	if not _jingle_player.playing:
		_start_music()


## Fades the current music away; the next play_music() starts at full volume.
func fade_out_music(duration: float) -> void:
	_music_track = ""
	_music_fade = create_tween()
	_music_fade.tween_property(_bgm_player, "volume_db", -60.0, duration).set_ease(Tween.EASE_IN)
	_music_fade.tween_callback(_bgm_player.stop)


## Silence, for the intro video, which carries its own sound.
func stop_music() -> void:
	_bgm_player.stop()
	_music_track = ""


## Ends the looping music and plays a one-shot track (victory, game over).
func play_jingle(track: String) -> void:
	_bgm_player.stop()
	_music_track = ""
	for p in _pool:
		for clip_name in TUNES_MUTED_BY_JINGLE:
			if p.playing and p.stream == _clips.get(clip_name):
				p.stop()
	_jingle_player.stream = load(MUSIC_FILES[track])
	_jingle_player.volume_db = MUSIC_VOLUME_DB[track]
	_jingle_player.play()


func stop_jingle() -> void:
	if _jingle_player.playing:
		_jingle_player.stop()
		_start_music()


func _start_music() -> void:
	if _music_fade != null:
		_music_fade.kill()
		_music_fade = null
	_bgm_player.stop()
	if _music_track.is_empty():
		return
	_bgm_player.stream = load(MUSIC_FILES[_music_track])
	_bgm_player.volume_db = MUSIC_VOLUME_DB[_music_track]
	_bgm_player.play()


func _build_player_pool() -> void:
	_pool.clear()
	for i in range(POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.name = "SfxPlayer_%d" % i
		player.bus = "SFX" if AudioServer.get_bus_index("SFX") != -1 else "Master"
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(player)
		_pool.append(player)


func _setup_music() -> void:
	_bgm_player = _make_music_player("BgmLoopPlayer")
	_jingle_player = _make_music_player("JinglePlayer")
	_jingle_player.finished.connect(_start_music)


func _make_music_player(player_name: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = player_name
	player.bus = "BGM" if AudioServer.get_bus_index("BGM") != -1 else "Master"
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(player)
	return player


func _generate_all_clips() -> void:
	_clips["bomb_place"] = _synth_sweep(0.095, 210.0, 105.0, 0.45, "triangle", 0.08)
	_clips["explosion"] = _synth_explosion(0.36, 155.0, 36.0, 0.62, false)
	_clips["nuke"] = _synth_explosion(0.72, 220.0, 26.0, 0.78, true)
	# Coin pickup uses a pre-made sound file; the synth below is only a fallback.
	var coin_file := "res://assets/audio/coin_pickup.wav"
	if ResourceLoader.exists(coin_file):
		_clips["coin_pickup"] = load(coin_file)
	else:
		_clips["coin_pickup"] = _synth_notes([
			{"freq": 987.77, "dur": 0.055, "wave": "square"},
			{"freq": 1318.51, "dur": 0.095, "wave": "square"},
		], 0.36)
	# One shared sound for every power-up pickup (Bomb Up, Flame Up, Speed
	# Boots); the synth jingle is only a fallback if the file is missing.
	var powerup_file := "res://assets/audio/pickup_powerup.wav"
	if ResourceLoader.exists(powerup_file):
		_clips["powerup"] = load(powerup_file)
	else:
		_clips["powerup"] = _synth_notes([
			{"freq": 523.25, "dur": 0.055, "wave": "square"},
			{"freq": 659.25, "dur": 0.055, "wave": "square"},
			{"freq": 783.99, "dur": 0.055, "wave": "square"},
			{"freq": 1046.50, "dur": 0.095, "wave": "square"},
		], 0.38)
	_clips["player_hurt"] = _synth_sweep(0.24, 340.0, 88.0, 0.52, "saw", 0.36)
	_clips["zombie_hit"] = _synth_sweep(0.11, 250.0, 82.0, 0.46, "square", 0.32)
	_clips["level_up"] = _synth_notes([
		{"freq": 523.25, "dur": 0.06, "wave": "square"},
		{"freq": 659.25, "dur": 0.06, "wave": "square"},
		{"freq": 783.99, "dur": 0.06, "wave": "square"},
		{"freq": 987.77, "dur": 0.06, "wave": "square"},
		{"freq": 1046.50, "dur": 0.14, "wave": "square"},
	], 0.40)
	_clips["portal_unlock"] = _synth_notes([
		{"freq": 440.0, "dur": 0.07, "wave": "triangle"},
		{"freq": 659.25, "dur": 0.07, "wave": "triangle"},
		{"freq": 880.0, "dur": 0.08, "wave": "square"},
		{"freq": 1318.51, "dur": 0.13, "wave": "square"},
	], 0.38)
	# Shared "something unlocked" sound (new bomb types, exit portal opening);
	# falls back to the old portal jingle if the file is missing.
	var unlock_file := "res://assets/audio/unlock.wav"
	_clips["unlock"] = load(unlock_file) if ResourceLoader.exists(unlock_file) else _clips["portal_unlock"]
	_clips["shop_buy"] = _synth_notes([
		{"freq": 880.0, "dur": 0.05, "wave": "square"},
		{"freq": 1174.66, "dur": 0.05, "wave": "square"},
		{"freq": 1760.0, "dur": 0.11, "wave": "triangle"},
	], 0.38)
	_clips["bill_gain"] = _synth_notes([
		{"freq": 1046.50, "dur": 0.045, "wave": "triangle"},
		{"freq": 1318.51, "dur": 0.045, "wave": "triangle"},
		{"freq": 1567.98, "dur": 0.055, "wave": "square"},
		{"freq": 2093.00, "dur": 0.130, "wave": "triangle"},
	], 0.38)
	_clips["boss_telegraph"] = _synth_boss_alarm(0.32, 260.0, 390.0, 0.46)
	_clips["ui_click"] = _synth_sweep(0.048, 760.0, 1080.0, 0.30, "square", 0.0)


func _synth_sweep(duration_sec: float, f_start: float, f_end: float, amp: float, wave: String, noise_mix: float) -> AudioStreamWAV:
	var count: int = maxi(64, roundi(duration_sec * float(MIX_RATE)))
	var buf := PackedByteArray()
	buf.resize(count * 2)

	var phase: float = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(f_start * 13.0 + f_end * 7.0)

	for i in range(count):
		var t: float = float(i) / float(count)
		var env: float = 1.0 - t
		if i < 48:
			env *= float(i) / 48.0
		var freq: float = lerpf(f_start, f_end, t)
		phase = fmod(phase + freq / float(MIX_RATE), 1.0)
		var osc: float = _osc_sample(phase, wave)
		if noise_mix > 0.0:
			osc = lerpf(osc, rng.randf_range(-1.0, 1.0), noise_mix)
		var s: int = clampi(roundi(osc * env * amp * 32767.0), -32768, 32767)
		buf.encode_s16(i * 2, s)

	return _make_wav(buf, false)


func _synth_explosion(duration_sec: float, f_start: float, f_end: float, amp: float, is_nuke: bool) -> AudioStreamWAV:
	var count: int = maxi(128, roundi(duration_sec * float(MIX_RATE)))
	var buf := PackedByteArray()
	buf.resize(count * 2)

	var phase: float = 0.0
	var sub_phase: float = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001 if is_nuke else 4242
	var held_noise: float = 0.0
	var hold_step: int = 4 if is_nuke else 3

	for i in range(count):
		var t: float = float(i) / float(count)
		var env: float = pow(1.0 - t, 1.35 if is_nuke else 1.75)
		if i < 36:
			env *= float(i) / 36.0
		if i % hold_step == 0:
			held_noise = rng.randf_range(-1.0, 1.0)

		var freq: float = lerpf(f_start, f_end, pow(t, 0.55))
		phase = fmod(phase + freq / float(MIX_RATE), 1.0)
		sub_phase = fmod(sub_phase + (freq * 0.5) / float(MIX_RATE), 1.0)

		var body: float = _osc_sample(phase, "saw") * 0.45 + sin(sub_phase * TAU) * 0.55
		var mixed: float = lerpf(body, held_noise, 0.58)
		if is_nuke:
			var siren: float = sin(t * 28.0) * 0.18
			mixed = clampf(mixed + siren, -1.0, 1.0)

		var s: int = clampi(roundi(mixed * env * amp * 32767.0), -32768, 32767)
		buf.encode_s16(i * 2, s)

	return _make_wav(buf, false)


func _synth_boss_alarm(duration_sec: float, f_low: float, f_high: float, amp: float) -> AudioStreamWAV:
	var count: int = maxi(128, roundi(duration_sec * float(MIX_RATE)))
	var buf := PackedByteArray()
	buf.resize(count * 2)
	var phase: float = 0.0

	for i in range(count):
		var t: float = float(i) / float(count)
		var env: float = 1.0 - 0.25 * t
		if i < 40:
			env *= float(i) / 40.0
		if i > count - 120:
			env *= float(count - i) / 120.0
		var mod_wave: float = 0.5 + 0.5 * sin(t * TAU * 6.0)
		var freq: float = lerpf(f_low, f_high, mod_wave)
		phase = fmod(phase + freq / float(MIX_RATE), 1.0)
		var osc: float = _osc_sample(phase, "saw")
		var s: int = clampi(roundi(osc * env * amp * 32767.0), -32768, 32767)
		buf.encode_s16(i * 2, s)

	return _make_wav(buf, false)


func _synth_notes(notes: Array[Dictionary], amp: float) -> AudioStreamWAV:
	var total_samples: int = 0
	for n in notes:
		total_samples += maxi(32, roundi(float(n["dur"]) * float(MIX_RATE)))

	var buf := PackedByteArray()
	buf.resize(total_samples * 2)
	var write_idx: int = 0
	var phase: float = 0.0

	for n in notes:
		var freq: float = float(n["freq"])
		var wave: String = str(n.get("wave", "square"))
		var seg_count: int = maxi(32, roundi(float(n["dur"]) * float(MIX_RATE)))
		for i in range(seg_count):
			var t: float = float(i) / float(seg_count)
			var env: float = 1.0 - 0.35 * t
			if i < 24:
				env *= float(i) / 24.0
			if i > seg_count - 48:
				env *= float(seg_count - i) / 48.0
			phase = fmod(phase + freq / float(MIX_RATE), 1.0)
			var osc: float = _osc_sample(phase, wave)
			var s: int = clampi(roundi(osc * env * amp * 32767.0), -32768, 32767)
			buf.encode_s16(write_idx * 2, s)
			write_idx += 1

	return _make_wav(buf, false)


static func _osc_sample(phase: float, wave: String) -> float:
	match wave:
		"square":
			return 1.0 if phase < 0.5 else -1.0
		"saw":
			return 2.0 * phase - 1.0
		"triangle":
			return 4.0 * absf(phase - 0.5) - 1.0
		_:
			return sin(phase * TAU)


static func _make_wav(pcm_bytes: PackedByteArray, looped: bool) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = pcm_bytes
	if looped:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = floori(float(pcm_bytes.size()) * 0.5)
	return wav
