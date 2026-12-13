extends Node3D
## Hit feel (visual and sound only, never rules): what one melee hit looks like. Numbers from data/hit_feel.json,
## tuned in Sandbox > Hit lab. One node per scene; the owner calls impact() when a blade lands and reads
## shake_offset() for its camera every frame.
##
## Layers (each can be switched off): hitstop, flash, reaction, recoil, knockback, sparks, blood, stain, trail,
## shake, sound. Tiers: normal, heavy, kill.

const UnitView := preload("res://scripts/battle/unit_view.gd")
const CFG_PATH := "res://data/hit_feel.json"
const LAYERS := ["hitstop", "flash", "reaction", "recoil", "physics", "knockback", "lunge", "trail", "sparks", "blood", "stain", "shake", "sound"]
const ZONES := ["head", "torso", "arm_l", "arm_r", "legs"]

var zone_override := ""              # lab: "" = where the blade really lands, "random", or a zone from ZONES
var last_zone := ""                  # where the last blow landed (lab info, test)

var cfg: Dictionary = {}
var on: Dictionary = {}              # layer -> enabled
var trauma := 0.0                    # camera shake 0..1, decays
var _shake_t := 0.0
var _trails: Array = []              # [view, until (s), samples [[inner, tip, age]]]
var _trail_mesh: ImmediateMesh
var _trail_mat: StandardMaterial3D
var _spark_mesh: Mesh
var _spark_mat: StandardMaterial3D
var _blood_mesh: Mesh
var _blood_mat: StandardMaterial3D
var _stain_tex: Texture2D
var _sounds: Dictionary = {}         # name -> AudioStreamWAV
var _players: Array[AudioStreamPlayer] = []
var _delayed: Array = []             # [time left, Callable]
var time_scale := 1.0                # time scale of the owner (lab slow motion): delayed calls, trails and particles follow it


static func load_cfg() -> Dictionary:
	var f := FileAccess.open(CFG_PATH, FileAccess.READ)
	if f == null:
		return {}
	var d: Variant = JSON.parse_string(f.get_as_text())
	return d if d is Dictionary else {}


func _ready() -> void:
	if cfg.is_empty():
		cfg = load_cfg()
	for l: String in LAYERS:
		if not on.has(l):
			on[l] = true
	var tm := MeshInstance3D.new()
	_trail_mesh = ImmediateMesh.new()
	tm.mesh = _trail_mesh
	_trail_mat = StandardMaterial3D.new()
	_trail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_trail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_trail_mat.vertex_color_use_as_albedo = true
	_trail_mat.no_depth_test = false
	tm.material_override = _trail_mat
	tm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tm.name = "Trails"
	add_child(tm)
	# sparks: thin bright streaks aligned with their flight
	var sm := BoxMesh.new()
	sm.size = Vector3(0.018, 0.16, 0.018)
	_spark_mesh = sm
	_spark_mat = StandardMaterial3D.new()
	_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spark_mat.albedo_color = Color(1.0, 0.86, 0.55)
	_spark_mat.emission_enabled = true
	_spark_mat.emission = Color(1.0, 0.7, 0.35)
	_spark_mat.emission_energy_multiplier = 3.0
	# blood: small dark drops, lit like the scene
	var bm := SphereMesh.new()
	bm.radius = 0.025
	bm.height = 0.05
	bm.radial_segments = 6
	bm.rings = 3
	_blood_mesh = bm
	_blood_mat = StandardMaterial3D.new()
	_blood_mat.albedo_color = Color("#6e0f12")
	_blood_mat.roughness = 0.25
	_stain_tex = _make_stain_texture()
	for i in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_sounds["cut"] = _synth_impact(false, false)
	_sounds["cut_heavy"] = _synth_impact(true, false)
	_sounds["clang"] = _synth_impact(false, true)
	_sounds["whoosh"] = _synth_whoosh()


## Attack chain of a unit (data `chains` by unit key): {attacks: [...], recover: {attack: animation}, heavy_at: n}.
func chain(key: String) -> Dictionary:
	return (cfg.get("chains", {}) as Dictionary).get(key, {})


func tier(name: String) -> Dictionary:
	return (cfg.get("tiers", {}) as Dictionary).get(name, {})


## Seconds from the start of an attack animation to the moment the blade lands (data `contact`), fallback 45 %.
func contact_time(view: UnitView, a_name: String) -> float:
	var c: Dictionary = cfg.get("contact", {})
	if c.has(a_name):
		return float(c[a_name])
	if view.anim != null and view.anim.has_animation(a_name):
		return view.anim.get_animation(a_name).length * 0.45
	return 0.2


