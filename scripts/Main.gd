extends Node3D
## INDUS Rail — prototype 1
## Indian express train on a straight route: drive, brake, horn, cameras.
## World is built in code so every part is easy to change and grow.

const TRACK_LENGTH := 3000.0
const MAX_SPEED := 30.5 # m/s, about 110 km/h

var train: Node3D
var camera: Camera3D
var speed := 0.0 # m/s
var throttle := 0 # 0..8 notches, like a real loco
var braking := false
var distance := 0.0
var camera_mode := 0 # 0 chase, 1 cab, 2 trackside
var speed_label: Label
var info_label: Label
var horn_player: AudioStreamPlayer

func _ready() -> void:
	_build_light_and_sky()
	_build_ground()
	_build_track()
	_build_scenery()
	_build_station(120.0, "Rampur")
	_build_station(1500.0, "Kasba Junction")
	_build_station(2800.0, "Sheher Central")
	train = _build_train()
	add_child(train)
	camera = Camera3D.new()
	camera.fov = 62.0
	camera.far = 900.0
	add_child(camera)
	_build_hud()
	_build_horn()

func _process(delta: float) -> void:
	# Realistic feel: heavy train accelerates slowly, brakes take distance.
	var accel := 0.0
	if throttle > 0 and not braking:
		accel = throttle * 0.09 * (1.0 - speed / (MAX_SPEED * 1.15))
	if braking:
		accel = -0.55
	accel -= speed * 0.004 # air resistance
	speed = clamp(speed + accel * delta, 0.0, MAX_SPEED)
	distance += speed * delta
	if distance > TRACK_LENGTH - 60.0:
		distance = TRACK_LENGTH - 60.0
		speed = 0.0
	train.position.z = -distance
	_update_camera(delta)
	speed_label.text = "%d km/h" % int(speed * 3.6)
	var next_station := "Sheher Central"
	var remain := 2800.0 - distance
	if distance < 1500.0:
		next_station = "Kasba Junction"
		remain = 1500.0 - distance
	if distance < 120.0:
		next_station = "Rampur"
		remain = 120.0 - distance
	info_label.text = "%d FPS   Throttle %d/8%s   Next: %s  %d m" % [
		Engine.get_frames_per_second(), throttle, "   BRAKE" if braking else "", next_station, int(max(remain, 0.0))]

func _update_camera(_delta: float) -> void:
	var tz := -distance
	match camera_mode:
		0: # chase, behind and above the train
			camera.position = Vector3(11.0, 7.5, tz + 38.0)
			camera.look_at(Vector3(0, 2.0, tz - 18.0), Vector3.UP)
		1: # cab view
			camera.position = Vector3(0.7, 3.1, tz - 8.6)
			camera.look_at(Vector3(0.4, 2.2, tz - 80.0), Vector3.UP)
		2: # trackside, train passes the camera
			var side_z: float = -floor(distance / 400.0) * 400.0 - 120.0
			camera.position = Vector3(9.0, 2.2, side_z)
			camera.look_at(Vector3(0, 2.0, tz), Vector3.UP)

# ---------------- world building ----------------

