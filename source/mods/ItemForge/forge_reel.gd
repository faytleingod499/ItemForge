extends Node
# A custom reel mounted on the side of a rod. Built from simple parts (foot, housing, spool of line, two plates,
# a crank with a knob), or from your own scene. The crank spins while the player reels in a fish.
#
# Everything is in the rod scene's own units (the vanilla rod is scaled by 0.042, its long axis is "y", its handle
# end is at y = 0). The vanilla reel sits at y 4.7 .. 9.1 and hangs out of the rod at local -z.

const REEL_Y = 6.9          # where the middle of the reel sits along the rod
const SHAFT_Z = -0.25       # the rod shaft's centre line
const STRUGGLE = 9          # player animation state while reeling in a fish

var rod = null              # the rod scene's "fishing_rod_main" node
var mount = null            # our Spatial, child of rod
var crank = null            # spins around its own x axis (the axle)
var player = null
var spin_rate = 12.0
var spin_now = 0.0
var light = null
var knob_mat = null
var glow = 0.0
var time = 0.0

func setup(rod_main, d):
	rod = rod_main
	mount = Spatial.new()
	mount.name = "ItemForgeReel"
	rod.add_child(mount)
	var s = float(d.get("size", 1.0))
	mount.translation = Vector3(0, REEL_Y + float(d.get("offset", 0.0)), SHAFT_Z)
	mount.rotation_degrees.y = _angle(d)
	spin_rate = float(d.get("spin", 12.0))
	glow = float(d.get("glow", 0.0))
	if d.has("scene") and d.scene != null:
		_custom(d, s)
	else:
		_build(d, s)
	player = _find_player()

func _angle(d):
	if d.has("angle"):
		return float(d.angle)
	match str(d.get("side", "out")):
		"in": return -90.0
		"under": return 0.0
		"top": return 180.0
	return 90.0

func _find_player():
	var n = rod
	while n != null:
		if "animation_data" in n:
			return n
		n = n.get_parent()
	return null

func _mat(color, emit = 0.0, rough = 0.45, metal = 0.0):
	var m = SpatialMaterial.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy = emit
	return m

func _mesh_node(mesh, material, parent, pos, rot = Vector3.ZERO):
	var mi = MeshInstance.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.translation = pos
	mi.rotation_degrees = rot
	parent.add_child(mi)
	return mi

func _cyl(radius, length, seg = 20):
	var c = CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = length
	c.radial_segments = seg
	c.rings = 1
	return c

func _box(x, y, z):
	var b = CubeMesh.new()
	b.size = Vector3(x, y, z)
	return b

# the radial direction (away from the rod) is local -z, the axle is local x
func _build(d, s):
	var body = d.get("body", Color(0.78, 0.78, 0.8))
	var plates = d.get("plates", body)
	var handle = d.get("handle", Color(0.15, 0.15, 0.17))
	var knob = d.get("knob", handle)
	var thread = d.get("thread", Color(0.92, 0.92, 0.9))
	var r_out = 1.15 * s
	var centre_z = -2.1 * s
	# foot: joins the housing to the rod
	_mesh_node(_box(0.6 * s, 1.4 * s, 1.3 * s), _mat(body, 0.0, 0.4, 0.3), mount, Vector3(0, 0, -0.8 * s))
	# housing and the spool of line
	_mesh_node(_cyl(r_out * 0.93, 1.2 * s), _mat(body, 0.0, 0.4, 0.3), mount, Vector3(0, 0, centre_z), Vector3(0, 0, 90))
	_mesh_node(_cyl(r_out * 0.72, 1.55 * s), _mat(thread, 0.0, 0.9), mount, Vector3(0, 0, centre_z), Vector3(0, 0, 90))
	# the two plates
	var pm = _mat(plates, glow * 0.6 if d.get("plates_glow", false) else 0.0, 0.35, 0.4)
	for sx in [-1, 1]:
		_mesh_node(_cyl(r_out, 0.22 * s, 24), pm, mount, Vector3(sx * 0.8 * s, 0, centre_z), Vector3(0, 0, 90))
	# crank: an arm and a knob on the +x side, turning around the axle
	crank = Spatial.new()
	crank.name = "Crank"
	crank.translation = Vector3(1.0 * s, 0, centre_z)
	mount.add_child(crank)
	_mesh_node(_box(0.2 * s, 1.5 * s, 0.24 * s), _mat(handle, 0.0, 0.4, 0.4), crank, Vector3(0, 0.75 * s, 0))
	var kmesh = SphereMesh.new()
	kmesh.radius = 0.32 * s
	kmesh.height = 0.64 * s
	kmesh.radial_segments = 14
	kmesh.rings = 7
	knob_mat = _mat(knob, glow if glow > 0.0 else 0.0, 0.35)
	var kn = _mesh_node(kmesh, knob_mat, crank, Vector3(0.25 * s, 1.5 * s, 0))
	if d.has("light"):
		var l = d.light
		light = OmniLight.new()
		light.light_color = l.get("color", knob)
		light.light_energy = float(l.get("energy", 1.0))
		# the rod scene is scaled by 0.042, so a range in metres is divided by that
		light.omni_range = float(l.get("range", 1.5)) / 0.042
		light.shadow_enabled = false
		kn.add_child(light)

func _custom(d, s):
	var sc = load(d.scene) if typeof(d.scene) == TYPE_STRING else d.scene
	if sc == null:
		return
	var inst = sc.instance()
	inst.scale = Vector3(s, s, s)
	mount.add_child(inst)
	crank = inst.find_node("Crank", true, false)

func _process(delta):
	time += delta
	if crank == null or not is_instance_valid(crank):
		return
	var reeling = false
	if player != null and is_instance_valid(player):
		reeling = int(player.animation_data.get("state", -1)) == STRUGGLE
	spin_now = lerp(spin_now, spin_rate if reeling else 0.0, clamp(delta * 6.0, 0.0, 1.0))
	if not reeling and spin_now < 0.05:
		spin_now = 0.0
	if spin_now > 0.0:
		crank.rotate_x(spin_now * delta)

func _exit_tree():
	if is_instance_valid(mount):
		mount.queue_free()
