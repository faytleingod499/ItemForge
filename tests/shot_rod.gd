extends SceneTree
# Renders the Lighthouse Rod held by the real player (windowed Godot under xvfb). env: IF_PCK LR_PCK TESTS_DIR OUT BG(day|night)
var t = 0.0
var p = null
var shots = 0
var cams = []
var done = false
func _init():
	var N = root.get_node("Network")
	N.STEAM_LOBBY_ID = 0; N.PLAYING_OFFLINE = true; N.OWNED_ACTORS = []
	ProjectSettings.load_resource_pack(OS.get_environment("IF_PCK"))
	ProjectSettings.load_resource_pack(OS.get_environment("LR_PCK"))
	var tdir = OS.get_environment("TESTS_DIR")
	var lure = Node.new(); lure.set_script(load(tdir + "/stub_lure.gd")); lure.name = "SulayreLure"; root.add_child(lure)
	var forge = Node.new(); forge.set_script(load("res://mods/ItemForge/main.gd")); forge.name = "ItemForge"; root.add_child(forge)
	var rod = Node.new(); rod.set_script(load("res://mods/LighthouseRod/main.gd")); rod.name = "LighthouseRod"; root.add_child(rod)
	if OS.get_environment("REEL") != "":
		# give the example rod a reel for the render (REEL=left|right|under|top)
		yield(create_timer(0.5), "timeout")
		forge.register_reel("Demo", "silver", {"side": OS.get_environment("REEL"), "size": 1.3, "body": Color(0.85, 0.85, 0.9), "plates": Color(0.75, 0.1, 0.1), "handle": Color(0.12, 0.12, 0.14), "knob": Color(1, 0.85, 0.2), "glow": 2.0, "plates_glow": false, "light": {"color": Color(1, 0.85, 0.2), "energy": 0.6, "range": 0.6}})
		forge.registry["LighthouseRod.lighthouse_rod"].def["reel"] = "Demo.silver"
	var env = Environment.new()
	var night = OS.get_environment("BG") == "night"
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.05, 0.1) if night else Color(0.55, 0.75, 0.95)
	env.ambient_light_color = Color(0.25, 0.3, 0.45) if night else Color(0.8, 0.8, 0.8)
	env.ambient_light_energy = 0.6 if night else 0.8
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_bloom = 0.2
	var we = WorldEnvironment.new(); we.environment = env; root.add_child(we)
	var sun = DirectionalLight.new(); sun.rotation_degrees = Vector3(-50, 35, 0); sun.light_energy = 0.25 if night else 1.0
	root.add_child(sun)
	p = load("res://Scenes/Entities/Player/player.tscn").instance()
	root.add_child(p)
	p.set_physics_process(false); p.set_process(false)
	p.controlled = true
	p.add_to_group("player"); p.add_to_group("controlled_player")
	p.in_zone = true
	p.rotation_degrees.y = 180
func _idle(delta):
	t += delta
	if t < 1.0 or done: return
	if shots == 0 and t < 1.2:
		p._update_held_item({"id": "LighthouseRod.lighthouse_rod", "ref": 7, "size": 1.0, "quality": 0, "tags": [], "custom_name": ""})
		shots = 0.5
	var hot = null
	if is_instance_valid(p.item_scene):
		hot = p.item_scene.get_node(p.item_scene.hotspot_node)
		p.item_scene.item_bend = 0.35
		p.bobber.visible = true
		p.bobber.global_transform.origin = hot.global_transform.origin + Vector3(1.2, -1.3, 1.6)
		p.bobber_line.active = true
		p.bobber_line.y_drop = -1.0
		p.bobber_line.end_anchor = hot.global_transform.origin
	if t > 6.0 and cams.size() == 0:
		var c = Camera.new(); root.add_child(c); c.current = true; cams.append(c)
		c.fov = 40
	if cams.size() > 0 and t > 6.0:
		var c = cams[0]
		var base = hot.global_transform.origin if hot else Vector3.ZERO
		var views = [Vector3(1.0, 0.1, 0.1), Vector3(0.1, 0.1, 1.0), Vector3(-1.0, 0.2, -0.3)] if OS.get_environment("REEL") != "" else [Vector3(3.2, 0.3, 0.3), Vector3(0.3, 0.4, 3.6), Vector3(-3.0, 0.8, -1.0)]
		var idx = int((t - 6.0) / 1.2)
		if idx >= views.size():
			done = true; quit(); return
		var hand = p.hand_bone.global_transform.origin
		var mid = (hand + base) * 0.5 + Vector3(0.4, -0.4, 0.4)
		var cam_at = null
		if OS.get_environment("REEL") != "" and is_instance_valid(p.item_scene):
			var mnt = p.item_scene.get_node_or_null("fishing_rod_main/ItemForgeReel")
			if mnt != null:
				var o = mnt.global_transform.origin
				var ax = mnt.global_transform.basis.x.normalized()
				var rad = -mnt.global_transform.basis.z.normalized()
				mid = o + rad * 0.05
				var dirs = [ax, rad, (ax + rad + Vector3(0, 0.6, 0)).normalized()]
				cam_at = mid + dirs[idx] * float(OS.get_environment('CAMD') if OS.get_environment('CAMD') != '' else '0.45')
		c.global_transform = Transform(Basis(), mid + views[idx]).looking_at(mid, Vector3.UP)
		if cam_at != null:
			c.global_transform = Transform(Basis(), cam_at).looking_at(mid, Vector3.UP)
			c.fov = 35
		if (t - 6.0) - idx * 1.2 > 0.8 and not has_meta("s" + str(idx)):
			set_meta("s" + str(idx), true)
			var img = root.get_texture().get_data(); img.flip_y()
			img.save_png(OS.get_environment("OUT") + "_" + OS.get_environment("BG") + "_" + str(idx) + ".png")
