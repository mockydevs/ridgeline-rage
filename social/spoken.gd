class_name Spoken
extends RefCounted
## The short Swahili calls of the market, sound by sound, so that the mouth moves as the words do.
## Swahili is written as it is spoken: ' stands before the stressed vowel, . is a short pause.
## Nothing is heard yet: a recording named file_name() in assets/audio is played as soon as there is one.

const LINES: Dictionary = {
	&"karibu": "k a r 'i b u",
	&"karibu_tena": "k a r 'i b u . t 'e n a",
	&"karibu_mteja": "k a r 'i b u . m t 'e j a . n j 'o o",
	&"asante": "a s 'a n t e",
	&"asante_tena": "a s 'a n t e . k a r 'i b u . t 'e n a",
	&"nzuri": "n z 'u r i . s 'a n a . a s 'a n t e",
	&"haya": "h 'a y a",
	&"ai": "'a i i . j a m 'a a n i",
	&"bei": "b 'e i . n i . h 'i y o",
	&"freshi": "f r 'e sh i . l 'e o . f r 'e sh i",
}

## s that each sound takes.
const SOUNDS: Dictionary = {"a": 0.105, "e": 0.100, "i": 0.092, "o": 0.105, "u": 0.092, "y": 0.060, "l": 0.060, "r": 0.030, "m": 0.075, "n": 0.068, "b": 0.060, "d": 0.050, "j": 0.080, "k": 0.070, "t": 0.066, "s": 0.105, "sh": 0.105, "z": 0.080, "f": 0.085, "h": 0.070, ".": 0.090}
const VOWELS: String = "aeiou"

static var _plans: Dictionary = {}


static func file_name(line: StringName, who: StringName) -> String:
	return "voice_%s_%s.wav" % [who, line]


## The sounds of a line one after the other: [sound, starts, ends (s), stressed].
static func plan(line: StringName) -> Array:
	if _plans.has(line):
		return _plans[line]
	var parts: PackedStringArray = String(LINES[line]).split(" ")
	var result: Array = []
	var at: float = 0.03
	for n: int in parts.size():
		var stressed: bool = parts[n].begins_with("'")
		var sound: String = parts[n].trim_prefix("'")
		var takes: float = SOUNDS[sound]
		if stressed:
			takes *= 1.55
		# The last vowel before a pause is drawn out.
		if VOWELS.contains(sound) and (n == parts.size() - 1 or parts[n + 1] == "."):
			takes *= 1.45
		result.append([sound, at, at + takes, stressed])
		at += takes
	_plans[line] = result
	return result


static func seconds(line: StringName) -> float:
	return plan(line)[-1][2] + 0.10


## How far the mouth is open at that moment, 0 to 1.
static func opening(line: StringName, time: float) -> float:
	for part: Array in plan(line):
		if time >= part[1] and time < part[2]:
			var open: float = {"a": 0.95, "e": 0.7, "o": 0.65, "i": 0.4, "u": 0.35, "h": 0.5, "l": 0.35, "n": 0.2, "r": 0.35, "k": 0.3, "y": 0.35}.get(part[0], 0.08)
			return open * (1.12 if part[3] else 0.9)
	return 0.0
