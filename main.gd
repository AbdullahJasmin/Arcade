extends Node3D
# Spike Ball. Phones join over Wi-Fi (net.gd); keyboard players are optional.

const HX := 80.0   # half length of pitch
const HZ := 50.0   # half width
const GW := 13.0    # half width of goal mouth
const GH := 9.0
const SPEED := 18.0
const BOOSTSPEED := 40.0
const BOOST_MAX := 100.0
const CEIL := 36.0
const QR := preload("res://qr.gd")
const GRAVITY := 22.0
const CORNER_R := 16.0
const BALL_R := 1.6     # collision and drawn size are the same
const GD := 6.0         # goal depth
const CAR_HALF := Vector3(2.45, 1.7, 1.4)
const JUMP := 15.0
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
var kb_pick: OptionButton
var team_picks := []
var cam: Camera3D
var cam_mode := 0   # 0 broadcast-wide, 1 close ball follow
var zoom := 0.15
var look := Vector3.ZERO
var clock := 0.0
var boards := []
var address := ""
var pads := []
var rim: DirectionalLight3D
var board: Label3D
var bots_enabled := false
var last_thud := 0.0
var ball_marker: Node3D
var volume := 0.8
var now_label: Label
var music_select: OptionButton
var controls_layer: CanvasLayer
var fit_players := false   # true: pull back far enough to show every player
var music_level := 0.5
var pause_settings: VBoxContainer
var settings_button: Button
var tracks := []
var track_choice := 0
var last_track := -1
var bots_pick: OptionButton
var roof_nodes := []
var goal_nodes := []
var bowl_tiers := 7
var grass_mats := []
var free_cam := false
var turf_path := "res://assets/grass.jpg"
var cam_h := 1.0
var used_names := []
var rec := []
var replaying := false
var replay_f := 0.0
var goal_pending := false
var paused := false
var ended := false
var match_len := 180.0
var last_touch := -1
var summary_panel: PanelContainer
var summary_grid: GridContainer
var summary_title: Label
var summary_sub: Label
var pause_label: Label
var pause_panel: Control
var pause_score: Label
var pause_grid: GridContainer
var restart_settings := false
var replay_bars: Control
var boost_l: VBoxContainer
var boost_r: VBoxContainer
var ground_mat: StandardMaterial3D
var crowd_material: ShaderMaterial
var skyline_mat: ShaderMaterial
var beams := []
var banks := []
var panel_mats := []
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
	set_sky(0)
	kickoff()
	if "--shot" in OS.get_cmdline_user_args():
		screenshot()

func line(a: Vector2, b: Vector2):
	var c := (a + b) / 2.0
	var d := (b - a).abs() + Vector2(0.35, 0.35)
	box(self, Vector3(d.x, 0.04, d.y), Vector3(c.x, 0.02, c.y), mat(Color("eefff4"), 0.2))

func option(parent: Node, title: String, items: Array, chosen := 0) -> OptionButton:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = title
	l.custom_minimum_size.x = 290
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
	info.position = Vector2(32, 24)
	info.add_theme_font_size_override("font_size", 20)
	layer.add_child(info)
	var hint := Label.new()
	hint.text = "Esc menu   Z camera   +/- or wheel zoom   N next track   H controls"
	hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hint.offset_left = 32
	hint.offset_top = -46
	hint.offset_bottom = -20
	layer.add_child(hint)
	now_label = Label.new()
	now_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	now_label.offset_left = 32
	now_label.offset_top = -76
	now_label.offset_bottom = -50
	now_label.add_theme_color_override("font_color", Color("ffd84d"))
	now_label.add_theme_color_override("font_outline_color", Color("10132b"))
	now_label.add_theme_constant_override("outline_size", 6)
	layer.add_child(now_label)
	build_overlays(layer)

func add_car(id: String, player_name: String, team: int, kb := -1) -> Dictionary:
	var n := Node3D.new()
	add_child(n)
	var model := load_model("res://assets/arena_car.glb", 4.9)
	n.add_child(model)
	var spikes := Node3D.new()
	n.add_child(spikes)
	spikes.scale = Vector3.ONE * 1.35
	var spike_nodes := []
	var spike_mat := mat(Color("e8edff"), 0, 0.2)
	for sp in [[Vector3(1.9, 0.8, 0.55), Vector3(1, 0.2, 0)], [Vector3(1.9, 0.8, -0.55), Vector3(1, 0.2, 0)],
			[Vector3(-1.9, 0.8, 0.55), Vector3(-1, 0.2, 0)], [Vector3(-1.9, 0.8, -0.55), Vector3(-1, 0.2, 0)],
			[Vector3(0.6, 1.5, 0), Vector3(0, 1, 0)], [Vector3(-0.6, 1.45, 0), Vector3(0, 1, 0)], [Vector3(0, 1.5, 0.5), Vector3(0, 1, 0.3)], [Vector3(0, 1.5, -0.5), Vector3(0, 1, -0.3)],
			[Vector3(0.9, 0.8, 1.05), Vector3(0, 0, 1)], [Vector3(-0.9, 0.8, 1.05), Vector3(0, 0, 1)], [Vector3(0.0, 0.8, 1.1), Vector3(0, 0, 1)],
			[Vector3(0.9, 0.8, -1.05), Vector3(0, 0, -1)], [Vector3(-0.9, 0.8, -1.05), Vector3(0, 0, -1)], [Vector3(0.0, 0.8, -1.1), Vector3(0, 0, -1)]]:
		var pivot := Node3D.new()
		pivot.position = sp[0]
		pivot.basis = Basis(Quaternion(Vector3.UP, sp[1].normalized()))
		part(pivot, cyl(0.0, 0.09, 0.8), Vector3(0, 0.4, 0), spike_mat)
		spikes.add_child(pivot)
		spike_nodes.append(pivot)
	var flame := CPUParticles3D.new()
	var dot := SphereMesh.new()
	dot.radius = 0.22
	dot.height = 0.44
	dot.material = mat(Color("ff9f1c"), 3.0)
	flame.mesh = dot
	flame.position = Vector3(-2.5, 0.65, 0)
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
	var haze := mat(Color(0.82, 0.84, 0.88, 0.32))
	haze.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff.material = haze
	smoke.position = Vector3(-2.3, 0.45, 0)
	smoke.local_coords = false
	smoke.amount = 36
	smoke.lifetime = 0.55
	smoke.direction = Vector3(-1, 0.4, 0)
	smoke.spread = 25
	smoke.initial_velocity_min = 1.0
	smoke.initial_velocity_max = 3.0
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	smoke.emission_box_extents = Vector3(0.1, 0.1, 1.1)
	var fade := Curve.new()
	fade.add_point(Vector2(0, 0.5))
	fade.add_point(Vector2(0.4, 1.0))
	fade.add_point(Vector2(1, 0.0))
	smoke.scale_amount_curve = fade
	smoke.emitting = false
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
	var tag := label(self, player_name, Vector3.ZERO, 66, Color.WHITE)
	tag.fixed_size = true
	tag.pixel_size = 0.00042
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = true
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	var c := {"uid": next_uid, "id": id, "name": player_name, "kb": kb, "team": team, "node": n, "spikes": spikes, "flame": flame, "smoke": smoke, "bar": bar, "tag": tag,
		"vel": Vector3.ZERO, "vy": 0.0, "cool": 0.0, "no_catch": 0.0, "hit": 0.0, "stun": 0.0, "spike_nodes": spike_nodes, "spike_s": 0.12, "carry_off": Vector3(3.8, 1.2, 0), "bot_name": player_name, "plan": 0, "plan_start": 0.0, "aim_z": 0.0, "stats": {"goals": 0, "demos": 0, "deaths": 0, "orbs": 0, "poss": 0.0}, "mode": 0, "wall_n": Vector3.ZERO, "driver": "", "slot": 0, "jumps": 0, "jump_held": false, "air_t": 0.0, "spin_axis": Vector3.UP, "spin_left": 0.0, "spin_rate": 0.0, "boost": 33.0, "boosting": false, "engine": eng, "bsnd": bsnd, "bbar": bbar, "hp": 100.0, "dead": false, "respawn": 0.0,
		"input": {"x": 0.0, "z": 0.0, "boost": false, "jump": false, "release": false}}
	next_uid += 1
	tint(c, RED if team == 0 else BLUE)
	var ring := TorusMesh.new()
	ring.inner_radius = 2.7
	ring.outer_radius = 3.15
	var halo := no_shadow(part(n, ring, Vector3(0, 0.08, 0), mat(Color("e0102a") if team == 0 else Color("0a6cff"), 0.9)))
	halo.scale.y = 0.08
	cars.append(c)
	spawn(c)
	return c

