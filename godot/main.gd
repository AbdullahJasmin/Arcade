extends Node3D
# Spike Ball. Phones join over Wi-Fi (net.gd); keyboard players are optional.

const HX := 48.0   # half length of pitch
const HZ := 30.0   # half width
const GW := 8.0    # half width of goal mouth
const GH := 6.0
const SPEED := 18.0
const BOOSTSPEED := 40.0
const BOOST_MAX := 100.0
const CEIL := 30.0
const QR := preload("res://qr.gd")
const GRAVITY := 22.0
const JUMP := 10.0
const DEMO_SPEED := 30.0
const RED := Color("ff4d61")
const BLUE := Color("2fb4ff")
const KB := [[KEY_W, KEY_S, KEY_A, KEY_D, KEY_SPACE, KEY_SHIFT, KEY_E], [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_ENTER, KEY_PERIOD, KEY_SLASH]]

var net = preload("res://net.gd").new()
var cars := []
var next_uid := 0
var ball: Node3D
var ball_vel := Vector3.ZERO
var carrier = null
var held := 0.0
var score := [0, 0]
var time_left := 180.0
var pause := 0.0
var spike_rush := true
var score_label: Label
var banner: Label
var info: Label
var menu: Control
var env: Environment
var sun: DirectionalLight3D
var mode_pick: OptionButton
var sky_pick: OptionButton
var kb_pick: OptionButton
var team_picks := []
var cam: Camera3D
var cam_mode := 1   # 0 wide, 1 follows the ball
var zoom := 1.0
var look := Vector3.ZERO
var clock := 0.0
var boards := []
var address := ""
var pads := []
var rim: DirectionalLight3D
var board: Label3D
var cam_attr: CameraAttributesPractical
var conn_label: Label
var alt_label: Label
var humans := {}
var per_side := 3
var per_pick: OptionButton
var chasers := {0: -1, 1: -1}
var switch_t := 0.0
var radar_t := 0.0
var orbs := []
var orb_t := 0.0
var trauma := 0.0
var toast_label: Label
var ball_trail: CPUParticles3D
var meter_t := 0.0
var lobby_box: VBoxContainer
var qr_rect: TextureRect
var addr_label: Label
var len_pick: OptionButton
var music_player: AudioStreamPlayer

