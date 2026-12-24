class_name ClubMusic
extends RefCounted
## The club's own songs, written and played by this file: nothing of anybody else's is in them.
## Rendered by audio/build_sounds.gd into loops of eight bars.

## name -> beats a minute.
const SONGS: Dictionary = {&"club_lake_house": 112.0, &"club_benga_night": 128.0}
const BARS: int = 8
const R: int = EngineSynth.RATE

var _rng := RandomNumberGenerator.new()
var _out := PackedFloat32Array()
var _beat: int = 0 ## samples


static func seconds(song: StringName) -> float:
	return BARS * 4 * 60.0 / float(SONGS[song])


func render(song: StringName) -> PackedFloat32Array:
	_rng.seed = hash(song)
	_beat = roundi(60.0 / float(SONGS[song]) * R)
	_out.resize(_beat * 4 * BARS)
	_out.fill(0.0)
	if song == &"club_lake_house":
		_lake_house()
	else:
		_benga_night()
	# Loud, and rounded off instead of clipped.
	var gain: float = 0.30 / maxf(EngineSynth.rms(_out), 1e-6)
	for i: int in _out.size():
		_out[i] = tanh(_out[i] * gain) * 0.92
	# Rounding off leans to one side; what is left of that is taken out again.
	var middle: float = 0.0
	for x: float in _out:
		middle += x
	middle /= _out.size()
	for i: int in _out.size():
		_out[i] = clampf(_out[i] - middle, -0.92, 0.92)
	return _out


## Slow and deep: four on the floor, a wooden bass that answers itself, warm chords after the beat.
func _lake_house() -> void:
	var chords: Array = [[57, 60, 64, 67], [53, 57, 60, 64], [48, 55, 60, 64], [55, 59, 62, 69]]
	var bass: Array = [[0, 0, 0.9], [1.5, 0, 0.7], [2.25, 12, 0.6], [2.75, 7, 0.8], [3.5, 0, 0.6]]
	var tune: Array = [[0.5, 76], [1.25, 79], [2.0, 81], [2.75, 79], [3.5, 76], [4.75, 74], [5.5, 72], [6.25, 74], [7.0, 69]]
	for bar: int in BARS:
		var chord: Array = chords[bar / 2 % 4]
		for beat: int in 4:
			_kick(bar * 4 + beat, 1.0)
			_hat(bar * 4 + beat + 0.5, 0.05, 0.42)
			if beat % 2 == 1:
				_clap(bar * 4 + beat, 0.55)
			for part: int in 4:
				_hat(bar * 4 + beat + part * 0.25 + (0.03 if part % 2 else 0.0), 0.016, 0.15 + 0.08 * float(part == 2))
		for stab: float in [0.5, 1.75, 3.0]:
			for note: int in chord:
				_keys(bar * 4 + stab, note, 0.55, 0.11)
		for hit: Array in bass:
			_log_drum(bar * 4 + float(hit[0]), int(chord[0]) - 24 + int(hit[1]), float(hit[2]))
		if bar % 4 >= 2:
			if bar % 2 == 0:
				for note: Array in tune:
					_string(bar * 4 + float(note[0]), int(note[1]), 0.6, 0.20)
	for at: Array in [[14.0, 62], [15.0, 57], [15.5, 57], [30.0, 62], [30.5, 65], [31.0, 57], [31.5, 60]]:
		_conga(float(at[0]), int(at[1]), 0.5)


## Quick and bright: two guitars that chase each other over a walking bass.
func _benga_night() -> void:
	var roots: Array = [48, 53, 55, 48]
	var lead: Array = [[0, 76], [0.5, 79], [0.75, 76], [1.25, 74], [1.5, 72], [2, 74], [2.5, 76], [3, 72], [3.25, 69], [3.5, 67]]
	var answer: Array = [[0, 81], [0.25, 79], [0.75, 76], [1, 79], [1.5, 76], [2, 74], [2.25, 72], [2.75, 74], [3.25, 72], [3.5, 69]]
	for bar: int in BARS:
		var root: int = roots[bar / 2 % 4]
		for beat: int in 4:
			_kick(bar * 4 + beat, 0.9)
			_hat(bar * 4 + beat + 0.5, 0.035, 0.45)
			_hat(bar * 4 + beat + 0.25, 0.012, 0.18)
			_hat(bar * 4 + beat + 0.75, 0.012, 0.22)
			_log_drum(bar * 4 + beat, root - 12 + [0, 4, 7, 9][beat], 0.8)
			_log_drum(bar * 4 + beat + 0.5, root - 12 + [0, 7, 4, 7][beat], 0.45)
			for part: int in 4: # the second guitar, rolling chords
				_string(bar * 4 + beat + part * 0.25, root + 12 + [0, 7, 4, 7][part], 0.18, 0.10)
		_clap(bar * 4 + 1.0, 0.4)
		_clap(bar * 4 + 3.0, 0.4)
		_clap(bar * 4 + 3.5, 0.25)
		for note: Array in (lead if bar % 2 == 0 else answer):
			_string(bar * 4 + float(note[0]), int(note[1]) + (5 if bar / 2 % 4 == 1 else 0), 0.35, 0.26)
		_conga(bar * 4 + 1.75, 60, 0.4)
		_conga(bar * 4 + 2.5, 64, 0.35)