## Attack starts: the attacker steps in to the contact, the trail and the whoosh are timed by it.
## windup > 0 (battle): the simulation lands the blow after `windup` s, so the animation is sped up or slowed down
## (rate = its contact / windup) for its blade to land exactly then. Returns the contact time in battle seconds.
func attack(att: UnitView, a_name: String, time_scale: float, recover: String = "", windup: float = -1.0) -> float:
	var anim_c := contact_time(att, a_name)
	var c := anim_c
	var rate := 1.0
	if windup > 0.0:
		rate = clampf(anim_c / windup, 0.4, 2.5)
		c = windup
	att.play_attack(a_name, time_scale, c, float(cfg.get("lunge", 0.2)) if on["lunge"] else 0.0, recover, rate)
	var tr: Dictionary = cfg.get("trail", {})
	if on["trail"]:
		var before := float(tr.get("before", 0.09))
		var after := float(tr.get("after", 0.05))
		_later(maxf(c - before, 0.0), func() -> void: _trails.append([att, before + after, []]))
	if on["sound"] and bool((cfg.get("sound", {}) as Dictionary).get("whoosh", true)):
		_later(maxf(c - 0.13, 0.0), func() -> void: _play("whoosh", -8.0, 0.08))
	return c


## The blade lands. kill: the target falls (the owner sets it dead after this call; the push is set here).
func impact(att: UnitView, tg: UnitView, t: Dictionary, time_scale: float, kill: bool = false, blocked: bool = false, zone_hint: String = "") -> void:
	var dir := tg.global_position - att.global_position
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	var zone := zone_override if zone_hint == "" else zone_hint
	if zone == "random":
		zone = ZONES[randi() % ZONES.size()]
	elif zone == "":
		zone = zone_of(att, tg)
	last_zone = zone
	# on the body's surface facing the attacker, at the height of the struck zone
	var side := Vector3.UP.cross(dir).normalized() * randf_range(-0.1, 0.1)
	var zh := {"head": 1.62, "torso": 1.12, "arm_l": 1.25, "arm_r": 1.25, "legs": 0.6}
	var right := dir.cross(Vector3.UP).normalized()   # the attacker's right = the target's left (they face each other)
	if zone == "arm_l":
		side += right * 0.25
	elif zone == "arm_r":
		side -= right * 0.25
	var point := tg.global_position + Vector3(0, float(zh.get(zone, 1.1)) * tg.scale.y, 0) - dir * 0.26 + side
	if on["hitstop"]:
		var hs := float(t.get("hitstop", 0.0))
		att.freeze(hs)
		tg.freeze(hs)
	if on["flash"]:
		var fa := float(cfg.get("flash_alpha", 0.85))
		tg.flash_hit(float(t.get("flash", 0.0)), Color(1, 1, 1, fa) if not blocked else Color(1.0, 0.92, 0.7, fa * 0.6))
	var down := tg.is_down()
	if kill:
		tg.set_death_push(dir, float(t.get("ragdoll_push", 6.0)), zone)
	elif down:
		# lying on the ground: only the struck part twitches (no reaction, no push)
		if on["recoil"]:
			tg.recoil(dir, float(t.get("recoil", 0.0)) * 0.6, zone)
	else:
		if on["reaction"]:
			var r := String(t.get("reaction", ""))
			if r == "zone":
				r = String((cfg.get("zone_reaction", {}) as Dictionary).get(zone, "A_Tank_UAL_Hit"))
			tg.play_reaction(r, time_scale, float(t.get("reaction_from", 0.0)), int(t.get("level", 1)))
		if on["recoil"]:
			var zm := float((cfg.get("zone_recoil", {}) as Dictionary).get(zone, 1.0))
			tg.recoil(dir, float(t.get("recoil", 0.0)) * zm * (0.5 if blocked else 1.0), zone)
		if on["physics"] and not blocked:
			var pp := float(t.get("phys_push", 0.0))
			if pp > 0.0:
				tg.phys_hit(zone, dir, pp, float(t.get("phys_hold", 0.08)), float(t.get("phys_back", 0.35)))
		if on["knockback"]:
			tg.knock(dir, float(t.get("knockback", 0.0)) * (0.6 if blocked else 1.0))
	# spray follows the swing (along the blade's path), a little back towards the attacker and up
	var swing := _swing_dir(att)
	if swing == Vector3.ZERO:
		swing = Vector3.UP.cross(dir).normalized()
	var spray := (swing * 0.85 - dir * 0.35 + Vector3(0, 0.45, 0)).normalized()
	if on["sparks"]:
		var n := int(t.get("sparks", 0)) * (2 if blocked else 1)
		if n > 0:
			_sparks(point, spray, n)
	if on["blood"] and not blocked:
		var nb := int(t.get("blood", 0))
		if nb > 0:
			_blood(point, spray, nb)
	if on["stain"] and not blocked:
		var st := float(t.get("stain", 0.0))
		if st > 0.0:
			var gp := tg.global_position + dir * (0.5 + randf() * 0.4)
			_later(0.25, func() -> void: _stain(gp, st))
	if on["shake"]:
		trauma = minf(1.0, trauma + float(t.get("shake", 0.0)))
	if on["sound"]:
		var heavy := float(t.get("hitstop", 0.0)) >= 0.1
		_play("clang" if blocked else ("cut_heavy" if heavy else "cut"), 0.0, 0.1)


