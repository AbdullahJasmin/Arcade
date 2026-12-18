extends Node3D
# Spike Ball. Phones join over Wi-Fi (net.gd); keyboard players are optional.

const HX := 32.0   # half length of pitch
const HZ := 20.0   # half width
const GW := 6.0    # half width of goal mouth
const GH := 4.5
const SPEED := 14.0
const BOOST := 32.0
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
var menu: PanelContainer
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
	net.controls.connect(on_controls)
	address = my_ip()
	if net.start():
		info.text = "Phones: open http://%s:8080" % address
	else:
		info.text = "Could not open ports 8080/8081 (is another copy running?)"
	kickoff()
	if "--shot" in OS.get_cmdline_user_args():
		screenshot()

func my_ip() -> String:
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and (a.begins_with("192.168.") or a.begins_with("10.") or a.begins_with("172.")):
			return a
	return "localhost"

# ---------- arena ----------
func line(a: Vector2, b: Vector2):
	var c := (a + b) / 2.0
	var d := (b - a).abs() + Vector2(0.2, 0.2)
	box(self, Vector3(d.x, 0.04, d.y), Vector3(c.x, 0.02, c.y), mat(Color("eefff4"), 0.2))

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
	for i in 16:
		var w := 2.0 * HX / 16.0
		var g := StandardMaterial3D.new()
		g.albedo_color = Color("a9d99a") if i % 2 else Color("86c277")
		g.albedo_texture = load("res://assets/grass.jpg")
		g.roughness = 0.95
		g.uv1_triplanar = true
		g.uv1_world_triplanar = true
		g.uv1_scale = Vector3.ONE * 0.18
		box(self, Vector3(w, 0.4, HZ * 2), Vector3(-HX + w / 2 + i * w, -0.2, 0), g)
	box(self, Vector3(600, 0.2, 600), Vector3(0, -0.5, 0), mat(Color("15182e"), 0, 0.9))
	line(Vector2(-HX, -HZ), Vector2(HX, -HZ))
	line(Vector2(-HX, HZ), Vector2(HX, HZ))
	line(Vector2(0, -HZ), Vector2(0, HZ))
	for s in [-1.0, 1.0]:
		line(Vector2(s * HX, -HZ), Vector2(s * HX, HZ))
		line(Vector2(s * (HX - 9), -12), Vector2(s * (HX - 9), 12))
		line(Vector2(s * (HX - 9), -12), Vector2(s * HX, -12))
		line(Vector2(s * (HX - 9), 12), Vector2(s * HX, 12))
		line(Vector2(s * (HX - 3.5), -7), Vector2(s * (HX - 3.5), 7))
	var ring := TorusMesh.new()
	ring.inner_radius = 4.9
	ring.outer_radius = 5.1
	part(self, ring, Vector3(0, 0.02, 0), mat(Color("eefff4"), 0.2)).scale.y = 0.1
	# Glass walls and LED advertising boards all round
	var glass := mat(Color(0.5, 0.7, 1, 0.15))
	for z in [-HZ - 0.1, HZ + 0.1]:
		box(self, Vector3(HX * 2, 1.4, 0.2), Vector3(0, 0.7, z), glass)
	for s in [-1.0, 1.0]:
		for z in [-(HZ + GW) / 2, (HZ + GW) / 2]:
			box(self, Vector3(0.2, 1.4, HZ - GW), Vector3(s * (HX + 0.1), 0.7, z), glass)
	var names := ["ARCADE", "SPIKE BALL", "TURBO", "GOOOAL"]
	for i in 16:
		var x := -HX + 2.0 + i * 4.0
		for z in [-HZ - 0.9, HZ + 0.9]:
			var bm := mat(Color("2a3070"), 1.2)
			box(self, Vector3(3.8, 0.8, 0.15), Vector3(x, 0.4, z), bm)
			boards.append(bm)
		label(self, names[i % 4], Vector3(x, 0.4, -HZ - 0.8), 56, Color("ffffff"))
	for s in [-1.0, 1.0]:
		var col: Color = RED if s < 0 else BLUE
		var neon := mat(col, 2.5)
		for z in [-GW, GW]:
			box(self, Vector3(0.3, GH, 0.3), Vector3(s * HX, GH / 2, z), neon)
		box(self, Vector3(0.3, 0.3, GW * 2), Vector3(s * HX, GH, 0), neon)
		box(self, Vector3(3.0, GH, GW * 2), Vector3(s * (HX + 1.6), GH / 2, 0), mat(Color(col, 0.2)))
		for z in [-HZ + 5, HZ - 5]:
			var bm := mat(Color("2a3070"), 1.2)
			box(self, Vector3(0.15, 0.8, 8.0), Vector3(s * (HX + 0.9), 0.4, z), bm)
			boards.append(bm)

