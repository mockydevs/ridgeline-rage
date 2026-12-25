class_name Ballistics
extends RefCounted
## Pure-math ballistics, damage falloff, hit-zone multipliers, and material penetration.
## Shared by FootMode, guards, and police so shots behave consistently across the world.

const GRAVITY: float = 9.81
const SOLID_LAYER: int = 1
const MAX_PENETRATIONS: int = 3

## Resistance per metre of material thickness against WeaponDef.penetration (0..1).
const MATERIAL_RESISTANCE: Dictionary[StringName, float] = {
	&"glass": 0.08,
	&"wood": 1.6,
	&"flesh": 1.8,
	&"water": 3.5,
	&"sheet_metal": 4.5,
	&"brick": 12.0,
	&"concrete": 18.0,
	&"stone": 22.0,
	&"steel": 40.0, # plates made to be shot at
}


static func speed_at(distance_m: float, muzzle_velocity_mps: float, bullet_drag: float) -> float:
	if muzzle_velocity_mps <= 0.0 or not is_finite(muzzle_velocity_mps):
		return 0.0
	var d: float = maxf(distance_m, 0.0)
	var k: float = maxf(bullet_drag, 0.0)
	return muzzle_velocity_mps * exp(-minf(k * d, 20.0))


## Approximate time of flight with exponential drag (s).
static func flight_time(distance_m: float, muzzle_velocity_mps: float, bullet_drag: float) -> float:
	if muzzle_velocity_mps <= 0.0 or not is_finite(muzzle_velocity_mps):
		return 0.0
	var d: float = maxf(distance_m, 0.0)
	var k: float = maxf(bullet_drag, 0.0)
	if d <= 0.0:
		return 0.0
	if k < 1e-6:
		return d / muzzle_velocity_mps
	return (exp(minf(k * d, 20.0)) - 1.0) / (muzzle_velocity_mps * k)


## Vertical drop below the bore line at `distance_m` (positive metres downward).
static func drop_at(distance_m: float, muzzle_velocity_mps: float, gravity_scale: float = 1.0, bullet_drag: float = 0.0) -> float:
	var t: float = flight_time(distance_m, muzzle_velocity_mps, bullet_drag)
	return 0.5 * GRAVITY * maxf(gravity_scale, 0.0) * t * t


## Linear distance falloff factor in [min_damage_share, 1.0], dropping to 0 past max_range_m.
static func falloff_share(def: WeaponDef, distance_m: float) -> float:
	if def == null or distance_m < 0.0 or not is_finite(distance_m):
		return 0.0
	if distance_m > def.max_range_m:
		return 0.0
	if distance_m <= def.falloff_start_m:
		return 1.0
	var span: float = maxf(def.falloff_end_m - def.falloff_start_m, 0.0001)
	var t: float = clampf((distance_m - def.falloff_start_m) / span, 0.0, 1.0)
	return lerpf(1.0, def.min_damage_share, t)


## Final damage for one hit (one pellet or one blow) after distance, hit zone, armor, and cover loss.
static func damage_at(
	def: WeaponDef,
	distance_m: float,
	zone: WeaponDef.HitZone = WeaponDef.HitZone.TORSO,
	armor: float = 0.0,
	energy_share: float = 1.0
) -> float:
	if def == null or energy_share <= 0.0:
		return 0.0
	var dist_share: float = falloff_share(def, distance_m)
	if dist_share <= 0.0:
		return 0.0
	var clamped_armor: float = clampf(armor if is_finite(armor) else 0.0, 0.0, 0.9)
	var mitigated: float = 1.0 - clamped_armor * (1.0 - def.armor_pen)
	return maxf(def.damage * dist_share * WeaponDef.zone_multiplier(zone) * mitigated * clampf(energy_share, 0.0, 1.0), 0.0)


## Checks whether a projectile punches through `thickness_m` of `material`.
## Returns { "through": bool, "energy_share": float } where energy_share is remaining [0..1].
static func penetrates(def: WeaponDef, material: StringName, thickness_m: float, energy_share: float = 1.0) -> Dictionary:
	if def == null or not def.is_firearm() or energy_share <= 0.0:
		return {"through": false, "energy_share": 0.0}
	var resistance: float = MATERIAL_RESISTANCE.get(material, 18.0)
	var cost: float = resistance * maxf(thickness_m, 0.0)
	var budget: float = def.penetration * energy_share
	if budget <= cost:
		return {"through": false, "energy_share": 0.0}
	var remaining: float = energy_share * clampf(1.0 - (cost / maxf(def.penetration, 0.0001)), 0.0, 1.0)
	return {"through": remaining > 0.05, "energy_share": remaining}


