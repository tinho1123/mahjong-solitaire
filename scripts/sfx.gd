class_name Sfx
extends Node
## Efeitos sonoros e música ambiente sintetizados por código.

const RATE := 22050
const MUSIC_RATE := 22050

var sound_on := true
var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _music := AudioStreamPlayer.new()
var _music_streams := {}
var _track := 0
var _rendering_track := 0
var _music_task := -1
var _music_data := PackedByteArray()
var _music_wanted := false


func _ready() -> void:
	for i in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_music.volume_db = -7.0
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


## Liga/desliga a música. track: 0 = Jardim (alegre), 1 = Noite (calma).
func set_music(on: bool, track := -1) -> void:
	if track >= 0 and track != _track:
		_track = track
		if _music_streams.has(track):
			_music.stream = _music_streams[track]
			if on:
				_music.play()
	_music_wanted = on
	if not on:
		_music.stop()
		return
	if _music_streams.has(_track):
		if _music.stream != _music_streams[_track]:
			_music.stream = _music_streams[_track]
		if not _music.playing:
			_music.play()
		return
	if _music_task == -1:
		_rendering_track = _track
		_music_task = WorkerThreadPool.add_task(_render_music.bind(_track))


func _process(_delta: float) -> void:
	if _music_task != -1 and WorkerThreadPool.is_task_completed(_music_task):
		WorkerThreadPool.wait_for_task_completion(_music_task)
		_music_task = -1
		var st := AudioStreamWAV.new()
		st.format = AudioStreamWAV.FORMAT_16_BITS
		st.mix_rate = MUSIC_RATE
		st.data = _music_data
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		st.loop_end = _music_data.size() / 2
		_music_streams[_rendering_track] = st
		if _music_wanted:
			set_music(true)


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


## Corda dedilhada (Karplus-Strong) somada ao buffer.
static func _pluck(buf: PackedFloat32Array, start: int, freq: float, seconds: float, gain: float, rng: RandomNumberGenerator) -> void:
	var period := int(MUSIC_RATE / freq)
	if period < 2:
		return
	var ring := PackedFloat32Array()
	ring.resize(period)
	for k in period:
		ring[k] = rng.randf_range(-1.0, 1.0)
	var n := int(seconds * MUSIC_RATE)
	var idx := 0
	var decay := 0.4985
	for k in n:
		var p := start + k
		if p >= buf.size():
			break
		var nxt := (idx + 1) % period
		var v: float = (ring[idx] + ring[nxt]) * decay
		ring[idx] = v
		buf[p] += v * gain
		idx = nxt


## Duas faixas no estilo pentatônico, com melodia em frases, baixo,
## acorde suave de fundo e um eco curto.
func _render_music(track: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026 + track * 17
	var bpm := 84.0 if track == 0 else 66.0
	var beat := 60.0 / bpm
	var bars := 16
	var seconds := bars * 4 * beat
	var n := int(MUSIC_RATE * seconds)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var root := 196.0 if track == 0 else 220.0
	# Escala pentatônica (maior na faixa 0, menor na 1), duas oitavas.
	var steps := [0, 2, 4, 7, 9] if track == 0 else [0, 3, 5, 7, 10]
	var scale: Array = []
	for octave in 3:
		for st in steps:
			scale.append(root * pow(2.0, octave + st / 12.0))
	var progression := [0, 3, 4, 2] if track == 0 else [0, 2, 3, 1]
	var degree := 5
	for bar in bars:
		var chord_root: int = progression[bar % progression.size()]
		var bar_start := bar * 4 * beat
		# Baixo: tônica do acorde no 1º tempo e quinta no 3º.
		_pluck(buf, int(bar_start * MUSIC_RATE), scale[chord_root] / 2.0, 3.0, 0.22, rng)
		_pluck(buf, int((bar_start + 2 * beat) * MUSIC_RATE), scale[(chord_root + 3) % 5] / 2.0, 2.5, 0.14, rng)
		# Melodia: frases de 4 compassos, a última nota volta para a tônica.
		var rhythm: Array = [[0, 1, 2, 3], [0, 1.5, 2, 3], [0, 0.5, 1, 2, 3], [0, 2]][rng.randi_range(0, 3)]
		if bar % 4 == 3:
			rhythm = [0, 2]
		for b in rhythm:
			degree = clamp(degree + rng.randi_range(-2, 2), 2, scale.size() - 2)
			if bar % 4 == 3 and b == 2:
				degree = 5
			var t: float = bar_start + b * beat
			_pluck(buf, int(t * MUSIC_RATE), scale[degree], 2.2, 0.2, rng)
		# Fundo: acorde de senos bem baixo.
		var c_start := int(bar_start * MUSIC_RATE)
		var c_len := int(4 * beat * MUSIC_RATE)
		for k in c_len:
			var tt := float(k) / MUSIC_RATE
			var env: float = min(1.0, tt / 0.8) * min(1.0, (4 * beat - tt) / 0.8)
			var v := 0.0
			for off in [0, 2, 4]:
				v += sin(TAU * scale[chord_root + off] * 0.5 * tt)
			buf[c_start + k] += v * 0.018 * env
	# Eco curto.
	var delay := int(0.33 * MUSIC_RATE)
	for i in range(delay, n):
		buf[i] += buf[i - delay] * 0.28
	_music_data.resize(n * 2)
	for i in n:
		_music_data.encode_s16(i * 2, int(clamp(buf[i] * 2.1, -1.0, 1.0) * 30000))