func mat(col: Color, glow := 0.0, rough := 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	if col.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = glow
	return m

func part(parent: Node, mesh: Mesh, pos: Vector3, material: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = material
	n.position = pos
	n.rotation_degrees = rot
	parent.add_child(n)
	return n

func box(parent: Node, size: Vector3, pos: Vector3, material: Material) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return part(parent, b, pos, material)

func cyl(r_top: float, r_bottom: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bottom
	c.height = h
	return c

func label(parent: Node, text: String, pos: Vector3, size: int, col: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.01
	l.modulate = col
	l.outline_size = 12
	l.outline_modulate = Color("10132b")
	l.position = pos
	parent.add_child(l)
	return l

func _ready():
	build_arena()
	make_ball()
	make_hud()
	make_menu()
	set_sky(0)
	add_child(net)
	net.joined.connect(on_join)
	net.left.connect(on_left)
	net.request.connect(func(ip): conn_label.text = "Page opened from %s ✓" % ip)
	net.controls.connect(on_controls)
	address = my_ip()
	if net.start():
		info.text = "Phones: open http://%s:8080" % address
	else:
		info.text = "Could not open ports 8080/8081 (is another copy running?)"
	refresh_qr()
	start_audio()
	build_roster()
	kickoff()
	if "--shot" in OS.get_cmdline_user_args():
		screenshot()

func line(a: Vector2, b: Vector2):
	var c := (a + b) / 2.0
	var d := (b - a).abs() + Vector2(0.2, 0.2)
	box(self, Vector3(d.x, 0.04, d.y), Vector3(c.x, 0.02, c.y), mat(Color("eefff4"), 0.2))

func set_sky(i: int):
	var night := i == 0
	var sky := PanoramaSkyMaterial.new()
	sky.panorama = load("res://assets/night.hdr" if night else "res://assets/sunset.hdr")
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.8 if night else 0.8
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.ssao_enabled = true
	env.glow_intensity = 0.6 if night else 0.3
	sun.light_color = Color("b9c8ff") if night else Color("ffc08a")
	sun.light_energy = 1.6 if night else 1.8
	rim.light_color = Color("5a8bff") if night else Color("ff7a9c")
	rim.light_energy = 1.2 if night else 0.8
	env.tonemap_exposure = 1.1
	sun.rotation_degrees = Vector3(-55 if night else -28, 25 if night else 55, 0)

# ---------- menu and HUD ----------
func option(parent: Node, title: String, items: Array, chosen := 0) -> OptionButton:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = title
	l.custom_minimum_size.x = 220
	row.add_child(l)
	var o := OptionButton.new()
	for item in items:
		o.add_item(item)
	o.select(chosen)
	o.custom_minimum_size.x = 220
	row.add_child(o)
	parent.add_child(row)
	return o

func make_hud():
	var layer := CanvasLayer.new()
	add_child(layer)
	for i in 2:
		var l := Label.new()
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.set_anchors_preset(Control.PRESET_TOP_WIDE)
		l.offset_top = 16 if i == 0 else 240
		l.add_theme_font_size_override("font_size", 48 if i == 0 else 110)
		l.add_theme_constant_override("outline_size", 14)
		l.add_theme_color_override("font_outline_color", Color("10132b"))
		layer.add_child(l)
		if i == 0: score_label = l
		else: banner = l
	var vig := ColorRect.new()
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vs := Shader.new()
	vs.code = "shader_type canvas_item;\nvoid fragment() { vec2 uv = UV - 0.5; float v = smoothstep(0.35, 0.85, length(uv * vec2(1.1, 1.0))); COLOR = vec4(0.0, 0.0, 0.05, v * 0.45); }"
	var vm := ShaderMaterial.new()
	vm.shader = vs
	vig.material = vm
	layer.add_child(vig)
	toast_label = Label.new()
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	toast_label.offset_top = 110
	toast_label.add_theme_font_size_override("font_size", 56)
	toast_label.add_theme_constant_override("outline_size", 12)
	toast_label.add_theme_color_override("font_outline_color", Color("10132b"))
	toast_label.modulate.a = 0.0
	layer.add_child(toast_label)
	info = Label.new()
	info.position = Vector2(16, 12)
	info.add_theme_font_size_override("font_size", 20)
	layer.add_child(info)
	var hint := Label.new()
	hint.text = "Esc menu   Z camera   +/- or wheel zoom"
	hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hint.position = Vector2(16, 690)
	layer.add_child(hint)

func add_car(id: String, player_name: String, team: int, kb := -1) -> Dictionary:
	var n := Node3D.new()
	add_child(n)
	var model: Node3D = load("res://assets/car.glb").instantiate()
	model.rotation_degrees.y = 90
	model.scale = Vector3.ONE * 0.78
	model.position.y = 0.1
	n.add_child(model)
	var spikes := Node3D.new()
	spikes.position = Vector3(1.5, 0.72, 0)
	n.add_child(spikes)
	for z in [-0.6, -0.3, 0.0, 0.3, 0.6]:
		part(spikes, cyl(0.0, 0.075, 0.7), Vector3(0.35, 0, z), mat(Color("e8edff"), 0, 0.2), Vector3(0, 0, -90))
	var flame := CPUParticles3D.new()
	var dot := SphereMesh.new()
	dot.radius = 0.22
	dot.height = 0.44
	dot.material = mat(Color("ff9f1c"), 3.0)
	flame.mesh = dot
	flame.position = Vector3(-1.9, 0.5, 0)
	flame.direction = Vector3(-1, 0, 0)
	flame.spread = 8
	flame.gravity = Vector3.ZERO
	flame.initial_velocity_min = 6
	flame.initial_velocity_max = 9
	flame.lifetime = 0.25
	flame.amount = 24
	flame.emitting = false
	n.add_child(flame)
	var smoke := CPUParticles3D.new()
	var puff := SphereMesh.new()
	puff.radius = 0.35
	puff.height = 0.7
	puff.material = mat(Color(0.15, 0.15, 0.15, 0.7))
	smoke.mesh = puff
	smoke.position = Vector3(1.2, 1.0, 0)
	smoke.direction = Vector3.UP
	smoke.spread = 15
	smoke.gravity = Vector3.ZERO
	smoke.initial_velocity_min = 1.5
	smoke.initial_velocity_max = 2.5
	smoke.lifetime = 1.2
	smoke.amount = 14
	smoke.emitting = false
	n.add_child(smoke)
	var bar := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.8, 0.16)
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bm.billboard_keep_scale = true
	quad.material = bm
	bar.mesh = quad
	add_child(bar)
	var eng := AudioStreamPlayer3D.new()
	eng.stream = loop_stream("engine")
	eng.unit_size = 14.0
	eng.max_distance = 120.0
	n.add_child(eng)
	eng.play()
	var bsnd := AudioStreamPlayer3D.new()
	bsnd.stream = loop_stream("boost")
	bsnd.unit_size = 14.0
	bsnd.volume_db = -8.0
	n.add_child(bsnd)
	var bbar := MeshInstance3D.new()
	var bq := QuadMesh.new()
	bq.size = Vector2(1.8, 0.1)
	var bbm := StandardMaterial3D.new()
	bbm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bbm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bbm.billboard_keep_scale = true
	bbm.albedo_color = Color("ffb340")
	bq.material = bbm
	bbar.mesh = bq
	add_child(bbar)
	var tag := label(self, player_name, Vector3.ZERO, 56, Color.WHITE)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	var c := {"uid": next_uid, "id": id, "name": player_name, "kb": kb, "team": team, "node": n, "spikes": spikes, "flame": flame, "smoke": smoke, "bar": bar, "tag": tag,
		"vel": Vector3.ZERO, "vy": 0.0, "cool": 0.0, "no_catch": 0.0, "hit": 0.0, "stun": 0.0, "mode": 0, "wall_n": Vector3.ZERO, "driver": "", "slot": 0, "jumps": 0, "jump_held": false, "air_t": 0.0, "spin_axis": Vector3.UP, "spin_left": 0.0, "spin_rate": 0.0, "boost": 33.0, "boosting": false, "engine": eng, "bsnd": bsnd, "bbar": bbar, "hp": 100.0, "dead": false, "respawn": 0.0,
		"input": {"x": 0.0, "z": 0.0, "boost": false, "jump": false, "release": false}}
	next_uid += 1
	tint(c, RED if team == 0 else BLUE)
	cars.append(c)
	spawn(c)
	return c

func tint(c: Dictionary, col: Color):
	for m in c.node.find_children("*", "MeshInstance3D", true, false):
		for i in m.mesh.get_surface_count():
			var mt = m.mesh.surface_get_material(i)
			if mt and mt.resource_name.begins_with("Paint"):
				var d: StandardMaterial3D = mt.duplicate()
				d.albedo_color = col if mt.resource_name.begins_with("Paint 1") else col.darkened(0.6)
				m.set_surface_override_material(i, d)

func remove_car(c: Dictionary):
	if has_ball(c):
		carrier = null
	for k in ["node", "bar", "bbar", "tag"]:
		c[k].queue_free()
	cars.erase(c)

func find_car(id: String):
	for c in cars:
		if c.id == id:
			return c
	return null

func has_ball(c: Dictionary) -> bool:
	return carrier != null and carrier.uid == c.uid

func spawn(c: Dictionary):
	var mates := cars.filter(func(o): return o.team == c.team)
	var slot := 0
	for i in mates.size():
		if mates[i].uid == c.uid:
			slot = i
	var gap := minf(8.0, (HZ * 2.0 - 10.0) / maxf(mates.size() - 1.0, 1.0))
	c.node.position = Vector3(-HX * 0.5 if c.team == 0 else HX * 0.5, 0, (slot - (mates.size() - 1) / 2.0) * gap)
	c.node.rotation.y = 0.0 if c.team == 0 else PI
	c.vel = Vector3.ZERO
	c.vy = 0.0
	c.hp = 100.0
	c.boost = 33.0
	c.dead = false
	c.stun = 0.0
	c.mode = 0
	c.node.visible = true

func kickoff():
	carrier = null
	ball.position = Vector3(0, 1.0, 0)
	ball_vel = Vector3.ZERO
	for c in cars:
		spawn(c)
	for p in pads:
		p.t = 0.0
		p.node.visible = true

func buzz(c: Dictionary, ms: int):
	if c.id != "":
		net.send(c.id, {"buzz": ms})

# ---------- game ----------
func make_ball():
	ball = Node3D.new()
	add_child(ball)
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	var m := mat(Color("ffcf3a"), 0.9, 0.15)
	m.metallic = 0.3
	part(ball, s, Vector3.ZERO, m)
	var glow := OmniLight3D.new()
	glow.light_color = Color("ffcf3a")
	glow.omni_range = 7
	glow.light_energy = 1.5
	ball.add_child(glow)
	ball_trail = CPUParticles3D.new()
	var tdot := SphereMesh.new()
	tdot.radius = 0.25
	tdot.height = 0.5
	tdot.material = mat(Color("ffcf3a"), 3.0)
	ball_trail.mesh = tdot
	ball_trail.amount = 30
	ball_trail.lifetime = 0.5
	ball_trail.gravity = Vector3.ZERO
	ball_trail.local_coords = false
	ball_trail.emitting = false
	ball.add_child(ball_trail)

func key(k: int) -> float:
	return 1.0 if Input.is_physical_key_pressed(k) else 0.0

func fire(pos: Vector3, col: Color):
	var p := CPUParticles3D.new()
	var dot := SphereMesh.new()
	dot.radius = 0.12
	dot.height = 0.24
	dot.material = mat(col, 4.0)
	p.mesh = dot
	p.position = pos
	p.amount = 120
	p.one_shot = true
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 180
	p.initial_velocity_min = 6
	p.initial_velocity_max = 14
	p.gravity = Vector3(0, -9, 0)
	p.lifetime = 1.6
	add_child(p)
	p.emitting = true
	get_tree().create_timer(3.0).timeout.connect(p.queue_free)

func drop_ball(c: Dictionary, other: Dictionary):
	var away: Vector3 = (c.node.position - other.node.position).normalized()
	ball_vel = c.vel + other.vel * 0.6 + away * 5.0 + Vector3(0, 4.0, 0)
	c.no_catch = 0.8
	other.no_catch = 0.3
	carrier = null

func move_ball(dt: float):
	if carrier != null:
		var c: Dictionary = carrier
		held += dt
		ball.position = c.node.position + c.node.basis.x * 2.9 + Vector3(0, 0.95, 0)
		if held > 5.0 or c.input.release:
			ball_vel = c.vel + c.node.basis.x * 16.0 + Vector3(0, 4, 0)
			c.no_catch = 0.6
			carrier = null
	else:
		ball_vel.y -= 14.0 * dt
		ball_vel.x *= 1.0 - 0.4 * dt
		ball_vel.z *= 1.0 - 0.4 * dt
		ball.position += ball_vel * dt
		if ball.position.y > CEIL - 1.0:
			ball.position.y = CEIL - 1.0
			ball_vel.y = -absf(ball_vel.y) * 0.6
		ball.rotate_z(-ball_vel.x * dt)
		ball.rotate_x(ball_vel.z * dt)
		if ball.position.y < 1.0:
			ball.position.y = 1.0
			ball_vel.y = -ball_vel.y * 0.65 if ball_vel.y < -2 else 0.0
		if absf(ball.position.z) > HZ - 1.0:
			ball.position.z = signf(ball.position.z) * (HZ - 1.0)
			ball_vel.z = -ball_vel.z
		for c in cars:
			if c.dead:
				continue
			var loc: Vector3 = c.node.basis.inverse() * (ball.position - c.node.position)
			# Only a ball that meets the spikes squarely is caught
			if spike_rush and c.no_catch <= 0 and loc.x > 1.5 and loc.x < 3.4 and absf(loc.z) < 1.1 and loc.y > 0.2 and loc.y < 2.2:
				carrier = c
				held = 0.0
				buzz(c, 60)
				sfx("catch", c.node.position, 0.0)
				shake(0.15)
				break
			# Anywhere else on the car the ball just bounces off
			for off in [-0.9, 0.9]:
				var centre: Vector3 = c.node.position + c.node.basis.x * off + Vector3(0, 0.8, 0)
				var away: Vector3 = ball.position - centre
				if away.length() < 2.0 and away.length() > 0.01:
					var dir := away.normalized()
					ball_vel = dir * (7.0 + c.vel.length() * 0.9) + Vector3(0, 2.5, 0)
					ball.position = centre + dir * 2.0
	if absf(ball.position.x) > HX - 1.0:
		if absf(ball.position.z) < GW and ball.position.y < GH:
			var team := 0 if ball.position.x > 0 else 1
			score[team] += 1
			banner.text = "GOAL!"
			sfx("goal", Vector3.ZERO, 6.0)
			shake(0.9)
			slowmo(0.35, 0.9)
			toast("GOAL for %s" % ("RED" if team == 0 else "BLUE"), RED if team == 0 else BLUE)
			pause = 2.0
			fire(Vector3(signf(ball.position.x) * HX, 3, 0), RED if team == 0 else BLUE)
			carrier = null
		elif carrier == null:
			ball.position.x = signf(ball.position.x) * (HX - 1.0)
			ball_vel.x = -ball_vel.x

func _unhandled_input(e):
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_Z: cam_mode = 1 - cam_mode
		if e.keycode == KEY_EQUAL: zoom = maxf(zoom - 0.15, 0.5)
		if e.keycode == KEY_MINUS: zoom = minf(zoom + 0.15, 2.0)
	if e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: zoom = maxf(zoom - 0.1, 0.5)
		if e.button_index == MOUSE_BUTTON_WHEEL_DOWN: zoom = minf(zoom + 0.1, 2.0)

func crowd_mat(c1: Color, c2: Color) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled;
uniform vec3 c1;
uniform vec3 c2;
varying vec3 wp;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = vec2(wp.x + wp.z, wp.y * 1.6) * 1.8;
	vec2 g = floor(p);
	vec2 f = fract(p);
	float r = h(g);
	vec3 col = mix(c1, c2, step(0.5, h(g + 7.0)));
	float body = smoothstep(0.5, 0.18, length(f - vec2(0.5, 0.42)));
	float pulse = 0.75 + 0.25 * sin(TIME * 3.0 + r * 40.0);
	ALBEDO = vec3(0.025) + col * body * (0.15 + 0.35 * r);
	EMISSION = col * body * 0.35 * pulse;
	ROUGHNESS = 1.0;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("c1", Vector3(c1.r, c1.g, c1.b))
	m.set_shader_parameter("c2", Vector3(c2.r, c2.g, c2.b))
	return m

func no_shadow(n: MeshInstance3D) -> MeshInstance3D:
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n

func build_arena():
	var world := WorldEnvironment.new()
	env = Environment.new()
	world.environment = env
	env.glow_enabled = true
	add_child(world)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 140
	add_child(sun)
	cam = Camera3D.new()
	cam.fov = 48
	cam.far = 600
	add_child(cam)
	cam.look_at_from_position(Vector3(0, 40, 44), Vector3(0, -1, 2))
	cam_attr = CameraAttributesPractical.new()
	cam_attr.dof_blur_far_enabled = true
	cam_attr.dof_blur_far_distance = 70.0
	cam_attr.dof_blur_far_transition = 40.0
	cam_attr.dof_blur_amount = 0.07
	cam.attributes = cam_attr
	rim = DirectionalLight3D.new()
	rim.light_energy = 0.9
	rim.rotation_degrees = Vector3(-18, 205, 0)
	add_child(rim)
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.12
	env.adjustment_saturation = 1.18
	# Bold mowing stripes, each half tinted towards its team
	for i in 12:
		var w := 2.0 * HX / 12.0
		var g := StandardMaterial3D.new()
		g.albedo_color = (Color("b9e6a8") if i % 2 else Color("6aa85c")).lerp(RED if i < 6 else BLUE, 0.16)
		g.albedo_texture = load("res://assets/grass.jpg")
		g.roughness = 0.9
		g.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		g.uv1_triplanar = true
		g.uv1_world_triplanar = true
		g.uv1_scale = Vector3.ONE * 0.18
		box(self, Vector3(w, 0.4, HZ * 2), Vector3(-HX + w / 2 + i * w, -0.2, 0), g)
	box(self, Vector3(600, 0.2, 600), Vector3(0, -0.5, 0), mat(Color("0d1024"), 0, 0.9))
	for s in [-1.0, 1.0]:
		var zone := RED if s < 0 else BLUE
		box(self, Vector3(12, 0.03, 32), Vector3(s * (HX - 6.0), 0.03, 0), mat(Color(zone, 0.5), 0.6))
	line(Vector2(-HX, -HZ), Vector2(HX, -HZ))
	line(Vector2(-HX, HZ), Vector2(HX, HZ))
	line(Vector2(0, -HZ), Vector2(0, HZ))
	for s in [-1.0, 1.0]:
		line(Vector2(s * HX, -HZ), Vector2(s * HX, HZ))
		line(Vector2(s * (HX - 12), -16), Vector2(s * (HX - 12), 16))
		line(Vector2(s * (HX - 12), -16), Vector2(s * HX, -16))
		line(Vector2(s * (HX - 12), 16), Vector2(s * HX, 16))
	var ring := TorusMesh.new()
	ring.inner_radius = 4.9
	ring.outer_radius = 5.1
	part(self, ring, Vector3(0, 0.02, 0), mat(Color("eefff4"), 0.2)).scale.y = 0.1
	# Glass cube: walls, neon frame and open goals
	var glass := mat(Color(0.55, 0.75, 1.0, 0.07), 0.0, 0.05)
	for z in [-HZ - 0.1]:
		no_shadow(box(self, Vector3(HX * 2, CEIL, 0.2), Vector3(0, CEIL / 2, z), glass))
	for s in [-1.0, 1.0]:
		for z in [-(HZ + GW) / 2, (HZ + GW) / 2]:
			no_shadow(box(self, Vector3(0.2, CEIL, HZ - GW), Vector3(s * (HX + 0.1), CEIL / 2, z), glass))
		no_shadow(box(self, Vector3(0.2, CEIL - GH, GW * 2), Vector3(s * (HX + 0.1), GH + (CEIL - GH) / 2, 0), glass))
		var col: Color = RED if s < 0 else BLUE
		var neon := mat(col, 2.5)
		for z in [-GW, GW]:
			box(self, Vector3(0.3, GH, 0.3), Vector3(s * HX, GH / 2, z), neon)
		box(self, Vector3(0.3, 0.3, GW * 2), Vector3(s * HX, GH, 0), neon)
		box(self, Vector3(3.0, GH, GW * 2), Vector3(s * (HX + 1.6), GH / 2, 0), mat(Color(col, 0.2)))
		no_shadow(box(self, Vector3(0.3, 0.3, HZ * 2), Vector3(s * HX, CEIL, 0), neon))
		no_shadow(box(self, Vector3(HX, 0.3, 0.3), Vector3(s * HX / 2, CEIL, -HZ), neon))
		for z in [-HZ]:
			no_shadow(box(self, Vector3(0.4, CEIL, 0.4), Vector3(s * HX, CEIL / 2, z), mat(Color("2a3070"), 0.6)))
	# LED boards along the walls
	var names := ["ARCADE", "SPIKE BALL", "TURBO", "GOOOAL"]
	for i in int(HX * 2.0 / 4.0):
		var x := -HX + 2.0 + i * 4.0
		for z in [-HZ - 0.9]:
			var bm := mat(Color("2a3070"), 1.2)
			box(self, Vector3(3.8, 0.8, 0.15), Vector3(x, 0.4, z), bm)
			boards.append(bm)
		label(self, names[i % 4], Vector3(x, 0.4, -HZ - 0.8), 56, Color.WHITE)
	build_bowl()
	build_lights_and_skyline()

# ---------- boost pickups ----------
func make_pads():
	var spots := []
	for s in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			spots.append([Vector3(s * (HX - 5), 0.05, z * (HZ - 5)), true])
	spots.append([Vector3(0, 0.05, -(HZ - 4)), true])
	spots.append([Vector3(0, 0.05, HZ - 4), true])
	for x in [-24.0, -12.0, 0.0, 12.0, 24.0]:
		for z in [-9.0, 0.0, 9.0]:
			var p := Vector3(x, 0.05, z)
			if spots.all(func(o): return o[0].distance_to(p) > 4.5):
				spots.append([p, false])
	for sp in spots:
		var n := Node3D.new()
		n.position = sp[0]
		add_child(n)
		var r: float = 1.4 if sp[1] else 0.65
		var col := Color("ffb340") if sp[1] else Color("7ee8ff")
		part(n, cyl(r, r, 0.12), Vector3.ZERO, mat(col, 2.0))
		part(n, cyl(r * 0.35, r * 0.35, 1.2 if sp[1] else 0.7), Vector3(0, 0.6, 0), mat(Color(col, 0.5), 1.5))
		pads.append({"node": n, "big": sp[1], "t": 0.0})

func grab_pads(dt: float):
	for p in pads:
		if p.t > 0.0:
			p.t -= dt
			p.node.visible = p.t <= 0.0
			continue
		for c in cars:
			if c.dead or c.boost >= BOOST_MAX:
				continue
			var d: Vector3 = c.node.position - p.node.position
			d.y = 0.0
			if d.length() < (2.4 if p.big else 1.8):
				c.boost = minf(BOOST_MAX, c.boost + (100.0 if p.big else 12.0))
				p.t = 8.0 if p.big else 4.0
				p.node.visible = false
				sfx("pickup", p.node.position, -2.0)
				buzz(c, 25)
				break

# ---------- audio ----------
func loop_stream(snd: String) -> AudioStreamWAV:
	var s: AudioStreamWAV = load("res://audio/%s.wav" % snd).duplicate()
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = int(s.get_length() * s.mix_rate)
	return s

func sfx(snd: String, pos: Vector3, db := 0.0):
	var p := AudioStreamPlayer3D.new()
	p.stream = load("res://audio/%s.wav" % snd)
	p.volume_db = db
	p.unit_size = 20.0
	p.position = pos
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)

func start_audio():
	var amb := AudioStreamPlayer.new()
	amb.stream = loop_stream("crowd")
	amb.volume_db = -20.0
	add_child(amb)
	amb.play()
	# Optional background track: drop music.ogg (or .mp3) into godot/audio/
	for ext in ["ogg", "mp3"]:
		var path := "res://audio/music.%s" % ext
		if ResourceLoader.exists(path):
			var st = load(path)
			st.loop = true
			music_player = AudioStreamPlayer.new()
			music_player.stream = st
			music_player.volume_db = -10.0
			add_child(music_player)
			music_player.play()

# ---------- menu ----------
func panel() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("141836", 0.94)
	sb.set_corner_radius_all(20)
	sb.set_border_width_all(2)
	sb.border_color = Color("3d4590")
	sb.set_content_margin_all(26)
	p.add_theme_stylebox_override("panel", sb)
	return p

func heading(text: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l

func slider_row(parent: Node, title: String, lo: float, hi: float, value: float, on_change: Callable):
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = title
	l.custom_minimum_size.x = 220
	row.add_child(l)
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = 0.05
	sl.value = value
	sl.custom_minimum_size.x = 220
	sl.value_changed.connect(on_change)
	row.add_child(sl)
	parent.add_child(row)

func make_menu():
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.09, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	menu = dim
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(center)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 28)
	center.add_child(row)
	var jp := panel()
	row.add_child(jp)
	var jl := VBoxContainer.new()
	jl.add_theme_constant_override("separation", 12)
	jp.add_child(jl)
	jl.add_child(heading("JOIN WITH YOUR PHONE", 26, Color("ffd84d")))
	qr_rect = TextureRect.new()
	qr_rect.custom_minimum_size = Vector2(300, 300)
	qr_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	qr_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	qr_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	jl.add_child(qr_rect)
	addr_label = heading("", 20, Color.WHITE)
	jl.add_child(addr_label)
	conn_label = heading("Waiting for a phone to open the page...", 16, Color("8c93c9"))
	jl.add_child(conn_label)
	alt_label = heading("", 14, Color("8c93c9"))
	jl.add_child(alt_label)
	jl.add_child(heading("Players", 22, Color("8fd8ff")))
	lobby_box = VBoxContainer.new()
	lobby_box.custom_minimum_size = Vector2(0, 130)
	jl.add_child(lobby_box)
	var mp := panel()
	row.add_child(mp)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 12)
	mp.add_child(list)
	list.add_child(heading("SPIKE BALL", 44, Color("ffd84d")))
	mode_pick = option(list, "Game mode", ["Spike Rush", "Classic soccer"])
	len_pick = option(list, "Match length", ["1 minute", "3 minutes", "5 minutes"], 1)
	sky_pick = option(list, "Lighting", ["Night", "Sunset"])
	sky_pick.item_selected.connect(set_sky)
	per_pick = option(list, "Cars per side", ["1", "2", "3", "4", "5", "6", "8", "10"], 2)
	kb_pick = option(list, "Keyboard players", ["0", "1 (WASD)", "2 (WASD + arrows)"], 0)
	team_picks = [option(list, "Keyboard P1 team", ["Red", "Blue"], 0), option(list, "Keyboard P2 team", ["Red", "Blue"], 1)]
	slider_row(list, "Camera zoom", 0.5, 2.0, zoom, func(v): zoom = v)
	slider_row(list, "Volume", 0.0, 1.0, 0.8, func(v): AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.001))))
	slider_row(list, "Music", 0.0, 1.0, 0.5, func(v):
		if music_player: music_player.volume_db = linear_to_db(maxf(v, 0.001)) - 6.0)
	var start := Button.new()
	start.text = "START MATCH"
	start.custom_minimum_size = Vector2(0, 66)
	start.add_theme_font_size_override("font_size", 28)
	start.add_theme_color_override("font_color", Color("10132b"))
	for st in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("ffd84d") if st == "normal" else (Color("ffe680") if st == "hover" else Color("d9b72f"))
		sb.set_corner_radius_all(14)
		start.add_theme_stylebox_override(st, sb)
	start.pressed.connect(start_match)
	list.add_child(start)
	list.add_child(heading("Esc returns to this menu", 16, Color("8c93c9")))