func tint(c: Dictionary, col: Color):
	for m in c.node.find_children("*", "MeshInstance3D", true, false):
		for i in m.mesh.get_surface_count():
			var mt = m.mesh.surface_get_material(i)
			if not mt:
				continue
			var name: String = mt.resource_name
			var d: StandardMaterial3D = mt.duplicate()
			if name.begins_with("Paint") or name in ["Pearly Swirly", "Carmine Candy"]:
				d.albedo_color = col.darkened(0.6) if name.begins_with("Paint 2") else col.darkened(0.15)
				d.albedo_texture = null
				d.metallic = 0.6
				d.roughness = 0.3
				d.clearcoat_enabled = true
				d.clearcoat = 1.0
				d.clearcoat_roughness = 0.06
				d.emission_enabled = true
				d.emission = col
				d.emission_energy_multiplier = 0.07
			elif name == "Trim":
				d.albedo_color = Color(0.16, 0.17, 0.19)
				d.albedo_texture = load("res://assets/carbon.png")
				d.uv1_triplanar = true
				d.uv1_scale = Vector3.ONE * 2.5
				d.roughness = 0.3
				d.clearcoat_enabled = true
				d.clearcoat = 0.6
			elif name == "Tyre":
				d.albedo_color = Color(0.025, 0.025, 0.028)
				d.roughness = 0.95
			elif name == "Rim":
				d.metallic = 1.0
				d.roughness = 0.18
			elif name == "Glass":
				d.metallic = 0.9
				d.roughness = 0.04
			else:
				continue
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
	last_touch = -1
	ball.position = Vector3(0, BALL_R, 0)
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
	# Dark chrome football with glowing gold seams.
	var s := SphereMesh.new()
	s.radius = BALL_R
	s.height = BALL_R * 2.0
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
varying vec3 p;
void vertex() { p = normalize(VERTEX); }
void fragment() {
\tfloat t = 1.618034;
\tvec3 v[6] = vec3[6](vec3(0.0,1.0,t), vec3(0.0,-1.0,t), vec3(1.0,t,0.0), vec3(-1.0,t,0.0), vec3(t,0.0,1.0), vec3(-t,0.0,1.0));
\tfloat a = 0.0;
\tfloat b = 0.0;
\tfor (int i = 0; i < 6; i++) {
\t\tfloat d = abs(dot(p, normalize(v[i])));
\t\tif (d > a) { b = a; a = d; } else if (d > b) { b = d; }
\t}
\tfloat seam = 1.0 - smoothstep(0.012, 0.03, a - b);
\tALBEDO = mix(vec3(0.75, 0.78, 0.82), vec3(0.04), step(0.93, a));
\tMETALLIC = 0.6;
\tROUGHNESS = 0.25;
\tEMISSION = vec3(1.0, 0.72, 0.15) * seam * 2.5;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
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

func _unhandled_input(e):
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_H:
			toggle_controls()
			return
		if e.keycode == KEY_ESCAPE:
			if controls_layer and controls_layer.visible:
				controls_layer.hide()
			elif replaying:
				stop_replay()
			elif menu.visible:
				menu.hide()
				if restart_settings:
					restart_settings = false
					paused = true
					update_pause_stats()
					pause_panel.show()
			else:
				toggle_pause()
			get_viewport().set_input_as_handled()
			return
		if replaying and e.keycode in [KEY_SPACE, KEY_ENTER, KEY_RIGHT]:
			stop_replay()
			get_viewport().set_input_as_handled()
			return
		if not replaying and e.keycode == KEY_Z:
			zoom = 0.0 if zoom > 0.05 else 0.15
		if e.keycode == KEY_C:
			fit_players = not fit_players
			toast("Camera: all players" if fit_players else "Camera: follow the ball", Color("ffd84d"))
		if e.keycode == KEY_N:
			next_track()
		if e.keycode == KEY_EQUAL: zoom = maxf(zoom - 0.1, 0.0)
		if e.keycode == KEY_MINUS: zoom = minf(zoom + 0.1, 1.0)
	if e is InputEventMouseButton and e.pressed:
		if replaying and e.button_index == MOUSE_BUTTON_LEFT:
			stop_replay()
			get_viewport().set_input_as_handled()
			return
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: zoom = maxf(zoom - 0.06, 0.0)
		if e.button_index == MOUSE_BUTTON_WHEEL_DOWN: zoom = minf(zoom + 0.06, 1.0)

func crowd_mat(c1: Color, c2: Color) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled;
uniform vec3 c1;
uniform vec3 c2;
uniform vec3 c3;
uniform float day;
varying vec3 wp;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = vec2(wp.x + wp.z, wp.y * 1.6) * 1.8;
	vec2 g = floor(p);
	vec2 f = fract(p);
	float r = h(g);
	float k = h(g + 7.0);
	vec3 col = k < 0.34 ? c1 : (k < 0.67 ? c2 : c3);
	float body = smoothstep(0.5, 0.18, length(f - vec2(0.5, 0.42)));
	float pulse = 0.75 + 0.25 * sin(TIME * 3.0 + r * 40.0);
	ALBEDO = vec3(0.025 + 0.12 * day) + col * body * (0.15 + 0.35 * r + 0.4 * day);
	EMISSION = col * body * 0.35 * pulse * (1.0 - 0.85 * day);
	float aisle = step(0.93, fract(atan(wp.z, wp.x * 0.62) * 5.1));
	ALBEDO = mix(ALBEDO, vec3(0.06, 0.07, 0.09), aisle) * 0.3;
	EMISSION *= (1.0 - aisle) * 0.6;
	ROUGHNESS = 1.0;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("c1", Vector3(c1.r, c1.g, c1.b))
	m.set_shader_parameter("c2", Vector3(c2.r, c2.g, c2.b))
	m.set_shader_parameter("c3", Vector3(0.55, 0.56, 0.6))
	m.set_shader_parameter("day", 0.0)
	return m

func no_shadow(n: MeshInstance3D) -> MeshInstance3D:
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n

func build_arena():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--turf="):
			turf_path = "res://assets/turf/" + a.substr(7)
	var world := WorldEnvironment.new()
	env = Environment.new()
	world.environment = env
	env.glow_enabled = true
	env.fog_enabled = true
	env.fog_density = 0.0025
	env.fog_aerial_perspective = 1.0
	env.fog_sky_affect = 0.0
	add_child(world)
	var probe := ReflectionProbe.new()
	probe.size = Vector3(HX * 2.4, 90, HZ * 2.6)
	probe.position = Vector3(0, 12, 0)
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.intensity = 0.8
	add_child(probe)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 180
	sun.shadow_opacity = 0.38
	sun.shadow_blur = 2.0
	env.ssao_intensity = 1.0
	add_child(sun)
	cam = Camera3D.new()
	cam.fov = 60
	cam.far = 600
	add_child(cam)
	cam.look_at_from_position(Vector3(0, 68, 85), Vector3(0, 0, 0))
	cam_attr = CameraAttributesPractical.new()
	cam_attr.dof_blur_far_enabled = false
	cam_attr.dof_blur_far_distance = 70.0
	cam_attr.dof_blur_far_transition = 40.0
	cam_attr.dof_blur_amount = 0.015
	cam.attributes = cam_attr
	rim = DirectionalLight3D.new()
	rim.light_energy = 0.9
	rim.rotation_degrees = Vector3(-18, 205, 0)
	add_child(rim)
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.12
	env.adjustment_saturation = 1.0
	# Bold mowing stripes, each half tinted towards its team
	for i in 12:
		var w := 2.0 * HX / 12.0
		var g := grass_material()
		grass_mats.append(g)
		g.set_shader_parameter("col", Vector3(0.085, 0.215, 0.045) if i % 2 == 0 else Vector3(0.11, 0.26, 0.058))
		box(self, Vector3(w, 0.4, HZ * 2), Vector3(-HX + w / 2 + i * w, -0.2, 0), g)
	ground_mat = mat(Color("0d1024"), 0, 0.9)
	box(self, Vector3(600, 0.2, 600), Vector3(0, -0.5, 0), ground_mat)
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
		var gnode := Node3D.new()
		gnode.position = Vector3(s * HX, 0, 0)
		gnode.rotation_degrees.y = 0.0 if s > 0 else 180.0
		add_child(gnode)
		build_goal(gnode, 1, col)
		# Glowing tubes along the posts and crossbar, in the team colour
		var neon := mat(col, 2.5)
		for gz in [-GW, GW]:
			no_shadow(box(gnode, Vector3(0.45, GH, 0.45), Vector3(-0.3, GH / 2.0, gz), neon))
		no_shadow(box(gnode, Vector3(0.45, 0.45, GW * 2.0), Vector3(-0.3, GH, 0), neon))
		goal_nodes.append(gnode)
	# LED boards along the walls
	var names := ["ARCADE", "SPIKE BALL", "TURBO", "GOOOAL"]
	for i in int(HX * 2.0 / 4.0):
		var x := -HX + 2.0 + i * 4.0
		for z in [-HZ - 0.9]:
			var bm := mat(Color("1b2658"), 0.35)
			box(self, Vector3(3.8, 0.8, 0.15), Vector3(x, 0.4, z), bm)
			boards.append(bm)
		label(self, names[i % 4], Vector3(x, 0.4, -HZ - 0.8), 56, Color.WHITE)
	build_corners()
	build_bowl()
	var first := get_child_count()
	build_roof()
	var grow := Vector3(HX / 64.0, 1.0, HZ / 40.0)  # roof was designed for a 128 x 80 pitch
	for i in range(first, get_child_count()):
		var node := get_child(i) as Node3D
		node.position *= grow
		node.scale *= grow
	build_lights_and_skyline()

# ---------- boost pickups ----------
func make_pads():
	var spots := []
	for s in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			spots.append([Vector3(s * (HX - 5), 0.05, z * (HZ - 5)), true])
	spots.append([Vector3(0, 0.05, -(HZ - 4)), true])
	spots.append([Vector3(0, 0.05, HZ - 4), true])
	for x in [-48.0, -32.0, -16.0, 0.0, 16.0, 32.0, 48.0]:
		for z in [-22.0, 0.0, 22.0]:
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
	# Background music: put .ogg, .mp3 or .wav files in godot/music/
	tracks = find_tracks()
	music_player = AudioStreamPlayer.new()
	music_player.volume_db = -10.0
	add_child(music_player)
	music_player.finished.connect(func(): play_music(track_choice))
	play_music(track_choice)

func find_tracks() -> Array:
	var found := []
	for folder in ["res://music", "res://audio"]:
		if not DirAccess.dir_exists_absolute(folder):
			continue
		for file in DirAccess.get_files_at(folder):
			# exported games list only the .import entry
			var name := file.trim_suffix(".import")
			var path := "%s/%s" % [folder, name]
			if folder == "res://audio" and name.get_basename() != "music":
				continue
			if name.get_extension().to_lower() in ["ogg", "mp3", "wav"] and not found.has(path) and ResourceLoader.exists(path):
				found.append(path)
	found.sort()
	return found

# 0 = shuffle, 1..n = that track on repeat, n+1 = off
func play_music(choice: int):
	track_choice = choice
	if music_player == null:
		return
	music_player.stop()
	now_label.text = ""
	if music_select:
		music_select.select(mini(choice, music_select.item_count - 1))
	if tracks.is_empty():
		now_label.text = "♪  No tracks in godot/music"
		return
	if choice > tracks.size():
		now_label.text = "♪  Music off   (N: play)"
		return
	var index := choice - 1
	if choice == 0:
		index = randi() % tracks.size()
		if tracks.size() > 1 and index == last_track:
			index = (index + 1) % tracks.size()
	start_track(index)

# Skip to the following track; shuffle stays on shuffle.
func next_track():
	if tracks.is_empty():
		toast("No tracks in godot/music", Color("ffd84d"))
		return
	var index := (last_track + 1) % tracks.size()
	if track_choice == 0:
		start_track(index)
	else:
		play_music(index + 1)

func start_track(index: int):
	last_track = index
	music_player.stop()
	music_player.stream = load(tracks[index])
	music_player.play()
	now_label.text = "♪  %s   (N: next)" % tracks[index].get_file().get_basename()

# ---------- menu ----------
func panel() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("141836", 0.88)
	sb.set_corner_radius_all(20)
	sb.set_border_width_all(2)
	sb.border_color = Color("3d4590")
	sb.set_content_margin_all(32)
	p.add_theme_stylebox_override("panel", sb)
	return p

func heading(text: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l

func slider_row(parent: Node, title: String, lo: float, hi: float, value: float, on_change: Callable) -> HSlider:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = title
	l.custom_minimum_size.x = 290
	row.add_child(l)
	var sl := HSlider.new()
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.min_value = lo
	sl.max_value = hi
	sl.step = 0.05
	sl.value = value
	sl.custom_minimum_size.x = 290
	sl.value_changed.connect(on_change)
	row.add_child(sl)
	parent.add_child(row)
	return sl

func make_menu():
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.09, 0.34)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	menu = dim
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(center)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	center.add_child(row)
	var jp := panel()
	row.add_child(jp)
	var jl := VBoxContainer.new()
	jl.add_theme_constant_override("separation", 8)
	jp.add_child(jl)
	jl.add_child(heading("JOIN WITH YOUR PHONE", 26, Color("ffd84d")))
	qr_rect = TextureRect.new()
	qr_rect.custom_minimum_size = Vector2(220, 220)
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
	lobby_box.custom_minimum_size = Vector2(0, 90)
	jl.add_child(lobby_box)
	jl.add_child(controls_button())
	var mp := panel()
	row.add_child(mp)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 5)
	mp.add_child(list)
	list.add_child(heading("SPIKE BALL", 38, Color("ffd84d")))
	list.add_child(heading("A stadium-sized battle", 15, Color("aebbe8")))
	mode_pick = option(list, "Game mode", ["Spike Rush", "Classic soccer"], 1)
	bots_pick = option(list, "Bots", ["Support: defend and set up players", "Competitive: full attack"], 0)
	len_pick = option(list, "Match length", ["1 minute", "3 minutes", "5 minutes"], 1)
	per_pick = option(list, "Cars per side", ["1", "2", "3", "4"], 2)
	kb_pick = option(list, "Keyboard players", ["0", "1 (WASD)", "2 (WASD + arrows)"], 0)
	team_picks = [option(list, "Keyboard P1 team", ["Red", "Blue"], 0), option(list, "Keyboard P2 team", ["Red", "Blue"], 1)]
	slider_row(list, "Camera zoom  (BALL  ↔  STADIUM)", 0.0, 1.0, zoom, func(v): zoom = v)
	slider_row(list, "Camera height", 0.3, 1.5, cam_h, func(v): cam_h = v)
	var names := ["Shuffle"]
	for path in find_tracks():
		names.append(path.get_file().get_basename().left(28))
	if names.size() == 1:
		names = ["No tracks in godot/music"]
	else:
		names.append("Off")
	music_select = option(list, "Music track", names, 0)
	music_select.item_selected.connect(play_music)
	slider_row(list, "Volume", 0.0, 1.0, volume, set_volume)
	slider_row(list, "Music", 0.0, 1.0, music_level, set_music_level)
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
	list.add_child(heading("Esc pauses during a match", 16, Color("8c93c9")))

func drive(c: Dictionary, dt: float):
	var n: Node3D = c.node
	var inp: Dictionary = c.input
	var dir := Vector3(inp.x, 0, inp.z).limit_length(1)
	c.no_catch -= dt
	c.stun -= dt
	if c.mode == 2:
		drive_wall(c, dt)
		return
	var air: bool = n.position.y > floor_height(n.basis) + 0.05 or c.vel.y > 0.5
	if c.get("was_air", false) and not air and c.get("fall", 0.0) < -6.0:
		sfx("land", n.position, clampf(-c.fall * 0.4 - 8.0, -8.0, 3.0))
	c.was_air = air
	c.fall = c.vel.y
	var jump_pressed: bool = inp.jump and not c.jump_held
	c.jump_held = inp.jump
	c.boosting = inp.boost and c.boost > 0.0 and c.stun <= 0.0
	if c.boosting:
		c.boost = maxf(c.boost - 33.0 * dt, 0.0)
	if not air:
		c.jumps = 0
		c.spin_left = 0.0
		c.yaw_rate = 0.0
		c.pitch_rate = 0.0
		c.righting = false
		var up := n.basis.y
		c.toppled = up.y < 0.5
		if c.toppled:
			# rest on the side or roof until the player jumps to get back up
			var rest := Vector3.DOWN if up.y < -0.3 else Vector3(up.x, 0, up.z).normalized()
			if absf(n.basis.x.y) > 0.6:
				rest = Vector3.UP if up.y >= 0.0 else Vector3.DOWN
			if up.angle_to(rest) > 0.01 and up.angle_to(rest) < 3.1:
				n.basis = Basis(Quaternion(up.normalized(), rest).slerp(Quaternion.IDENTITY, exp(-10.0 * dt))) * n.basis
			n.position.y = floor_height(n.basis)
			c.vel.x *= exp(-3.0 * dt)
			c.vel.z *= exp(-3.0 * dt)
			c.vel.y = maxf(c.vel.y, 0.0)
			if jump_pressed:
				c.vel.y = 11.0
				c.righting = true
				sfx("jump", n.position, -2.0)
		else:
			# suspension takes out the small tilt left from a landing
			var fwd := n.basis.x
			var flat := Basis(Vector3.UP, atan2(-fwd.z, fwd.x))
			n.basis = n.basis.orthonormalized().slerp(flat, 1.0 - exp(-18.0 * dt))
			n.position.y = floor_height(n.basis)
		if not c.toppled and dir.length() > 0.2 and c.stun <= 0.0:
			n.rotation.y = lerp_angle(n.rotation.y, atan2(-dir.z, dir.x), 1.0 - exp(-10.0 * dt))
		var target := Vector3.ZERO if c.toppled else dir * SPEED
		var rate := 6.0 if c.stun <= 0.0 else 1.0
		if c.boosting and not c.toppled:
			target = n.basis.x * BOOSTSPEED
			target.y = 0.0
			rate = 3.0
		var hv := Vector3(c.vel.x, 0, c.vel.z).lerp(target, 1.0 - exp(-rate * dt))
		c.vel = Vector3(hv.x, maxf(c.vel.y, 0.0), hv.z)
		if jump_pressed and not c.toppled:
			c.air_lock = true
			c.takeoff = dir
			c.vel.y = JUMP
			c.jumps = 1
			c.air_t = 0.0
			sfx("jump", n.position, -2.0)
	else:
		c.air_t += dt
		if c.spin_left > 0.0:
			var step := minf(c.spin_rate * dt, c.spin_left)
			n.basis = n.basis.rotated(c.spin_axis, step).orthonormalized()
			c.spin_left -= step
		elif c.get("righting", false):
			var f3 := n.basis.x
			n.basis = n.basis.orthonormalized().slerp(Basis(Vector3.UP, atan2(-f3.z, f3.x)), 1.0 - exp(-7.0 * dt))
		elif c.driver != "":
			# the stick held at take-off does nothing until it is moved
			if c.get("air_lock", false) and (dir - c.takeoff).length() > 0.5:
				c.air_lock = false
			if not c.get("air_lock", false) and c.stun <= 0.0 and dir.length() > 0.2:
				# stick left/right yaws, up/down pitches (pull back = nose up)
				c.yaw_rate = move_toward(c.get("yaw_rate", 0.0), -dir.x * 3.2, 12.0 * dt)
				c.pitch_rate = move_toward(c.get("pitch_rate", 0.0), dir.z * 3.0, 12.0 * dt)
			# momentum carries the rotation on after the stick is let go
			n.basis = n.basis.rotated(n.basis.y.normalized(), c.get("yaw_rate", 0.0) * dt).orthonormalized()
			n.basis = n.basis.rotated(n.basis.z.normalized(), c.get("pitch_rate", 0.0) * dt).orthonormalized()
		if jump_pressed and c.jumps == 1 and c.air_t < 1.5 and c.spin_left <= 0.0:
			c.jumps = 2
			sfx("djump", n.position, -2.0)
			if dir.length() < 0.3:
				c.vel.y += 12.0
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
	var floor_y := floor_height(n.basis)
	if n.position.y <= floor_y:
		n.position.y = floor_y
		c.vel.y = maxf(c.vel.y, 0.0)
	var pre_v := Vector3(c.vel.x, 0, c.vel.z)
	# Goal pockets are recessed into the end walls; the back of the net is the limit.
	var lim := car_bounds(n.position)
	if lim.x != n.position.x: c.vel.x = 0.0
	if lim.z != n.position.z: c.vel.z = 0.0
	if lim.y != n.position.y and n.position.y > 0.0: c.vel.y = minf(c.vel.y, 0.0)
	n.position = lim if absf(lim.x) > HX - 2.0 and absf(lim.z) < GW else round_clamp(lim, 1.8)
	var w := wall_project(n.position)
	var goal_mouth := absf(n.position.x) > HX - 5.0 and absf(n.position.z) < GW + 1.5
	if w.dist < 1.95 and not goal_mouth and n.position.y < 4.0 and n.basis.x.dot(w.out) > 0.5 and pre_v.length() > 8.0:
		var out: Vector3 = w.out
		c.mode = 2
		c.wall_n = -out
		# the camera-side wall faces the other way, so left and right are mirrored there
		c.wall_flip = -1.0 if out.z > 0.7 else 1.0
		var into := maxf(pre_v.dot(out), 0.0)
		c.vel = pre_v - out * pre_v.dot(out) + Vector3(0, minf(into, SPEED), 0)
	c.flame.emitting = c.boosting

