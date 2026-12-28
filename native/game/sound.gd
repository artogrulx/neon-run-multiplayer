extends Node
# Sound effects and music, made from the same notes as the web game's Web Audio code.

const RATE := 22050

const SFX := {
	"horn": [["t", 370, 372, 0.17, "square", 0.2, 0.0], ["t", 466, 468, 0.17, "square", 0.18, 0.0], ["t", 370, 372, 0.17, "square", 0.2, 0.22], ["t", 466, 468, 0.17, "square", 0.18, 0.22]],
	"orb": [["t", 880, 1320, 0.12, "sine", 0.35, 0.0], ["t", 1320, 1760, 0.16, "sine", 0.28, 0.08]],
	"ring": [["t", 420, 1300, 0.28, "triangle", 0.4, 0.0], ["t", 840, 2000, 0.3, "sine", 0.2, 0.05]],
	"launch": [["t", 180, 900, 0.38, "saw", 0.2, 0.0], ["n", 0.3, 0.15, 2000, 0.0]],
	"land": [["t", 150, 45, 0.22, "sine", 0.6, 0.0], ["n", 0.12, 0.25, 400, 0.0]],
	"splash": [["n", 0.4, 0.4, 2200, 0.0], ["t", 420, 90, 0.28, "sine", 0.3, 0.0]],
	"boing": [["t", 260, 720, 0.16, "sine", 0.5, 0.0], ["t", 720, 260, 0.22, "sine", 0.4, 0.16]],
	"smash": [["n", 0.16, 0.4, 1100, 0.0], ["t", 190, 70, 0.14, "square", 0.16, 0.0]],
	"boom": [["n", 0.45, 0.6, 500, 0.0], ["t", 120, 35, 0.4, "saw", 0.35, 0.0]],
	"bump": [["n", 0.1, 0.3, 300, 0.0], ["t", 110, 60, 0.12, "square", 0.2, 0.0]],
	"siren": [["t", 740, 740, 0.22, "square", 0.1, 0.0], ["t", 980, 980, 0.22, "square", 0.1, 0.22], ["t", 740, 740, 0.22, "square", 0.1, 0.44], ["t", 980, 980, 0.22, "square", 0.1, 0.66]],
	"chat": [["t", 740, 990, 0.09, "sine", 0.22, 0.0], ["t", 990, 1240, 0.1, "sine", 0.18, 0.08]],
	"combo": [["t", 660, 990, 0.1, "square", 0.18, 0.0], ["t", 990, 1320, 0.14, "square", 0.18, 0.09]],
}

const MIN := [0, 3, 7, 10]
const MAJ := [0, 4, 7, 11]
const N := -99  # no bass note on this step
var TRACKS := [
	{"name": "City Drive", "bpm": 108, "prog": [[57, MIN], [53, MAJ], [48, MAJ], [55, MAJ]], "bass": [0, N, 0, 12, 0, N, 0, 7, 0, N, 0, 12, 0, N, 7, 5], "kick": [0, 4, 8, 12], "snare": [4, 12], "hat": [2, 6, 10, 14], "arp": [0, 2, 4, 6, 8, 10, 12, 14]},
	{"name": "Midnight Highway", "bpm": 92, "prog": [[50, MIN], [46, MAJ], [53, MAJ], [48, MAJ]], "bass": [0, N, N, N, 0, N, 7, N, 0, N, N, N, 12, N, 7, N], "kick": [0, 10], "snare": [8], "hat": [0, 2, 4, 6, 8, 10, 12, 14], "arp": [0, 3, 6, 8, 11, 14]},
	{"name": "Turbo Rush", "bpm": 132, "prog": [[52, MIN], [48, MAJ], [43, MAJ], [50, MAJ]], "bass": [0, 0, 12, 0, 0, 0, 12, 0, 0, 0, 12, 0, 0, 7, 5, 7], "kick": [0, 4, 8, 12], "snare": [4, 12], "hat": [1, 3, 5, 7, 9, 11, 13, 15], "arp": [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15]},
	{"name": "Merry Rizzmas", "file": "res://assets/song.mp3"},
]

var enabled := true  # the "Sound effects" setting
var volume := 0.6
var track := 0
var playing := false
var held := false
var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var _last := {}
var _cache := {}
var _music: AudioStreamPlayer
var _thread: Thread
var _loops := {}
var _custom: Array = []  # music files the player added

func _ready() -> void:
	for i in 14:
		var p := AudioStreamPlayer.new()
		p.volume_db = linear_to_db(0.32 * 1.6)
		add_child(p)
		_pool.append(p)
	_music = AudioStreamPlayer.new()
	_music.finished.connect(func() -> void:
		if playing and not _music.stream is AudioStreamWAV:
			step(1))
	add_child(_music)

# ---------------------------------------------------------------- effects
func sfx(name: String) -> void:
	var now := Time.get_ticks_msec()
	if now - _last.get(name, -999) < 70 or not SFX.has(name):
		return
	_last[name] = now
	_play(name, SFX[name])