func drive(c: Dictionary, dt: float):
	var n: Node3D = c.node
	var inp: Dictionary = c.input
	var dir := Vector3(inp.x, 0, inp.z).limit_length(1)
	c.no_catch -= dt
	c.stun -= dt
	if c.mode == 2:
		drive_wall(c, dt)
		return
	var air: bool = n.position.y > 0.05 or c.vel.y > 0.5
	var jump_pressed: bool = inp.jump and not c.jump_held
	c.jump_held = inp.jump
	c.boosting = inp.boost and c.boost > 0.0 and c.stun <= 0.0
	if c.boosting:
		c.boost = maxf(c.boost - 33.0 * dt, 0.0)
	if not air:
		c.jumps = 0
		c.spin_left = 0.0
		var fwd := n.basis.x
		n.rotation = Vector3(0, atan2(-fwd.z, fwd.x), 0)   # wheels flat again
		if dir.length() > 0.2 and c.stun <= 0.0:
			n.rotation.y = lerp_angle(n.rotation.y, atan2(-dir.z, dir.x), 1.0 - exp(-10.0 * dt))
		var target := dir * SPEED
		var rate := 6.0 if c.stun <= 0.0 else 1.0
		if c.boosting:
			target = n.basis.x * BOOSTSPEED
			target.y = 0.0
			rate = 3.0
		var hv := Vector3(c.vel.x, 0, c.vel.z).lerp(target, 1.0 - exp(-rate * dt))
		c.vel = Vector3(hv.x, maxf(c.vel.y, 0.0), hv.z)
		if jump_pressed:
			c.vel.y = JUMP
			c.jumps = 1
			c.air_t = 0.0
	else:
		c.air_t += dt
		if c.spin_left > 0.0:
			var step := minf(c.spin_rate * dt, c.spin_left)
			n.basis = n.basis.rotated(c.spin_axis, step).orthonormalized()
			c.spin_left -= step
		elif c.stun <= 0.0:
			# stick left/right yaws, up/down pitches (pull back = nose up)
			n.basis = n.basis.rotated(n.basis.y, -dir.x * 3.2 * dt).orthonormalized()
			n.basis = n.basis.rotated(n.basis.z, dir.z * 3.0 * dt).orthonormalized()
		if jump_pressed and c.jumps == 1 and c.air_t < 1.5 and c.spin_left <= 0.0:
			c.jumps = 2
			if dir.length() < 0.3:
				c.vel.y += 8.0
			else:
				var f := n.basis.x
				f.y = 0.0
				var side := n.basis.z
				side.y = 0.0
				c.vel += (f.normalized() * -dir.z + side.normalized() * dir.x) * 16.0 + Vector3(0, 2.0, 0)
				c.spin_axis = (n.basis.z * dir.z + n.basis.x * dir.x).normalized()
				c.spin_left = TAU
				c.spin_rate = TAU / 0.45
		if c.boosting:
			c.vel += n.basis.x * 45.0 * dt
			c.vel = c.vel.limit_length(BOOSTSPEED + 6.0)
		c.vel.y -= GRAVITY * dt
		c.vel *= 1.0 - 0.08 * dt
	n.position += c.vel * dt
	if n.position.y <= 0.0:
		n.position.y = 0.0
		c.vel.y = maxf(c.vel.y, 0.0)
	var pre_v := Vector2(c.vel.x, c.vel.z)
	var lim := n.position.clamp(Vector3(-HX + 2, 0, -HZ + 1.6), Vector3(HX - 2, CEIL - 2, HZ - 1.6))
	if lim.x != n.position.x: c.vel.x = 0.0
	if lim.z != n.position.z: c.vel.z = 0.0
	if lim.y != n.position.y and n.position.y > 0.0: c.vel.y = minf(c.vel.y, 0.0)
	var wall_out := Vector3.ZERO
	if lim.z != n.position.z:
		wall_out = Vector3(0, 0, signf(n.position.z))
	elif lim.x != n.position.x and absf(n.position.z) > GW + 2.0:
		wall_out = Vector3(signf(n.position.x), 0, 0)
	if wall_out != Vector3.ZERO and n.position.y < 4.0 and n.basis.x.dot(wall_out) > 0.5 and pre_v.length() > 8.0:
		c.mode = 2
		c.wall_n = -wall_out
		c.vel = Vector3(0, minf(pre_v.length(), SPEED), 0)
	n.position = lim
	c.flame.emitting = c.boosting