# How high the car's origin must be so that no corner of a tilted body is underground.
func floor_height(b: Basis) -> float:
	var low := 0.0
	for x in [-CAR_HALF.x, CAR_HALF.x]:
		for y in [0.0, CAR_HALF.y]:
			for z in [-CAR_HALF.z, CAR_HALF.z]:
				low = minf(low, (b * Vector3(x, y, z)).y)
	return -low

# Keep the car boundary in one pure helper so goal-pocket limits can be regression-tested.
func car_bounds(position: Vector3) -> Vector3:
	var goal_lane := absf(position.z) < GW - 1.8
	var end_limit := HX + 4.5 if goal_lane else HX - 2.0
	return position.clamp(Vector3(-end_limit, 0, -HZ + 1.6), Vector3(end_limit, CEIL - 2, HZ - 1.6))

# ---------- crashes: only a supersonic car demolishes ----------
func demolish(c: Dictionary, by: Dictionary):
	if c.dead:
		return
	c.dead = true
	c.respawn = 1.0
	c.stats.deaths += 1
	by.stats.demos += 1
	c.node.visible = false
	fire(c.node.position + Vector3(0, 1, 0), Color("ff9f1c"))
	sfx("crash", c.node.position, 4.0)
	shake(0.7)
	toast("%s demolished %s" % [by.name, c.name], Color("ff9f1c"))
	buzz(c, 80)
	if has_ball(c):
		carrier = null
		ball_vel = Vector3(0, 6, 0) + by.vel * 0.3

func collide():
	for i in cars.size():
		for j in range(i + 1, cars.size()):
			var a: Dictionary = cars[i]
			var b: Dictionary = cars[j]
			var gap: Vector3 = b.node.position - a.node.position
			if a.dead or b.dead or gap.length() >= 4.2 or gap.length() < 0.01:
				continue
			var n := gap.normalized()
			var push := n * (4.2 - gap.length()) / 2.0
			a.node.position -= push
			b.node.position += push
			a.node.position.y = maxf(a.node.position.y, 0.0)
			b.node.position.y = maxf(b.node.position.y, 0.0)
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
			if -closing > 4.0:
				spark((a.node.position + b.node.position) / 2.0 + Vector3(0, 1, 0), -closing)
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
	sph.radius = 0.32
	sph.height = 0.64
	m.mesh = sph
	m.material_override = mat(Color("3fbfff"), 1.2)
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
					c.stats.orbs += 1
					sfx("pickup", o.node.position, -4.0)
					buzz(c, 8)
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

func cam_update(dt: float):
	if info:
		info.visible = info.text.begins_with("Could")  # address is already on the lobby QR card
	if free_cam:
		return
	# Side-on camera that frames the ball and human-driven cars. It never yaws,
	# so stick directions match the screen. Zoom sets how close it may get;
	# zoom 1 is the full-pitch view.
	var lo := Vector3(ball.position.x, 0, ball.position.z)
	var hi := lo
	for c in cars:
		if fit_players and c.driver != "" and not c.dead:
			lo = lo.min(c.node.position)
			hi = hi.max(c.node.position)
	var mid := (lo + hi) / 2.0
	var span := maxf((hi.x - lo.x) * 0.62, (hi.z - lo.z) * 0.9) + 9.0
	var near_d := lerpf(18.0, 118.0, zoom)
	var dist := clampf(span, near_d, maxf(near_d, 118.0))
	var wide := clampf((dist - 18.0) / 100.0, 0.0, 1.0)
	var aim := Vector3(clampf(mid.x, -58.0, 58.0) * (1.0 - wide), 2.0, lerpf(clampf(mid.z, -34.0, 34.0), 3.0, wide))
	var want := Vector3(aim.x, (dist * 0.46 + 1.0) * cam_h, aim.z + dist)
	var k := 1.0 - exp(-7.0 * dt)
	cam.position = cam.position.lerp(want, k)
	look = look.lerp(aim, k)
	cam.look_at(look)
	cam_attr.dof_blur_far_distance = cam.position.distance_to(look) + 60.0
	trauma = maxf(trauma - 1.5 * dt, 0.0)
	cam.h_offset = randf_range(-1.0, 1.0) * trauma * trauma * 1.5
	cam.v_offset = randf_range(-1.0, 1.0) * trauma * trauma * 1.5


# ---------- driving up walls ----------
func drive_wall(c: Dictionary, dt: float):
	var n: Node3D = c.node
	var inp: Dictionary = c.input
	var wn: Vector3 = c.wall_n
	# "right" follows the curve of the wall, so you can drive round corners onto the next one
	var side: Vector3 = Vector3.UP.cross(wn) * c.get("wall_flip", 1.0)
	var want: Vector3 = (side * inp.x + Vector3.UP * -inp.z).limit_length(1.0)
	c.boosting = inp.boost and c.boost > 0.0 and c.stun <= 0.0
	var target := want * SPEED
	if c.boosting:
		c.boost = maxf(c.boost - 33.0 * dt, 0.0)
		target = n.basis.x * BOOSTSPEED
	c.vel = c.vel.lerp(target, 1.0 - exp(-6.0 * dt))
	c.vel -= wn * c.vel.dot(wn)
	var before := n.position
	n.position += c.vel * dt
	var w := wall_project(n.position)
	if w.out != Vector3.ZERO:
		var out: Vector3 = w.out
		var on_wall: Vector3 = w.centre + out * (CORNER_R - 0.15)
		n.position.x = on_wall.x
		n.position.z = on_wall.z
		var turn: float = wn.signed_angle_to(-out, Vector3.UP)
		c.vel = c.vel.rotated(Vector3.UP, turn)
		wn = -out
		c.wall_n = wn
	if absf(n.position.x) > HX - 1.0 and absf(n.position.z) < GW + 1.5 and n.position.y < GH + 1.5:
		if before.y >= GH + 1.45:
			n.position.y = GH + 1.5
			c.vel.y = maxf(c.vel.y, 0.0)
		else:
			n.position = before
			c.vel.x = 0.0
			c.vel.z = 0.0
	var f: Vector3 = c.vel if c.vel.length() > 1.0 else n.basis.x
	f = f - wn * f.dot(wn)
	if f.length() < 0.01:
		f = Vector3.UP
	f = f.normalized()
	n.basis = Basis(f, wn, f.cross(wn))
	c.flame.emitting = c.boosting
	var pressed: bool = inp.jump and not c.jump_held
	c.jump_held = inp.jump
	if pressed:
		c.mode = 0
		c.vel += wn * 14.0 + Vector3(0, 2.0, 0)
		c.jumps = 1
		c.air_t = 0.0
		sfx("jump", n.position, -2.0)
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
	c.tag.modulate = Color(1.0, 0.95, 0.5)

func release(c: Dictionary):
	c.driver = ""
	c.id = ""
	c.tag.text = c.bot_name
	c.tag.modulate = Color(1, 1, 1, 0.65)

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
	buzz(best, 30)

func on_join(id: String, player_name: String, team: int):
	if humans.has(id):
		humans[id].name = player_name
	else:
		humans[id] = {"name": player_name, "team": clampi(team, 0, 1), "ctrl": -1, "kb": -1, "input": {"x": 0.0, "z": 0.0, "boost": false, "jump": false, "release": false}}
	assign_humans()
	refresh_lobby()
	net.send(id, {"buzz": 25})

func on_left(id: String):
	if humans.has(id):
		var c = find_uid(humans[id].ctrl)
		if c != null:
			release(c)
		humans.erase(id)
		refresh_lobby()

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
	var steps := 144
	var seat_surface := SurfaceTool.new()
	seat_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fascia_surface := SurfaceTool.new()
	fascia_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	crowd_material = crowd_mat(Color("8a6f5a"), Color("4a648c"))
	# Lower seating deck wraps around the entire playable arena.
	for tier in bowl_tiers:
		var inner := 6.0 + float(tier) * 2.4
		var outer := inner + 2.4
		var y0 := 0.55 + float(tier) * 1.55
		var y1 := y0 + 1.55
		for i in steps:
			var a := TAU * float(i) / steps
			var b := TAU * float(i + 1) / steps
			if near_side(a) and (tier > 1 or inner > 20.0):
				continue
			quad(seat_surface, v3(ring_pt(inner, a), y0), v3(ring_pt(inner, b), y0), v3(ring_pt(inner, b), y1), v3(ring_pt(inner, a), y1))
			quad(seat_surface, v3(ring_pt(inner, a), y1), v3(ring_pt(inner, b), y1), v3(ring_pt(outer, b), y1), v3(ring_pt(outer, a), y1))
			quad(fascia_surface, v3(ring_pt(outer, a), y0), v3(ring_pt(outer, b), y0), v3(ring_pt(outer, b), y1), v3(ring_pt(outer, a), y1))
	# Upper seating deck with a broad concourse separating the tiers.
	for tier in bowl_tiers:
		var inner := 27.0 + float(tier) * 2.5
		var outer := inner + 2.5
		var y0 := 16.0 + float(tier) * 1.65
		var y1 := y0 + 1.65
		for i in steps:
			var a := TAU * float(i) / steps
			var b := TAU * float(i + 1) / steps
			if near_side(a) and (tier > 1 or inner > 20.0):
				continue
			quad(seat_surface, v3(ring_pt(inner, a), y0), v3(ring_pt(inner, b), y0), v3(ring_pt(inner, b), y1), v3(ring_pt(inner, a), y1))
			quad(seat_surface, v3(ring_pt(inner, a), y1), v3(ring_pt(inner, b), y1), v3(ring_pt(outer, b), y1), v3(ring_pt(outer, a), y1))
			quad(fascia_surface, v3(ring_pt(outer, a), y0), v3(ring_pt(outer, b), y0), v3(ring_pt(outer, b), y1), v3(ring_pt(outer, a), y1))
	seat_surface.generate_normals()
	var seats := MeshInstance3D.new()
	seats.mesh = seat_surface.commit()
	seats.material_override = crowd_material
	add_child(seats)
	fascia_surface.generate_normals()
	var fascia := MeshInstance3D.new()
	fascia.mesh = fascia_surface.commit()
	var fascia_mat := mat(Color("18263b"), 0.12, 0.38)
	fascia_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	fascia.material_override = fascia_mat
	add_child(fascia)
	# Glowing concourse rails break up the two seating decks.
	for off in [24.0, 45.0]:
		var rail := SurfaceTool.new()
		rail.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rail_y := 15.0 if off < 30.0 else 28.0
		for i in steps:
			var a := TAU * float(i) / steps
			var b := TAU * float(i + 1) / steps
			if near_side(a):
				continue
			quad(rail, v3(ring_pt(off, a), rail_y), v3(ring_pt(off, b), rail_y), v3(ring_pt(off, b), rail_y + 0.28), v3(ring_pt(off, a), rail_y + 0.28))
		rail.generate_normals()
		var rail_mesh := MeshInstance3D.new()
		rail_mesh.mesh = rail.commit()
		var rail_mat := mat(Color("7ecfff"), 0.5, 0.25)
		rail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		rail_mesh.material_override = rail_mat
		add_child(rail_mesh)
	build_concourse_architecture()
	build_back_wall()
	build_crowd()
	build_trusses()
	board = label(self, "", Vector3(0, 31.0, -(HZ + 30.0)), 220, Color.WHITE)


func near_side(a: float) -> bool:
	return ring_pt(10.0, a).y > HZ


