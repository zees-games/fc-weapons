extends GSSimAwLaserNode

## A fitted laser: a ray along the emitter's -Z each frame, a glowing beam to the hit and a dot there (preloaded by path).
## [AwAttachmentDress] hangs it on a laser part (row's `beam` point). First person: a short fading beam and the dot; others see
## the whole beam. Both top-level in world space; layers follow the view or world model.

## How far the beam reaches when it hits nothing, in metres.
var reach := 100.0
## The physics layers the ray stops on (all by default).
var mask := 0xFFFFFFFF
## In first person the beam is drawn only this far from the gun (m), fading, as a long line from the eye reads as a stick;
## 0.6 m leaves a red speck that reads as no laser, 3 m reaches toward the crosshair.
var first_person_beam := 3.0
## The beam's half thickness and the dot's size per metre away (with a floor), in metres: about the same pixels at any range;
## a 25 mm floor draws a disc over a red-dot window up close and 2.5 mm a metre vanishes on a far wall.
var beam_radius := 0.0012
var dot_per_metre := 0.0055
var dot_min := 0.004
## The render layers the dot is on in first person: the world's, as the view model's own layer is drawn over everything by its own camera.
var world_layers := 1
## In first person the beam and dot go to the point under the crosshair while the barrel is this close to the camera's aim
## (cosine of 25 degrees): a canted hip hold's own barrel ray crossed the aim a few metres out and ran up-left. Past it
## (a reload, a lowered gun) the ray follows the barrel.
var converge_cos := 0.906

var _first_person := false
var _camera: Camera3D = null
var _beam: MeshInstance3D = null
var _dot: MeshInstance3D = null
## Aims and places the beam and dot (`GSSimLaserSight`); null without the library, and then no beam is shown.
var _drawn: RefCounted = GSNativeHooks.make(&"GSSimLaserSight", "a laser sight shows no beam")
## Where the last update put the dot, and whether the ray hit something (read by the self-test and capture tools).
var hit := false
var hit_point := Vector3.ZERO

static var _beam_mesh: ArrayMesh = null
static var _beam_material: StandardMaterial3D = null
static var _dot_mesh: QuadMesh = null
static var _dot_material: StandardMaterial3D = null

## The laser's red, above 1 so the glow catches it; the dot a little less, as its bloom grew it to a disc a hand wide.
const RED := Color(4.0, 0.12, 0.06)
const DOT_RED := Color(3.0, 0.1, 0.05)


## A laser for a part whose emitter face is at [param at] in the part's space.
static func make(at: Vector3) -> Node3D:
	return GSSimLaserSight.create(at)


## Draws the beam from [param from] along [param forward] for [param distance] metres and, on a hit, the dot there facing [param normal].
## Does nothing before [method build].
# native-twin: GSSimLaserSight.place
func place(from: Vector3, forward: Vector3, distance: float, normal: Vector3, landed: bool) -> void:
	if _beam != null and _drawn != null:
		_drawn.call(&"place", self, _first_person, from, forward, distance, normal, landed)  # perf-lint: allow dynamic_call optional native class, used by tests and tools


## Makes the beam, the dot and the ray query; once (later calls do nothing).
func build() -> void:
	GSSimLaserSight.build_node(self)
