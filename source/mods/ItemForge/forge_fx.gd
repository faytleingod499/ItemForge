extends Node
# Visual effects ItemForge adds to a held item scene (a child of the scene, so it goes away with the scene):
# striped / coloured shaft, painted fittings, and a pulsing light plus glowing bead at the tip of a rod.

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
var def = {}
var light = null
var bead_mat = null
var energy = 1.2
var pulse = 0.5
var time = 0.0

func setup(s, d):
	scene = s
	def = d
	_reset_overrides()
	_paint()
	_add_tip()
	_add_reel()

# start from the scene's own look (a restyle must not inherit the previous style's materials)
func _reset_overrides():
	var list = []
	_meshes(scene, list)
	for mi in list:
		for i in range(mi.mesh.get_surface_count()):
			mi.set_surface_material(i, null)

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

func _shaft_material(shaft, mi):
	if typeof(shaft) == TYPE_COLOR:
		var m = SpatialMaterial.new()
		m.albedo_color = shaft
		m.roughness = 0.55
		return m
	var colors = shaft.get("colors", [Color(0.8, 0.1, 0.1), Color(1, 1, 1)])
	var sm = ShaderMaterial.new()
	var sh = Shader.new()
	sh.code = BAND_SHADER
	sm.shader = sh
	sm.set_shader_param("color_a", colors[0])
	sm.set_shader_param("color_b", colors[1] if colors.size() > 1 else Color(1, 1, 1))
	sm.set_shader_param("bands", float(shaft.get("bands", 9)))
	var box = mi.mesh.surface_get_arrays(0)
	var lo = 1e9
	var hi = -1e9
	for v in box[Mesh.ARRAY_VERTEX]:
		lo = min(lo, v.y)
		hi = max(hi, v.y)
	sm.set_shader_param("y_min", lo)
	sm.set_shader_param("y_max", hi)
	return sm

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

	# a small glowing bead; the rod scene is scaled, so size it in world metres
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

# ---- reel ----
const HIDE_REEL_SHADER = """
shader_type spatial;
uniform vec4 albedo : hint_color = vec4(0.8, 0.8, 0.8, 1.0);
varying float ly;
void vertex() {
	ly = VERTEX.y;
}
void fragment() {
	if (ly < 9.6) {
		discard;
	}
	ALBEDO = albedo.rgb;
	ROUGHNESS = 0.5;
}
"""

func _add_reel():
	var reel = def.get("reel_def", null)
	if reel == null or typeof(reel) != TYPE_DICTIONARY:
		return
	var rod = scene.get_node_or_null("fishing_rod_main")
	if rod == null:
		print("[ItemForge] this item's scene has no fishing_rod_main, so the reel was not added")
		return
	var node = Node.new()
	node.set_script(load("res://mods/ItemForge/forge_reel.gd"))
	node.name = "ItemForgeReelDriver"
	add_child(node)
	node.setup(rod, reel)
	# the vanilla reel is part of the rod's mesh (surface 1, everything below y 9.6): cut it out
	if bool(reel.get("hide_vanilla", true)):
		var list = []
		_meshes(scene, list)
		for mi in list:
			if mi.mesh.get_surface_count() > 1:
				var col = def.get("fittings", null)
				if typeof(col) != TYPE_COLOR:
					var orig = mi.mesh.surface_get_material(1)
					col = orig.albedo_color if orig is SpatialMaterial else Color(0.8, 0.8, 0.8)
				var sm = ShaderMaterial.new()
				var sh = Shader.new()
				sh.code = HIDE_REEL_SHADER
				sm.shader = sh
				sm.set_shader_param("albedo", col)
				mi.set_surface_material(1, sm)