# Glass wall with curved steel ribs behind the far stands.
# Individual spectators on the far and end stands, drawn in one batch.
func build_crowd() -> void:
	var person := SurfaceTool.new()
	person.begin(Mesh.PRIMITIVE_TRIANGLES)
	var torso := CapsuleMesh.new()
	torso.radius = 0.32
	torso.height = 1.1
	torso.radial_segments = 6
	torso.rings = 2
	person.append_from(torso, 0, Transform3D(Basis(), Vector3(0, 0.55, 0)))
	var head := SphereMesh.new()
	head.radius = 0.22
	head.height = 0.44
	head.radial_segments = 6
	head.rings = 3
	person.append_from(head, 0, Transform3D(Basis(), Vector3(0, 1.3, 0)))
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
void vertex() { VERTEX.y += max(0.0, sin(TIME * 2.0 + float(INSTANCE_ID) * 12.9)) * 0.12; }
void fragment() { ALBEDO = COLOR.rgb; EMISSION = COLOR.rgb * 0.12; ROUGHNESS = 1.0; }
"""
	var skin := ShaderMaterial.new()
	skin.shader = sh
	var spots := []
	var tones := []
	var colours := [Color("7a1f28"), Color("1f3f7a"), Color("8b8f9a"), Color("2b2f3a"), Color("8a6a2a"), Color("4a5568")]
	var chance := RandomNumberGenerator.new()
	chance.seed = 42
	# x = first row offset, y = row spacing, z = first row height, w = row rise
	for block in [Vector4(6.0, 2.4, 0.55, 1.55), Vector4(27.0, 2.5, 16.0, 1.65)]:
		for tier in bowl_tiers:
			var off: float = block.x + float(tier) * block.y + 1.2
			var height: float = block.z + float(tier) * block.w + 1.55
			var seats := int(TAU * (HX + HZ) * 0.5 / 1.5)
			for i in seats:
				var a := TAU * float(i) / float(seats)
				if near_side(a) or chance.randf() < 0.18 or i % 17 == 0:
					continue
				var at := ring_pt(off, a)
				spots.append(Vector3(at.x, height, at.y))
				tones.append(colours[chance.randi() % colours.size()])
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = person.commit()
	many.instance_count = spots.size()
	for i in spots.size():
		many.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * chance.randf_range(0.85, 1.1)), spots[i]))
		many.set_instance_color(i, tones[i])
	var crowd := MultiMeshInstance3D.new()
	crowd.multimesh = many
	crowd.material_override = skin
	crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(crowd)

# Triangulated steel girders over the far half of the roof.
func build_trusses() -> void:
	var steel := mat(Color("8fa3b8"), 0.05, 0.35)
	steel.metallic = 0.85
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(-3, 4):
		var x := float(k) * HX / 3.0
		var last_low := Vector3.ZERO
		var last_high := Vector3.ZERO
		for i in 15:
			var t := float(i) / 14.0
			var z := lerpf(-(HZ + 44.0), 4.0, t)
			var low := Vector3(x, 38.0 + sin(t * PI * 0.55) * 9.0, z)
			var high := low + Vector3(0, 3.2, 0)
			append_beam(st, low, high, 0.25, 0.25)
			if i > 0:
				append_beam(st, last_low, low, 0.45, 0.45)
				append_beam(st, last_high, high, 0.45, 0.45)
				append_beam(st, last_low if i % 2 == 0 else last_high, high if i % 2 == 0 else low, 0.22, 0.22)
			last_low = low
			last_high = high
	st.generate_normals()
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = steel
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)


func build_back_wall() -> void:
	var glass := mat(Color("10233a"), 0.25, 0.15)
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var steel := mat(Color("9fb4c8"), 0.08, 0.3)
	steel.metallic = 0.8
	var wall := SurfaceTool.new()
	wall.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ribs := SurfaceTool.new()
	ribs.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 144:
		var a := TAU * float(i) / 144.0
		var b := TAU * float(i + 1) / 144.0
		if near_side(a):
			continue
		var pa := ring_pt(47.0, a)
		var pb := ring_pt(47.0, b)
		quad(wall, v3(pa, 26.0), v3(pb, 26.0), v3(pb, 46.0), v3(pa, 46.0))
		append_beam(ribs, v3(ring_pt(46.6, a), 37.0), v3(ring_pt(46.6, b), 37.0), 0.4, 0.4)
		if i % 6 == 0:
			append_beam(ribs, v3(ring_pt(46.0, a), 26.0), v3(ring_pt(45.0, a), 39.0), 1.1, 1.1)
			append_beam(ribs, v3(ring_pt(45.0, a), 39.0), v3(ring_pt(38.0, a), 46.0), 1.1, 1.1)
	for pair in [[wall, glass], [ribs, steel]]:
		pair[0].generate_normals()
		var m := MeshInstance3D.new()
		m.mesh = pair[0].commit()
		m.material_override = pair[1]
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)


func build_concourse_architecture() -> void:
	# Broad architectural fascia makes the two seating bowls read as real stadium decks.
	var fascia_mat := mat(Color("17283b"), 0.08, 0.34)
	fascia_mat.metallic = 0.58
	var glass_mat := mat(Color(0.12, 0.34, 0.48, 0.42), 0.12, 0.2)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.metallic = 0.42
	glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var trim_mat := mat(Color("9bdcff"), 1.15, 0.24)
	var mullion_mat := mat(Color("526b80"), 0.04, 0.3)
	mullion_mat.metallic = 0.72
	for deck in 2:
		var radius := 24.0 if deck == 0 else 45.0
		var y0 := 13.7 if deck == 0 else 26.4
		var y1 := 15.6 if deck == 0 else 28.5
		var fascia := SurfaceTool.new()
		fascia.begin(Mesh.PRIMITIVE_TRIANGLES)
		var glazing := SurfaceTool.new()
		glazing.begin(Mesh.PRIMITIVE_TRIANGLES)
		var trim := SurfaceTool.new()
		trim.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 192:
			var a := TAU * float(i) / 192.0
			var b := TAU * float(i + 1) / 192.0
			if near_side(a):
				continue
			var pa := ring_pt(radius, a)
			var pb := ring_pt(radius, b)
			var qa := ring_pt(radius + 0.75, a)
			var qb := ring_pt(radius + 0.75, b)
			quad(fascia, v3(pa, y0), v3(pb, y0), v3(pb, y1), v3(pa, y1))
			quad(glazing, v3(qa, y0 + 0.22), v3(qb, y0 + 0.22), v3(qb, y1 - 0.16), v3(qa, y1 - 0.16))
			quad(trim, v3(qa, y0), v3(qb, y0), v3(qb, y0 + 0.16), v3(qa, y0 + 0.16))
			quad(trim, v3(qa, y1 - 0.13), v3(qb, y1 - 0.13), v3(qb, y1), v3(qa, y1))
		fascia.generate_normals()
		glazing.generate_normals()
		trim.generate_normals()
		var fm := MeshInstance3D.new()
		fm.mesh = fascia.commit()
		fm.material_override = fascia_mat
		fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(fm)
		var gm := MeshInstance3D.new()
		gm.mesh = glazing.commit()
		gm.material_override = glass_mat
		gm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(gm)
		var tm := MeshInstance3D.new()
		tm.mesh = trim.commit()
		tm.material_override = trim_mat
		tm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(tm)
		# Repeated steel mullions and illuminated access portals add human scale.
		for i in 32:
			var a := TAU * float(i) / 32.0
			if near_side(a):
				continue
			var p := ring_pt(radius + 0.86, a)
			var post := box(self, Vector3(0.32, y1 - y0 - 0.12, 0.42), Vector3(p.x, (y0 + y1) * 0.5, p.y), mullion_mat)
			post.rotation.y = -a
			if i % 4 == 0:
				var portal_mat := mat(Color("d9f1ff"), 1.7, 0.22)
				var light := box(self, Vector3(2.8, 0.12, 0.18), Vector3(p.x, y1 + 0.12, p.y), portal_mat)
				light.rotation.y = -a

func roof_height(x: float, z: float) -> float:
	var nx := clampf(x / 92.0, -1.0, 1.0)
	var nz := clampf(z / 68.0, -1.0, 1.0)
	return 30.0 + 21.0 * sqrt(maxf(0.0, 1.0 - nx * nx)) * sqrt(maxf(0.0, 1.0 - nz * nz))

func append_beam(st: SurfaceTool, a: Vector3, b: Vector3, width: float, depth: float) -> void:
	var direction := (b - a).normalized()
	var side := direction.cross(Vector3.UP)
	if side.length_squared() < 0.001:
		side = direction.cross(Vector3.FORWARD)
	side = side.normalized() * width * 0.5
	var up := side.normalized().cross(direction).normalized() * depth * 0.5
	var v0 := a - side - up
	var v1 := a + side - up
	var v2 := a + side + up
	var v3a := a - side + up
	var v4 := b - side - up
	var v5 := b + side - up
	var v6 := b + side + up
	var v7 := b - side + up
	quad(st, v0, v1, v2, v3a)
	quad(st, v4, v7, v6, v5)
	quad(st, v0, v4, v5, v1)
	quad(st, v1, v5, v6, v2)
	quad(st, v2, v6, v7, v3a)
	quad(st, v3a, v7, v4, v0)

func build_roof() -> void:
	# A shallow glass-and-steel dome, built as real geometry above the stands.
	var glass_surface := SurfaceTool.new()
	glass_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var frame_surface := SurfaceTool.new()
	frame_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x_steps := 48
	var z_steps := 36
	for xi in x_steps:
		var x0 := lerpf(-92.0, 92.0, float(xi) / x_steps)
		var x1 := lerpf(-92.0, 92.0, float(xi + 1) / x_steps)
		for zi in z_steps / 2:
			var z0 := lerpf(-68.0, 68.0, float(zi) / z_steps)
			var z1 := lerpf(-68.0, 68.0, float(zi + 1) / z_steps)
			var p0 := Vector3(x0, roof_height(x0, z0), z0)
			var p1 := Vector3(x1, roof_height(x1, z0), z0)
			var p2 := Vector3(x1, roof_height(x1, z1), z1)
			var p3 := Vector3(x0, roof_height(x0, z1), z1)
			quad(glass_surface, p0, p3, p2, p1)
	# Repeating transverse arches and longitudinal purlins create the steel lattice.
	for xi in 17:
		var x := lerpf(-88.0, 88.0, float(xi) / 16.0)
		for zi in 16:
			var z0 := lerpf(-66.0, 66.0, float(zi) / 32.0)
			var z1 := lerpf(-66.0, 66.0, float(zi + 1) / 32.0)
			append_beam(frame_surface, Vector3(x, roof_height(x, z0), z0), Vector3(x, roof_height(x, z1), z1), 0.42, 0.48)
	for zi in 7:
		var z := lerpf(-66.0, 66.0, float(zi) / 12.0)
		for xi in 48:
			var x0 := lerpf(-88.0, 88.0, float(xi) / 48.0)
			var x1 := lerpf(-88.0, 88.0, float(xi + 1) / 48.0)
			append_beam(frame_surface, Vector3(x0, roof_height(x0, z), z), Vector3(x1, roof_height(x1, z), z), 0.28, 0.32)
	glass_surface.generate_normals()
	var glass := MeshInstance3D.new()
	glass.mesh = glass_surface.commit()
	var glass_mat := mat(Color(0.22, 0.48, 0.64, 0.11), 0.04, 0.26)
	glass_mat.metallic = 0.38
	glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass.material_override = glass_mat
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glass)
	frame_surface.generate_normals()
	var frame := MeshInstance3D.new()
	frame.mesh = frame_surface.commit()
	var steel_mat := mat(Color("42596d"), 0.06, 0.28)
	steel_mat.metallic = 0.82
	frame.material_override = steel_mat
	frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(frame)
	# Heavy columns and end trusses support the canopy.
	for x in [-82.0, -42.0, 0.0, 42.0, 82.0]:
		for z in [-57.0]:
			var top := roof_height(x, z)
			var column := box(self, Vector3(1.3, top - 13.0, 1.3), Vector3(x, (top + 13.0) / 2.0, z), steel_mat)
			column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for z in [-38.0, 0.0]:
		for x in [-88.0, 88.0]:
			var top := roof_height(x, z)
			var column := box(self, Vector3(1.3, top - 13.0, 1.3), Vector3(x, (top + 13.0) / 2.0, z), steel_mat)
			column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Cool illuminated strip along the roof perimeter.
	var edge := SurfaceTool.new()
	edge.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 144:
		var a := TAU * float(i) / 144.0
		var b := TAU * float(i + 1) / 144.0
		if near_side(a):
			continue
		var pa := ring_pt(30.0, a)
		var pb := ring_pt(30.0, b)
		quad(edge, v3(pa, 30.0), v3(pb, 30.0), v3(pb, 30.7), v3(pa, 30.7))
	edge.generate_normals()
	var edge_mesh := MeshInstance3D.new()
	edge_mesh.mesh = edge.commit()
	var edge_mat := mat(Color("9bdcff"), 0.8, 0.22)
	edge_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	edge_mesh.material_override = edge_mat
	add_child(edge_mesh)
	var lamp := mat(Color("f4f9ff"), 6.0)
	for i in 33:
		var lx := lerpf(-80.0, 80.0, float(i) / 32.0)
		if i % 4 != 0:
			for lz in [-44.0, -22.0]:
				no_shadow(box(self, Vector3(1.4, 0.5, 0.5), Vector3(lx, roof_height(lx, lz) - 1.2, lz), lamp))
	# Suspended architectural light bars add readable highlights to the roof structure
	# and wash the pitch with cool-white arena light without casting extra shadows.
	var fixture_mat := mat(Color("d9efff"), 3.0, 0.18)
	for x in [-36.0, 36.0]:
		for z in [-46.0]:
			var y := roof_height(x, z) - 2.8
			box(self, Vector3(9.0, 0.32, 1.1), Vector3(x, y, z), fixture_mat)
			var fixture_light := OmniLight3D.new()
			fixture_light.light_color = Color("c7e5ff")
			fixture_light.light_energy = 2.0
			fixture_light.omni_range = 58.0
			fixture_light.shadow_enabled = false
			fixture_light.position = Vector3(x, y - 0.6, z)
			add_child(fixture_light)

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
		for sz in []:
			var base := Vector3(sx * (HX + 10.0), 0, sz * (HZ + 12.0))
			box(self, Vector3(1.0, 30, 1.0), base + Vector3(0, 15, 0), mat(Color("1a1d3a"), 0, 0.4))
			var bank := base + Vector3(0, 31, 0)
			var pm := mat(Color("fff6e0"), 4.0)
			panel_mats.append(pm)
			var panel := box(self, Vector3(9, 5, 0.6), bank, pm)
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
			beams.append(cone)
			var sp := SpotLight3D.new()
			sp.spot_range = 90
			sp.spot_angle = 28
			sp.light_energy = 10
			sp.light_color = RED.lerp(Color.WHITE, 0.6) if sx < 0 else BLUE.lerp(Color.WHITE, 0.6)
			add_child(sp)
			banks.append(sp)
			sp.look_at_from_position(bank, Vector3(sx * 8.0, 0, 0), Vector3.UP)
	# City skyline with lit windows
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
uniform float day;
varying vec3 wp;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 g = floor(vec2(wp.x + wp.z, wp.y) * vec2(0.45, 0.3));
	float on = step(0.6, h(g));
	ALBEDO = mix(vec3(0.02, 0.03, 0.07), vec3(0.5, 0.55, 0.65), day) * (1.0 - 0.45 * on * day);
	EMISSION = vec3(1.0, 0.78, 0.45) * on * (0.4 + 0.5 * h(g + 3.0)) * (1.0 - day);
}
"""
	var bm := ShaderMaterial.new()
	bm.shader = sh
	bm.set_shader_parameter("day", 0.0)
	skyline_mat = bm
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 0:
		var a := rng.randf() * TAU
		var r := rng.randf_range(190.0, 280.0)
		var hgt := rng.randf_range(25.0, 110.0)
		var w := rng.randf_range(10.0, 24.0)
		var b := box(self, Vector3(w, hgt, w), Vector3(cos(a) * r * 1.3, hgt / 2.0 - 2.0, sin(a) * r), bm)
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# ---------- lighting modes: night, sunset, day ----------
func set_sky(i: int):
	var night := i == 0
	var day := i == 2
	if day:
		var ps := PhysicalSkyMaterial.new()
		ps.rayleigh_coefficient = 2.2
		ps.mie_coefficient = 0.004
		ps.turbidity = 9.0
		ps.sun_disk_scale = 1.0
		ps.ground_color = Color("7d8a96")
		ps.energy_multiplier = 1.3
		env.sky = Sky.new()
		env.sky.sky_material = ps
	else:
		var pm := PanoramaSkyMaterial.new()
		pm.panorama = load("res://assets/night.hdr" if night else "res://assets/sunset.hdr")
		env.sky = Sky.new()
		env.sky.sky_material = pm
	env.background_mode = Environment.BG_COLOR if night else Environment.BG_SKY
	env.background_color = Color("070d18")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.15 if day else 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0 if day else 1.1
	env.ssao_enabled = true
	env.glow_intensity = 0.12 if day else (0.38 if night else 0.24)
	if day:
		sun.light_color = Color("fff3df")
		sun.light_energy = 2.4
		sun.rotation_degrees = Vector3(-50, 35, 0)
		rim.light_color = Color("cfe3ff")
		rim.light_energy = 0.3
	elif night:
		sun.light_color = Color("e8f0ff")
		sun.light_energy = 1.5
		sun.rotation_degrees = Vector3(-55, 25, 0)
		rim.light_color = Color("5a8bff")
		rim.light_energy = 1.2
	else:
		sun.light_color = Color("ffc08a")
		sun.light_energy = 1.8
		sun.rotation_degrees = Vector3(-28, 55, 0)
		rim.light_color = Color("ff7a9c")
		rim.light_energy = 0.8
	ground_mat.albedo_color = Color("5d6773") if day else (Color("2a2236") if i == 1 else Color("0d1024"))
	for b in beams:
		b.visible = not day
	for sp in banks:
		sp.light_energy = 0.0 if day else 10.0
	for pm2 in panel_mats:
		pm2.emission_energy_multiplier = 0.5 if day else 4.0
	var dv := 1.0 if day else 0.0
	if crowd_material:
		crowd_material.set_shader_parameter("day", dv)
	if skyline_mat:
		skyline_mat.set_shader_parameter("day", dv)