# ---------- crashes: only a supersonic car demolishes ----------
func demolish(c: Dictionary, by: Dictionary):
	if c.dead:
		return
	c.dead = true
	c.respawn = 1.0
	c.node.visible = false
	fire(c.node.position + Vector3(0, 1, 0), Color("ff9f1c"))
	sfx("crash", c.node.position, 4.0)
	shake(0.7)
	toast("%s demolished %s" % [by.name, c.name], Color("ff9f1c"))
	buzz(c, 250)
	if has_ball(c):
		carrier = null
		ball_vel = Vector3(0, 6, 0) + by.vel * 0.3

func collide():
	for i in cars.size():
		for j in range(i + 1, cars.size()):
			var a: Dictionary = cars[i]
			var b: Dictionary = cars[j]
			var gap: Vector3 = b.node.position - a.node.position
			if a.dead or b.dead or gap.length() >= 3.0 or gap.length() < 0.01:
				continue
			var n := gap.normalized()
			var push := n * (3.0 - gap.length()) / 2.0
			a.node.position -= push
			b.node.position += push
			var closing: float = (b.vel - a.vel).dot(n)
			if closing > -1.0:
				continue
			var sa: float = a.vel.length()
			var sb: float = b.vel.length()
			var j2 := -1.5 * closing / 2.0
			a.vel -= n * j2
			b.vel += n * j2
			a.stun = 0.35
			b.stun = 0.35
			shake(clampf(-closing / 40.0, 0.0, 0.5))
			sfx("crash", a.node.position, clampf(-closing, 0.0, 30.0) * 0.3 - 6.0)
			if a.team != b.team and -closing > 3.0:
				if sa >= DEMO_SPEED:
					demolish(b, a)
				if sb >= DEMO_SPEED:
					demolish(a, b)
			if -closing > 4.0:
				if has_ball(a):
					drop_ball(a, b)
				elif has_ball(b):
					drop_ball(b, a)

