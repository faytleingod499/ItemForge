extends Node
# Visual effects ItemForge adds to a held item scene (a child of the scene, so it goes away with the scene):
# striped / colored shaft, painted fittings, and a pulsing light plus glowing bead at the tip of a rod.

const BAND_SHADER = """
shader_type spatial;
uniform vec4 color_a : hint_color = vec4(0.8, 0.1, 0.1, 1.0);
uniform vec4 color_b : hint_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float bands = 8.0;
uniform float y_min = -3.4;
uniform float y_max = 45.6;
uniform float rough = 0.55;
varying float ly;
void vertex() {
	ly = VERTEX.y;
}
void fragment() {
	float t = clamp((ly - y_min) / (y_max - y_min), 0.0, 0.9999);
	float m = mod(floor(t * bands), 2.0);
	ALBEDO = mix(color_a.rgb, color_b.rgb, m);
	EMISSION = ALBEDO * 0.12;
	ROUGHNESS = rough;
	SPECULAR = 0.3;
}
"""

var scene = null
var mod_id = ""
var reel_node = null
var def = {}
var light = null
var bead_mat = null
var energy = 1.2
var pulse = 0.5
var time = 0.0

func setup(s, d):
	scene = s
	def = d
	_reel()
	_paint()
	_add_tip()

func _meshes(n, out):
	if n is MeshInstance and n.mesh != null:
		out.append(n)
	for c in n.get_children():
		_meshes(c, out)

func _paint():
	var list = []
	_meshes(scene, list)
	for mi in list:
		var shaft = def.get("shaft", null)
		if shaft != null and mi.mesh.get_surface_count() > 0:
			mi.set_surface_material(0, _shaft_material(shaft, mi))
		var fit = def.get("fittings", null)
		if fit != null and mi.mesh.get_surface_count() > 1:
			var m = SpatialMaterial.new()
			m.albedo_color = fit
			m.roughness = 0.5
			mi.set_surface_material(1, m)
			if mi.mesh.get_surface_count() > REEL_SURFACE and not def.has("reel"):
				mi.set_surface_material(REEL_SURFACE, m)      # a reel we split off still follows the fittings color

# ---------------------------------------------------------------------------------------------------------------
# The reel (API 3). The game's rod mesh has one surface (1) for the line guides AND the reel. To treat the reel on its
# own we give this one held rod a copy of the mesh where the reel triangles are a surface of their own (REEL_SURFACE).
# The shared game mesh is never changed. def["reel"]:
#   Color                      paint the game's reel
#   false                      no reel at all
#   {"color": Color, "scale": 1.0, "metallic": 0.3, "roughness": 0.5,
#    "mesh": Mesh or "mod://file.tres" or "res://...", "offset": Vector3, "rotation": Vector3 (degrees)}
# With "mesh" the game's reel is removed and your mesh takes its place: its origin sits at the middle of the game's reel,
# in the rod's own units (1 unit is about 4 cm; the game's reel is roughly 4 units across, its axle along x).
# ---------------------------------------------------------------------------------------------------------------

const REEL_SURFACE = 3
const REEL_TOP = 12.0            # rod mesh units: triangles with all three corners below this are the reel

func _reel():
	if not def.has("reel"):
		return
	var spec = def["reel"]
	if typeof(spec) == TYPE_STRING:                       # an id made with register_reel
		var forge = get_node_or_null("/root/ItemForge")
		spec = {"parts": forge.reels.get(spec, {})} if forge != null and forge.reels.has(spec) else true
	var list = []
	_meshes(scene, list)
	for mi in list:
		if mi.mesh == null or mi.mesh.get_surface_count() != 3 or not (mi.mesh is ArrayMesh):
			continue
		_split_reel(mi, spec)
		break
	if typeof(spec) == TYPE_DICTIONARY and typeof(spec.get("parts", null)) == TYPE_DICTIONARY:
		_add_parts_reel(spec["parts"])

# "parts": a reel built from parts (housing, plates, spool, crank...) on the side of the rod, see forge_reel.gd.
func _add_parts_reel(parts):
	var rod = scene.get_node_or_null("fishing_rod_main")
	if rod == null:
		return
	var node = Node.new()
	node.set_script(load("res://mods/ItemForge/forge_reel.gd"))
	node.name = "ItemForgeReelDriver"
	add_child(node)
	node.setup(rod, parts)