# ---------- ball: carry anywhere on the car, rounded corners ----------
func carry_dir(c: Dictionary) -> Vector3:
	var off: Vector3 = c.carry_off
	return (c.node.basis * (off - Vector3(clampf(off.x, -1.2, 1.2), 0.8, 0.0))).normalized()

func round_clamp(p: Vector3, margin: float) -> Vector3:
	if absf(p.x) > HX - CORNER_R and absf(p.z) > HZ - CORNER_R:
		var cx := signf(p.x) * (HX - CORNER_R)
		var cz := signf(p.z) * (HZ - CORNER_R)
		var d := Vector2(p.x - cx, p.z - cz)
		var maxd := CORNER_R - margin
		if d.length() > maxd:
			var n := d.normalized()
			p.x = cx + n.x * maxd
			p.z = cz + n.y * maxd
	return p

func wall_bounce():
	var p := ball.position
	var deep := absf(p.x) - HX
	if absf(p.z) < GW and p.y < GH and deep > -CORNER_R:
		# goal pocket: side nets, roof and back of the net
		if deep > 0.0:
			if absf(p.z) > GW - BALL_R:
				ball.position.z = signf(p.z) * (GW - BALL_R)
				ball_vel.z *= -0.3
			if p.y > GH - BALL_R:
				ball.position.y = GH - BALL_R
				ball_vel.y = minf(ball_vel.y, 0.0)
		if deep > GD - BALL_R:
			ball.position.x = signf(p.x) * (HX + GD - BALL_R)
			ball_vel.x *= -0.2
	else:
		var w := wall_project(p)
		if w.dist < BALL_R:
			var out: Vector3 = w.out
			ball.position -= out * (BALL_R - w.dist)
			var vn := ball_vel.dot(out)
			if vn > 0.0:
				ball_vel -= out * vn * 1.72
				thud("bounce", ball.position, vn)
	# posts and crossbars are solid
	for sx in [-HX, HX]:
		var here := ball.position
		for q in [Vector3(sx, clampf(here.y, 0.0, GH), -GW), Vector3(sx, clampf(here.y, 0.0, GH), GW), Vector3(sx, GH, clampf(here.z, -GW, GW))]:
			var d: Vector3 = ball.position - q
			var gap := d.length()
			if gap < BALL_R + 0.45 and gap > 0.01:
				var n := d / gap
				ball.position = q + n * (BALL_R + 0.45)
				var vn := ball_vel.dot(n)
				if vn < 0.0:
					ball_vel -= n * vn * 1.75
					thud("post", q, -vn)

# Nearest point of the rounded-rectangle wall: outward normal and distance to it.
func wall_project(p: Vector3) -> Dictionary:
	var cx := clampf(p.x, -(HX - CORNER_R), HX - CORNER_R)
	var cz := clampf(p.z, -(HZ - CORNER_R), HZ - CORNER_R)
	var d := Vector3(p.x - cx, 0, p.z - cz)
	var l := d.length()
	if l < 0.001:
		return {"out": Vector3.ZERO, "dist": 1000.0, "centre": Vector3(cx, 0, cz)}
	return {"out": d / l, "dist": CORNER_R - l, "centre": Vector3(cx, 0, cz)}

func thud(snd: String, pos: Vector3, speed: float):
	if speed > 4.0 and clock - last_thud > 0.08:
		last_thud = clock
		sfx(snd, pos, clampf(speed * 0.5 - 12.0, -12.0, 4.0))

func move_ball(dt: float):
	if carrier != null:
		var c: Dictionary = carrier
		held += dt
		c.stats.poss += dt
		ball.position = c.node.position + c.node.basis * c.carry_off
		ball.position.y = maxf(ball.position.y, BALL_R)
		wall_bounce()
		if c.input.release:
			ball_vel = c.vel + carry_dir(c) * (16.0 if c.driver != "" else 28.0) + Vector3(0, 4, 0)
			c.no_catch = 0.6
			carrier = null
			sfx("kick", ball.position, 0.0)
	else:
		for i in 3:
			ball_step(dt / 3.0)
	# like Rocket League, the whole ball has to cross the line
	if absf(ball.position.x) - BALL_R >= HX and absf(ball.position.z) < GW and ball.position.y < GH:
		score_goal()

func ball_step(dt: float):
	ball_vel.y -= 14.0 * dt
	ball_vel.x *= 1.0 - 0.4 * dt
	ball_vel.z *= 1.0 - 0.4 * dt
	ball.position += ball_vel * dt
	if ball.position.y > CEIL - BALL_R:
		ball.position.y = CEIL - BALL_R
		ball_vel.y = -absf(ball_vel.y) * 0.6
	ball.rotate_z(-ball_vel.x * dt / BALL_R)
	ball.rotate_x(ball_vel.z * dt / BALL_R)
	if ball.position.y < BALL_R:
		ball.position.y = BALL_R
		thud("bounce", ball.position, -ball_vel.y)
		ball_vel.y = -ball_vel.y * 0.65 if ball_vel.y < -2.5 else 0.0
	wall_bounce()
	if carrier != null:
		return
	for c in cars:
		if c.dead or c.no_catch > 0.0:
			continue
		var loc: Vector3 = c.node.basis.inverse() * (ball.position - c.node.position)
		var axis_pt := Vector3(clampf(loc.x, -1.4, 1.4), 0.8, 0.0)
		var rel := loc - axis_pt
		var dist := rel.length()
		if dist > BALL_R + 1.1 or dist < 0.01:
			continue
		last_touch = c.uid
		# support bots (bots off) may block and clear, but never pick the ball up
		var may_carry: bool = c.driver != "" or bots_enabled
		if spike_rush and may_carry:
			carrier = c
			held = 0.0
			c.carry_off = axis_pt + rel.normalized() * (BALL_R + 1.3)
			if c.driver == "":
				c.plan = [0, 0, 1, 2][randi() % 4]
				c.plan_start = clock
				c.aim_z = randf_range(-7.0, 7.0)
			buzz(c, 25)
			sfx("catch", c.node.position, 0.0)
			shake(0.15)
			return
		var dir: Vector3 = (c.node.basis * rel).normalized()
		if not may_carry:
			dir = (dir + Vector3(0.9 if c.team == 0 else -0.9, 0.2, 0)).normalized()
		elif c.driver == "":
			# competitive bots place their touches towards a corner of the goal
			var shot := Vector3(HX if c.team == 0 else -HX, 2.0, signf(c.aim_z) * (GW - 3.0)) - ball.position
			dir = (dir + shot.normalized() * 1.6).normalized()
		var hit_speed: float = 7.0 + c.vel.length() * 0.9
		ball_vel = dir * hit_speed + Vector3(0, 2.5, 0)
		ball.position = c.node.position + c.node.basis * axis_pt + dir * (BALL_R + 1.15)
		ball.position.y = maxf(ball.position.y, BALL_R)
		c.no_catch = 0.15
		thud("hit", ball.position, hit_speed)

func score_goal():
	var team := 0 if ball.position.x > 0 else 1
	score[team] += 1
	var who = find_uid(last_touch)
	var who_txt := "RED" if team == 0 else "BLUE"
	if who != null and who.team == team:
		who.stats.goals += 1
		who_txt = who.tag.text
	sfx("goal", Vector3.ZERO, 6.0)
	shake(0.9)
	slowmo(0.35, 0.9)
	toast("GOAL  %s" % who_txt, RED if team == 0 else BLUE)
	for z in [-GW, 0.0, GW]:
		fire(Vector3(signf(ball.position.x) * HX, 4, z), RED if team == 0 else BLUE)
	pause = 1.4
	goal_pending = true
	carrier = null

func build_corners():
	var fill := mat(Color("0f1226"), 0, 0.9)
	var wallm := mat(Color("26306a"), 0.0, 0.5)
	wallm.cull_mode = BaseMaterial3D.CULL_DISABLED
	fill.cull_mode = BaseMaterial3D.CULL_DISABLED
	var fs := SurfaceTool.new()
	fs.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ws := SurfaceTool.new()
	ws.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var c := Vector2(sx * (HX - CORNER_R), sz * (HZ - CORNER_R))
			var base: float = atan2(sz, sx) - PI / 4.0
			var corner := Vector3(sx * HX, 0.03, sz * HZ)
			for i in 16:
				var a: float = base + float(i) / 16.0 * PI / 2.0
				var b: float = base + float(i + 1) / 16.0 * PI / 2.0
				var pa := Vector3(c.x + CORNER_R * cos(a), 0.03, c.y + CORNER_R * sin(a))
				var pb := Vector3(c.x + CORNER_R * cos(b), 0.03, c.y + CORNER_R * sin(b))
				for v in [corner, pa, pb]:
					fs.add_vertex(v)
				quad(ws, pa, pb, pb + Vector3(0, 2.4, 0), pa + Vector3(0, 2.4, 0))
				if sz < 0.0:
					var up := Vector3(0, CEIL * 0.45, 0)
					var pane := box(self, Vector3(pa.distance_to(pb), 0.18, 0.18), (pa + pb) / 2.0 + up, mat(Color("9bdcff"), 0.8))
					pane.rotation.y = atan2(-(pb.z - pa.z), pb.x - pa.x)
	fs.generate_normals()
	ws.generate_normals()
	var f := MeshInstance3D.new()
	f.mesh = fs.commit()
	f.material_override = fill
	add_child(f)
	var w := MeshInstance3D.new()
	w.mesh = ws.commit()
	w.material_override = wallm
	add_child(w)

# ---------- bots ----------
func bot_name() -> String:
	var adj := ["Swift", "Mighty", "Cosmic", "Turbo", "Sneaky", "Jolly", "Rapid", "Lucky", "Wild", "Silent", "Frosty", "Dizzy", "Brave", "Cheeky", "Zesty"]
	var noun := ["Falcon", "Panda", "Comet", "Tiger", "Piston", "Rocket", "Gecko", "Badger", "Raven", "Otter", "Cobra", "Mango", "Wombat", "Dingo", "Pixel"]
	for i in 40:
		var n := "%s %s" % [adj[randi() % adj.size()], noun[randi() % noun.size()]]
		if not used_names.has(n):
			used_names.append(n)
			return n
	return "Bot %d" % randi_range(100, 999)

func build_roster():
	for c in cars.duplicate():
		remove_car(c)
	used_names.clear()
	for team in 2:
		for i in per_side:
			var c := add_car("", bot_name(), team)
			c.slot = i
			c.tag.modulate = Color(1, 1, 1, 0.65)
	for key in humans:
		humans[key].ctrl = -1
	assign_humans()
	build_boost_hud()
	refresh_lobby()
	apply_look(0)

func best_mate(c: Dictionary):
	var best = null
	var bs := -1e9
	var dirx := 1.0 if c.team == 0 else -1.0
	for o in cars:
		if o.team == c.team and o.uid != c.uid and not o.dead:
			var d: float = o.node.position.distance_to(c.node.position)
			if d > 8.0 and d < 50.0:
				var sc: float = o.node.position.x * dirx - d * 0.3
				if sc > bs:
					bs = sc
					best = o
	return best

func nearest_orb(p: Vector3):
	var best = null
	var bd := 35.0
	for o in orbs:
		var d: float = o.node.position.distance_to(p)
		if d < bd:
			bd = d
			best = o
	return best

# Where the ball will be in t seconds, and the first moment this car can get there.
func predict_ball(t: float) -> Vector3:
	if carrier != null:
		return carrier.node.position + carrier.vel * minf(t, 0.6)
	var p := ball.position + ball_vel * t + Vector3(0, -7.0 * t * t, 0)
	p.x = clampf(p.x, -HX + BALL_R, HX - BALL_R)
	p.z = clampf(p.z, -HZ + BALL_R, HZ - BALL_R)
	p.y = maxf(p.y, BALL_R)
	return p

func intercept(c: Dictionary) -> Vector3:
	for i in range(1, 13):
		var t := i * 0.18
		var p := predict_ball(t)
		if Vector2(p.x - c.node.position.x, p.z - c.node.position.z).length() <= SPEED * t and p.y < 8.0:
			return p
	return predict_ball(1.2)

func ai_input(c: Dictionary) -> Dictionary:
	var inp := {"x": 0.0, "z": 0.0, "boost": false, "jump": false, "release": false}
	if c.dead:
		return inp
	var dirx := 1.0 if c.team == 0 else -1.0
	var my: Vector3 = c.node.position
	var own := Vector3(-HX * dirx, 0, 0)
	if c.get("toppled", false):
		inp.jump = not c.jump_held
		return inp
	if c.mode == 2:
		inp.z = 1.0   # bots drive straight back down off walls
		return inp
	if has_ball(c):
		return carry_input(c, inp, dirx)
	var human_near := 1e9   # closest human team-mate to the ball
	var keeper = null
	var keeper_d := 1e9
	var free := 0
	for o in cars:
		if o.team != c.team or o.dead:
			continue
		if o.driver != "":
			human_near = minf(human_near, o.node.position.distance_to(ball.position))
			continue
		free += 1
		if o.uid != chasers[c.team] or not bots_enabled:
			var od: float = o.node.position.distance_to(own)
			if od < keeper_d:
				keeper_d = od
				keeper = o
	var chaser: bool = chasers[c.team] == c.uid
	var ours: bool = carrier != null and carrier.team == c.team
	var danger: bool = ball.position.x * dirx < -HX * 0.35
	var is_keeper: bool = keeper != null and keeper.uid == c.uid and (free > 1 or human_near < 1e8) and not (chaser and danger)
	var meet := intercept(c)
	var target := Vector3.ZERO
	var urgent := false
	if is_keeper:
		target = own + Vector3(dirx * 6.0, 0, clampf(meet.z * 0.6, -GW + 2.0, GW - 2.0))
		if ball.position.distance_to(own) < 30.0 and not ours:
			target = meet - (own - meet).normalized() * 0.5
			urgent = true
	elif chaser and not ours and (bots_enabled or danger or (human_near > my.distance_to(ball.position) + 10.0 and ball.position.x * dirx < 8.0)):
		# get behind the ball so the hit sends it towards the other goal
		var aim := (Vector3(HX * dirx, 0, clampf(c.aim_z, -GW, GW)) - meet)
		aim.y = 0.0
		aim = aim.normalized()
		var flat := Vector3(meet.x - my.x, 0, meet.z - my.z)
		target = meet - aim * 2.5
		if flat.normalized().dot(aim) < 0.2:
			var around := Vector3(-aim.z, 0, aim.x)
			if around.dot(my - meet) < 0.0:
				around = -around
			target = meet - aim * 7.0 + around * 6.0
		elif flat.length() < 12.0 and flat.normalized().dot(aim) > 0.8:
			target = meet + aim * 6.0   # lined up: drive through the ball
		if carrier != null:
			target = carrier.node.position + carrier.vel * 0.3   # tackle the carrier
		urgent = true
	else:
		# support: offer a pass ahead when we have it, otherwise cover behind the ball
		var lane := 1.0 if ball.position.z < 0.0 else -1.0
		if c.slot % 2 == 1:
			lane *= -0.6
		if bots_enabled and not ours and not danger and c.slot % 2 == 0:
			# second attacker: trail the play, ready for the rebound
			target = Vector3(ball.position.x - dirx * 9.0, 0, ball.position.z * 0.5)
		elif ours or (bots_enabled and not danger):
			target = Vector3(ball.position.x + dirx * 18.0, 0, ball.position.z + lane * 18.0)
		else:
			target = Vector3(lerpf(own.x, ball.position.x, 0.55), 0, ball.position.z * 0.4 + lane * 12.0)
		if c.boost < 50.0 and not ours:
			var orb = nearest_orb(my)
			if orb != null and orb.node.position.distance_to(my) < 16.0:
				target = orb.node.position
	target.x = clampf(target.x, -HX + 3.0, HX - 3.0)
	target.z = clampf(target.z, -HZ + 3.0, HZ - 3.0)
	var d := target - my
	d.y = 0.0
	if d.length() > 1.5:
		var dir := d.normalized() * clampf(d.length() / 6.0, 0.35, 1.0)
		inp.x = dir.x
		inp.z = dir.z
	inp.boost = urgent and (d.length() > 18.0 or d.length() > 8.0 and chaser and bots_enabled) and c.node.basis.x.dot(d.normalized()) > 0.9
	var to_ball := Vector2(ball.position.x - my.x, ball.position.z - my.z).length()
	var height := ball.position.y - my.y
	if (urgent or is_keeper) and to_ball < 7.0 and height > 3.0 and height < 10.0 and not c.jump_held:
		inp.jump = c.jumps == 0 or (c.jumps == 1 and height > 5.0)
	return inp