# ---------- nitrous blobs: small glowing orbs that appear at random ----------
func spawn_orbs(dt: float):
	orb_t -= dt
	if orb_t > 0.0 or orbs.size() >= 24:
		return
	orb_t = 0.6
	var m := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.6
	sph.height = 1.2
	m.mesh = sph
	m.material_override = mat(Color("7ee8ff"), 3.5)
	var y := randf_range(1.0, 9.0) if randf() < 0.4 else 1.2
	m.position = Vector3(randf_range(-HX + 6, HX - 6), y, randf_range(-HZ + 5, HZ - 5))
	add_child(m)
	orbs.append({"node": m, "life": 25.0, "y": y, "ph": randf() * 6.0})

func grab_orbs(dt: float):
	for o in orbs.duplicate():
		o.life -= dt
		o.node.position.y = o.y + sin(clock * 3.0 + o.ph) * 0.25
		var taken := false
		if o.life > 0.0:
			for c in cars:
				if not c.dead and c.boost < BOOST_MAX and (c.node.position + Vector3(0, 0.8, 0)).distance_to(o.node.position) < 2.6:
					c.boost = minf(BOOST_MAX, c.boost + 12.0)
					sfx("pickup", o.node.position, -4.0)
					buzz(c, 20)
					taken = true
					break
		if taken or o.life <= 0.0:
			o.node.queue_free()
			orbs.erase(o)