## Where the blade lands on the target: the point of the blade nearest the target's vertical axis, in the target's
## own space (model height ~1.9 m, it faces +Z so its left is +X). Too far from the body = torso.
func zone_of(att: UnitView, tg: UnitView) -> String:
	var bp := att.blade_points(0.0)
	if bp.is_empty():
		return "torso"
	var inv := tg.global_transform.affine_inverse()
	var a: Vector3 = inv * (bp[0] as Vector3)
	var b: Vector3 = inv * (bp[1] as Vector3)
	var d := b - a
	var dh := Vector2(d.x, d.z)
	var s := 0.0
	if dh.length_squared() > 0.0001:
		s = clampf(-Vector2(a.x, a.z).dot(dh) / dh.length_squared(), 0.0, 1.0)
	var p := a + d * s
	if Vector2(p.x, p.z).length() > 0.9:
		return "torso"
	if p.y > 1.5:
		return "head"
	if p.y < 0.8:
		return "legs"
	if absf(p.x) > 0.2:
		return "arm_l" if p.x > 0.0 else "arm_r"
	return "torso"


## Direction the attacker's blade travels now (from its trail samples), or zero.
func _swing_dir(att: UnitView) -> Vector3:
	for e: Array in _trails:
		if e[0] == att:
			var s: Array = e[2]
			if s.size() >= 2:
				var v: Vector3 = (s[s.size() - 1][1] as Vector3) - (s[s.size() - 2][1] as Vector3)
				if v.length() > 0.01:
					return v.normalized()
	return Vector3.ZERO


## Camera shake for this frame: [offset (camera right, up) in metres, roll in degrees]. Call once per frame.
func shake_offset(delta: float) -> Array:
	var s: Dictionary = cfg.get("shake", {})
	_shake_t += delta
	trauma = maxf(0.0, trauma - delta * float(s.get("decay", 2.2)) * 0.5)
	var k := trauma * trauma
	if k <= 0.0001:
		return [Vector2.ZERO, 0.0]
	var f := float(s.get("freq", 26.0))
	var nx := sin(_shake_t * f * 1.0) * 0.6 + sin(_shake_t * f * 2.3 + 1.7) * 0.4
	var ny := sin(_shake_t * f * 1.3 + 4.1) * 0.6 + sin(_shake_t * f * 2.9 + 0.3) * 0.4
	var nr := sin(_shake_t * f * 0.9 + 2.2)
	var mo := float(s.get("max_offset", 0.35))
	return [Vector2(nx, ny) * mo * k, nr * float(s.get("max_roll", 1.2)) * k]


func _process(delta: float) -> void:
	for i in range(_delayed.size() - 1, -1, -1):
		_delayed[i][0] -= delta   # process delta already carries Engine.time_scale (lab slow motion)
		if _delayed[i][0] <= 0.0:
			var cb: Callable = _delayed[i][1]
			_delayed.remove_at(i)
			cb.call()
	_draw_trails(delta)


func _later(t: float, cb: Callable) -> void:
	if t <= 0.0:
		cb.call()
	else:
		_delayed.append([t / maxf(time_scale, 0.01), cb])