static func hit_zone_from_height(rel_height_m: float, standing_height_m: float = 1.75) -> WeaponDef.HitZone:
	var h: float = maxf(standing_height_m, 0.5)
	var share: float = rel_height_m / h
	if share >= 0.85:
		return WeaponDef.HitZone.HEAD
	if share >= 0.48:
		return WeaponDef.HitZone.TORSO
	return WeaponDef.HitZone.LEG


static func hit_zone_from_bone(bone_name: String) -> WeaponDef.HitZone:
	var lower: String = bone_name.to_lower()
	if lower.contains("head") or lower.contains("neck"):
		return WeaponDef.HitZone.HEAD
	if lower.contains("arm") or lower.contains("hand") or lower.contains("shoulder"):
		return WeaponDef.HitZone.ARM
	if lower.contains("leg") or lower.contains("foot") or lower.contains("toe"):
		return WeaponDef.HitZone.LEG
	return WeaponDef.HitZone.TORSO


## Traces one ballistic projectile along its gravity-dropped arc in the physics world.
## Each hit dict contains: collider, position, normal, distance_m, zone, energy_share, material.
static func trace_shot(
	space: PhysicsDirectSpaceState3D,
	def: WeaponDef,
	origin: Vector3,
	direction: Vector3,
	mask: int,
	exclude: Array[RID] = [],
	material_of: Callable = Callable(),
	segments: int = 4
) -> Array[Dictionary]:
	var hits: Array[Dictionary] = []
	if space == null or def == null or not def.is_firearm() or direction.length_squared() < 1e-8:
		return hits
	var dir: Vector3 = direction.normalized()
	var steps: int = maxi(segments, 1)
	var energy: float = 1.0
	var local_exclude: Array[RID] = exclude.duplicate()
	var prev_pos: Vector3 = origin
	var prev_dist: float = 0.0
	var pen_count: int = 0
	for step_idx: int in range(1, steps + 1):
		var target_dist: float = def.max_range_m * (float(step_idx) / float(steps))
		var drop: float = drop_at(target_dist, def.muzzle_velocity_mps, def.gravity_scale, def.bullet_drag)
		var next_pos: Vector3 = origin + dir * target_dist + Vector3.DOWN * drop
		var ray_from: Vector3 = prev_pos
		var ray_done: bool = false
		while not ray_done and energy > 0.0:
			var query := PhysicsRayQueryParameters3D.create(ray_from, next_pos, mask)
			query.exclude = local_exclude
			var hit: Dictionary = space.intersect_ray(query)
			if hit.is_empty():
				break
			var collider: Object = hit.get("collider")
			var hit_pos: Vector3 = hit.get("position", next_pos) as Vector3
			var hit_dist: float = prev_dist + prev_pos.distance_to(hit_pos)
			var mat: StringName = &"concrete"
			if material_of.is_valid():
				var resolved: Variant = material_of.call(collider, hit)
				if resolved is StringName:
					mat = resolved
			elif collider is Node3D and &"vitals" in collider:
				mat = &"flesh"
			var zone: WeaponDef.HitZone = WeaponDef.HitZone.TORSO
			if collider is Node3D:
				zone = hit_zone_from_height(hit_pos.y - (collider as Node3D).global_position.y)
			hits.append({
				"collider": collider,
				"position": hit_pos,
				"normal": hit.get("normal", Vector3.UP),
				"distance_m": hit_dist,
				"zone": zone,
				"energy_share": energy,
				"material": mat,
			})
			if collider is CollisionObject3D:
				local_exclude.append((collider as CollisionObject3D).get_rid())
			if pen_count >= MAX_PENETRATIONS:
				energy = 0.0
				break
			var thick: float = 0.14 if mat == &"flesh" else (0.015 if mat == &"glass" else 0.06)
			var pen: Dictionary = penetrates(def, mat, thick, energy)
			if not bool(pen["through"]):
				energy = 0.0
				ray_done = true
			else:
				energy = float(pen["energy_share"])
				pen_count += 1
				ray_from = hit_pos + dir * 0.02
				if (next_pos - ray_from).dot(dir) <= 0.0:
					ray_done = true
		if energy <= 0.0:
			break
		prev_pos = next_pos
		prev_dist = target_dist
	return hits