# ---------- game feel: trauma shake, slow motion, pop-up text ----------
func shake(a: float):
	trauma = minf(1.0, trauma + a)

func slowmo(scale: float, secs: float):
	Engine.time_scale = scale
	get_tree().create_timer(secs, true, false, true).timeout.connect(func(): Engine.time_scale = 1.0)

func toast(text: String, col: Color):
	toast_label.text = text
	toast_label.add_theme_color_override("font_color", col)
	toast_label.modulate.a = 1.0
	toast_label.pivot_offset = toast_label.size / 2.0
	toast_label.scale = Vector2(0.5, 0.5)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(toast_label, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(toast_label, "modulate:a", 0.0, 0.5).set_delay(1.0)

func _process(dt):
	clock += dt
	if board:
		board.text = "RED %d - %d BLUE" % [score[0], score[1]]
	meter_t -= dt
	for i in boards.size():
		boards[i].emission = Color.from_hsv(fmod(clock * 0.05 + i * 0.015, 1.0), 0.55, 1.0)
	ball_trail.emitting = carrier == null and ball_vel.length() > 10.0
	for c in cars:
		var speed: float = c.vel.length()
		var live: bool = not c.dead and not menu.visible
		c.engine.pitch_scale = 0.7 + speed / SPEED * 0.9 + (0.4 if c.boosting else 0.0)
		c.engine.volume_db = (-10.0 + minf(speed, 18.0) * 0.2) if live else -80.0
		if c.boosting and live:
			if not c.bsnd.playing:
				c.bsnd.play()
		elif c.bsnd.playing:
			c.bsnd.stop()
		var near: bool = c.node.position.distance_to(ball.position) < 6.0
		c.spikes.scale.x = lerpf(c.spikes.scale.x, 1.0 if (spike_rush and (near or has_ball(c))) else 0.12, 1.0 - exp(-14.0 * dt))
		c.bar.visible = false
		c.smoke.emitting = false
		c.bbar.visible = not c.dead and c.driver != ""
		c.tag.visible = not c.dead and c.driver != ""
		c.bbar.position = c.node.position + Vector3(0, 2.9, 0)
		c.tag.position = c.node.position + Vector3(0, 3.6, 0)
		c.bbar.scale.x = maxf(c.boost, 1.0) / 100.0
		if meter_t <= 0.0 and c.id != "":
			net.send(c.id, {"meter": int(c.boost)})
	if meter_t <= 0.0:
		meter_t = 0.1
		var pts := []
		for c in cars:
			if not c.dead:
				pts.append([int(c.node.position.x), int(c.node.position.z), c.team, c.uid])
		for key in humans:
			if humans[key].kb < 0:
				net.send(key, {"radar": pts, "ball": [int(ball.position.x), int(ball.position.z)], "me": humans[key].ctrl, "hx": HX, "hz": HZ})
	cam_update(dt)

func cam_update(dt: float):
	var want := Vector3(0, 80, 85)
	var aim := Vector3(0, -1, 3)
	if cam_mode == 1:
		aim = Vector3(clampf(ball.position.x, -HX + 16, HX - 16), clampf(ball.position.y * 0.4, 0.0, 8.0), clampf(ball.position.z, -HZ + 8, HZ - 8))
		want = aim + Vector3(0, 18, 30) * zoom
	var k := 1.0 - exp(-4.0 * dt)
	cam.position = cam.position.lerp(want, k)
	look = look.lerp(aim, k)
	cam.look_at(look)
	cam_attr.dof_blur_far_distance = cam.position.distance_to(look) + 45.0
	trauma = maxf(trauma - 1.5 * dt, 0.0)
	cam.h_offset = randf_range(-1.0, 1.0) * trauma * trauma * 1.5
	cam.v_offset = randf_range(-1.0, 1.0) * trauma * trauma * 1.5


# ---------- driving up walls ----------
func drive_wall(c: Dictionary, dt: float):
	var n: Node3D = c.node
	var inp: Dictionary = c.input
	var wn: Vector3 = c.wall_n
	var side := Vector3.RIGHT if absf(wn.z) > 0.5 else Vector3.BACK
	var want: Vector3 = (side * inp.x + Vector3.UP * -inp.z).limit_length(1.0)
	c.boosting = inp.boost and c.boost > 0.0 and c.stun <= 0.0
	var target := want * SPEED
	if c.boosting:
		c.boost = maxf(c.boost - 33.0 * dt, 0.0)
		target = n.basis.x * BOOSTSPEED
	c.vel = c.vel.lerp(target, 1.0 - exp(-6.0 * dt))
	c.vel -= wn * c.vel.dot(wn)
	n.position += c.vel * dt
	if absf(wn.z) > 0.5:
		n.position.z = -wn.z * (HZ - 0.15)
		n.position.x = clampf(n.position.x, -HX + 2.0, HX - 2.0)
	else:
		n.position.x = -wn.x * (HX - 0.15)
		var zs := signf(n.position.z) if n.position.z != 0.0 else 1.0
		n.position.z = clampf(zs * maxf(absf(n.position.z), GW + 1.5), -HZ + 1.6, HZ - 1.6)
	var f: Vector3 = c.vel if c.vel.length() > 1.0 else n.basis.x
	f = (f - wn * f.dot(wn)).normalized()
	n.basis = Basis(f, wn, f.cross(wn))
	c.flame.emitting = c.boosting
	var pressed: bool = inp.jump and not c.jump_held
	c.jump_held = inp.jump
	if pressed:
		c.mode = 0
		c.vel += wn * 14.0 + Vector3(0, 2.0, 0)
		c.jumps = 1
		c.air_t = 0.0
	elif n.position.y <= 0.6 and want.y <= 0.0:
		c.mode = 0
		n.position.y = 0.0
		c.vel.y = 0.0
	elif n.position.y > CEIL - 4.0:
		c.mode = 0
		c.vel += wn * 6.0

# ---------- players, AI teams and car switching ----------
func find_uid(uid: int):
	for c in cars:
		if c.uid == uid:
			return c
	return null

func take(key: String, c: Dictionary):
	var h: Dictionary = humans[key]
	c.driver = key
	c.id = key if h.kb < 0 else ""
	h.ctrl = c.uid
	c.tag.text = h.name

func release(c: Dictionary):
	c.driver = ""
	c.id = ""

func closest_free(team: int, exclude):
	var best = null
	var bd := 1e9
	for c in cars:
		if c.team == team and c.driver == "" and not c.dead and (exclude == null or c.uid != exclude.uid):
			var d: float = c.node.position.distance_to(ball.position)
			if d < bd:
				bd = d
				best = c
	return best

func assign_humans():
	for key in humans:
		var h: Dictionary = humans[key]
		if find_uid(h.ctrl) != null:
			continue
		var best = closest_free(h.team, null)
		if best != null:
			take(key, best)

func swap_car(key: String, cur: Dictionary, best: Dictionary):
	release(cur)
	take(key, best)
	buzz(best, 60)

func auto_switch(dt: float):
	switch_t -= dt
	if switch_t > 0.0:
		return
	switch_t = 0.4
	for key in humans:
		var h: Dictionary = humans[key]
		var cur = find_uid(h.ctrl)
		if cur == null:
			continue
		var best = closest_free(h.team, cur)
		if best != null and (cur.dead or cur.node.position.distance_to(ball.position) - best.node.position.distance_to(ball.position) > 8.0):
			swap_car(key, cur, best)

func manual_switch(key: String):
	var h: Dictionary = humans[key]
	var cur = find_uid(h.ctrl)
	var best = closest_free(h.team, cur)
	if cur != null and best != null:
		swap_car(key, cur, best)

func build_roster():
	for c in cars.duplicate():
		remove_car(c)
	var names := ["Red", "Blue"]
	for team in 2:
		for i in per_side:
			var c := add_car("", "%s %d" % [names[team], i + 1], team)
			c.slot = i
	for key in humans:
		humans[key].ctrl = -1
	assign_humans()
	refresh_lobby()

func on_join(id: String, player_name: String, team: int):
	if humans.has(id):
		humans[id].name = player_name
	else:
		humans[id] = {"name": player_name, "team": clampi(team, 0, 1), "ctrl": -1, "kb": -1, "input": {"x": 0.0, "z": 0.0, "boost": false, "jump": false, "release": false}}
	assign_humans()
	refresh_lobby()
	net.send(id, {"buzz": 40})

func on_left(id: String):
	if humans.has(id):
		var c = find_uid(humans[id].ctrl)
		if c != null:
			release(c)
		humans.erase(id)
		refresh_lobby()

func on_controls(id: String, d: Dictionary):
	if not humans.has(id):
		return
	humans[id].input = {"x": float(d.get("x", 0.0)), "z": float(d.get("y", 0.0)), "boost": bool(d.get("boost", false)), "jump": bool(d.get("jump", false)), "release": bool(d.get("release", false))}
	if d.get("switch", false):
		manual_switch(id)

func update_chasers():
	for team in 2:
		var best := -1
		var bd := 1e9
		for c in cars:
			if c.team == team and c.driver == "" and not c.dead:
				var d: float = c.node.position.distance_to(ball.position)
				if d < bd:
					bd = d
					best = c.uid
		chasers[team] = best

func ai_input(c: Dictionary) -> Dictionary:
	var inp := {"x": 0.0, "z": 0.0, "boost": false, "jump": false, "release": false}
	if c.dead:
		return inp
	var goal := Vector3(HX if c.team == 0 else -HX, 0, 0)
	var my: Vector3 = c.node.position
	var target := Vector3.ZERO
	var chaser: bool = chasers[c.team] == c.uid
	if has_ball(c):
		target = goal
		var to_goal := (goal - my)
		to_goal.y = 0.0
		if to_goal.length() < 26.0 and c.node.basis.x.dot(to_goal.normalized()) > 0.9:
			inp.release = true
	elif chaser:
		target = ball.position
	else:
		var own_x := -HX if c.team == 0 else HX
		var fz: float = ((c.slot % 5) - 2.0) * (HZ * 2.0 / 6.0)
		target = Vector3(lerpf(own_x * 0.55, ball.position.x, clampf(0.25 + c.slot * 0.08, 0.0, 0.9)), 0, fz)
	var d := target - my
	d.y = 0.0
	if d.length() > 1.5:
		var dir := d.normalized()
		inp.x = dir.x
		inp.z = dir.z
	inp.boost = chaser and d.length() > 30.0
	return inp

func _physics_process(dt):
	if Input.is_key_pressed(KEY_ESCAPE):
		menu.show()
	if menu.visible:
		return
	for key in humans:
		var h: Dictionary = humans[key]
		if h.kb >= 0:
			var k: Array = KB[h.kb]
			h.input = {"x": key_axis(k[3]) - key_axis(k[2]), "z": key_axis(k[1]) - key_axis(k[0]), "boost": key_axis(k[5]) > 0, "jump": key_axis(k[4]) > 0, "release": key_axis(k[6]) > 0}
	var left := int(ceil(maxf(time_left, 0)))
	score_label.text = "RED %d    %d:%02d    %d BLUE" % [score[0], left / 60, left % 60, score[1]]
	if time_left <= 0:
		banner.text = "DRAW!" if score[0] == score[1] else ("RED WINS!" if score[0] > score[1] else "BLUE WINS!")
		return
	if pause > 0:
		pause -= dt
		if pause <= 0:
			banner.text = ""
			kickoff()
		return
	time_left -= dt
	update_chasers()
	auto_switch(dt)
	for c in cars:
		c.input = humans[c.driver].input if (c.driver != "" and humans.has(c.driver)) else ai_input(c)
		if c.dead:
			c.respawn -= dt
			if c.respawn <= 0.0:
				spawn(c)
		else:
			drive(c, dt)
	collide()
	spawn_orbs(dt)
	grab_orbs(dt)
	move_ball(dt)

func key_axis(k: int) -> float:
	return 1.0 if Input.is_physical_key_pressed(k) else 0.0

# ---------- menu bits ----------
func refresh_lobby():
	for ch in lobby_box.get_children():
		ch.queue_free()
	for key in humans:
		var h: Dictionary = humans[key]
		var l := Label.new()
		l.text = "●  %s  (%s)%s" % [h.name, "Red" if h.team == 0 else "Blue", "  keyboard" if h.kb >= 0 else ""]
		l.add_theme_color_override("font_color", RED if h.team == 0 else BLUE)
		l.add_theme_font_size_override("font_size", 22)
		lobby_box.add_child(l)

func start_match():
	spike_rush = mode_pick.selected == 0
	per_side = [1, 2, 3, 4, 5, 6, 8, 10][per_pick.selected]
	for key in humans.keys():
		if key.begins_with("kb"):
			humans.erase(key)
	for i in kb_pick.selected:
		humans["kb%d" % i] = {"name": "P%d" % (i + 1), "team": team_picks[i].selected, "ctrl": -1, "kb": i, "input": {"x": 0.0, "z": 0.0, "boost": false, "jump": false, "release": false}}
	build_roster()
	score = [0, 0]
	time_left = [60.0, 180.0, 300.0][len_pick.selected]
	pause = 0.0
	banner.text = ""
	menu.hide()
	kickoff()

func screenshot():
	set_physics_process(false)
	menu.visible = "--menu" in OS.get_cmdline_user_args()
	on_join("x", "Ann", 0)
	on_join("y", "Raj", 1)
	kickoff()
	cars[0].node.position = Vector3(-9, 0, 4)
	cars[0].node.rotation.y = 0.35
	cars[1].node.position = Vector3(-22, 0, -12)
	cars[2].node.position = Vector3(-30, 0, 14)
	cars[3].node.position = Vector3(16, 0, -6)
	cars[4].node.position = Vector3(6, 0, 12)
	cars[5].node.position = Vector3(30, 0, -14)
	var wc: Dictionary = cars[3]
	wc.node.position = Vector3(10, 9, -HZ + 0.15)
	wc.mode = 2
	wc.wall_n = Vector3(0, 0, 1)
	wc.vel = Vector3(0, 6, 0)
	drive_wall(wc, 0.016)
	carrier = cars[0]
	ball.position = cars[0].node.position + cars[0].node.basis.x * 2.9 + Vector3(0, 0.95, 0)
	cars[0].flame.emitting = true
	score_label.text = "RED 0    3:00    0 BLUE"
	for i in 30:
		await get_tree().process_frame
	if "--wide" in OS.get_cmdline_user_args():
		cam_mode = 0
		zoom = 1.0
	cam_update(10.0)
	for i in 10:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("/tmp/shot.png")
	get_tree().quit()

# ---------- finding the address phones should use ----------
func local_ips() -> Array:
	var wifi := []
	var other := []
	for a in IP.get_local_addresses():
		if a.count(".") != 3 or a.begins_with("127.") or a.begins_with("169.254."):
			continue
		if a.begins_with("192.168."):
			wifi.append(a)
		elif a.begins_with("10."):
			other.append(a)
		elif a.begins_with("172."):
			var second := int(a.split(".")[1])
			if second >= 16 and second <= 31 and second != 17:
				other.append(a)
	return wifi + other

func my_ip() -> String:
	var ips := local_ips()
	return ips[0] if ips.size() > 0 else "localhost"

func refresh_qr():
	var url := "http://%s:8080" % address
	qr_rect.texture = QR.texture(url, 8)
	addr_label.text = url
	var ips := local_ips()
	ips.erase(address)
	alt_label.text = ("Other addresses: " + ", ".join(ips)) if ips.size() > 0 else ""

# ---------- stadium bowl, light banks and skyline ----------
func ring_pt(off: float, a: float) -> Vector2:
	return Vector2(signf(cos(a)) * sqrt(absf(cos(a))) * (HX + off), signf(sin(a)) * sqrt(absf(sin(a))) * (HZ + off))

func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3):
	for v in [a, b, c, a, c, d]:
		st.add_vertex(v)