func tone(f0: float, f1: float, dur: float, type := "sine", vol := 0.5, delay := 0.0) -> void:
	_play("t%d|%d|%.3f|%s|%.3f|%.3f" % [f0, f1, dur, type, vol, delay], [["t", f0, f1, dur, type, vol, delay]])

func noise(dur: float, vol := 0.4, freq := 1000.0) -> void:
	_play("n%.3f|%.3f|%d" % [dur, vol, freq], [["n", dur, vol, freq, 0.0]])

func _play(key: String, ops: Array) -> void:
	if not enabled:
		return
	if not _cache.has(key):
		_cache[key] = _render(ops)
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = _cache[key]
	p.play()

func _render(ops: Array) -> AudioStreamWAV:
	var length := 0.0
	for o in ops:
		length = maxf(length, (o[6] + o[3]) if o[0] == "t" else (o[4] + o[1]))
	var buf := PackedFloat32Array()
	buf.resize(int((length + 0.04) * RATE))
	for o in ops:
		if o[0] == "t":
			var f0: float = o[1]
			var f1: float = maxf(20, o[2])
			var dur: float = o[3]
			var at := int(o[6] * RATE)
			var phase := 0.0
			var n := int(dur * RATE)
			for i in n:
				var u := float(i) / n
				phase = fmod(phase + f0 * pow(f1 / f0, u) / RATE, 1.0)
				buf[at + i] += _wave(o[4], phase) * o[5] * pow(0.001 / o[5], u)
		else:
			var dur: float = o[1]
			var at := int(o[4] * RATE)
			var n := int(dur * RATE)
			var f := _biquad("band", o[3], 1.0)
			var x1 := 0.0
			var x2 := 0.0
			var y1 := 0.0
			var y2 := 0.0
			for i in n:
				var x := randf_range(-1, 1) * (1.0 - float(i) / n)
				var y: float = f[0] * x + f[1] * x1 + f[2] * x2 - f[3] * y1 - f[4] * y2
				x2 = x1
				x1 = x
				y2 = y1
				y1 = y
				buf[at + i] += y * o[2]
	return _wav(buf)

static func _wave(type: String, phase: float) -> float:
	match type:
		"square":
			return 1.0 if phase < 0.5 else -1.0
		"saw":
			return 2.0 * phase - 1.0
		"triangle":
			return 1.0 - 4.0 * absf(phase - 0.5)
	return sin(phase * TAU)

static func _biquad(kind: String, freq: float, q: float) -> Array:
	var w := TAU * minf(freq, RATE * 0.45) / RATE
	var alpha := sin(w) / (2.0 * q)
	var cw := cos(w)
	var b0: float
	var b1: float
	var b2: float
	if kind == "low":
		b0 = (1 - cw) / 2
		b1 = 1 - cw
		b2 = b0
	elif kind == "high":
		b0 = (1 + cw) / 2
		b1 = -(1 + cw)
		b2 = b0
	else:
		b0 = alpha
		b1 = 0
		b2 = -alpha
	var a0 := 1 + alpha
	return [b0 / a0, b1 / a0, b2 / a0, -2 * cw / a0, (1 - alpha) / a0]

