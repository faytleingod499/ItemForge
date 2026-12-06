extends Node
# ItemForge's volume slider in the game's settings menu ("Item Sound Volume"), next to Instrument Volume.
# It controls every sound registered with register_sound (they play on the audio bus "ItemForge", which goes to the game's
# "SFX" bus, so the game's own Sound Effect Volume still applies on top). Saved in user://itemforge_settings.json.

const BUS = "ItemForge"
const FILE = "user://itemforge_settings.json"
const ROW_NAME = "ItemForgeVolumeRow"
const LIGHTS_ROW_NAME = "ItemForgeLightsRow"

var volume = 1.0
var lights_on = true            # "Item Lights" setting: the small lights that held items (rods) carry
var _slider = null
var _label = null
var _lights_button = null

func _ready():
	_load()
	_ensure_bus()
	_apply()

func _ensure_bus():
	if AudioServer.get_bus_index(BUS) != -1:
		return
	AudioServer.add_bus()
	var i = AudioServer.get_bus_count() - 1
	AudioServer.set_bus_name(i, BUS)
	AudioServer.set_bus_send(i, "SFX" if AudioServer.get_bus_index("SFX") != -1 else "Master")

func _apply():
	var i = AudioServer.get_bus_index(BUS)
	if i != -1:
		AudioServer.set_bus_volume_db(i, linear2db(volume) if volume > 0.001 else -80.0)

func _load():
	var f = File.new()
	if f.open(FILE, File.READ) != OK:
		return
	var r = JSON.parse(f.get_as_text())
	f.close()
	if r.error == OK and typeof(r.result) == TYPE_DICTIONARY:
		volume = clamp(float(r.result.get("volume", 1.0)), 0.0, 2.0)
		lights_on = bool(r.result.get("lights", true))

func _save():
	var f = File.new()
	if f.open(FILE, File.WRITE) == OK:
		f.store_string(JSON.print({"volume": volume, "lights": lights_on}))
		f.close()

# The settings menu is an autoload; (re)build the row whenever it is missing.
func _process(_delta):
	if is_instance_valid(_slider) and is_instance_valid(_lights_button):
		return
	if is_instance_valid(_slider):
		_build_lights_row()
		return
	var menu = get_node_or_null("/root/OptionsMenu")
	if menu == null:
		return
	var src = menu.find_node("ins_vol", true, false)       # the Instrument Volume row (an HBoxContainer)
	while src != null and not (src is HBoxContainer):
		src = src.get_parent()
	if src == null or src.get_parent() == null:
		return
	if src.get_parent().has_node(ROW_NAME):
		src.get_parent().get_node(ROW_NAME).queue_free()
	var row = src.duplicate()
	row.name = ROW_NAME
	_strip(row)
	var parent = src.get_parent()
	parent.add_child(row)
	parent.move_child(row, src.get_index() + 1)
	var sep = null                                         # copy the separator the game puts after each row, too
	if src.get_index() + 1 < parent.get_child_count():
		var nxt = parent.get_child(src.get_index() + 2) if src.get_index() + 2 < parent.get_child_count() else null
		if nxt != null and nxt is HSeparator:
			sep = nxt.duplicate()
			sep.name = "ItemForgeVolumeSep"
			parent.add_child(sep)
			parent.move_child(sep, row.get_index() + 1)
	var labels = []
	var sliders = []
	_collect(row, labels, sliders)
	if sliders.empty():
		return
	_slider = sliders[0]
	for l in labels:
		if l.get_parent() == row:
			l.text = "Item Sound Volume: "
		else:
			_label = l
	_slider.value = volume
	_slider.connect("value_changed", self, "_changed")
	_changed(volume, false)
	_build_lights_row()

# "Item Lights: On / Off" under the volume slider (a copy of the game's own "Catch Bell" dropdown row).
func _build_lights_row():
	var menu = get_node_or_null("/root/OptionsMenu")
	if menu == null or not is_instance_valid(_slider):
		return
	var src = menu.find_node("catch_bell", true, false)
	while src != null and not (src is HBoxContainer):
		src = src.get_parent()
	var vol_row = _slider.get_parent()
	while vol_row != null and vol_row.name != ROW_NAME:
		vol_row = vol_row.get_parent()
	if src == null or vol_row == null:
		return
	var parent = vol_row.get_parent()
	if parent.has_node(LIGHTS_ROW_NAME):
		parent.get_node(LIGHTS_ROW_NAME).queue_free()
	var row = src.duplicate()
	row.name = LIGHTS_ROW_NAME
	_strip(row)
	var button = null
	for c in row.get_children():
		if c is OptionButton:
			button = c
		elif c is Label:
			c.text = "Item Lights: "
	if button == null:
		row.queue_free()
		return
	button.clear()
	button.add_item("On")
	button.add_item("Off")
	button.selected = 0 if lights_on else 1
	for con in button.get_signal_connection_list("item_selected"):
		button.disconnect("item_selected", con.target, con.method)
	button.connect("item_selected", self, "_lights_changed")
	parent.add_child(row)
	parent.move_child(row, vol_row.get_index() + 1)
	_lights_button = button

func _lights_changed(index):
	lights_on = index == 0
	_save()

func _strip(n):
	n.unique_name_in_owner = false
	if n is OptionButton:
		for con in n.get_signal_connection_list("item_selected"):
			n.disconnect("item_selected", con.target, con.method)
	for c in n.get_children():
		_strip(c)
	if n is Range:
		for con in n.get_signal_connection_list("value_changed"):
			n.disconnect("value_changed", con.target, con.method)

func _collect(n, labels, sliders):
	for c in n.get_children():
		if c is Label:
			labels.append(c)
		elif c is HSlider:
			sliders.append(c)
		_collect(c, labels, sliders)

func _changed(v, save = true):
	volume = float(v)
	if _label != null:
		_label.text = str(stepify(volume * 100.0, 1)) + "%"
	_apply()
	if save:
		_save()