func v3(p: Vector2, h: float) -> Vector3:
	return Vector3(p.x, h, p.y)

func build_bowl():
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 80
	var a0 := PI - 0.5
	var a1 := TAU + 0.5
	for t in 9:
		var o0 := 6.0 + t * 2.4
		var o1 := o0 + 2.4
		var h0 := 0.5 + t * 1.6
		var h1 := h0 + 1.6
		for i in steps:
			var a := lerpf(a0, a1, float(i) / steps)
			var b := lerpf(a0, a1, float(i + 1) / steps)
			quad(st, v3(ring_pt(o0, a), h0), v3(ring_pt(o0, b), h0), v3(ring_pt(o0, b), h1), v3(ring_pt(o0, a), h1))
			quad(st, v3(ring_pt(o0, a), h1), v3(ring_pt(o0, b), h1), v3(ring_pt(o1, b), h1), v3(ring_pt(o1, a), h1))
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = crowd_mat(Color("ffb35c"), Color("8fb4ff"))
	add_child(mi)
	# Roof over the far stand with a glowing front edge
	var rs := SurfaceTool.new()
	rs.begin(Mesh.PRIMITIVE_TRIANGLES)
	var es := SurfaceTool.new()
	es.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in steps:
		var a := lerpf(PI + 0.35, TAU - 0.35, float(i) / steps)
		var b := lerpf(PI + 0.35, TAU - 0.35, float(i + 1) / steps)
		quad(rs, v3(ring_pt(14.0, a), 21.0), v3(ring_pt(14.0, b), 21.0), v3(ring_pt(36.0, b), 24.0), v3(ring_pt(36.0, a), 24.0))
		quad(es, v3(ring_pt(14.0, a), 20.4), v3(ring_pt(14.0, b), 20.4), v3(ring_pt(14.0, b), 21.2), v3(ring_pt(14.0, a), 21.2))
	rs.generate_normals()
	var rm := MeshInstance3D.new()
	rm.mesh = rs.commit()
	var dark := mat(Color("0b0d1c"), 0, 0.5)
	dark.cull_mode = BaseMaterial3D.CULL_DISABLED
	rm.material_override = dark
	add_child(rm)
	var em := MeshInstance3D.new()
	em.mesh = es.commit()
	var glow := mat(Color("e8f0ff"), 3.0)
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	em.material_override = glow
	add_child(em)
	board = label(self, "", Vector3(0, 17.5, -(HZ + 16.0)), 220, Color.WHITE)

