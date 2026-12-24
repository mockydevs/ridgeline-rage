class_name GraphicsBudget
extends RefCounted
## GPU samples arrive four times a second. Wait for sustained pressure and recover slowly
## to avoid repeatedly reallocating buffers on the edge of a busy stretch.

const STEP: int = 5
const MIN_SCALE: int = 60
const BUSY_SAMPLES: int = 6
const LIGHT_SAMPLES: int = 16
const SETTLE_SAMPLES: int = 8

var scale: int
var _ceiling: int
var _target_ms: float
var _busy: int = 0
var _light: int = 0
var _settle: int = SETTLE_SAMPLES


func _init(ceiling: int, fps: int) -> void:
	_ceiling = ceiling
	scale = ceiling
	_target_ms = 1000.0 / (fps if fps > 0 else 60)


## A slow simulation alone must never lower resolution. No GPU timing means no adjustment.
func sample(gpu_ms: float) -> bool:
	if _settle > 0:
		_settle -= 1
		return false
	if not is_finite(gpu_ms) or gpu_ms <= 0.0 or gpu_ms > 250.0:
		_busy = 0
		_light = 0
		return false
	_busy = _busy + 1 if gpu_ms > _target_ms * 0.98 else 0
	_light = _light + 1 if gpu_ms < _target_ms * 0.72 else 0
	if _busy >= BUSY_SAMPLES and scale > MIN_SCALE:
		scale = maxi(MIN_SCALE, scale - STEP)
	elif _light >= LIGHT_SAMPLES and scale < _ceiling:
		scale = mini(_ceiling, scale + STEP)
	else:
		return false
	_busy = 0
	_light = 0
	_settle = SETTLE_SAMPLES
	return true