func _split_reel(mi, spec):
	var src = mi.mesh
	var cfg0 = spec if typeof(spec) == TYPE_DICTIONARY else {}
	var cache_key = "reel_mesh_" + str(src.get_instance_id()) + "_" + var2str([typeof(spec), spec if typeof(spec) != TYPE_DICTIONARY else 0, cfg0.get("scale", 1.0), cfg0.get("color", null), cfg0.get("metallic", null), cfg0.get("roughness", null), cfg0.get("mesh", null) != null, typeof(cfg0.get("parts", null)) == TYPE_DICTIONARY])
	var cached = _shared(cache_key, null)
	if cached != null and cached.mesh != null:
		mi.mesh = cached.mesh
		if cached.center != null and cfg0.get("mesh", null) != null:
			_add_custom_reel(mi, cfg0["mesh"], cfg0, cached.center, float(cfg0.get("scale", 1.0)))
		return
	var guides = src.surface_get_arrays(1)
	var verts = guides[Mesh.ARRAY_VERTEX]
	var idx = guides[Mesh.ARRAY_INDEX]
	if verts == null or idx == null:
		return
	var low = PoolIntArray()
	var high = PoolIntArray()
	var lo = Vector3(1e9, 1e9, 1e9)
	var hi = Vector3(-1e9, -1e9, -1e9)
	for t in range(0, idx.size() - 2, 3):
		var all_low = true
		for k in range(3):
			if verts[idx[t + k]].y >= REEL_TOP:
				all_low = false
		for k in range(3):
			if all_low:
				low.append(idx[t + k])
				var v = verts[idx[t + k]]
				lo = Vector3(min(lo.x, v.x), min(lo.y, v.y), min(lo.z, v.z))
				hi = Vector3(max(hi.x, v.x), max(hi.y, v.y), max(hi.z, v.z))
			else:
				high.append(idx[t + k])
	if low.size() == 0:
		return
	var center = (lo + hi) * 0.5
	var cfg = spec if typeof(spec) == TYPE_DICTIONARY else {}
	var hidden = typeof(spec) == TYPE_BOOL and spec == false
	var custom = cfg.get("mesh", null)
	var parts = cfg.get("parts", null)
	var remove_game_reel = hidden or custom != null or typeof(parts) == TYPE_DICTIONARY
	var scale = float(cfg.get("scale", 1.0))

	var mesh = ArrayMesh.new()
	for si in range(3):
		var arrays = src.surface_get_arrays(si)
		if si == 1:
			arrays[Mesh.ARRAY_INDEX] = high
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(si, src.surface_get_material(si))
	# the reel surface: the same vertices, only the reel triangles (scaled about its middle when asked)
	var rv = PoolVector3Array(verts)
	if scale != 1.0:
		for i in range(rv.size()):
			if rv[i].y < REEL_TOP:
				rv[i] = center + (rv[i] - center) * scale
	var ra = src.surface_get_arrays(1)
	ra[Mesh.ARRAY_VERTEX] = rv
	ra[Mesh.ARRAY_INDEX] = low
	if not remove_game_reel:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ra)
		var base = src.surface_get_material(1)
		var m = base.duplicate() if base != null else SpatialMaterial.new()
		var col = spec if typeof(spec) == TYPE_COLOR else cfg.get("color", null)
		if col != null and m is SpatialMaterial:
			m.albedo_color = col
		if m is SpatialMaterial:
			if cfg.has("metallic"): m.metallic = float(cfg["metallic"])
			if cfg.has("roughness"): m.roughness = float(cfg["roughness"])
		mesh.surface_set_material(REEL_SURFACE, m)
	mesh.custom_aabb = src.get_aabb()
	mi.mesh = mesh
	Engine.set_meta("itemforge_" + cache_key, {"mesh": mesh, "center": center})

	if custom != null:
		_add_custom_reel(mi, custom, cfg, center, scale)

