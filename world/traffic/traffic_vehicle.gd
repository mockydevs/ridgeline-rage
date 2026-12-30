class_name TrafficVehicle
extends RefCounted
## One vehicle on the road. Others may read position, velocity, basis and size; the rest belongs to
## Traffic and its drivers.

var id: int
var kind: VehicleKinds.Kind
var position: Vector3 ## on the ground, in the middle of the wheelbase
var velocity: Vector3
var basis: Basis = Basis.IDENTITY ## -Z forward
var size: Vector3 ## width, height, length; the trailer is apart
var colour: int = 0

var route: PackedInt32Array = PackedInt32Array() ## the lane it is on, then those to come
var errand: PackedInt32Array = PackedInt32Array() ## the lanes to take after `route`, of one who knows where to go
var goal: int = -1 ## the lane on which it stops and stays, or -1
var goal_s: float = 0.0 ## how far along it
var past: PackedInt32Array = PackedInt32Array() ## lanes its tail is still on, the latest first
var s: float = 0.0 ## along route[0]
var speed: float = 0.0
var accel: float = 0.0
var rough: float = 1.0 ## of the road it is on: 1 good tarmac, 5 murram; only for how it looks
var lateral: float = 0.0 ## from the lane's middle, right positive
var lateral_target: float = 0.0
var home: float = 0.0 ## the lateral it rides at when nothing else asks: a boda keeps to the left
var down: float = -1.0 ## s since it was knocked over, -1 while upright
var fell_at: float = 0.0 ## its lateral when it was knocked over
var stage: int = 0 ## a boda: 0 on the road, 1 waiting with its rider, 2 left standing empty
var front: float ## m from position to the foremost part
var back: float ## m from position to the rearmost, trailer included

var siren: bool = false ## with lights and siren on: others make room
var yields: bool = false ## it does so now
var eagerness: float = 1.0 ## of its desired speed
var headway: float = 1.3 ## s kept to the one ahead
var gap: float = INF ## clear road ahead when last looked, less what has been driven since
var gap_speed: float = 0.0
var think_in: float = 0.0
var early_start: bool = false ## one short initial movement interval to stagger traffic
var age: float = 0.0 ## s since it was last moved on
var near: bool = true
var blocked: float = 0.0 ## s standing behind something that can be driven round
var standing: float = 0.0 ## s standing at all
var idle: float = 0.0 ## s standing since it last got a turn at a junction
var wants: PackedInt32Array = [] ## the ways over several junctions that it waits to get all at once
var number: int = 0 ## when it asked for its next junction, counted over everybody
var number_at: int = -1 ## which junction that is
var been: PackedInt32Array = [] ## the last lanes it has driven out of (Traffic.BEEN), the latest at the end
var patience: float = 8.0 ## s of standing at which the driver looks for another way (Traffic.PATIENCE)
var halt: float = 0.0 ## s for which the driver stays stopped, after touching a bike
var touched: float = 0.0 ## s for which it still counts as the same touch
var passing_left: float = 0.0 ## m still to go before it may return to its lane
var over: bool = false ## overtaking somebody who moves: TrafficOvertaking
var over_back: bool = false ## it has thought better of it and falls back
var hurry: bool = false ## while it overtakes, somebody is coming
var held: float = 0.0 ## s behind somebody slower
var swerving: bool = false ## eased over to clear somebody
var twin: int = -1 ## the lane the other way that it is intruding on
var leaving: int = -1 ## the lane beside its own, the same way, that it has changed from and is not out of yet
var leaving_by: float = 0.0 ## what its lateral is more by in that one
var settled: float = 0.0 ## s since it last changed lanes
var horn: float = 0.0 ## s the horn still sounds
var horn_wait: float = 0.0
var yield_time: float = 0.0
var yield_over: float = 0.0 ## s for which crossings are taken carefully without waiting longer
var braking: bool = false
var indicator: int = 0 ## -1 left, 1 right: what the lamps show
var flash: float = 0.0 ## s that it still flashes its headlights for: "let me pass", or "you are in my way"
var flash_wait: float = 3.0
var hazards: bool = false ## both blink: heavy, and crawling up a hill
var signal_pull: int = 0 ## for pulling in or out and passing
var signal_turn: int = 0 ## for the turn coming at a junction
var stop_at: float = -1.0 ## m of travel to the next halt for passengers
var pulls_in: bool = false ## on its way to the roadside for that halt
var stopping: float = 0.0 ## s left at the roadside
var holds: Array[int] = [] ## connector lanes reserved
var asked_at: float = -1.0

var trailer: VehicleKinds.Kind
var trailer_position: Vector3
var trailer_basis: Basis = Basis.IDENTITY
var trailer_axle: Vector3 = Vector3.INF
var fifth: Vector3 = Vector3(0.0, 1.25, 1.3) ## the tractor's coupling, in its own space
var hitch: Vector3 = Vector3(0.0, 1.25, -4.4) ## the trailer's, in its own space
var trailer_reach: float = 8.0 ## m from the coupling to the trailer's axles

var view: Node3D
var body: AnimatableBody3D
var trailer_body: AnimatableBody3D
var odometer: float = 0.0


func forward() -> Vector3:
	return -basis.z