func carry_input(c: Dictionary, inp: Dictionary, dirx: float) -> Dictionary:
	var my: Vector3 = c.node.position
	var plan: int = c.plan
	var mate = best_mate(c)
	for o in cars:   # prefer a human team-mate who is further forward
		if o.team == c.team and o.driver != "" and not o.dead and (o.node.position.x - my.x) * dirx > 6.0:
			mate = o
			plan = 1
	if plan == 1 and mate == null:
		plan = 0
	var aim_at: Vector3 = Vector3(HX * dirx, 0, c.aim_z)
	if plan == 1:
		aim_at = mate.node.position + mate.vel * 0.4
	var to := aim_at - my
	to.y = 0.0
	var move := to.normalized()
	for o in cars:   # steer around opponents in the way
		var rel: Vector3 = o.node.position - my
		if o.team != c.team and not o.dead and rel.length() < 12.0 and rel.dot(move) > 0.0:
			var across := Vector3(-move.z, 0, move.x)
			move = (move - across * signf(across.dot(rel)) * 0.8).normalized()
	inp.x = move.x
	inp.z = move.z
	inp.boost = to.length() > 24.0
	if to.length() < 52.0:
		# swing the ball round to face the target, then let go
		var cd := carry_dir(c)
		var lo: Vector3 = c.node.basis.inverse() * cd
		var want_yaw := atan2(-to.z, to.x) - atan2(-lo.z, lo.x)
		inp.x = cos(want_yaw)
		inp.z = -sin(want_yaw)
		inp.release = Vector3(cd.x, 0, cd.z).normalized().dot(to.normalized()) > 0.93
	return inp

# ---------- switching cars: pick the best placed car ----------
func switch_score(c: Dictionary) -> float:
	var predicted := ball.position + (ball_vel * 0.6 if carrier == null else Vector3.ZERO)
	var d: float = c.node.position.distance_to(predicted)
	var facing: Vector3 = (predicted - c.node.position).normalized()
	d -= 4.0 * maxf(c.node.basis.x.dot(facing), 0.0)
	if carrier != null and carrier.uid == c.uid and c.driver != "":
		d -= 40.0
	return d

func best_for(h: Dictionary, exclude):
	var best = null
	var bs := 1e9
	for c in cars:
		if c.team == h.team and c.driver == "" and not c.dead and (exclude == null or c.uid != exclude.uid):
			var sc := switch_score(c)
			if sc < bs:
				bs = sc
				best = c
	return best

func auto_switch(dt: float):
	switch_t -= dt
	if switch_t > 0.0:
		return
	switch_t = 0.3
	for key in humans:
		var h: Dictionary = humans[key]
		h["cool"] = float(h.get("cool", 0.0)) - 0.3
		var cur = find_uid(h.ctrl)
		if cur == null:
			continue
		if has_ball(cur) and not cur.dead:
			continue
		var best = best_for(h, cur)
		if best == null:
			continue
		if cur.dead or (h.cool <= 0.0 and switch_score(cur) - switch_score(best) > 7.0):
			swap_car(key, cur, best)
			h.cool = 1.0

func manual_switch(key: String):
	var h: Dictionary = humans[key]
	var cur = find_uid(h.ctrl)
	var best = best_for(h, cur)
	if cur != null and best != null:
		swap_car(key, cur, best)
		h["cool"] = 1.5

func on_controls(id: String, d: Dictionary):
	if not humans.has(id):
		return
	humans[id].input = {"x": float(d.get("x", 0.0)), "z": float(d.get("y", 0.0)), "boost": bool(d.get("boost", false)), "jump": bool(d.get("jump", false)), "release": bool(d.get("release", false))}
	if d.get("switch", false):
		manual_switch(id)
	if d.get("pause", false):
		toggle_pause()
	if d.get("restart", false) and ended:
		restart_match()

# ---------- pause, replay, match end ----------
func set_volume(v: float):
	volume = v
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.001)))

func set_music_level(v: float):
	music_level = v
	if music_player:
		music_player.volume_db = linear_to_db(maxf(v, 0.001)) - 6.0

# Rebuilt on every visit so it always shows the current values.
func fill_settings():
	for ch in pause_settings.get_children():
		ch.queue_free()
	slider_row(pause_settings, "Camera zoom  (close  ↔  stadium)", 0.0, 1.0, zoom, func(v): zoom = v)
	slider_row(pause_settings, "Camera height", 0.3, 1.5, cam_h, func(v): cam_h = v)
	slider_row(pause_settings, "Volume", 0.0, 1.0, volume, set_volume)
	slider_row(pause_settings, "Music", 0.0, 1.0, music_level, set_music_level)
	if not tracks.is_empty():
		var names := ["Shuffle"]
		for path in tracks:
			names.append(path.get_file().get_basename().left(28))
		names.append("Off")
		option(pause_settings, "Music track (N)", names, track_choice).item_selected.connect(play_music)
	var framing := option(pause_settings, "Camera keeps in view (C)", ["The ball (zoom freely)", "All players"], 1 if fit_players else 0)
	framing.item_selected.connect(func(i): fit_players = i == 1)
	pause_settings.add_child(controls_button())
	var bots := option(pause_settings, "Bots", ["Support: defend and set up players", "Competitive: full attack"], 1 if bots_enabled else 0)
	bots.item_selected.connect(func(i):
		bots_enabled = i == 1
		bots_pick.select(i))

func show_settings(on: bool):
	if on:
		fill_settings()
	pause_settings.visible = on
	pause_grid.visible = not on
	settings_button.text = "STATS" if on else "SETTINGS"

# Keyboard reference, shown over the lobby, the match or the pause menu.
func toggle_controls():
	if controls_layer == null:
		controls_layer = CanvasLayer.new()
		controls_layer.layer = 20
		controls_layer.hide()
		add_child(controls_layer)
		var card := panel()
		card.set_anchors_preset(Control.PRESET_CENTER)
		card.grow_horizontal = Control.GROW_DIRECTION_BOTH
		card.grow_vertical = Control.GROW_DIRECTION_BOTH
		var solid: StyleBoxFlat = card.get_theme_stylebox("panel").duplicate()
		solid.bg_color = Color("141836")
		card.add_theme_stylebox_override("panel", solid)
		controls_layer.add_child(card)
		var box_v := VBoxContainer.new()
		box_v.add_theme_constant_override("separation", 14)
		card.add_child(box_v)
		box_v.add_child(heading("KEYBOARD CONTROLS", 34, Color("ffd84d")))
		var keys := [
			["Action", "Player 1", "Player 2"],
			["Drive / steer", "W A S D", "Arrow keys"],
			["Jump (twice: flip)", "Space", "Enter"],
			["Boost", "Shift", ".  (period)"],
			["Release ball", "E", "/  (slash)"],
		]
		var shared := [
			["Pause", "Esc"], ["Next track", "N"], ["Close / full camera", "Z"], ["Ball / all players view", "C"],
			["Zoom in / out", "=  /  -  or wheel"], ["Skip replay", "Space, Enter or Right"], ["Show this list", "H"],
		]
		for block in [keys, shared]:
			var grid := GridContainer.new()
			grid.columns = block[0].size()
			grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			grid.add_theme_constant_override("h_separation", 40)
			grid.add_theme_constant_override("v_separation", 8)
			for row in block.size():
				for text in block[row]:
					var l := Label.new()
					l.text = text
					l.custom_minimum_size.x = 190
					if block == keys and row == 0:
						l.add_theme_color_override("font_color", Color("8fd8ff"))
					grid.add_child(l)
			box_v.add_child(grid)
		box_v.add_child(heading("Turn on keyboard players under Keyboard players in the lobby.", 15, Color("8c93c9")))
		var close := styled_button("CLOSE", Color("ffd84d"))
		close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		close.pressed.connect(func(): controls_layer.hide())
		box_v.add_child(close)
	controls_layer.visible = not controls_layer.visible
	# pause a running match while the list is open
	if controls_layer.visible and not menu.visible and not paused and not ended and not replaying:
		toggle_pause()

func controls_button() -> Button:
	var b := Button.new()
	b.text = "Keyboard controls  (H)"
	b.custom_minimum_size = Vector2(260, 42)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(toggle_controls)
	return b

func toggle_pause():
	if replaying:
		stop_replay()
		return
	if ended:
		return
	if menu.visible:
		menu.hide()
	paused = not paused
	if paused:
		update_pause_stats()
		show_settings(false)
		pause_panel.show()
	else:
		pause_panel.hide()

func fill_stats(grid: GridContainer):
	for ch in grid.get_children():
		grid.remove_child(ch)
		ch.queue_free()
	for h in ["Player", "Goals", "Demos", "Deaths", "Boost orbs", "Ball time"]:
		var head_cell := cell(h, Color("8fd8ff"), true)
		if h == "Player":
			head_cell.custom_minimum_size.x = 210
		grid.add_child(head_cell)
	var list := cars.duplicate()
	list.sort_custom(func(a, b): return a.stats.goals > b.stats.goals)
	for c in list:
		var col := RED if c.team == 0 else BLUE
		for v in [c.tag.text, str(c.stats.goals), str(c.stats.demos), str(c.stats.deaths), str(c.stats.orbs), "%d s" % int(c.stats.poss)]:
			grid.add_child(cell(v, col, false))

func update_pause_stats():
	if not pause_grid:
		return
	var remaining := int(ceil(maxf(time_left, 0.0)))
	pause_score.text = "RED %d  -  %d BLUE      %d:%02d left" % [score[0], score[1], remaining / 60, remaining % 60]
	fill_stats(pause_grid)

func open_restart_settings():
	restart_settings = true
	pause_panel.hide()
	menu.show()

func record_frame():
	var fr := {"b": ball.position, "c": []}
	for c in cars:
		fr.c.append([c.node.global_transform, c.dead, c.boosting])
	rec.append(fr)
	if rec.size() > 420:
		rec.pop_front()

func start_replay():
	if rec.size() < 60:
		kickoff()
		return
	replaying = true
	replay_f = float(maxi(0, rec.size() - 330))
	replay_bars.show()
	banner.text = ""
	cam_mode = 1

func play_replay():
	replay_f += 0.6
	var i := int(replay_f)
	if i >= rec.size():
		stop_replay()
		return
	var fr: Dictionary = rec[i]
	ball.position = fr.b
	for k in mini(cars.size(), fr.c.size()):
		cars[k].node.global_transform = fr.c[k][0]
		cars[k].node.visible = not fr.c[k][1]
		cars[k].flame.emitting = fr.c[k][2]

func stop_replay():
	replaying = false
	replay_bars.hide()
	rec.clear()
	kickoff()

func cell(text: String, col: Color, head: bool) -> Label:
	var l := Label.new()
	l.text = text
	l.custom_minimum_size.x = 120
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", col)
	return l

func end_match():
	ended = true
	banner.text = ""
	var tie: bool = score[0] == score[1]
	summary_title.text = "DRAW!" if tie else ("RED WINS!" if score[0] > score[1] else "BLUE WINS!")
	summary_title.add_theme_color_override("font_color", Color("ffd84d") if tie else (RED if score[0] > score[1] else BLUE))
	summary_sub.text = "RED %d  -  %d BLUE" % [score[0], score[1]]
	fill_stats(summary_grid)
	summary_panel.show()
	for key in humans:
		if humans[key].kb < 0:
			net.send(key, {"over": true})

func restart_match():
	ended = false
	paused = false
	restart_settings = false
	pause_panel.hide()
	pause_label.visible = false
	summary_panel.hide()
	score = [0, 0]
	time_left = match_len
	pause = 0.0
	goal_pending = false
	replaying = false
	replay_bars.hide()
	for c in cars:
		c.stats = {"goals": 0, "demos": 0, "deaths": 0, "orbs": 0, "poss": 0.0}
	rec.clear()
	banner.text = ""
	kickoff()
	for key in humans:
		if humans[key].kb < 0:
			net.send(key, {"over": false})

func start_match():
	spike_rush = mode_pick.selected == 0
	bots_enabled = bots_pick.selected == 1
	per_side = [1, 2, 3, 4][per_pick.selected]
	match_len = [60.0, 180.0, 300.0][len_pick.selected]
	for key in humans.keys():
		if key.begins_with("kb"):
			humans.erase(key)
	for i in kb_pick.selected:
		humans["kb%d" % i] = {"name": "P%d" % (i + 1), "team": team_picks[i].selected, "ctrl": -1, "kb": i, "input": {"x": 0.0, "z": 0.0, "boost": false, "jump": false, "release": false}}
	build_roster()
	menu.hide()
	restart_settings = false
	restart_match()

