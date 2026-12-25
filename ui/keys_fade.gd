class_name KeysFade
extends Node
## Lets a line of keys go once it has been read, and brings it back whenever it says something new.

const READ: float = 12.0 ## s it stays
const FADES: float = 1.5

var _line: Label
var _said: String = ""
var _left: float = 0.0


static func on(line: Label) -> KeysFade:
	var fade := KeysFade.new()
	fade.name = "KeysFade"
	fade._line = line
	line.add_child(fade)
	return fade


## A key that asks for the line: gone, it comes back; there, it goes.
func toggle() -> void:
	_left = 0.0 if _left > 0.0 else READ + FADES


func _process(delta: float) -> void:
	if _line.text != _said:
		_said = _line.text
		_left = READ + FADES
	elif _line.is_visible_in_tree():
		_left = maxf(_left - delta, 0.0)
	_line.modulate.a = clampf(_left / FADES, 0.0, 1.0)