func _add_custom_reel(mi, custom, cfg, center, scale):
	if typeof(custom) == TYPE_STRING:
		var path = custom
		if path.begins_with("mod://"):
			path = "res://mods/" + mod_id + "/" + path.substr(6)
		custom = load(path)
	if not (custom is Mesh):
		print("[ItemForge] reel mesh could not be loaded, the reel is left out")
		return
	var skel = mi.get_parent()
	if not (skel is Skeleton):
		return
	var att = BoneAttachment.new()
	att.bone_name = skel.get_bone_name(0)
	skel.add_child(att)
	var node = MeshInstance.new()
	node.mesh = custom
	node.name = "ItemForgeReel"
	var rot = cfg.get("rotation", Vector3.ZERO)
	var basis = Basis(Vector3(deg2rad(rot.x), deg2rad(rot.y), deg2rad(rot.z))).scaled(Vector3.ONE * scale)
	var at = center + cfg.get("offset", Vector3.ZERO)
	# the attachment moves by the bone's pose and our numbers are in the rest pose: remove the rest part once
	var parent = skel.get_bone_parent(0)
	var rest = skel.get_bone_rest(0) if parent < 0 else skel.get_bone_global_pose(parent) * skel.get_bone_rest(0)
	node.transform = rest.affine_inverse() * Transform(basis, at)
	att.add_child(node)
	reel_node = att
	if custom.get_surface_count() > 0 and custom.surface_get_material(0) == null and cfg.has("color"):
		var m = SpatialMaterial.new()
		m.albedo_color = cfg["color"]
		m.roughness = 0.5
		node.material_override = m

func _shaft_material(shaft, mi):
	if typeof(shaft) == TYPE_COLOR:
		var m = SpatialMaterial.new()
		m.albedo_color = shaft
		m.roughness = 0.55
		return m
	var colors = shaft.get("colors", [Color(0.8, 0.1, 0.1), Color(1, 1, 1)])
	var sm = ShaderMaterial.new()
	sm.shader = _shared("band_shader", funcref(self, "_make_band_shader"))   # one Shader for every rod: a new Shader means a driver recompile (a hitch)
	sm.set_shader_param("color_a", colors[0])
	sm.set_shader_param("color_b", colors[1] if colors.size() > 1 else Color(1, 1, 1))
	sm.set_shader_param("bands", float(shaft.get("bands", 9)))
	var range_key = "shaft_y_" + str(mi.mesh.get_instance_id())
	var yr = _shared(range_key, null)
	if yr == null:
		var box = mi.mesh.surface_get_arrays(0)
		var lo = 1e9
		var hi = -1e9
		for v in box[Mesh.ARRAY_VERTEX]:
			lo = min(lo, v.y)
			hi = max(hi, v.y)
		yr = Vector2(lo, hi)
		Engine.set_meta("itemforge_" + range_key, yr)
	sm.set_shader_param("y_min", yr.x)
	sm.set_shader_param("y_max", yr.y)
	return sm

# Things that are expensive to make and the same every time (the game rebuilds other players' rods every few seconds, and
# each rebuild restyles them): kept in the Engine's metadata so they are made once per game session.
func _shared(key, maker):
	var k = "itemforge_" + key
	if Engine.has_meta(k):
		return Engine.get_meta(k)
	if maker == null:
		return null
	var v = maker.call_func()
	Engine.set_meta(k, v)
	return v

func _make_band_shader():
	var sh = Shader.new()
	sh.code = BAND_SHADER
	return sh

func _add_tip():
	var tip = def.get("tip", null)
	if tip == null or not ("hotspot_node" in scene):
		return
	var hot = scene.get_node_or_null(scene.hotspot_node)
	if hot == null:
		return
	var col = tip.get("color", Color(1.0, 0.85, 0.2))
	energy = float(tip.get("energy", 1.2))
	pulse = float(tip.get("pulse", 0.5))
	light = OmniLight.new()
	light.light_color = col
	light.light_energy = energy
	light.omni_range = float(tip.get("range", 3.0))
	light.shadow_enabled = false
	hot.add_child(light)

	# a small glowing bead; the rod scene is scaled, so size it in world meters
	var world_scale = hot.global_transform.basis.get_scale().x
	if world_scale < 0.0001:
		world_scale = 1.0
	var radius = float(tip.get("size", 0.03)) / world_scale
	var mesh = SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	bead_mat = SpatialMaterial.new()
	bead_mat.albedo_color = col
	bead_mat.flags_unshaded = true
	bead_mat.emission_enabled = true
	bead_mat.emission = col
	bead_mat.emission_energy = 3.0
	mesh.material = bead_mat
	var bead = MeshInstance.new()
	bead.mesh = mesh
	bead.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
	hot.add_child(bead)

func _process(delta):
	if light == null:
		return
	time += delta
	var k = 0.5 + 0.5 * sin(time * TAU * pulse)
	light.light_energy = energy * (0.7 + 0.3 * k)
	if bead_mat != null:
		bead_mat.emission_energy = 2.5 + 1.5 * k