static func _wav(buf: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(buf.size() * 2)
	for i in buf.size():
		bytes.encode_s16(i * 2, int(clampf(buf[i], -1, 1) * 32767))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = buf.size()
	return w

# ---------------------------------------------------------------- music
func names() -> Array:
	return TRACKS.map(func(t: Dictionary) -> String: return t.name) + _custom.map(func(t: Dictionary) -> String: return t.name)

func track_name() -> String:
	return names()[track % names().size()]

func play() -> void:
	playing = true
	_start()

func pause() -> void:
	playing = false
	_music.stop()

func toggle() -> void:
	if playing:
		pause()
	else:
		play()

func step(d: int) -> void:
	track = posmod(track + d, names().size())
	if playing:
		_start()

func hold(v: bool) -> void:
	held = v
	_music.stream_paused = v

func set_volume(v: float) -> void:
	volume = v
	_music.volume_db = linear_to_db(maxf(0.0001, v * v * 0.9))

func add_file(path: String) -> void:
	var stream: AudioStream = null
	match path.get_extension().to_lower():
		"mp3":
			var m := AudioStreamMP3.new()
			m.data = FileAccess.get_file_as_bytes(path)
			stream = m
		"ogg":
			stream = AudioStreamOggVorbis.load_from_file(path)
		"wav":
			stream = AudioStreamWAV.load_from_file(path)
	if stream == null:
		return
	_custom.append({"name": path.get_file().get_basename(), "stream": stream})
	track = names().size() - 1
	play()

func _start() -> void:
	_music.stop()
	set_volume(volume)
	if track >= TRACKS.size():
		_music.stream = _custom[track - TRACKS.size()].stream
		_music.play()
		return
	var t: Dictionary = TRACKS[track]
	if t.has("file"):
		_music.stream = load(t.file)
		_music.play()
	elif _loops.has(track):
		_music.stream = _loops[track]
		_music.play()
	elif _thread == null:
		_thread = Thread.new()
		_thread.start(_compose.bind(track))
	_music.stream_paused = held

func _compose(index: int) -> void:
	var loop := _wav(_song(TRACKS[index]), true)
	_done.call_deferred(index, loop)

func _done(index: int, loop: AudioStreamWAV) -> void:
	_thread.wait_to_finish()
	_thread = null
	_loops[index] = loop
	if playing:
		_start()

func _exit_tree() -> void:
	if _thread:
		_thread.wait_to_finish()

func _song(g: Dictionary) -> PackedFloat32Array:
	var step_len: float = 60.0 / g.bpm / 4.0
	var total := int(step_len * 64 * RATE)
	var buf := PackedFloat32Array()
	buf.resize(total)
	var send := PackedFloat32Array()
	send.resize(total)
	var rng := RandomNumberGenerator.new()
	for s in 64:
		var bar := (s >> 4) % 4
		var st := s % 16
		var root: int = g.prog[bar][0]
		var tones: Array = g.prog[bar][1]
		var at := int(s * step_len * RATE)
		if st in g.kick:
			var phase := 0.0
			var n := int(0.3 * RATE)
			for i in n:
				var u := float(i) / RATE
				phase += 150.0 * pow(42.0 / 150.0, minf(1.0, u / 0.12)) / RATE
				buf[(at + i) % total] += sin(phase * TAU) * 0.9 * pow(0.001 / 0.9, u / 0.3)
		if st in g.snare:
			_hiss(buf, at, 0.14, "band", 1900, 0.32, rng)
			_voice(buf, null, 0.0, at, 190.0, 0.08, "triangle", 0.18, 1500, 0.005, 0.02)
		if st in g.hat:
			_hiss(buf, at, 0.1 if st % 4 == 2 else 0.04, "high", 7500, 0.1 if st % 4 == 2 else 0.07, rng)
		if g.bass[st] != N:
			_voice(buf, null, 0.0, at, _midi(root - 12 + g.bass[st]), step_len * 0.92, "saw", 0.2, 700, 0.005, 0.04)
		if st in g.arp:
			var k := (s >> 1) % 8
			_voice(buf, send, 0.5, at, _midi(root + 12 + tones[k % 4] + (12 if k >= 4 else 0)), step_len * 1.6, "square", 0.05, 2600, 0.005, 0.08)
		if st == 0:
			for tn in [tones[0], tones[1], tones[2]]:
				for det in [-7.0, 7.0]:
					_voice(buf, null, 0.0, at, _midi(root + 12 + tn) * pow(2.0, det / 1200.0), step_len * 16, "saw", 0.018, 900, 0.5, 0.8)
	var d := int(step_len * 3 * RATE)
	var line := send.duplicate()
	for pass_no in 2:  # the echo wraps around the loop
		for i in total:
			line[i] = send[i] + line[posmod(i - d, total)] * 0.35
	for i in total:
		buf[i] = (buf[i] + line[posmod(i - d, total)]) * 0.8
	return buf

static func _midi(n: float) -> float:
	return 440.0 * pow(2.0, (n - 69) / 12.0)

static func _voice(buf: PackedFloat32Array, send: Variant, amount: float, at: int, freq: float, dur: float, type: String, vol: float, cut: float, att: float, rel: float) -> void:
	var f := _biquad("low", cut, 1.12)
	var n := int(dur * RATE)
	var total := buf.size()
	var phase := 0.0
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	var release := maxf(att, dur - rel)
	for i in n:
		var t := float(i) / RATE
		phase = fmod(phase + freq / RATE, 1.0)
		var x := _wave(type, phase)
		var y: float = f[0] * x + f[1] * x1 + f[2] * x2 - f[3] * y1 - f[4] * y2
		x2 = x1
		x1 = x
		y2 = y1
		y1 = y
		var env := t / att if t < att else (1.0 if t < release else maxf(0.0, 1.0 - (t - release) / maxf(0.001, dur - release)))
		var j := (at + i) % total
		buf[j] += y * env * vol
		if amount > 0.0:
			send[j] += y * env * vol * amount

static func _hiss(buf: PackedFloat32Array, at: int, dur: float, kind: String, freq: float, vol: float, rng: RandomNumberGenerator) -> void:
	var f := _biquad(kind, freq, 1.0)
	var n := int(dur * RATE)
	var total := buf.size()
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	for i in n:
		var x := rng.randf_range(-1, 1)
		var y: float = f[0] * x + f[1] * x1 + f[2] * x2 - f[3] * y1 - f[4] * y2
		x2 = x1
		x1 = x
		y2 = y1
		y1 = y
		buf[(at + i) % total] += y * vol * pow(0.001 / vol, float(i) / n)