func styled_button(text: String, col: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(200, 60)
	b.add_theme_font_size_override("font_size", 26)
	b.add_theme_color_override("font_color", Color("10132b"))
	for st in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = col if st == "normal" else (col.lightened(0.2) if st == "hover" else col.darkened(0.2))
		sb.set_corner_radius_all(14)
		sb.content_margin_left = 28
		sb.content_margin_right = 28
		sb.content_margin_top = 12
		sb.content_margin_bottom = 12
		b.add_theme_stylebox_override(st, sb)
	return b

func build_overlays(layer: CanvasLayer):
	boost_l = VBoxContainer.new()
	boost_l.position = Vector2(32, 104)
	boost_l.add_theme_constant_override("separation", 10)
	layer.add_child(boost_l)
	boost_r = VBoxContainer.new()
	boost_r.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	boost_r.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	boost_r.offset_right = -32
	boost_r.offset_top = 104
	boost_r.add_theme_constant_override("separation", 10)
	layer.add_child(boost_r)
	pause_label = heading("PAUSED", 90, Color.WHITE)
	pause_label.visible = false
	layer.add_child(pause_label)
	pause_panel = Control.new()
	pause_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_panel.visible = false
	layer.add_child(pause_panel)
	var pause_dim := ColorRect.new()
	pause_dim.color = Color(0.015, 0.025, 0.06, 0.78)
	pause_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_panel.add_child(pause_dim)
	var pause_center := CenterContainer.new()
	pause_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_panel.add_child(pause_center)
	var pause_card := panel()
	pause_card.custom_minimum_size = Vector2(900, 0)
	pause_center.add_child(pause_card)
	var pause_content := VBoxContainer.new()
	pause_content.add_theme_constant_override("separation", 18)
	pause_card.add_child(pause_content)
	pause_content.add_child(heading("MATCH PAUSED", 42, Color("ffd84d")))
	pause_score = heading("", 30, Color.WHITE)
	pause_content.add_child(pause_score)
	pause_grid = GridContainer.new()
	pause_grid.columns = 6
	pause_grid.add_theme_constant_override("h_separation", 24)
	pause_grid.add_theme_constant_override("v_separation", 10)
	pause_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pause_content.add_child(pause_grid)
	pause_settings = VBoxContainer.new()
	pause_settings.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pause_settings.add_theme_constant_override("separation", 10)
	pause_settings.hide()
	pause_content.add_child(pause_settings)
	var pause_actions := HBoxContainer.new()
	pause_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	pause_actions.add_theme_constant_override("separation", 18)
	var resume_btn := styled_button("RESUME MATCH", Color("ffd84d"))
	resume_btn.pressed.connect(toggle_pause)
	pause_actions.add_child(resume_btn)
	var restart_btn := styled_button("RESTART MATCH", Color("8fd8ff"))
	restart_btn.pressed.connect(restart_match)
	pause_actions.add_child(restart_btn)
	settings_button = styled_button("SETTINGS", Color("c6f08f"))
	settings_button.pressed.connect(func(): show_settings(not pause_settings.visible))
	pause_actions.add_child(settings_button)
	var setup_btn := styled_button("MATCH SETUP", Color("aebbe8"))
	setup_btn.pressed.connect(open_restart_settings)
	pause_actions.add_child(setup_btn)
	pause_content.add_child(pause_actions)
	pause_content.add_child(heading("ESC  •  RESUME", 15, Color("8c93c9")))
	replay_bars = Control.new()
	replay_bars.set_anchors_preset(Control.PRESET_FULL_RECT)
	replay_bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for top in [true, false]:
		var r := ColorRect.new()
		r.color = Color.BLACK
		r.set_anchors_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
		if top:
			r.offset_bottom = 80
		else:
			r.offset_top = -80
		replay_bars.add_child(r)
	var rl := heading("● REPLAY  —  SPACE / ENTER / ESC TO SKIP", 34, Color("ff4d4d"))
	rl.position = Vector2(30, 18)
	replay_bars.add_child(rl)
	replay_bars.hide()
	layer.add_child(replay_bars)
	summary_panel = panel()
	summary_panel.set_anchors_preset(Control.PRESET_CENTER)
	summary_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	summary_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 12)
	summary_panel.add_child(sv)
	summary_title = heading("", 56, Color("ffd84d"))
	sv.add_child(summary_title)
	summary_sub = heading("", 30, Color.WHITE)
	sv.add_child(summary_sub)
	summary_grid = GridContainer.new()
	summary_grid.columns = 6
	summary_grid.add_theme_constant_override("h_separation", 24)
	summary_grid.add_theme_constant_override("v_separation", 10)
	summary_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sv.add_child(summary_grid)
	var br := HBoxContainer.new()
	br.alignment = BoxContainer.ALIGNMENT_CENTER
	br.add_theme_constant_override("separation", 20)
	var again := styled_button("PLAY AGAIN", Color("ffd84d"))
	again.pressed.connect(restart_match)
	br.add_child(again)
	var back := styled_button("MENU", Color("8fd8ff"))
	back.pressed.connect(func(): menu.show())
	br.add_child(back)
	sv.add_child(br)
	summary_panel.hide()
	layer.add_child(summary_panel)

func build_boost_hud():
	for bx in [boost_l, boost_r]:
		for ch in bx.get_children():
			ch.queue_free()
	for c in cars:
		var row := HBoxContainer.new()
		var l := Label.new()
		l.custom_minimum_size.x = 150
		l.add_theme_font_size_override("font_size", 16)
		l.add_theme_color_override("font_color", RED if c.team == 0 else BLUE)
		l.add_theme_constant_override("outline_size", 6)
		l.add_theme_color_override("font_outline_color", Color("10132b"))
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(90, 12)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.show_percentage = false
		bar.max_value = 100.0
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0, 0, 0, 0.5)
		bg.set_corner_radius_all(4)
		var fg := StyleBoxFlat.new()
		fg.bg_color = Color("ffb340")
		fg.set_corner_radius_all(4)
		bar.add_theme_stylebox_override("background", bg)
		bar.add_theme_stylebox_override("fill", fg)
		row.add_child(l)
		row.add_child(bar)
		(boost_l if c.team == 0 else boost_r).add_child(row)
		c["row_label"] = l
		c["row_bar"] = bar

# ---------- main loops ----------
func _physics_process(dt):
	if menu.visible or paused:
		return
	for key in humans:
		var h: Dictionary = humans[key]
		if h.kb >= 0:
			var k: Array = KB[h.kb]
			h.input = {"x": key_axis(k[3]) - key_axis(k[2]), "z": key_axis(k[1]) - key_axis(k[0]), "boost": key_axis(k[5]) > 0, "jump": key_axis(k[4]) > 0, "release": key_axis(k[6]) > 0}
	if replaying:
		play_replay()
		return
	var left := int(ceil(maxf(time_left, 0)))
	score_label.text = "RED %d    %d:%02d    %d BLUE" % [score[0], left / 60, left % 60, score[1]]
	if time_left <= 0:
		if not ended:
			end_match()
		return
	if pause > 0:
		pause -= dt
		if pause <= 0:
			banner.text = ""
			if goal_pending:
				goal_pending = false
				start_replay()
			else:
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
	record_frame()

func update_ball_marker():
	if ball_marker == null:
		ball_marker = Node3D.new()
		add_child(ball_marker)
		for size in [[1.0, 0.14, 2.4], [0.25, 0.12, 1.6]]:
			var t := TorusMesh.new()
			t.inner_radius = size[0] - size[1]
			t.outer_radius = size[0]
			var glow := mat(Color("ffd23f"), size[2])
			glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			var ring := part(ball_marker, t, Vector3.ZERO, glow)
			ring.scale.y = 0.1
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var height := ball.position.y - BALL_R
	ball_marker.visible = height > 1.0 and carrier == null
	ball_marker.position = Vector3(ball.position.x, 0.08, ball.position.z)
	# wide while the ball is high, closing in to its own size as it comes down
	ball_marker.scale = Vector3.ONE * BALL_R * (1.0 + clampf(height / 14.0, 0.0, 1.0))

func _process(dt):
	clock += dt
	update_ball_marker()
	if board:
		board.text = "RED %d - %d BLUE" % [score[0], score[1]]
	info.visible = menu.visible
	meter_t -= dt
	ball_trail.emitting = carrier == null and ball_vel.length() > 10.0
	for c in cars:
		var speed: float = c.vel.length()
		var live: bool = not c.dead and not menu.visible and not paused and not replaying
		c.engine.pitch_scale = 0.7 + speed / SPEED * 0.9 + (0.4 if c.boosting else 0.0)
		c.engine.volume_db = (-10.0 + minf(speed, 18.0) * 0.2) if live else -80.0
		if c.boosting and live:
			if not c.bsnd.playing:
				c.bsnd.play()
		elif c.bsnd.playing:
			c.bsnd.stop()
		var near: bool = c.node.position.distance_to(ball.position) < 6.0
		c.spike_s = lerpf(c.spike_s, 1.0 if (spike_rush and (near or has_ball(c))) else 0.12, 1.0 - exp(-14.0 * dt))
		for p in c.spike_nodes:
			p.scale = Vector3.ONE * c.spike_s
		c.bar.visible = false
		c.bbar.visible = false
		c.smoke.emitting = live and speed > 6.0 and c.node.position.y < 0.3
		c.tag.visible = not c.dead
		c.tag.position = c.node.position + Vector3(0, 4.6, 0)
		if c.has("row_bar"):
			c.row_bar.value = c.boost
			c.row_label.text = ("▶ " if c.driver != "" else "") + c.tag.text
			c.row_label.modulate = Color(1, 1, 1, 0.45) if c.dead else Color.WHITE
		if meter_t <= 0.0 and c.id != "":
			net.send(c.id, {"meter": int(c.boost), "held": has_ball(c), "over": ended})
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

func screenshot():
	set_physics_process(false)
	if "--lineup-cars" in OS.get_cmdline_user_args():
		await lineup_cars()
		return
	if "--lineup-goals" in OS.get_cmdline_user_args():
		await lineup_goals()
		return
	menu.visible = "--menu" in OS.get_cmdline_user_args()
	if "--lowcam" in OS.get_cmdline_user_args():
		cam_h = 0.35
	if "--day" in OS.get_cmdline_user_args():
		set_sky(2)
	if "--sunset" in OS.get_cmdline_user_args():
		set_sky(1)
	on_join("x", "Ann", 0)
	on_join("y", "Raj", 1)
	kickoff()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--camh="):
			cam_h = float(a.substr(7))
	var rp := {"x": -9.0, "z": 4.0}
	cars[0].node.position = Vector3(-9, 0, 4)
	cars[0].node.rotation.y = 0.35
	cars[1].node.position = Vector3(-26, 0, -14)
	cars[2].node.position = Vector3(-36, 0, 16)
	cars[3].node.position = Vector3(18, 0, -6)
	cars[4].node.position = Vector3(6, 0, 14)
	cars[5].node.position = Vector3(36, 0, -14)
	carrier = cars[0]
	cars[0].carry_off = Vector3(0.4, 1.0, 2.0)
	ball.position = cars[0].node.position + cars[0].node.basis * cars[0].carry_off
	cars[0].spike_s = 1.0
	cars[0].boost = 80.0
	cars[3].boost = 20.0
	if "--summary" in OS.get_cmdline_user_args():
		cars[0].stats.goals = 2
		cars[3].stats.goals = 1
		cars[3].stats.demos = 2
		score = [2, 1]
		end_match()
	if "--replay" in OS.get_cmdline_user_args():
		replay_bars.show()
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