static func _hz(note: int) -> float:
	return 440.0 * pow(2.0, (note - 69) / 12.0)


func _add(at: float, sound: PackedFloat32Array, loud: float) -> void:
	var from: int = roundi(at * _beat)
	for i: int in sound.size():
		_out[(from + i) % _out.size()] += sound[i] * loud


static var _made: Dictionary = {}


## Every sound is made once and laid down as often as it is wanted.
func _once(key: String, length: float, wave: Callable) -> PackedFloat32Array:
	if not _made.has(key):
		var sound := PackedFloat32Array()
		sound.resize(int(length * R))
		for i: int in sound.size():
			sound[i] = wave.call(float(i) / R)
		_made[key] = sound
	return _made[key]


func _kick(at: float, loud: float) -> void:
	_add(at, _once("kick", 0.32, func(t: float) -> float:
		return sin(TAU * (47.0 * t + 95.0 * 0.028 * (1.0 - exp(-t / 0.028)))) * exp(-t / 0.13) * 1.3 + _rng.randf_range(-0.3, 0.3) * exp(-t / 0.002)), loud)


func _hat(at: float, decay: float, loud: float) -> void:
	var last: Array[float] = [0.0]
	_add(at, _once("hat%.3f" % decay, decay * 5.0, func(t: float) -> float:
		var now: float = _rng.randf_range(-1.0, 1.0)
		var high: float = now - last[0]
		last[0] = now
		return high * 0.6 * exp(-t / decay)), loud)


func _clap(at: float, loud: float) -> void:
	if not _made.has("clap"):
		var raw: PackedFloat32Array = EngineSynth.biquad(EngineSynth.noise(int(0.25 * R), _rng), EngineSynth.band_pass(1500.0, 1.1))
		for i: int in raw.size():
			var t: float = float(i) / R
			var hands: float = 0.0
			for late: float in [0.0, 0.011, 0.023]:
				if t >= late:
					hands = maxf(hands, exp(-(t - late) / (0.006 if late < 0.02 else 0.07)))
			raw[i] *= hands * 2.6
		_made["clap"] = raw
	_add(at, _made["clap"], loud)


## A struck hollow log: the pitch falls into the note.
func _log_drum(at: float, note: int, loud: float) -> void:
	var hz: float = _hz(note)
	_add(at, _once("log%d" % note, 0.55, func(t: float) -> float:
		var turn: float = TAU * (hz * t + hz * 0.9 * 0.018 * (1.0 - exp(-t / 0.018)))
		return tanh((sin(turn) + 0.35 * sin(turn * 2.0) * exp(-t / 0.08)) * 1.6) * exp(-t / 0.20) * minf(t / 0.003, 1.0) * minf((0.55 - t) / 0.02, 1.0)), loud * 0.75)


func _keys(at: float, note: int, length: float, loud: float) -> void:
	var hz: float = _hz(note)
	_add(at, _once("keys%d" % note, length, func(t: float) -> float:
		var bell: float = sin(TAU * hz * 2.0 * t) * exp(-t / 0.10)
		return (sin(TAU * hz * t + bell * 1.1) + 0.4 * sin(TAU * hz * 1.004 * t)) * exp(-t / 0.26) * minf(t / 0.004, 1.0) * minf((length - t) / 0.03, 1.0)), loud)


## A plucked guitar string (Karplus and Strong).
func _string(at: float, note: int, length: float, loud: float) -> void:
	var key: String = "string%d_%.2f" % [note, length]
	if not _made.has(key):
		var period: int = maxi(roundi(R / _hz(note)), 2)
		var sound := PackedFloat32Array()
		sound.resize(int((length + 0.12) * R))
		var soft: float = 0.0
		for i: int in sound.size():
			if i < period:
				soft = lerpf(_rng.randf_range(-1.0, 1.0), soft, 0.35)
				sound[i] = soft
			else:
				sound[i] = (sound[i - period] * 0.52 + sound[maxi(i - period - 1, 0)] * 0.48) * 0.9965
		for i: int in sound.size():
			sound[i] *= minf(float(sound.size() - i) / (0.1 * R), 1.0)
		_made[key] = sound
	_add(at, _made[key], loud * 1.5)


func _conga(at: float, note: int, loud: float) -> void:
	var hz: float = _hz(note - 7)
	_add(at, _once("conga%d" % note, 0.3, func(t: float) -> float:
		return (sin(TAU * hz * (t + 0.006 * (1.0 - exp(-t / 0.01)))) * exp(-t / 0.09) + _rng.randf_range(-0.5, 0.5) * exp(-t / 0.004)) * minf(t / 0.001, 1.0)), loud)