func set_sky(i: int):
	var night := i == 0
	var sky := PanoramaSkyMaterial.new()
	sky.panorama = load("res://assets/night.hdr" if night else "res://assets/sunset.hdr")
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.2 if night else 0.9
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.ssao_enabled = true
	env.glow_intensity = 0.6 if night else 0.3
	sun.light_color = Color("b9c8ff") if night else Color("ffc08a")
	sun.light_energy = 2.0 if night else 1.8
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

func make_menu():
	var layer := CanvasLayer.new()
	add_child(layer)
	menu = PanelContainer.new()
	menu.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	menu.grow_horizontal = Control.GROW_DIRECTION_BOTH
	menu.grow_vertical = Control.GROW_DIRECTION_BOTH
	layer.add_child(menu)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 14)
	menu.add_child(list)
	var head := Label.new()
	head.text = "Phones join at the address in the top left corner"
	list.add_child(head)
	mode_pick = option(list, "Game mode", ["Spike Rush", "Classic soccer"])
	sky_pick = option(list, "Lighting", ["Night", "Sunset"])
	sky_pick.item_selected.connect(set_sky)
	kb_pick = option(list, "Keyboard players", ["0", "1 (WASD)", "2 (WASD + arrows)"], 2)
	team_picks = [option(list, "Keyboard P1 team", ["Red", "Blue"], 0), option(list, "Keyboard P2 team", ["Red", "Blue"], 1)]
	var zrow := HBoxContainer.new()
	var zl := Label.new()
	zl.text = "Camera zoom"
	zl.custom_minimum_size.x = 220
	zrow.add_child(zl)
	var slider := HSlider.new()
	slider.min_value = 0.5
	slider.max_value = 2.0
	slider.step = 0.05
	slider.value = zoom
	slider.custom_minimum_size.x = 220
	slider.value_changed.connect(func(v): zoom = v)
	zrow.add_child(slider)
	list.add_child(zrow)
	var start := Button.new()
	start.text = "Start match"
	start.pressed.connect(start_match)
	list.add_child(start)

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
	info = Label.new()
	info.position = Vector2(16, 12)
	info.add_theme_font_size_override("font_size", 20)
	layer.add_child(info)
	var hint := Label.new()
	hint.text = "Esc menu   Z camera   +/- or wheel zoom"
	hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hint.position = Vector2(16, 690)
	layer.add_child(hint)

func start_match():
	spike_rush = mode_pick.selected == 0
	for c in cars.filter(func(o): return o.id == ""):
		remove_car(c)
	for i in kb_pick.selected:
		add_car("", "P%d" % (i + 1), team_picks[i].selected, i)
	score = [0, 0]
	time_left = 180.0
	pause = 0.0
	banner.text = ""
	menu.hide()
	kickoff()