func _mat(color: Color, rough := 0.9, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metallic
	return m

func _box(parent: Node, size: Vector3, pos: Vector3, color: Color, rough := 0.9) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _mat(color, rough)
	mi.mesh = mesh
	mi.position = pos
	parent.add_child(mi)
	return mi

func _cylinder(parent: Node, radius: float, height: float, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.material = _mat(color)
	mi.mesh = mesh
	mi.position = pos
	parent.add_child(mi)
	return mi

func _build_light_and_sky() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -35.0, 0.0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 220.0
	add_child(sun)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.12, 0.38, 0.85)
	sky_mat.sky_energy_multiplier = 0.85
	sky_mat.sky_horizon_color = Color(0.75, 0.85, 0.95)
	sky_mat.ground_bottom_color = Color(0.35, 0.45, 0.3)
	sky_mat.ground_horizon_color = Color(0.75, 0.85, 0.95)
	sky.sky_material = sky_mat
	e.sky = sky
	e.background_mode = Environment.BG_SKY
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	e.fog_enabled = true
	e.fog_light_color = Color(0.75, 0.85, 0.95)
	e.fog_density = 0.0006
	env.environment = e
	add_child(env)

func _build_ground() -> void:
	_box(self, Vector3(600, 1, TRACK_LENGTH + 600), Vector3(0, -0.55, -TRACK_LENGTH / 2.0),
			Color(0.32, 0.55, 0.25))
	# Field patches on both sides, Indian countryside feel
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var field_colors := [Color(0.45, 0.65, 0.28), Color(0.6, 0.72, 0.3),
			Color(0.75, 0.68, 0.35), Color(0.35, 0.6, 0.3)]
	for i in range(40):
		var side := 1.0 if i % 2 == 0 else -1.0
		var x := side * rng.randf_range(25.0, 160.0)
		var z := -rng.randf_range(0.0, TRACK_LENGTH)
		_box(self, Vector3(rng.randf_range(30.0, 70.0), 0.15, rng.randf_range(40.0, 90.0)),
				Vector3(x, -0.02, z), field_colors[i % field_colors.size()])

func _build_track() -> void:
	# Ballast strip
	_box(self, Vector3(5.2, 0.35, TRACK_LENGTH), Vector3(0, 0.05, -TRACK_LENGTH / 2.0),
			Color(0.45, 0.43, 0.4))
	# Sleepers with MultiMesh so thousands stay cheap
	var sleeper_mesh := BoxMesh.new()
	sleeper_mesh.size = Vector3(2.6, 0.12, 0.32)
	sleeper_mesh.material = _mat(Color(0.3, 0.22, 0.16))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = sleeper_mesh
	var count := int(TRACK_LENGTH / 1.4)
	mm.instance_count = count
	for i in range(count):
		var t := Transform3D(Basis.IDENTITY, Vector3(0, 0.26, -i * 1.4))
		mm.set_instance_transform(i, t)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	add_child(mmi)
	# Rails, shiny steel
	for side in [-0.75, 0.75]:
		var rail := _box(self, Vector3(0.09, 0.16, TRACK_LENGTH),
				Vector3(side, 0.4, -TRACK_LENGTH / 2.0), Color(0.75, 0.78, 0.82), 0.25)
		(rail.mesh as BoxMesh).material.metallic = 0.9
	# Overhead electric poles and wire
	var z := 0.0
	while z > -TRACK_LENGTH:
		_cylinder(self, 0.09, 6.4, Vector3(3.4, 3.2, z), Color(0.35, 0.37, 0.4))
		_box(self, Vector3(3.6, 0.09, 0.09), Vector3(1.7, 6.1, z), Color(0.35, 0.37, 0.4))
		z -= 90.0
	_box(self, Vector3(0.03, 0.03, TRACK_LENGTH), Vector3(0, 5.75, -TRACK_LENGTH / 2.0),
			Color(0.15, 0.15, 0.15))

func _build_scenery() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in range(110):
		var side := 1.0 if rng.randf() > 0.5 else -1.0
		var x := side * rng.randf_range(9.0, 90.0)
		var z := -rng.randf_range(0.0, TRACK_LENGTH)
		var h := rng.randf_range(2.2, 4.2)
		_cylinder(self, 0.16, h * 0.5, Vector3(x, h * 0.25, z), Color(0.35, 0.25, 0.16))
		var crown := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = h * 0.55
		sphere.height = h * 1.1
		sphere.material = _mat(Color(0.2, 0.45, 0.2).lerp(Color(0.35, 0.6, 0.25), rng.randf()))
		crown.mesh = sphere
		crown.position = Vector3(x, h, z)
		add_child(crown)
	# Village houses
	for i in range(22):
		var side := 1.0 if rng.randf() > 0.5 else -1.0
		var x := side * rng.randf_range(22.0, 70.0)
		var z := -rng.randf_range(0.0, TRACK_LENGTH)
		var w := rng.randf_range(5.0, 9.0)
		var h := rng.randf_range(3.0, 5.5)
		var wall: Color = [Color(0.92, 0.85, 0.7), Color(0.85, 0.7, 0.55),
				Color(0.8, 0.82, 0.85), Color(0.9, 0.75, 0.6)][i % 4]
		_box(self, Vector3(w, h, w), Vector3(x, h / 2.0, z), wall)
		_box(self, Vector3(w + 0.6, 0.35, w + 0.6), Vector3(x, h + 0.18, z),
				Color(0.55, 0.3, 0.2))

func _build_station(at: float, station_name: String) -> void:
	var z := -at
	# Platform
	_box(self, Vector3(4.5, 0.9, 160), Vector3(-4.6, 0.45, z), Color(0.72, 0.7, 0.68))
	_box(self, Vector3(4.5, 0.08, 160), Vector3(-4.6, 0.94, z), Color(0.85, 0.83, 0.8))
	# Shelter roof on poles
	for dz in [-50.0, -25.0, 0.0, 25.0, 50.0]:
		_cylinder(self, 0.08, 3.4, Vector3(-6.2, 2.6, z + dz), Color(0.3, 0.35, 0.45))
	_box(self, Vector3(4.8, 0.15, 120), Vector3(-4.6, 4.35, z), Color(0.2, 0.4, 0.65))
	# Station building
	_box(self, Vector3(7, 4.2, 26), Vector3(-11.5, 2.1, z), Color(0.95, 0.88, 0.72))
	_box(self, Vector3(7.8, 0.4, 27), Vector3(-11.5, 4.4, z), Color(0.6, 0.32, 0.2))
	# Name board, Hindi + English feel
	var board := Label3D.new()
	board.text = station_name
	board.font_size = 96
	board.modulate = Color(1, 1, 1)
	board.outline_size = 12
	board.outline_modulate = Color(0.05, 0.15, 0.4)
	board.position = Vector3(-6.4, 3.4, z)
	board.rotation_degrees = Vector3(0, 90, 0)
	board.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	add_child(board)
	_box(self, Vector3(0.15, 1.5, 11), Vector3(-6.55, 3.4, z), Color(0.08, 0.2, 0.55))
	# Benches and waiting people (simple figures)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(at)
	for i in range(10):
		var pz := z + rng.randf_range(-55.0, 55.0)
		_cylinder(self, 0.22, 1.05, Vector3(-4.4 + rng.randf_range(-0.8, 0.8), 1.5, pz),
				[Color(0.85, 0.3, 0.25), Color(0.25, 0.45, 0.85),
				Color(0.95, 0.75, 0.25), Color(0.3, 0.7, 0.4)][i % 4])
		var head := MeshInstance3D.new()
		var hs := SphereMesh.new()
		hs.radius = 0.19
		hs.height = 0.38
		hs.material = _mat(Color(0.55, 0.38, 0.26))
		head.mesh = hs
		head.position = Vector3(-4.4, 2.25, pz)
		add_child(head)

# ---------------- train ----------------

func _build_train() -> Node3D:
	var t := Node3D.new()
	# WAP-7 style locomotive: white body, red band, dark roof
	var loco := Node3D.new()
	_box(loco, Vector3(3.0, 0.5, 18.5), Vector3(0, 0.85, 0), Color(0.16, 0.16, 0.18))
	_box(loco, Vector3(3.05, 2.5, 18.0), Vector3(0, 2.35, 0), Color(0.94, 0.94, 0.95))
	_box(loco, Vector3(3.1, 0.85, 18.05), Vector3(0, 1.75, 0), Color(0.82, 0.12, 0.14))
	_box(loco, Vector3(3.1, 0.5, 18.05), Vector3(0, 2.95, 0), Color(0.15, 0.25, 0.6))
	_box(loco, Vector3(2.9, 0.35, 17.6), Vector3(0, 3.78, 0), Color(0.25, 0.25, 0.28))
	# Cab windows front and back
	_box(loco, Vector3(2.4, 0.95, 0.12), Vector3(0, 3.0, -9.05), Color(0.08, 0.12, 0.18), 0.2)
	_box(loco, Vector3(2.4, 0.95, 0.12), Vector3(0, 3.0, 9.05), Color(0.08, 0.12, 0.18), 0.2)
	# Headlight
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 2.4, -9.4)
	lamp.light_energy = 0.7
	lamp.omni_range = 14.0
	loco.add_child(lamp)
	_box(loco, Vector3(0.5, 0.35, 0.1), Vector3(0, 2.4, -9.08), Color(1.0, 0.95, 0.75))
	# Pantograph
	_box(loco, Vector3(0.08, 1.5, 0.08), Vector3(-0.7, 4.6, 3.5), Color(0.2, 0.2, 0.2))
	_box(loco, Vector3(0.08, 1.5, 0.08), Vector3(0.7, 4.6, 3.5), Color(0.2, 0.2, 0.2))
	_box(loco, Vector3(1.9, 0.07, 0.5), Vector3(0, 5.38, 3.5), Color(0.2, 0.2, 0.2))
	_add_bogies(loco, [-6.2, 6.2])
	t.add_child(loco)
	# LHB red coaches
	for i in range(6):
		var coach := Node3D.new()
		coach.position.z = 21.5 + i * 22.0
		_box(coach, Vector3(3.0, 0.5, 21.0), Vector3(0, 0.85, 0), Color(0.16, 0.16, 0.18))
		_box(coach, Vector3(3.05, 2.6, 21.2), Vector3(0, 2.4, 0), Color(0.78, 0.1, 0.12))
		_box(coach, Vector3(3.1, 0.95, 21.25), Vector3(0, 2.95, 0), Color(0.1, 0.14, 0.2), 0.25)
		_box(coach, Vector3(3.1, 0.32, 21.25), Vector3(0, 1.55, 0), Color(0.95, 0.8, 0.25))
		_box(coach, Vector3(2.85, 0.3, 20.8), Vector3(0, 3.85, 0), Color(0.8, 0.8, 0.82))
		_add_bogies(coach, [-7.6, 7.6])
		t.add_child(coach)
	return t