func _draw_trails(delta: float) -> void:
	_trail_mesh.clear_surfaces()
	var tr: Dictionary = cfg.get("trail", {})
	var life := float(tr.get("life", 0.14))
	var from := float(tr.get("width_from", 0.35))
	var col := Color(String(tr.get("color", "#fff4dc")))
	var alpha := float(tr.get("alpha", 0.75))
	var dt := delta * time_scale
	var any := false
	for i in range(_trails.size() - 1, -1, -1):
		var e: Array = _trails[i]
		if not is_instance_valid(e[0]):
			_trails.remove_at(i)   # the view is gone (sandbox restart, a new battle)
			continue
		var v: UnitView = e[0]
		var samples: Array = e[2]
		for s: Array in samples:
			s[2] = float(s[2]) + dt
		e[1] = float(e[1]) - dt
		if float(e[1]) > 0.0 and is_instance_valid(v) and v.is_inside_tree():
			if v._freeze_t <= 0.0 or samples.is_empty():
				var bp := v.blade_points(from)
				if not bp.is_empty():
					samples.append([bp[0], bp[1], 0.0])
		while not samples.is_empty() and float(samples[0][2]) > life:
			samples.remove_at(0)
		if samples.is_empty() and float(e[1]) <= 0.0:
			_trails.remove_at(i)
			continue
		if samples.size() < 2:
			continue
		if not any:
			_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
			any = true
		else:
			# degenerate triangles join separate trails into one strip
			var first: Array = samples[0]
			_trail_mesh.surface_set_color(Color(col, 0.0))
			_trail_mesh.surface_add_vertex(first[0])
			_trail_mesh.surface_add_vertex(first[0])
		for s: Array in _smooth(samples):
			var a := alpha * pow(1.0 - clampf(float(s[2]) / life, 0.0, 1.0), 1.5)
			_trail_mesh.surface_set_color(Color(col, a * 0.15))
			_trail_mesh.surface_add_vertex(s[0])
			_trail_mesh.surface_set_color(Color(col, a))
			_trail_mesh.surface_add_vertex(s[1])
		var last: Array = samples[samples.size() - 1]
		_trail_mesh.surface_set_color(Color(col, 0.0))
		_trail_mesh.surface_add_vertex(last[1])
		_trail_mesh.surface_add_vertex(last[1])
	if any:
		_trail_mesh.surface_end()


## The blade moves up to a metre between two frames: Catmull-Rom points in between keep the trail an arc.
static func _smooth(samples: Array) -> Array:
	if samples.size() < 3:
		return samples
	var out: Array = []
	var n := samples.size()
	for i in n - 1:
		var p0: Array = samples[maxi(i - 1, 0)]
		var p1: Array = samples[i]
		var p2: Array = samples[i + 1]
		var p3: Array = samples[mini(i + 2, n - 1)]
		for k in 4:
			var t := k / 4.0
			out.append([_cr(p0[0], p1[0], p2[0], p3[0], t), _cr(p0[1], p1[1], p2[1], p3[1], t), lerpf(float(p1[2]), float(p2[2]), t)])
	out.append(samples[n - 1])
	return out


static func _cr(a: Vector3, b: Vector3, c: Vector3, d: Vector3, t: float) -> Vector3:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * b) + (-a + c) * t + (2.0 * a - 5.0 * b + 4.0 * c - d) * t2 + (-a + 3.0 * b - 3.0 * c + d) * t3)


func _sparks(point: Vector3, dir: Vector3, n: int) -> void:
	var p := CPUParticles3D.new()
	p.mesh = _spark_mesh
	p.material_override = _spark_mat
	p.amount = n
	p.one_shot = true
	p.explosiveness = 1.0
	p.lifetime = 0.28
	p.speed_scale = time_scale
	p.direction = dir
	p.spread = 38.0
	p.initial_velocity_min = 2.5
	p.initial_velocity_max = 6.0
	p.gravity = Vector3(0, -9.0, 0)
	p.damping_min = 4.0
	p.damping_max = 8.0
	p.particle_flag_align_y = true
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3
	var c := Curve.new()
	c.add_point(Vector2(0, 1))
	c.add_point(Vector2(1, 0))
	p.scale_amount_curve = c
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_emit(p, point)
	_later(0.6, p.queue_free)


