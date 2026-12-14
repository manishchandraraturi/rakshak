extends Node
class_name AudioManager

const MIX_RATE := 22050

var muted: bool = false

var _players: Dictionary = {}


func _ready() -> void:
	_add_player("rain", _make_noise_loop(1.0, 0.18, 0.35), true)
	_add_player("flood", _make_rumble_loop(1.0, 0.22), true)
	_add_player("alarm", _make_tone(880.0, 0.18, 0.5, true), false)
	_add_player("siren", _make_sweep(520.0, 1180.0, 0.45, 0.45), false)
	_add_player("chime", _make_chime(), false)
	_add_player("tick", _make_tone(1250.0, 0.035, 0.25, false), false)
	_add_player("fanfare", _make_fanfare(), false)


func _add_player(name: String, stream: AudioStreamWAV, loop: bool) -> void:
	var player := AudioStreamPlayer.new()
	player.name = name
	player.stream = stream
	player.volume_db = 0.0
	add_child(player)
	_players[name] = player


func _make_stream(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.data = _pcm16(samples)
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = samples.size()
	return stream


func _pcm16(samples: PackedFloat32Array) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in range(samples.size()):
		var value := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		data[i * 2] = value & 0xff
		data[i * 2 + 1] = (value >> 8) & 0xff
	return data


func _make_noise_loop(seconds: float, amplitude: float, filter: float) -> AudioStreamWAV:
	var count := int(MIX_RATE * seconds)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var prev := 0.0
	for i in range(count):
		var white := randf() * 2.0 - 1.0
		prev = prev * filter + white * (1.0 - filter)
		var fade := 1.0
		if i < 256:
			fade = float(i) / 256.0
		elif i > count - 256:
			fade = float(count - i) / 256.0
		samples[i] = prev * amplitude * fade
	return _make_stream(samples, true)


func _make_rumble_loop(seconds: float, amplitude: float) -> AudioStreamWAV:
	var count := int(MIX_RATE * seconds)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase := 0.0
	var prev := 0.0
	for i in range(count):
		phase += TAU * 55.0 / float(MIX_RATE)
		var tone := sin(phase) * 0.35
		var white := randf() * 2.0 - 1.0
		prev = prev * 0.92 + white * 0.08
		samples[i] = (tone + prev) * amplitude
	return _make_stream(samples, true)


func _make_tone(frequency: float, seconds: float, amplitude: float, decay: bool) -> AudioStreamWAV:
	var count := int(MIX_RATE * seconds)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase := 0.0
	for i in range(count):
		phase += TAU * frequency / float(MIX_RATE)
		var env := 1.0
		if decay:
			env = 1.0 - float(i) / float(count)
		samples[i] = sin(phase) * amplitude * env
	return _make_stream(samples, false)


func _make_sweep(start_freq: float, end_freq: float, seconds: float, amplitude: float) -> AudioStreamWAV:
	var count := int(MIX_RATE * seconds)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		var freq := lerpf(start_freq, end_freq, t)
		phase += TAU * freq / float(MIX_RATE)
		var env := 1.0 - t * 0.35
		samples[i] = sin(phase) * amplitude * env
	return _make_stream(samples, false)


func _make_chime() -> AudioStreamWAV:
	var seconds := 0.45
	var count := int(MIX_RATE * seconds)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var p1 := 0.0
	var p2 := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		p1 += TAU * 880.0 / float(MIX_RATE)
		p2 += TAU * 1320.0 / float(MIX_RATE)
		var env := exp(-t * 4.5)
		samples[i] = (sin(p1) * 0.5 + sin(p2) * 0.35) * 0.35 * env
	return _make_stream(samples, false)


func _make_fanfare() -> AudioStreamWAV:
	var seconds := 1.1
	var count := int(MIX_RATE * seconds)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var p1 := 0.0
	var p2 := 0.0
	var p3 := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		p1 += TAU * 523.25 / float(MIX_RATE)
		p2 += TAU * 659.25 / float(MIX_RATE)
		p3 += TAU * 783.99 / float(MIX_RATE)
		var env := exp(-t * 1.8)
		samples[i] = (sin(p1) + sin(p2) + sin(p3)) * 0.18 * env
	return _make_stream(samples, false)


func set_muted(value: bool) -> void:
	muted = value
	_apply_volume()


func _apply_volume() -> void:
	var db := -80.0 if muted else 0.0
	for player in _players.values():
		(player as AudioStreamPlayer).volume_db = db


func _play(name: String) -> void:
	if muted:
		return
	var player := _players.get(name) as AudioStreamPlayer
	if player == null:
		return
	if player.playing and not player.stream.loop_mode == AudioStreamWAV.LOOP_FORWARD:
		player.stop()
	player.play()


func _stop(name: String) -> void:
	var player := _players.get(name) as AudioStreamPlayer
	if player != null:
		player.stop()


func play_rain(enabled: bool) -> void:
	if enabled:
		_play("rain")
	else:
		_stop("rain")


func play_flood(enabled: bool) -> void:
	if enabled:
		_play("flood")
	else:
		_stop("flood")


func play_alarm() -> void:
	_play("alarm")


func play_siren() -> void:
	_play("siren")


func play_chime() -> void:
	_play("chime")


func play_ui_tick() -> void:
	_play("tick")


func play_fanfare() -> void:
	_play("fanfare")
