class_name Sfx
extends Node
## Efeitos sonoros e música ambiente sintetizados por código.

const RATE := 22050
const MUSIC_RATE := 22050
const MUSIC_SECONDS := 48.0

var sound_on := true
var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _music := AudioStreamPlayer.new()
var _music_stream: AudioStreamWAV
var _music_task := -1
var _music_data := PackedByteArray()
var _music_wanted := false


func _ready() -> void:
	for i in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_music.volume_db = -9.0
	add_child(_music)
	_streams["select"] = _make(_select_sample, 0.07)
	_streams["match"] = _make(_match_sample, 0.55)
	_streams["invalid"] = _make(_invalid_sample, 0.14)
	_streams["shuffle"] = _make(_shuffle_sample, 0.45)
	_streams["win"] = _make(_win_sample, 1.6)
	_streams["undo"] = _make(_undo_sample, 0.12)


func play(name: String) -> void:
	if not sound_on or not _streams.has(name):
		return
	for p in _players:
		if not p.playing:
			p.stream = _streams[name]
			p.play()
			return
	_players[0].stream = _streams[name]
	_players[0].play()


func set_music(on: bool) -> void:
	_music_wanted = on
	if not on:
		_music.stop()
		return
	if _music_stream:
		if not _music.playing:
			_music.play()
		return
	if _music_task == -1:
		_music_task = WorkerThreadPool.add_task(_render_music)


func _process(_delta: float) -> void:
	if _music_task != -1 and WorkerThreadPool.is_task_completed(_music_task):
		WorkerThreadPool.wait_for_task_completion(_music_task)
		_music_task = -1
		_music_stream = AudioStreamWAV.new()
		_music_stream.format = AudioStreamWAV.FORMAT_16_BITS
		_music_stream.mix_rate = MUSIC_RATE
		_music_stream.data = _music_data
		_music_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		_music_stream.loop_end = _music_data.size() / 2
		_music.stream = _music_stream
		if _music_wanted:
			_music.play()


func _make(fn: Callable, seconds: float) -> AudioStreamWAV:
	var n := int(RATE * seconds)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var v: float = clamp(fn.call(float(i) / RATE), -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 32000))
	var st := AudioStreamWAV.new()
	st.format = AudioStreamWAV.FORMAT_16_BITS
	st.mix_rate = RATE
	st.data = data
	return st


# --- Timbres ---

static func _tone(t: float, f: float, decay: float) -> float:
	return sin(TAU * f * t) * exp(-t * decay)


## Batida de peça de madeira/marfim: ruído curto filtrado + corpo grave.
static func _clack(t: float, pitch: float) -> float:
	var noise := sin(t * 91234.7 + sin(t * 3711.3) * 40.0)
	return (noise * exp(-t * 180.0) * 0.5 + _tone(t, pitch, 60.0) * 0.6 + _tone(t, pitch * 2.7, 90.0) * 0.25)


func _select_sample(t: float) -> float:
	return _clack(t, 1150.0) * 0.55


func _invalid_sample(t: float) -> float:
	return (_tone(t, 150.0, 30.0) + _tone(t, 110.0, 25.0) * 0.6) * 0.5


func _undo_sample(t: float) -> float:
	return _clack(t, 820.0) * 0.45


func _match_sample(t: float) -> float:
	var v := _clack(t, 980.0) * 0.5
	if t > 0.06:
		var u := t - 0.06
		v += (_tone(u, 1046.5, 7.0) + _tone(u, 1568.0, 9.0) * 0.6 + _tone(u, 2093.0, 12.0) * 0.25) * 0.28
	return v


func _shuffle_sample(t: float) -> float:
	var v := 0.0
	for k in 7:
		var s := t - k * 0.055
		if s > 0.0:
			v += _clack(s, 900.0 + 90.0 * (k % 3)) * 0.3
	return v


func _win_sample(t: float) -> float:
	var notes := [523.25, 659.25, 783.99, 1046.5, 1318.5]
	var v := 0.0
	for k in notes.size():
		var s := t - k * 0.13
		if s > 0.0:
			v += (_tone(s, notes[k], 3.0) + _tone(s, notes[k] * 2.0, 5.0) * 0.3) * 0.22
	return v


## Música calma: pulsos de notas pentatônicas sobre um acorde suave.
func _render_music() -> void:
	var n := int(MUSIC_RATE * MUSIC_SECONDS)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var scale := [261.63, 293.66, 329.63, 392.0, 440.0, 523.25, 587.33, 659.25]
	var chords := [[130.81, 196.0, 261.63], [110.0, 164.81, 220.0], [146.83, 220.0, 293.66], [98.0, 146.83, 196.0]]
	# Acordes de fundo (12 s cada, com entrada e saída suaves).
	var chord_len := MUSIC_SECONDS / chords.size()
	for i in n:
		var t := float(i) / MUSIC_RATE
		var ci := int(t / chord_len) % chords.size()
		var local := fmod(t, chord_len)
		var env: float = min(1.0, local / 2.0) * min(1.0, (chord_len - local) / 2.0)
		var v := 0.0
		for f in chords[ci]:
			v += sin(TAU * f * t) * 0.05 + sin(TAU * f * 2.003 * t) * 0.015
		buf[i] = v * env
	# Notas dedilhadas.
	var t0 := 0.5
	while t0 < MUSIC_SECONDS - 2.5:
		var f: float = scale[rng.randi_range(0, scale.size() - 1)]
		var start := int(t0 * MUSIC_RATE)
		var length := int(2.4 * MUSIC_RATE)
		for k in length:
			if start + k >= n:
				break
			var s := float(k) / MUSIC_RATE
			buf[start + k] += (sin(TAU * f * s) + sin(TAU * f * 2.0 * s) * 0.25) * exp(-s * 2.2) * 0.12
		t0 += rng.randf_range(0.6, 1.4)
	_music_data.resize(n * 2)
	for i in n:
		_music_data.encode_s16(i * 2, int(clamp(buf[i], -1.0, 1.0) * 30000))
