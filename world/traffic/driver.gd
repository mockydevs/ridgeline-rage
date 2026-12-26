class_name TrafficDriver
extends RefCounted
## How somebody behind a wheel chooses to speed up or brake.

const COMFORT: float = 2.0 ## m/s^2 of braking a driver is happy with
const LATE: float = 1.0 ## m kept in hand when braking hard
const AT_THE_WHEELS: float = 0.85 ## of the engine's power


## Intelligent driver model, hardened: with `room` m clear ahead, something there doing `their`
## m/s (negative: coming this way), `wanted` the speed wished for, `rest` the gap kept when standing.
static func toward(v: float, wanted: float, accel: float, hardest: float, room: float, their: float,
		headway: float, rest: float) -> float:
	var free: float = accel * (1.0 - pow(v / maxf(wanted, 0.5), 4.0))
	var want: float = rest + maxf(v * headway + v * (v - their) / (2.0 * sqrt(accel * COMFORT)), 0.0)
	var a: float = free - accel * pow(want / maxf(room, 0.1), 2.0)
	var closing: float = v - their
	if closing > 0.0:
		var needed: float = closing * closing / (2.0 * maxf(room - LATE, 0.2))
		if needed > COMFORT:
			a = minf(a, -needed * 1.2)
	return clampf(a, -hardest, accel)


## Speed wished for on a stretch: the kind's pace, the bend, and the hill for heavy vehicles.
static func wanted(kind: VehicleKinds.Kind, road: StringName, radius: float, grade: float) -> float:
	var v: float = kind.pace * float(VehicleKinds.PACE.get(road, 0.5))
	if grade > 0.0:
		# No faster up the hill than the engine can lift the weight, rolling included.
		v = minf(v, kind.power * AT_THE_WHEELS / (kind.gross * 9.81 * (grade + 0.012)))
	else:
		# This escarpment is taken carefully on the way down, most of all with a load behind.
		v *= 1.0 - minf(-grade * (1.0 + 3.0 * kind.descent), 0.4)
	return minf(v, sqrt(kind.sideways * radius))
