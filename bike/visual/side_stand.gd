class_name SideStand
extends MeshInstance3D
## The prop a parked motorbike leans on, on its left: a part of every bike, folded back along the frame
## while it is ridden. Its mesh is made standing, for level ground right under the wheels.

const LEANS: float = 0.17 ## rad to the left when the bike stands on it
const REACHES := Vector3(-0.17, 0.0, -0.03) ## m out and forwards from its hinge, where its foot stands
## m a parked bike stands higher than it is set to, its springs rid of the rider: the foot reaches so much further.
const UNLADEN: float = BikeBoarding.RISES
const FOLDED := Vector3(-0.10, 0.05, 1.0) ## which way it points when folded

var out: float = 0.0: ## 0 folded away, 1 on the ground
	set(value):
		out = value
		_put()

var _made: Vector3 ## from the hinge to the foot, as the mesh is
var _way: Vector3 ## the same for the ground it stands on


## Where it hangs, in the bike's space.
static func hinge(at: BikeLayout) -> Vector3:
	return Vector3(-0.136, at.pivot.y - 0.075, at.pivot.z - 0.03)


## From the hinge to the foot. ground: its height in the bike's space, in the middle.
static func reach(from: Vector3, ground: float) -> Vector3:
	var foot := Vector3(from.x + REACHES.x, 0.0, from.z + REACHES.z)
	foot.y = ground - foot.x * tan(LEANS)
	return foot - from


## In the bike's space, like every part.
static func shape(kit: MeshKit, metal: Material, from: Vector3) -> void:
	var foot: Vector3 = from + reach(from, 0.0)
	kit.rod(metal, from, foot, 0.012, 8)
	if kit.detail < 2:
		kit.box(metal, foot + Vector3.UP * 0.006, Vector3(0.05, 0.012, 0.06), Basis(Vector3.BACK, -LEANS), 0.002)


## Sets it to the height of the ground in the bike's space, in the middle.
func prop(ground: float) -> void:
	_made = reach(position, 0.0)
	_way = reach(position, ground - UNLADEN)
	_put()


func _put() -> void:
	if _way == Vector3.ZERO:
		return
	cast_shadow = SHADOW_CASTING_SETTING_ON if out > 0.0 else SHADOW_CASTING_SETTING_OFF
	var along: Vector3 = _made.normalized()
	var more: float = _way.length() / _made.length() - 1.0
	var longer := Basis(Vector3.RIGHT + along * along.x * more, Vector3.UP + along * along.y * more,
			Vector3.BACK + along * along.z * more)
	var folded := Quaternion(_way.normalized(), FOLDED.normalized())
	basis = Basis(folded.slerp(Quaternion.IDENTITY, clampf(out, 0.0, 1.0)) * Quaternion(along, _way.normalized())) * longer