# ---------- look options: car models and goal designs (used for the preview boards) ----------
func model_aabb(node: Node, root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for m in node.find_children("*", "MeshInstance3D", true, false):
		var t := Transform3D()
		var n: Node = m
		while n != root and n != null:
			t = n.transform * t
			n = n.get_parent()
		var b: AABB = t * m.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box

func load_model(path: String, length := 3.6) -> Node3D:
	var root := Node3D.new()
	var m: Node3D = load(path).instantiate()
	for extra in m.find_children("Fabric*", "MeshInstance3D", true, false):
		extra.queue_free()
		extra.get_parent().remove_child(extra)
	root.add_child(m)
	var box := model_aabb(m, root)
	if box.size.z > box.size.x:
		m.rotation_degrees.y = 90
	var l := maxf(box.size.x, box.size.z)
	m.scale = Vector3.ONE * (length / l)
	box = model_aabb(m, root)
	var c := box.get_center()
	m.position = Vector3(-c.x, -box.position.y, -c.z)
	return root

func paint_model(root: Node, col: Color, mode: int):
	for m in root.find_children("*", "MeshInstance3D", true, false):
		for i in m.mesh.get_surface_count():
			var mt = m.mesh.surface_get_material(i)
			if mt and mt.resource_name.begins_with("Paint"):
				var d: StandardMaterial3D = mt.duplicate()
				var main: bool = mt.resource_name.begins_with("Paint 1")
				d.albedo_color = col if main else (Color("f2f4ff") if mode == 2 else col.darkened(0.6))
				if mode == 1:
					d.metallic = 0.0
					d.roughness = 0.75
				m.set_surface_override_material(i, d)

func net_mat(col: Color) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform vec3 col;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 g = vec2(wp.y, wp.x + wp.z) * 1.4;
	vec2 f = abs(fract(g) - 0.5);
	float line = step(0.43, max(f.x, f.y));
	ALBEDO = col;
	ALPHA = line * 0.6 + 0.03;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("col", Vector3(col.r, col.g, col.b))
	return m

# The mouth of the goal is the plane x = 0 facing -x; the net runs back towards +x.
func build_goal(parent: Node3D, style: int, col: Color):
	var white := mat(Color("f2f4ff"), 0.0, 0.3)
	var steel := mat(Color("2b3042"), 0.0, 0.35)
	var band := mat(col, 0.0, 0.4)
	if style == 0:
		# Classic: slim round white posts, tidy net box
		for z in [-GW, GW]:
			part(parent, cyl(0.25, 0.25, GH), Vector3(0, GH / 2, z), white)
		part(parent, cyl(0.25, 0.25, GW * 2), Vector3(0, GH, 0), white, Vector3(90, 0, 0))
	elif style == 1:
		# Modern: chunky square posts with a team colour band, sloping net
		for z in [-GW, GW]:
			box(parent, Vector3(0.9, GH, 0.9), Vector3(0, GH / 2, z), white)
			box(parent, Vector3(0.95, 1.4, 0.95), Vector3(0, 1.0, z), band)
		box(parent, Vector3(0.9, 0.9, GW * 2 + 0.9), Vector3(0, GH, 0), white)
		box(parent, Vector3(0.95, 0.35, GW * 2), Vector3(0, GH, 0), band)
		for z in [-GW, GW]:
			box(parent, Vector3(GD, 0.25, 0.25), Vector3(GD / 2.0, GH, z), white)
			box(parent, Vector3(0.25, GH, 0.25), Vector3(GD, GH / 2, z), white)
		box(parent, Vector3(0.25, 0.25, GW * 2), Vector3(GD, GH, 0), white)
		box(parent, Vector3(GD, 0.1, GW * 2), Vector3(GD / 2.0, 0.05, 0), mat(Color(col, 0.45), 0.4))
	else:
		# Arena: dark steel frame, deep net and a coloured back panel
		for z in [-GW, GW]:
			box(parent, Vector3(1.1, GH + 0.6, 1.1), Vector3(0, GH / 2, z), steel)
			box(parent, Vector3(5.5, 0.7, 0.8), Vector3(2.75, GH + 0.3, z), steel)
		box(parent, Vector3(1.1, 1.0, GW * 2 + 1.1), Vector3(0, GH + 0.3, 0), steel)
		box(parent, Vector3(0.3, GH, GW * 2), Vector3(5.5, GH / 2, 0), mat(Color(col, 0.35), 0.0, 0.5))
		box(parent, Vector3(5.5, 0.12, GW * 2), Vector3(2.75, 0.06, 0), mat(Color(col, 0.55), 0.0, 0.7))

func hide_hud():
	menu.hide()
	cam_attr.dof_blur_far_enabled = false
	for n in [boost_l, boost_r, score_label, info, banner, toast_label]:
		n.hide()
	for c in cars:
		c.node.visible = false
		c.tag.visible = false
	ball.visible = false

func lineup_cars():
	hide_hud()
	free_cam = true
	set_sky(2)
	var items := [
		["ToyCar (CC0)", "res://assets/options/toycar.glb", 0, Color("ff4d61"), 3.6],
		["Milk truck (low poly, CC BY)", "res://assets/options/milktruck.glb", 0, Color("2fb4ff"), 3.6],
		["Concept car: glossy (current)", "res://assets/car.glb", 0, RED, 3.6],
		["Concept car: matte", "res://assets/car.glb", 1, Color("2fb4ff"), 3.6],
		["Concept car: two-tone", "res://assets/car.glb", 2, Color("ffb340"), 3.6],
		["Concept car: dark", "res://assets/car.glb", 0, Color("2a2f3a"), 3.6]]
	for i in items.size():
		var it: Array = items[i]
		var node := load_model(it[1], it[4])
		var col: Color = it[3]
		if it[1] == "res://assets/car.glb":
			node.get_child(0).scale *= 1.0
			paint_model(node, col, it[2])
		node.position = Vector3(-7.5 + (i % 3) * 7.5, 0, -3.5 + (i / 3) * 6.0)
		node.rotation_degrees.y = -35
		add_child(node)
		var l := label(self, it[0], Vector3(node.position.x, 2.6, node.position.z), 40, Color.WHITE)
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	cam.fov = 40
	cam.position = Vector3(0, 7.5, 15.5)
	cam.look_at(Vector3(0, 0.6, 0.5))
	for i in 25:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("/tmp/shot.png")
	get_tree().quit()

func lineup_goals():
	hide_hud()
	free_cam = true
	set_sky(2)
	var names := ["Classic", "Modern", "Arena"]
	for i in 3:
		var g := Node3D.new()
		g.position = Vector3(-30 + i * 30, 0, 0)
		g.rotation_degrees.y = 90
		add_child(g)
		build_goal(g, i, RED if i != 1 else BLUE)
		var l := label(self, "%s goal" % names[i], Vector3(-30 + i * 30, GH + 3.0, 2), 120, Color.WHITE)
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	var car := load_model("res://assets/car.glb", 5.0)
	paint_model(car, RED, 0)
	car.position = Vector3(-14, 0, 14)
	car.rotation_degrees.y = -20
	add_child(car)
	cam.fov = 45
	cam.position = Vector3(0, 15, 62)
	cam.look_at(Vector3(0, 3.0, 0))
	for i in 25:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("/tmp/shot.png")
	get_tree().quit()

# ---------- art directions ("looks") ----------
func lin(c: Color) -> Vector3:
	var l := c.srgb_to_linear()
	return Vector3(l.r, l.g, l.b)

func grass_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
uniform sampler2D blades : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 col;
uniform float detail = 0.75;
uniform float goal_x = 80.0;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	float near_l = texture(blades, wp.xz * 0.16).r;
	float far_l = texture(blades, wp.zx * 0.037).r;
	float shade = mix(1.0, 0.25 + near_l * 1.1 + far_l * 0.7, detail);
	float patchy = noise(wp.xz * 0.11) * 0.6 + noise(wp.xz * 0.5) * 0.4;
	vec3 c = col * shade * (0.82 + patchy * 0.36);
	c = mix(c, c * vec3(1.25, 1.08, 0.7), smoothstep(0.55, 0.9, noise(wp.xz * 0.045 + 7.0)) * 0.45);
	float mouth = 1.0 - smoothstep(4.0, 16.0, length(vec2(abs(wp.x) - goal_x, wp.z * 0.8)));
	c = mix(c, vec3(0.09, 0.07, 0.035), mouth * smoothstep(0.35, 0.75, noise(wp.xz * 0.7)) * 0.65);
	ALBEDO = c;
	ROUGHNESS = 0.82;
	SPECULAR = 0.25;
	NORMAL_MAP = texture(bumps, wp.xz * 0.16).rgb;
	NORMAL_MAP_DEPTH = 0.6;
	TANGENT = normalize((VIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	BINORMAL = normalize((VIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("blades", load("res://assets/turf_blades.jpg"))
	m.set_shader_parameter("bumps", load("res://assets/turf_normal.png"))
	m.set_shader_parameter("goal_x", HX)
	m.set_shader_parameter("col", Vector3(0.4, 0.8, 0.2))
	return m

func sky_look_mat(top: Color, horizon: Color, ground: Color, cloud: Color, clouds: float, sun: Color) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type sky;
uniform vec3 top;
uniform vec3 horizon;
uniform vec3 ground;
uniform vec3 cloud_col;
uniform vec3 sun_col;
uniform float clouds;
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) { v += a * vnoise(p); p *= 2.0; a *= 0.5; }
	return v;
}
void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	vec3 col = mix(horizon, top, pow(clamp(h, 0.0, 1.0), 0.45));
	if (h < 0.0) { col = mix(horizon, ground, clamp(-h * 4.0, 0.0, 1.0)); }
	vec2 uv = d.xz / (abs(h) + 0.35) * 1.6;
	float c = fbm(uv + vec2(TIME * 0.01, 0.0));
	float cm = smoothstep(0.48, 0.78, c) * smoothstep(0.02, 0.3, h) * clouds;
	col = mix(col, cloud_col, cm);
	float s = max(dot(d, normalize(LIGHT0_DIRECTION)), 0.0);
	col += sun_col * (pow(s, 500.0) * 1.5 + pow(s, 10.0) * 0.12);
	COLOR = col;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	for kv in [["top", top], ["horizon", horizon], ["ground", ground], ["cloud_col", cloud], ["sun_col", sun]]:
		var c: Color = kv[1]
		m.set_shader_parameter(kv[0], lin(c))
	m.set_shader_parameter("clouds", clouds)
	return m

func outline_mat(col: Color, w: float) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_front, unshaded;
uniform float w = 0.04;
uniform vec3 col;
void vertex() { VERTEX += NORMAL * w; }
void fragment() { ALBEDO = col; }
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("w", w)
	m.set_shader_parameter("col", lin(col))
	return m

func look_defs() -> Array:
	return [
		{"name": "Night arena", "top": Color("0b1a33"), "horizon": Color("22405f"), "ground": Color("0a0f18"), "cloud": Color("22405f"), "clouds": 0.0, "sun_col": Color("cfe0ff"),
		 "tone": Environment.TONE_MAPPER_AGX, "sat": 1.05, "contrast": 1.12, "ambient": 0.3, "ambient_col": Color("6f86ad"), "glow": 0.45, "fog": 0.0, "backdrop": Color("070d18"),
		 "sun": Color("eaf2ff"), "sun_e": 1.9, "sun_rot": Vector3(-58, 28, 0), "rim": Color("5a8bff"), "rim_e": 0.6,
		 "grass_a": Color("4a6630"), "grass_b": Color("3f582a"), "detail": 0.6, "board": Color("2f7bff"),
		 "crowd": [Color("e0b48a"), Color("7fa6e8"), Color("e8ecf5")], "day": 0.12, "toon": false, "outline": false},
		{"name": "Storybook", "top": Color("1fa0ff"), "horizon": Color("d9f3ff"), "ground": Color("8fd0a0"), "cloud": Color("ffffff"), "clouds": 1.0, "sun_col": Color("fff4dc"),
		 "tone": Environment.TONE_MAPPER_FILMIC, "sat": 1.5, "contrast": 1.0, "ambient": 0.7, "glow": 0.25, "fog": 0.003,
		 "sun": Color("fff4dc"), "sun_e": 1.1, "sun_rot": Vector3(-52, 30, 0), "rim": Color("ffd9a0"), "rim_e": 0.9,
		 "grass_a": Color("86dc48"), "grass_b": Color("52bd34"), "detail": 0.15, "board": Color("2ad2c9"),
		 "crowd": [Color("ffd23f"), Color("ff6b6b"), Color("6bd6ff")], "day": 0.9, "toon": true, "outline": true},
		{"name": "Sunset arcade", "top": Color("3a2a8a"), "horizon": Color("ff9a3c"), "ground": Color("3a2030"), "cloud": Color("ff8fb0"), "clouds": 0.8, "sun_col": Color("ffb060"),
		 "tone": Environment.TONE_MAPPER_ACES, "sat": 1.4, "contrast": 1.2, "ambient": 0.5, "glow": 0.4, "fog": 0.002,
		 "sun": Color("ff9a4a"), "sun_e": 1.5, "sun_rot": Vector3(-22, 55, 0), "rim": Color("ff3fa0"), "rim_e": 1.0,
		 "grass_a": Color("74c533"), "grass_b": Color("479a26"), "detail": 0.4, "board": Color("ff5a1f"),
		 "crowd": [Color("ff8a3c"), Color("ff3f8a"), Color("5a7cff")], "day": 0.5, "toon": false, "outline": false},
		{"name": "Arcade Strikers", "top": Color("1456e8"), "horizon": Color("ffc890"), "ground": Color("3d6e55"), "cloud": Color("fff1e0"), "clouds": 0.9, "sun_col": Color("ffc070"),
		 "tone": Environment.TONE_MAPPER_ACES, "sat": 1.3, "contrast": 1.15, "ambient": 0.6, "ambient_col": Color("6f9dff"), "glow": 0.08, "fog": 0.0008,
		 "sun": Color("ffe2b0"), "sun_e": 1.5, "sun_rot": Vector3(-34, 40, 0), "rim": Color("3de0c8"), "rim_e": 1.1,
		 "grass_a": Color("57d43b"), "grass_b": Color("2fa621"), "detail": 0.3, "board": Color("ff3fa4"), "board2": Color("2fd8c4"),
		 "crowd": [Color("ffb83f"), Color("ff4d6d"), Color("3fa9ff")], "day": 0.85, "toon": true, "outline": true, "open_sky": true, "dof": 0.04}]

func restyle_cars(toon: bool, outline: ShaderMaterial):
	var nodes := []
	for c in cars:
		nodes.append(c.node)
	nodes.append(ball)
	for root in nodes:
		for m in root.find_children("*", "MeshInstance3D", true, false):
			m.material_overlay = outline
			for i in m.mesh.get_surface_count():
				var o = m.get_surface_override_material(i)
				if o is StandardMaterial3D:
					o.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON if toon else BaseMaterial3D.DIFFUSE_BURLEY
					o.specular_mode = BaseMaterial3D.SPECULAR_TOON if toon else BaseMaterial3D.SPECULAR_SCHLICK_GGX
					o.rim_enabled = true
					o.rim = 0.5
					o.rim_tint = 0.6

func apply_look(i: int):
	var L: Dictionary = look_defs()[i]
	env.sky = Sky.new()
	env.sky.sky_material = sky_look_mat(L.top, L.horizon, L.ground, L.cloud, L.clouds, L.sun_col)
	env.background_mode = Environment.BG_COLOR if L.has("backdrop") else Environment.BG_SKY
	env.background_color = L.get("backdrop", Color.BLACK)
	if L.has("ambient_col"):
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = L.ambient_col
	else:
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = L.ambient
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = L.tone
	env.tonemap_exposure = 0.85
	env.adjustment_enabled = true
	env.adjustment_saturation = L.sat
	env.adjustment_contrast = L.contrast
	env.glow_intensity = L.glow
	env.fog_density = L.fog
	sun.light_color = L.sun
	sun.light_energy = L.sun_e
	sun.rotation_degrees = L.sun_rot
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	rim.light_color = L.rim
	rim.light_energy = L.rim_e
	for k in grass_mats.size():
		var c: Color = L.grass_a if k % 2 == 1 else L.grass_b
		grass_mats[k].set_shader_parameter("col", lin(c))
		grass_mats[k].set_shader_parameter("detail", L.detail)
	for k in boards.size():
		var bc: Color = L.board2 if (L.has("board2") and k % 2 == 1) else L.board
		boards[k].albedo_color = bc
		boards[k].emission = bc
		boards[k].emission_energy_multiplier = 0.9
	for rn in roof_nodes:
		rn.visible = not L.get("open_sky", false)
	cam_attr.dof_blur_amount = L.get("dof", 0.07)
	var cc: Array = L.crowd
	crowd_material.set_shader_parameter("c1", lin(cc[0]))
	crowd_material.set_shader_parameter("c2", lin(cc[1]))
	crowd_material.set_shader_parameter("c3", lin(cc[2]))
	crowd_material.set_shader_parameter("day", L.day)
	skyline_mat.set_shader_parameter("day", 1.0)
	ground_mat.albedo_color = Color("10151f")
	for b in beams:
		b.visible = false
	for sp in banks:
		sp.light_energy = 0.0
	for pm2 in panel_mats:
		pm2.emission_energy_multiplier = 0.5
	restyle_cars(L.toon, outline_mat(Color("1a1030"), 0.05) if L.outline else null)
	var go: ShaderMaterial = outline_mat(Color("1a1030"), 0.1) if L.outline else null
	for g in goal_nodes:
		for m in g.find_children("*", "MeshInstance3D", true, false):
			m.material_overlay = go if m.material_override is StandardMaterial3D else null

func spark(pos: Vector3, power: float):
	var p := CPUParticles3D.new()
	var dot := SphereMesh.new()
	dot.radius = 0.14
	dot.height = 0.28
	dot.material = mat(Color("fff2a8"), 4.0)
	p.mesh = dot
	p.position = pos
	p.amount = 18
	p.one_shot = true
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 180
	p.initial_velocity_min = 4.0
	p.initial_velocity_max = 8.0 + power * 0.3
	p.gravity = Vector3(0, -12, 0)
	p.lifetime = 0.5
	add_child(p)
	p.emitting = true
	get_tree().create_timer(1.2).timeout.connect(p.queue_free)