# ---------- cars ----------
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
	var tag := label(self, player_name, Vector3.ZERO, 56, Color.WHITE)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	var c := {"uid": next_uid, "id": id, "name": player_name, "kb": kb, "team": team, "node": n, "spikes": spikes, "flame": flame, "smoke": smoke, "bar": bar, "tag": tag,
		"vel": Vector3.ZERO, "vy": 0.0, "cool": 0.0, "no_catch": 0.0, "hit": 0.0, "stun": 0.0, "hp": 100.0, "dead": false, "respawn": 0.0,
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
	for k in ["node", "bar", "tag"]:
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
	c.dead = false
	c.stun = 0.0
	c.node.visible = true

func kickoff():
	carrier = null
	ball.position = Vector3(0, 0.6, 0)
	ball_vel = Vector3.ZERO
	for c in cars:
		spawn(c)

func on_join(id: String, player_name: String, team: int):
	var c = find_car(id)
	if c == null:
		add_car(id, player_name, clampi(team, 0, 1))
	net.send(id, {"buzz": 40})

func on_left(id: String):
	var c = find_car(id)
	if c != null:
		c.input = {"x": 0.0, "z": 0.0, "boost": false, "jump": false, "release": false}

func on_controls(id: String, d: Dictionary):
	var c = find_car(id)
	if c != null:
		c.input = {"x": float(d.get("x", 0.0)), "z": float(d.get("y", 0.0)), "boost": bool(d.get("boost", false)), "jump": bool(d.get("jump", false)), "release": bool(d.get("release", false))}

func buzz(c: Dictionary, ms: int):
	if c.id != "":
		net.send(c.id, {"buzz": ms})

# ---------- game ----------
func make_ball():
	ball = Node3D.new()
	add_child(ball)
	var s := SphereMesh.new()
	s.radius = 0.6
	s.height = 1.2
	var m := mat(Color("ffcf3a"), 0.9, 0.15)
	m.metallic = 0.3
	part(ball, s, Vector3.ZERO, m)
	var glow := OmniLight3D.new()
	glow.light_color = Color("ffcf3a")
	glow.omni_range = 7
	glow.light_energy = 1.5
	ball.add_child(glow)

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

func hurt(c: Dictionary, amount: float):
	if amount <= 0.0 or c.dead:
		return
	c.hp -= amount
	buzz(c, 150)
	if c.hp <= 0.0:
		c.dead = true
		c.respawn = 3.0
		c.node.visible = false
		fire(c.node.position + Vector3(0, 1, 0), Color("ff9f1c"))
		if has_ball(c):
			carrier = null
			ball_vel = Vector3(0, 6, 0)

# A crash with the carrier knocks the ball loose; it then flies by physics
func drop_ball(c: Dictionary, other: Dictionary):
	var away: Vector3 = (c.node.position - other.node.position).normalized()
	ball_vel = c.vel + other.vel * 0.6 + away * 5.0 + Vector3(0, 4.0, 0)
	c.no_catch = 0.8
	other.no_catch = 0.3
	carrier = null

func collide():
	for i in cars.size():
		for j in range(i + 1, cars.size()):
			var a: Dictionary = cars[i]
			var b: Dictionary = cars[j]
			var gap: Vector3 = b.node.position - a.node.position
			gap.y = 0.0
			if a.dead or b.dead or gap.length() >= 3.0 or gap.length() < 0.01:
				continue
			var n := gap.normalized()
			var push := n * (3.0 - gap.length()) / 2.0
			a.node.position -= push
			b.node.position += push
			var closing: float = (b.vel - a.vel).dot(n)
			if closing > -1.0:
				continue
			var j2 := -1.5 * closing / 2.0
			a.vel -= n * j2
			b.vel += n * j2
			a.stun = 0.35
			b.stun = 0.35
			if a.team != b.team and a.hit <= 0.0 and b.hit <= 0.0:
				hurt(a, maxf(-closing - 5.0, 0.0) * 3.0)
				hurt(b, maxf(-closing - 5.0, 0.0) * 3.0)
				a.hit = 0.5
				b.hit = 0.5
			if -closing > 4.0:
				if has_ball(a):
					drop_ball(a, b)
				elif has_ball(b):
					drop_ball(b, a)

func _physics_process(dt):
	if Input.is_key_pressed(KEY_ESCAPE):
		menu.show()
	if menu.visible:
		return
	for c in cars:
		if c.kb >= 0:
			var k: Array = KB[c.kb]
			c.input = {"x": key(k[3]) - key(k[2]), "z": key(k[1]) - key(k[0]), "boost": key(k[5]) > 0, "jump": key(k[4]) > 0, "release": key(k[6]) > 0}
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
	for c in cars:
		if c.dead:
			c.respawn -= dt
			if c.respawn <= 0.0:
				spawn(c)
		else:
			drive(c, dt)
	collide()
	move_ball(dt)

func drive(c: Dictionary, dt: float):
	var n: Node3D = c.node
	var inp: Dictionary = c.input
	var dir := Vector3(inp.x, 0, inp.z).limit_length(1)
	c.cool -= dt
	c.hit -= dt
	c.no_catch -= dt
	c.stun -= dt
	c.vel = c.vel.lerp(dir * SPEED, 1.0 - exp(-(6.0 if c.stun <= 0.0 else 1.0) * dt))
	if inp.boost and c.cool <= 0 and c.stun <= 0:
		c.vel = n.basis.x * BOOST
		c.cool = 1.2
	if dir.length() > 0.2 and c.stun <= 0.0:
		n.rotation.y = lerp_angle(n.rotation.y, atan2(-dir.z, dir.x), 1.0 - exp(-10.0 * dt))
	if inp.jump and n.position.y <= 0:
		c.vy = 9.0
	c.vy -= 24.0 * dt
	n.position += (c.vel + Vector3(0, c.vy, 0)) * dt
	n.position = n.position.clamp(Vector3(-HX + 2, 0, -HZ + 1.6), Vector3(HX - 2, 8, HZ - 1.6))
	c.flame.emitting = c.cool > 0.8

func move_ball(dt: float):
	if carrier != null:
		var c: Dictionary = carrier
		held += dt
		ball.position = c.node.position + c.node.basis.x * 2.55 + Vector3(0, 0.85, 0)
		if held > 5.0 or c.input.release:
			ball_vel = c.vel + c.node.basis.x * 16.0 + Vector3(0, 4, 0)
			c.no_catch = 0.6
			carrier = null
	else:
		ball_vel.y -= 14.0 * dt
		ball_vel.x *= 1.0 - 0.4 * dt
		ball_vel.z *= 1.0 - 0.4 * dt
		ball.position += ball_vel * dt
		ball.rotate_z(-ball_vel.x * dt)
		ball.rotate_x(ball_vel.z * dt)
		if ball.position.y < 0.6:
			ball.position.y = 0.6
			ball_vel.y = -ball_vel.y * 0.65 if ball_vel.y < -2 else 0.0
		if absf(ball.position.z) > HZ - 0.6:
			ball.position.z = signf(ball.position.z) * (HZ - 0.6)
			ball_vel.z = -ball_vel.z
		for c in cars:
			if c.dead:
				continue
			var loc: Vector3 = c.node.basis.inverse() * (ball.position - c.node.position)
			# Only a ball that meets the spikes squarely is caught
			if spike_rush and c.no_catch <= 0 and loc.x > 1.5 and loc.x < 3.0 and absf(loc.z) < 0.8 and loc.y > 0.3 and loc.y < 1.7:
				carrier = c
				held = 0.0
				buzz(c, 60)
				break
			# Anywhere else on the car the ball just bounces off
			for off in [-0.9, 0.9]:
				var centre: Vector3 = c.node.position + c.node.basis.x * off + Vector3(0, 0.8, 0)
				var away: Vector3 = ball.position - centre
				if away.length() < 1.6 and away.length() > 0.01:
					var dir := away.normalized()
					ball_vel = dir * (7.0 + c.vel.length() * 0.9) + Vector3(0, 2.5, 0)
					ball.position = centre + dir * 1.6
	if absf(ball.position.x) > HX - 0.6:
		if absf(ball.position.z) < GW and ball.position.y < GH:
			var team := 0 if ball.position.x > 0 else 1
			score[team] += 1
			banner.text = "GOAL!"
			pause = 2.0
			fire(Vector3(signf(ball.position.x) * HX, 3, 0), RED if team == 0 else BLUE)
			carrier = null
		elif carrier == null:
			ball.position.x = signf(ball.position.x) * (HX - 0.6)
			ball_vel.x = -ball_vel.x

func _process(dt):
	clock += dt
	for i in boards.size():
		boards[i].emission = Color.from_hsv(fmod(clock * 0.05 + i * 0.015, 1.0), 0.55, 1.0)
	for c in cars:
		var near: bool = c.node.position.distance_to(ball.position) < 5.0
		c.spikes.scale.x = lerpf(c.spikes.scale.x, 1.0 if (spike_rush and (near or has_ball(c))) else 0.12, 1.0 - exp(-14.0 * dt))
		c.smoke.emitting = c.hp < 50.0 and not c.dead
		c.bar.visible = not c.dead
		c.tag.visible = not c.dead
		c.bar.position = c.node.position + Vector3(0, 2.9, 0)
		c.tag.position = c.node.position + Vector3(0, 3.5, 0)
		c.bar.scale.x = maxf(c.hp, 1.0) / 100.0
		c.bar.mesh.material.albedo_color = Color("ff4d4d").lerp(Color("5dff8a"), c.hp / 100.0)
	cam_update(dt)

func cam_update(dt: float):
	var want := Vector3(0, 58, 62)
	var aim := Vector3(0, -1, 2)
	if cam_mode == 1:
		aim = Vector3(clampf(ball.position.x, -HX + 12, HX - 12), 0, clampf(ball.position.z, -HZ + 6, HZ - 6))
		want = aim + Vector3(0, 13, 21) * zoom
	var k := 1.0 - exp(-4.0 * dt)
	cam.position = cam.position.lerp(want, k)
	look = look.lerp(aim, k)
	cam.look_at(look)

func _unhandled_input(e):
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_Z: cam_mode = 1 - cam_mode
		if e.keycode == KEY_EQUAL: zoom = maxf(zoom - 0.15, 0.5)
		if e.keycode == KEY_MINUS: zoom = minf(zoom + 0.15, 2.0)
	if e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: zoom = maxf(zoom - 0.1, 0.5)
		if e.button_index == MOUSE_BUTTON_WHEEL_DOWN: zoom = minf(zoom + 0.1, 2.0)

func screenshot():
	set_physics_process(false)
	menu.visible = "--menu" in OS.get_cmdline_user_args()
	for i in 4:
		add_car("p%d" % i, ["Ann", "Raj", "Sam", "Lee"][i], i % 2)
	kickoff()
	cars[0].node.position = Vector3(-6, 0, 3)
	cars[0].node.rotation.y = 0.35
	cars[2].node.position = Vector3(-14, 0, -8)
	cars[1].node.position = Vector3(12, 0, -4)
	cars[3].node.position = Vector3(5, 2.0, 8)
	cars[3].hp = 40.0
	carrier = cars[0]
	ball.position = cars[0].node.position + cars[0].node.basis.x * 2.55 + Vector3(0, 0.85, 0)
	cars[0].flame.emitting = true
	score_label.text = "RED 0    3:00    0 BLUE"
	for i in 30:
		await get_tree().process_frame
	cam_update(10.0)
	for i in 10:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("/tmp/shot.png")
	get_tree().quit()