func _blood(point: Vector3, dir: Vector3, n: int) -> void:
	var p := CPUParticles3D.new()
	p.mesh = _blood_mesh
	p.material_override = _blood_mat
	p.amount = n
	p.one_shot = true
	p.explosiveness = 0.9
	p.lifetime = 0.55
	p.speed_scale = time_scale
	p.direction = (dir + Vector3(0, 0.25, 0)).normalized()
	p.spread = 30.0
	p.initial_velocity_min = 1.4
	p.initial_velocity_max = 3.2
	p.gravity = Vector3(0, -11.0, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.4
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_emit(p, point)
	_later(1.0, p.queue_free)


## CPUParticles3D emit on entering the tree (emitting is on by default): placed first, then one burst there.
func _emit(p: CPUParticles3D, point: Vector3) -> void:
	p.emitting = false
	p.top_level = true
	p.position = point
	add_child(p)
	p.global_position = point
	p.restart()


## Dark wet patch on the ground that stays (the field remembers the fight). size = diameter in metres.
func _stain(pos: Vector3, size: float) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(size, size)
	mi.mesh = pm
	var m := StandardMaterial3D.new()
	m.albedo_texture = _stain_tex
	m.albedo_color = Color("#5a0d10")
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.3
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = Vector3(pos.x, pos.y + 0.025, pos.z)
	mi.rotation.y = randf() * TAU
	mi.scale = Vector3.ONE * 0.2
	var tw := create_tween()
	tw.set_speed_scale(time_scale)
	tw.tween_property(mi, "scale", Vector3.ONE, 0.25).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	mi.add_to_group("hit_stains")


## Removes the stains left on the ground (lab reset).
func clear_stains() -> void:
	for n in get_tree().get_nodes_in_group("hit_stains"):
		n.queue_free()


static func _make_stain_texture() -> Texture2D:
	var s := 64
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.09
	noise.seed = 7
	for y in s:
		for x in s:
			var d := Vector2(x - s * 0.5, y - s * 0.5).length() / (s * 0.5)
			var n := noise.get_noise_2d(x, y) * 0.35
			var a := clampf((1.0 - d + n) * 3.0, 0.0, 1.0) * 0.85
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


func _play(name: String, db: float, pitch_var: float) -> void:
	if not _sounds.has(name):
		return
	var vol := float((cfg.get("sound", {}) as Dictionary).get("volume_db", -4.0))
	for p in _players:
		if not p.playing:
			p.stream = _sounds[name]
			p.volume_db = vol + db
			p.pitch_scale = maxf(0.2, (1.0 + randf_range(-pitch_var, pitch_var)) * clampf(time_scale * Engine.time_scale, 0.35, 1.0))
			p.play()
			return


# ---------------------------------------------------------------- placeholder sounds, generated (no audio assets yet)

const RATE := 22050


static func _to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	return w


## Blow: a short crack of noise, a low body thump; metal = ringing partials (blocked on a shield or armour).
static func _synth_impact(heavy: bool, metal: bool) -> AudioStreamWAV:
	var dur := 0.45 if metal else (0.3 if heavy else 0.22)
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 11 if heavy else (23 if metal else 5)
	var f0 := 70.0 if heavy else 95.0
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var noise := rng.randf_range(-1.0, 1.0)
		lp += (noise - lp) * (0.55 if metal else 0.3)
		var crack := lp * exp(-t / (0.012 if not heavy else 0.02)) * 0.9
		var f := f0 * (1.0 + 0.8 * exp(-t / 0.02))
		phase += TAU * f / RATE
		var thump := sin(phase) * exp(-t / (0.09 if heavy else 0.055)) * (1.0 if heavy else 0.75)
		var ring := 0.0
		if metal:
			for pr: Array in [[1730.0, 0.16, 0.35], [2710.0, 0.11, 0.3], [3950.0, 0.07, 0.22], [5230.0, 0.05, 0.15]]:
				ring += sin(TAU * float(pr[0]) * t) * exp(-t / float(pr[1])) * float(pr[2])
			thump *= 0.4
		var s := crack + thump + ring
		out[i] = s * 0.8 * minf(1.0, t / 0.0015)
	return _to_wav(out)


## Swing: band-limited noise swelling and fading over ~0.22 s.
static func _synth_whoosh() -> AudioStreamWAV:
	var dur := 0.24
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp1 := 0.0
	var lp2 := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in n:
		var t := float(i) / dur / RATE
		var env := sin(PI * pow(t, 0.7)) ** 2
		var a := 0.04 + 0.35 * env
		lp1 += (rng.randf_range(-1.0, 1.0) - lp1) * a
		lp2 += (lp1 - lp2) * a
		out[i] = (lp1 - lp2) * env * 2.2
	return _to_wav(out)