func _add_bogies(parent: Node, offsets: Array) -> void:
	for oz in offsets:
		_box(parent, Vector3(2.4, 0.55, 3.4), Vector3(0, 0.48, oz), Color(0.12, 0.12, 0.13))
		for wx in [-0.75, 0.75]:
			for wz in [-1.1, 1.1]:
				var wheel := _cylinder(parent, 0.42, 0.18, Vector3(wx, 0.42, oz + wz),
						Color(0.1, 0.1, 0.11))
				wheel.rotation_degrees = Vector3(0, 0, 90)

# ---------------- HUD and horn ----------------

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	speed_label = Label.new()
	speed_label.add_theme_font_size_override("font_size", 54)
	speed_label.add_theme_color_override("font_color", Color(0.05,0.1,0.2))
	speed_label.add_theme_color_override("font_shadow_color", Color(1,1,1,0.7))
	speed_label.position = Vector2(28, 18)
	layer.add_child(speed_label)
	info_label = Label.new()
	info_label.add_theme_font_size_override("font_size", 26)
	info_label.add_theme_color_override("font_color", Color(0.05,0.1,0.2))
	info_label.position = Vector2(30, 88)
	layer.add_child(info_label)
	var title := Label.new()
	title.text = "INDUS Rail"
	title.add_theme_font_size_override("font_size", 30)
	title.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	title.position = Vector2(-230, 20)
	layer.add_child(title)
	_add_button(layer, "Throttle +", Vector2(28, -190), func() -> void:
		throttle = min(throttle + 1, 8)
		braking = false)
	_add_button(layer, "Throttle -", Vector2(28, -110), func() -> void:
		throttle = max(throttle - 1, 0))
	_add_button(layer, "BRAKE", Vector2(-240, -190), func() -> void:
		braking = not braking
		if braking:
			throttle = 0)
	_add_button(layer, "Horn", Vector2(-240, -110), func() -> void:
		horn_player.play())
	_add_button(layer, "Camera", Vector2(-240, -270), func() -> void:
		camera_mode = (camera_mode + 1) % 3)

func _add_button(layer: CanvasLayer, text: String, offset: Vector2, action: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(190, 68)
	b.add_theme_font_size_override("font_size", 26)
	if offset.x < 0:
		b.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	else:
		b.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	b.position = offset
	b.pressed.connect(action)
	layer.add_child(b)

func _build_horn() -> void:
	# Two-tone Indian loco horn, generated so no audio file is needed.
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 22050
	var frames := 22050
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in range(frames):
		var t := float(i) / 22050.0
		var env: float = min(1.0, t * 12.0) * min(1.0, (1.0 - t) * 6.0)
		var v: float = (sin(TAU * 370.0 * t) + sin(TAU * 466.0 * t)) * 0.32 * env
		var s := int(clamp(v, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, s)
	stream.data = data
	horn_player = AudioStreamPlayer.new()
	horn_player.stream = stream
	add_child(horn_player)