func light_cone_mat() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;
uniform vec3 tint;
void fragment() {
	ALBEDO = tint;
	ALPHA = pow(1.0 - UV.y, 2.0) * 0.05;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("tint", Vector3(0.75, 0.82, 1.0))
	return m

func build_lights_and_skyline():
	# Four floodlight masts with light banks and visible beams
	var beam := light_cone_mat()
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var base := Vector3(sx * (HX + 10.0), 0, sz * (HZ + 12.0))
			box(self, Vector3(1.0, 30, 1.0), base + Vector3(0, 15, 0), mat(Color("1a1d3a"), 0, 0.4))
			var bank := base + Vector3(0, 31, 0)
			var panel := box(self, Vector3(9, 5, 0.6), bank, mat(Color("fff6e0"), 4.0))
			panel.look_at_from_position(bank, Vector3(0, 0, 0), Vector3.UP)
			var pivot := Node3D.new()
			add_child(pivot)
			pivot.look_at_from_position(bank, Vector3(sx * 8.0, 0, 0), Vector3.UP)
			var length := bank.distance_to(Vector3(sx * 8.0, 0, 0))
			var cone := MeshInstance3D.new()
			cone.mesh = cyl(0.6, 9.0, length)
			cone.material_override = beam
			cone.rotation_degrees = Vector3(90, 0, 0)
			cone.position = Vector3(0, 0, -length / 2.0)
			cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pivot.add_child(cone)
			var sp := SpotLight3D.new()
			sp.spot_range = 90
			sp.spot_angle = 28
			sp.light_energy = 10
			sp.light_color = RED.lerp(Color.WHITE, 0.6) if sx < 0 else BLUE.lerp(Color.WHITE, 0.6)
			add_child(sp)
			sp.look_at_from_position(bank, Vector3(sx * 8.0, 0, 0), Vector3.UP)
	# City skyline with lit windows
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
varying vec3 wp;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 g = floor(vec2(wp.x + wp.z, wp.y) * vec2(0.45, 0.3));
	float on = step(0.6, h(g));
	ALBEDO = vec3(0.02, 0.03, 0.07);
	EMISSION = vec3(1.0, 0.78, 0.45) * on * (0.4 + 0.5 * h(g + 3.0));
}
"""
	var bm := ShaderMaterial.new()
	bm.shader = sh
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 90:
		var a := rng.randf() * TAU
		var r := rng.randf_range(190.0, 280.0)
		var hgt := rng.randf_range(25.0, 110.0)
		var w := rng.randf_range(10.0, 24.0)
		var b := box(self, Vector3(w, hgt, w), Vector3(cos(a) * r * 1.3, hgt / 2.0 - 2.0, sin(a) * r), bm)
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
