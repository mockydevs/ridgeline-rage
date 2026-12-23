class_name SurfaceSpec
extends Resource
## How one kind of ground behaves under a tyre.

@export var id: StringName = &"hardpack"
@export var grip: float = 0.85 ## peak friction coefficient
@export var sliding_grip: float = 0.75 ## fraction of peak grip kept when fully sliding
@export var slip_scale: float = 1.0 ## >1 moves the grip peak to higher slip (loose ground)
@export var rolling_resistance: float = 0.02 ## coefficient on wheel load
@export var color: Color = Color(0.5, 0.42, 0.32)
