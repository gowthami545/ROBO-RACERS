extends Node
## Procedural audio synthesizer for futuristic engine loops, tire screech, and race SFX.

const SAMPLE_RATE := 22050

var _sfx_players: Array[AudioStreamPlayer] = []
var _streams: Dictionary = {}


func _ready() -> void:
	for i in range(6):
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_sfx_players.append(p)

	_streams["countdown"] = _build_tone_wav(520.0, 0.16, 0.35, 0.0)
	_streams["go"] = _build_chord_wav([523.25, 659.25, 1046.5], 0.38, 0.42)
	_streams["checkpoint"] = _build_chirp_wav(680.0, 1020.0, 0.14, 0.28)
	_streams["lap"] = _build_chord_wav([587.33, 880.0, 1174.66], 0.32, 0.38)
	_streams["finish"] = _build_arpeggio_wav([523.25, 659.25, 783.99, 1046.5], 0.11, 0.42)
	_streams["ui_click"] = _build_chirp_wav(900.0, 1250.0, 0.05, 0.22)
	_streams["boost"] = _build_chirp_wav(220.0, 740.0, 0.28, 0.32)
	_streams["gearshift"] = _build_chirp_wav(220.0, 95.0, 0.075, 0.26)
	_streams["emp"] = _build_chirp_wav(980.0, 140.0, 0.38, 0.40)
	_streams["engine_loop"] = _build_engine_loop_wav()
	_streams["tire_loop"] = _build_tire_loop_wav()


func _exit_tree() -> void:
	for p in _sfx_players:
		if is_instance_valid(p):
			p.stop()
			p.stream = null
	_sfx_players.clear()
	_streams.clear()


func play_sfx(sfx_name: String, volume_db: float = -4.0, pitch: float = 1.0) -> void:
	if not _streams.has(sfx_name):
		return
	var player := _get_free_player()
	player.stream = _streams[sfx_name]
	player.volume_db = volume_db
	player.pitch_scale = pitch
	player.play()


func get_engine_stream() -> AudioStreamWAV:
	return _streams["engine_loop"]


func get_tire_stream() -> AudioStreamWAV:
	return _streams["tire_loop"]


func _get_free_player() -> AudioStreamPlayer:
	for p in _sfx_players:
		if not p.playing:
			return p
	return _sfx_players[0]


func _samples_to_wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in range(samples.size()):
		var clamped := clampf(samples[i], -1.0, 1.0)
		var pcm := int(round(clamped * 32767.0))
		data.encode_s16(i * 2, pcm)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav


func _build_tone_wav(freq: float, duration: float, amp: float, slide: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		var env := minf(1.0, t * 25.0) * pow(1.0 - t, 1.4)
		var f := freq + slide * t
		phase += TAU * f / float(SAMPLE_RATE)
		var s := sin(phase) * 0.7 + sin(phase * 2.0) * 0.25 + sin(phase * 0.5) * 0.15
		samples[i] = s * env * amp
	return _samples_to_wav(samples)


func _build_chirp_wav(f_start: float, f_end: float, duration: float, amp: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		var env := minf(1.0, t * 30.0) * pow(1.0 - t, 1.5)
		var f := lerpf(f_start, f_end, t)
		phase += TAU * f / float(SAMPLE_RATE)
		samples[i] = (sin(phase) * 0.75 + sin(phase * 2.0) * 0.25) * env * amp
	return _samples_to_wav(samples)


func _build_chord_wav(freqs: Array, duration: float, amp: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in range(count):
		var t := float(i) / float(count)
		var env := minf(1.0, t * 20.0) * pow(1.0 - t, 1.3)
		var mix := 0.0
		var time_s := float(i) / float(SAMPLE_RATE)
		for f_val in freqs:
			var f := float(f_val)
			mix += sin(TAU * f * time_s)
		samples[i] = (mix / float(freqs.size())) * env * amp
	return _samples_to_wav(samples)


func _build_arpeggio_wav(freqs: Array, note_len: float, amp: float) -> AudioStreamWAV:
	var note_samples := int(SAMPLE_RATE * note_len)
	var total := note_samples * freqs.size() + int(SAMPLE_RATE * 0.2)
	var samples := PackedFloat32Array()
	samples.resize(total)
	for n in range(freqs.size()):
		var f := float(freqs[n])
		var start_idx := n * note_samples
		var len_idx := total - start_idx
		for i in range(len_idx):
			var t := float(i) / float(len_idx)
			var env := minf(1.0, float(i) / 250.0) * pow(1.0 - t, 1.8)
			var time_s := float(i) / float(SAMPLE_RATE)
			samples[start_idx + i] += (sin(TAU * f * time_s) * 0.7 + sin(TAU * f * 2.0 * time_s) * 0.2) * env * amp * 0.6
	return _samples_to_wav(samples)


func _build_engine_loop_wav() -> AudioStreamWAV:
	# Seamless integer-cycle asymmetric combustion exhaust + sub-octave growl
	var duration := 0.5  # 32 full cycles at 64 Hz -> seamless loop
	var count := int(round(SAMPLE_RATE * duration))
	var samples := PackedFloat32Array()
	samples.resize(count)
	var prev := 0.0
	for i in range(count):
		var cyc_pos := fmod(float(i) * 32.0 / float(count), 1.0)
		var cyc_idx := int(float(i) * 32.0 / float(count))
		var jitter := 0.88 + 0.07 * sin(float(cyc_idx) * 2.3) + 0.05 * cos(float(cyc_idx) * 4.7)
		var comb := exp(-cyc_pos * 4.4) * (
			sin(TAU * cyc_pos) * 0.56 +
			sin(TAU * 2.0 * cyc_pos) * 0.34 +
			sin(TAU * 3.0 * cyc_pos) * 0.18 +
			sin(TAU * 4.5 * cyc_pos) * 0.10
		)
		var sub := sin(TAU * 16.0 * (float(i) / float(count))) * 0.24
		var raw := clampf(tanh((comb * jitter + sub) * 1.45), -0.95, 0.95)
		prev = lerpf(prev, raw, 0.72)
		samples[i] = prev * 0.65
	return _samples_to_wav(samples, true)


func _build_tire_loop_wav() -> AudioStreamWAV:
	# Seamless filtered noise + resonant squeal for tire skid/drift
	var duration := 0.5
	var count := int(round(SAMPLE_RATE * duration))
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42069
	var prev := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		var white := rng.randf_range(-1.0, 1.0)
		var lp := lerpf(prev, white, 0.32)
		prev = lp
		var squeal := sin(TAU * 460.0 * t) * 0.22 + sin(TAU * 710.0 * t) * 0.14
		# Crossfade ends for click-free loop
		var fade := 1.0
		if t < 0.05:
			fade = t / 0.05
		elif t > 0.95:
			fade = (1.0 - t) / 0.05
		samples[i] = (lp * 0.45 + squeal) * fade * 0.55
	return _samples_to_wav(samples, true)
