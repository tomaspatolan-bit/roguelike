extends Node3D
## Visuals of one unit. Hero = GLB model with the role colour. Enemy = GLB model when the data give `model`
## (brigands: SK_Brigand2 and its siblings on the knight skeleton, palette v2 row 6 or 7), otherwise a blocky figure.
## Takes position and state from the simulation every frame (sync).

const Sim := preload("res://scripts/sim/battle_sim.gd")
const Field := preload("res://scripts/battle/battlefield.gd")
const KNIGHT_SCENE := preload("res://art/knight/SK_Knight.glb")
const PALETTE_SHADER := preload("res://art/knight/knight_palette.gdshader")
const LOOK_SHADER := preload("res://art/chars/character.gdshader")   # one character shader: lit like the diorama, material response, rim
const OUTLINE_SHADER := preload("res://art/chars/char_outline.gdshader")
const CONTACT_SHADER := preload("res://art/chars/contact_shadow.gdshader")
const Diorama := preload("res://scripts/battle/diorama.gd")
const PAL2_ALBEDO := preload("res://art/chars/T_Char_Palette_D.png")   # palette v2 (characters built with char_kit.py, data `palette: "v2"`)
const PAL2_ORM := preload("res://art/chars/T_Char_Palette_ORM.png")

## True on a battlefield with the diorama look (scenario `look`): characters use LOOK_SHADER, so they are not brighter than the scene.
static var look_lighting := false
const PAL_ALBEDO := preload("res://art/knight/T_Knight_Palette_D.png")
const PAL_ORM := preload("res://art/knight/T_Knight_Palette_ORM.png")
const ANIM_IDLE := "A_Knight_Idle"
const ANIM_WALK := "A_Knight_Walk"
const ANIM_HIT := "A_Knight_Hit"
const ANIM_DEATH := "A_Knight_Death"
const ANIM_ATTACK := "A_Knight_Attack_Slash"

static var _foe_mats: Dictionary = {}

var unit_id: String
var is_knight := false
var body: Node3D
var anim: AnimationPlayer
var palette_mat: ShaderMaterial
var _fall := 0.0
var _heal_flash := 0.0
var _anim_attack := ANIM_ATTACK
var _anim_ability := ANIM_ATTACK
var _anim_idle := ANIM_IDLE
var _anim_walk := ANIM_WALK
var _anim_hit := ANIM_HIT
var _anim_death := ANIM_DEATH
var _anim_stance := ""        # idle while fighting (tank: shield raised); empty = the normal idle
var _anim_block := ""         # every other hit lands on the shield instead of the hit reaction
var _ability_anims: Dictionary = {}   # ability key -> animation (data `ability_anims`), otherwise _anim_ability
var _walk_ref := 2.4           # speed (m/s) at which the walk loop plays at 1x, so the feet do not slide (data `anims.walk_speed`)
var _fight_t := 0.0           # how much longer the fighting idle holds after the last blow given or taken
var _hits := 0
var _contact: MeshInstance3D = null
static var _contact_mat: ShaderMaterial = null
var _oneshot_t := 0.0      # how much longer a one-shot animation plays (attack, hit, ability)
var _prev_atk := 0.0
var _prev_hit := 0.0
var _dead_played := false
var _ragdoll := false
var _foe_body: RigidBody3D = null
var _figure: Node3D = null          # the hero's figure (for the cavalier the rider on the horse, otherwise the same as body)
# the cavalier's horse (mount_model): own skeleton and animations, the rider sits on the `saddle` bone
var _mount_anim: AnimationPlayer = null
var _mount_names := {"idle": "A_Horse_Idle", "walk": "A_Horse_Walk", "gallop": "A_Horse_Gallop", "hit": "A_Horse_Hit", "death": "A_Horse_Death"}
var _mount_walk_speed := 5.0
var _mount_hit_t := 0.0
# bow string (archer): ends in bow model space, upper and lower segment
var _bow: Node3D = null
var _bow_top := Vector3.ZERO
var _bow_bottom := Vector3.ZERO
var _string_a: MeshInstance3D = null
var _string_b: MeshInstance3D = null
var _skel: Skeleton3D = null
var _hand_r := -1
# hit feel (data/hit_feel.json, Sandbox > Hit lab): visual only, the simulation never sees any of it
var _freeze_t := 0.0                # hitstop: the animation stands still this much longer
var _flash_t := 0.0                 # hit flash: how much longer, of _flash_len, in _flash_col
var _flash_len := 0.0
var _flash_col := Color.WHITE
var _recoil: Recoil = null          # spine flinch on top of the animation
var _kb_dir := Vector3.ZERO         # knockback: visual offset that slides out and returns to the simulation position
var _kb_dist := 0.0
var _kb_t := -1.0
var _lunge_t := -1.0                # attack with a known contact time: the step in peaks when the blade lands
var _lunge_contact := 0.2
var _lunge_dist := 0.0
var _weapon: Node3D = null          # main weapon model (the slash trail runs along its blade)
var _blade := Vector2.ZERO          # blade along the weapon's Y axis: x = guard end, y = tip (weapon space)
var _death_push := Vector3.ZERO     # direction and strength of the fall (the last blow); zero = backwards from the facing
var _recover_after := ""           # attack chain: animation that follows when the attack ends
var _rate := 1.0                    # speed of the one-shot animation on top of the battle speed
var _clock := 0.0                   # battle time seen by this view (reaction priorities)
var _attack_until := -1.0
var _react_until := -1.0
var _react_level := 0
var _last_react := -99.0
var _last_impact := -99.0           # last hit shown by HitFx (a plain u.hit then adds nothing)
var _walking := false
var _down := false                  # lying on the ground (knockdown from the simulation)
var _getting_up := false
var _stars: Node3D = null
const REACT_BUDGET := 0.4
## Driven by simulation events (swing, strike): the battle with hit feel. Off = the old triggers from u.atk and u.hit.
var event_driven := false
var _death_zone := "torso"          # where the last blow landed (that part leads the fall)
var _phys: PhysicalBoneSimulator3D = null   # physical bones: partial ragdoll in a hit, full ragdoll in death
var _phys_bones: Dictionary = {}    # bone name -> PhysicalBone3D
var _phys_t := -1.0                 # time since a physical hit started (-1 = none running)
var _phys_hold := 0.1
var _phys_back := 0.3
const STRING_PLANE := 0.2    # how close to the bow plane the right hand must be to draw the string (m)
const STRING_DRAW_MAX := 0.75   # farther than full draw: the hand is away (after release), the string is straight

## Ragdoll: bones that get a physics body [bone, radius, mass, joint].
## Joint: "cone" (ball with a limit), "hinge" (elbow, knee).
const RAGDOLL := [
	["pelvis", 0.16, 9.0, "cone"], ["spine_02", 0.17, 7.0, "cone"], ["spine_03", 0.17, 6.0, "cone"], ["head", 0.13, 3.0, "cone"],
	["upperarm_l", 0.08, 2.0, "cone"], ["lowerarm_l", 0.07, 1.5, "hinge"],
	["upperarm_r", 0.08, 2.0, "cone"], ["lowerarm_r", 0.07, 1.5, "hinge"],
	["thigh_l", 0.1, 4.0, "cone"], ["calf_l", 0.08, 3.0, "hinge"],
	["thigh_r", 0.1, 4.0, "cone"], ["calf_r", 0.08, 3.0, "hinge"],
]
const RAGDOLL_LAYER := 2   # bodies of the fallen collide only with the ground (layer 1), not with each other


func setup(u: Sim.Unit) -> void:
	unit_id = u.id
	name = "Unit_" + u.id
	is_knight = u.side == Sim.SIDE_KNIGHT
	if is_knight or String(u.base.get("model", "")) != "":
		_build_knight(u)   # skinned model with animations (heroes and enemies with a model alike)
	else:
		_build_foe(u)
	var sc: Array = u.base.get("scale", [])
	if sc.size() == 2:
		scale = Vector3(float(sc[0]), float(sc[1]), float(sc[0]))   # build of the figure (data `scale` [width, height])
	elif not is_knight and u.leader:
		scale = Vector3.ONE * 1.3   # the enemy leader is visible from afar
	if look_lighting:
		_add_contact_shade(u)


## Soft shade on the ground under the unit (diorama look): the figure sits on the land even where its sun shadow
## falls beside it. One shared material, no shadow casting.
func _add_contact_shade(u: Sim.Unit) -> void:
	if _contact_mat == null:
		_contact_mat = ShaderMaterial.new()
		_contact_mat.shader = CONTACT_SHADER
		_contact_mat.render_priority = -1
	_contact = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	var d := maxf(u.radius * 2.7, 1.15) / maxf(scale.x, 0.1)   # the view is already scaled by the build (`scale`)
	pm.size = Vector2(d, d * (1.5 if u.mounted else 1.0))
	_contact.position = Vector3(0, 0.035 / maxf(scale.y, 0.1), 0)
	_contact.mesh = pm
	_contact.material_override = _contact_mat
	_contact.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_contact.name = "ContactShade"
	add_child(_contact)


func _build_knight(u: Sim.Unit) -> void:
	# class model from the data (`model`), otherwise the shared knight; same skeleton and palette for all
	var scene: PackedScene = KNIGHT_SCENE
	var model := String(u.base.get("model", ""))
	if model != "" and ResourceLoader.exists(model):
		scene = load(model) as PackedScene
	var figure := scene.instantiate() as Node3D
	var mount_path := String(u.base.get("mount_model", ""))
	if mount_path != "" and ResourceLoader.exists(mount_path):
		# cavalier on a horse: the horse is the unit's body, the rider sits on the `saddle` bone
		body = (load(mount_path) as PackedScene).instantiate() as Node3D
		add_child(body)
		_mount_setup(u, figure)
	else:
		body = figure
		add_child(body)
	_figure = figure
	var v2 := String(u.base.get("palette", "")) == "v2"
	var pal_d: Texture2D = PAL2_ALBEDO if v2 else PAL_ALBEDO
	var pal_rows := 16.0 if v2 else 8.0
	palette_mat = ShaderMaterial.new()
	palette_mat.shader = LOOK_SHADER if (look_lighting or v2) else PALETTE_SHADER
	palette_mat.set_shader_parameter("palette_albedo", pal_d)
	palette_mat.set_shader_parameter("palette_orm", PAL2_ORM if v2 else PAL_ORM)
	palette_mat.set_shader_parameter("palette_rows", pal_rows)
	palette_mat.set_shader_parameter("role_row", float(u.palette_row))
	if look_lighting or v2:
		# coloured outline of the figure (and of the weapons, which share the material)
		var ol := ShaderMaterial.new()
		ol.shader = OUTLINE_SHADER
		ol.set_shader_parameter("palette_albedo", pal_d)
		ol.set_shader_parameter("palette_rows", pal_rows)
		ol.set_shader_parameter("role_row", float(u.palette_row))
		palette_mat.next_pass = ol
	for n in body.find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).material_override = palette_mat
	_anim_attack = String(u.base.get("anim_attack", ANIM_ATTACK))
	_anim_ability = String(u.base.get("anim_ability", _anim_attack))
	var anims: Dictionary = u.base.get("anims", {})
	_anim_idle = String(anims.get("idle", ANIM_IDLE))
	_anim_walk = String(anims.get("walk", ANIM_WALK))
	_anim_hit = String(anims.get("hit", ANIM_HIT))
	_anim_death = String(anims.get("death", ANIM_DEATH))
	_anim_attack = String(anims.get("attack", _anim_attack))
	_anim_ability = String(anims.get("ability", _anim_ability))
	_anim_stance = String(anims.get("stance", ""))
	_anim_block = String(anims.get("block", ""))
	_walk_ref = float(anims.get("walk_speed", 2.4))
	_ability_anims = u.base.get("ability_anims", {})
	var players := _figure.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		anim = players[0] as AnimationPlayer
		for a_name: String in anim.get_animation_list():
			anim.get_animation(a_name).loop_mode = Animation.LOOP_LINEAR if a_name in [_anim_idle, _anim_walk, _anim_stance] else Animation.LOOP_NONE
		if anim.has_animation(_anim_idle):
			anim.play(_anim_idle)
			anim.seek(randf() * anim.current_animation_length, true)
	_setup_recoil()
	var wm := String(u.base.get("weapon_model", ""))
	if wm != "" and ResourceLoader.exists(wm):
		var w := _attach_weapon_model(wm, String(u.base.get("weapon_bone", "hand_r")), u.base.get("weapon_grip", {}))
		_weapon = w
		_measure_blade()
		var bs: Dictionary = u.base.get("bow_string", {})
		if w != null and not bs.is_empty():
			_setup_bow_string(w, bs)
		var om := String(u.base.get("offhand_model", ""))
		if om != "" and ResourceLoader.exists(om):
			_attach_weapon_model(om, String(u.base.get("offhand_bone", "hand_l")), u.base.get("offhand_grip", {}))   # second weapon (assassin: dagger in the left hand)
	else:
		_attach_weapon(String(u.base.get("weapon", "")))


## Horse: seats the rider on the `saddle` bone (rider_offset = rider origin relative to the horse origin in the rest pose,
## Godot coordinates) and prepares the horse animations (mount_anims, mount_walk_speed = speed at which the trot plays at 1×).
func _mount_setup(u: Sim.Unit, rider: Node3D) -> void:
	var names: Dictionary = u.base.get("mount_anims", {})
	for k: String in names:
		_mount_names[k] = String(names[k])
	_mount_walk_speed = float(u.base.get("mount_walk_speed", 5.0))
	var skels := body.find_children("*", "Skeleton3D", true, false)
	var off_a: Array = u.base.get("rider_offset", [0.0, 0.0, 0.0])
	var off := Vector3(float(off_a[0]), float(off_a[1]), float(off_a[2]))
	if skels.is_empty() or (skels[0] as Skeleton3D).find_bone("saddle") < 0:
		rider.position = off
		body.add_child(rider)
	else:
		var skel := skels[0] as Skeleton3D
		var att := BoneAttachment3D.new()
		att.bone_name = "saddle"
		skel.add_child(att)
		var rest := skel.get_bone_global_rest(skel.find_bone("saddle"))
		rider.transform = rest.affine_inverse() * Transform3D(Basis.IDENTITY, off)
		att.add_child(rider)
	var players := body.find_children("*", "AnimationPlayer", true, false)
	for pl in players:
		if pl.get_parent() == body or not rider.is_ancestor_of(pl):
			_mount_anim = pl as AnimationPlayer
			break
	if _mount_anim != null:
		for a_name: String in _mount_anim.get_animation_list():
			var looped: bool = a_name in [_mount_names["idle"], _mount_names["walk"], _mount_names["gallop"]]
			_mount_anim.get_animation(a_name).loop_mode = Animation.LOOP_LINEAR if looped else Animation.LOOP_NONE
		if _mount_anim.has_animation(_mount_names["idle"]):
			_mount_anim.play(_mount_names["idle"])
			_mount_anim.seek(randf() * _mount_anim.current_animation_length, true)


## Horse by unit state: idle, trot, gallop during Charge, hit; death starts _start_ragdoll.
func _sync_mount(u: Sim.Unit, delta: float, sim_running: bool, time_scale: float) -> void:
	if _mount_anim == null or not u.alive():
		return
	if sim_running:
		_mount_hit_t -= delta * time_scale
	var want: String = _mount_names["idle"]
	var scale := time_scale
	if u.dashing and sim_running:
		want = _mount_names["gallop"]
	elif u.moving and sim_running:
		want = _mount_names["walk"]
		scale = clampf(u.speed / maxf(_mount_walk_speed, 0.1), 0.5, 2.0) * time_scale
	elif _mount_hit_t > 0.0:
		want = _mount_names["hit"]
	elif u.hit > _prev_hit + 0.01 and sim_running and _mount_anim.has_animation(_mount_names["hit"]):
		want = _mount_names["hit"]
		_mount_hit_t = _mount_anim.get_animation(want).length
	if _mount_anim.current_animation != want and _mount_anim.has_animation(want):
		_mount_anim.play(want, 0.15)
	if not sim_running:
		_mount_anim.speed_scale = 1.0 if want == _mount_names["idle"] else 0.0
	else:
		_mount_anim.speed_scale = maxf(scale, 0.01)


## Weapon from a model (GLB from Blender, palette like the figure). Grip: the weapon origin is in the fist
## (0.08 m along the bone's Y from the wrist), the weapon axis (+Z in Blender, +Y after import) lies along the hand bone's Z.
## grip (optional, data `weapon_grip`): {"rot": [x, y, z] degrees, "pos": [x, y, z] m} fine-tunes how the weapon sits
## in the fist on top of the default (style pilot 2.0s).
func _attach_weapon_model(path: String, hand: String, grip: Dictionary = {}) -> Node3D:
	var skels := _figure.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		return null
	var skel := skels[0] as Skeleton3D
	if skel.find_bone(hand) < 0:
		return null
	var att := BoneAttachment3D.new()
	att.bone_name = hand
	skel.add_child(att)
	var w := (load(path) as PackedScene).instantiate() as Node3D
	w.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0, 0.08, 0))
	if not grip.is_empty():
		var r: Array = grip.get("rot", [0.0, 0.0, 0.0])
		var p: Array = grip.get("pos", [0.0, 0.0, 0.0])
		var extra := Transform3D(Basis.from_euler(Vector3(deg_to_rad(float(r[0])), deg_to_rad(float(r[1])), deg_to_rad(float(r[2])))), Vector3(float(p[0]), float(p[1]), float(p[2])))
		w.transform = extra * w.transform
	att.add_child(w)
	for mi in w.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = palette_mat
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return w


## Bow string: two thin segments from the bow ends. If the right hand is near the bow plane behind the string
## (drawing), the string runs through it, otherwise it is straight. Driven by the animation pose, not the simulation.
func _setup_bow_string(w: Node3D, bs: Dictionary) -> void:
	var top: Array = bs.get("top", [])
	var bottom: Array = bs.get("bottom", [])
	if top.size() != 3 or bottom.size() != 3:
		return
	_bow = w
	_bow_top = Vector3(float(top[0]), float(top[1]), float(top[2]))
	_bow_bottom = Vector3(float(bottom[0]), float(bottom[1]), float(bottom[2]))
	_skel = _figure.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_hand_r = _skel.find_bone("hand_r")
	var cm := CylinderMesh.new()
	cm.top_radius = 0.007
	cm.bottom_radius = 0.007
	cm.height = 1.0
	cm.radial_segments = 4
	cm.rings = 1
	var mat := Field.mat(Color("#e8e2d0"), 0.9)
	_string_a = MeshInstance3D.new()
	_string_b = MeshInstance3D.new()
	for mi: MeshInstance3D in [_string_a, _string_b]:
		mi.mesh = cm
		mi.material_override = mat
		mi.top_level = true
		add_child(mi)


## Point the string runs through (global); Vector3.INF = straight string.
func bow_pull_point() -> Vector3:
	if _bow == null or _hand_r < 0:
		return Vector3.INF
	var t := _bow.global_transform * _bow_top
	var b := _bow.global_transform * _bow_bottom
	var grip := _bow.global_position
	var hand := _skel.global_transform * _skel.get_bone_global_pose(_hand_r) * Vector3(0, 0.08, 0)
	var axis := t - b
	var n := axis.cross(grip - b)
	if n.length() < 0.0001 or axis.length() < 0.0001:
		return Vector3.INF
	n = n.normalized()
	var off := (hand - b).dot(n)
	if absf(off) > STRING_PLANE:
		return Vector3.INF
	var p := hand - n * off
	var k := (p - b).dot(axis) / axis.length_squared()
	if k < 0.15 or k > 0.85:
		return Vector3.INF
	var on_line := b + axis * k
	var back := on_line - grip   # direction from the grip to the string (towards the archer)
	var pull := (p - on_line).dot(back.normalized())
	if pull < 0.0 or pull > STRING_DRAW_MAX:
		return Vector3.INF
	return p


func _process(_delta: float) -> void:
	if _bow == null:
		return
	var t := _bow.global_transform * _bow_top
	var b := _bow.global_transform * _bow_bottom
	var p := bow_pull_point()
	if p == Vector3.INF:
		var m := (t + b) * 0.5
		_place_segment(_string_a, t, m)
		_place_segment(_string_b, m, b)
	else:
		_place_segment(_string_a, t, p)
		_place_segment(_string_b, p, b)


static func _place_segment(mi: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.001:
		mi.visible = false
		return
	mi.visible = true
	var y := d / l
	var x := y.cross(Vector3.UP)
	if x.length() < 0.01:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	var z := x.cross(y)
	mi.global_transform = Transform3D(Basis(x, y * l, z), (a + b) * 0.5)


## Weapon in the hero's hand (placeholder primitives on the hand bone; final models in phase 3).
func _attach_weapon(kind: String) -> void:
	if kind == "":
		return
	var skels := _figure.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		return
	var skel := skels[0] as Skeleton3D
	var steel := Field.mat(Color("#c9cdd4"), 0.3, 0.85)
	var wood := Field.mat(Color("#6b4a2b"), 0.9)
	var grip := Field.mat(Color("#3a2a1c"), 0.9)
	var hand := "hand_l" if kind == "bow" else "hand_r"
	if skel.find_bone(hand) < 0:
		return
	var att := BoneAttachment3D.new()
	att.bone_name = hand
	skel.add_child(att)
	# the hand bone points along its Y axis from wrist to fingers: the blade continues out of the fist
	match kind:
		"sword":
			Field.box(att, Vector3(0.05, 0.16, 0.05), Vector3(0, 0.08, 0), grip)
			Field.box(att, Vector3(0.22, 0.04, 0.05), Vector3(0, 0.17, 0), steel)
			Field.box(att, Vector3(0.06, 0.78, 0.015), Vector3(0, 0.57, 0), steel)
		"dagger":
			Field.box(att, Vector3(0.04, 0.1, 0.04), Vector3(0, 0.06, 0), grip)
			Field.box(att, Vector3(0.12, 0.03, 0.04), Vector3(0, 0.12, 0), steel)
			Field.box(att, Vector3(0.04, 0.3, 0.012), Vector3(0, 0.28, 0), steel)
		"mace":
			Field.box(att, Vector3(0.045, 0.6, 0.045), Vector3(0, 0.3, 0), wood)
			Field.box(att, Vector3(0.13, 0.16, 0.13), Vector3(0, 0.62, 0), steel)
		"bow":
			# bow across the fist, the arc made of two limbs
			Field.box(att, Vector3(0.035, 0.035, 0.6), Vector3(0, 0.08, 0.28), wood, Vector3(0.25, 0, 0))
			Field.box(att, Vector3(0.035, 0.035, 0.6), Vector3(0, 0.08, -0.28), wood, Vector3(-0.25, 0, 0))
			Field.box(att, Vector3(0.006, 0.006, 1.1), Vector3(0, -0.05, 0), Field.mat(Color("#e8e2d0"), 0.9))
	for mi in att.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## One-shot animation (attack, hit, ability); when it ends, idle or walk resumes. rate = its own speed on top of the
## battle speed (an attack fitted to the simulation's windup).
func _play_once(a_name: String, time_scale: float, rate: float = 1.0) -> void:
	if anim == null or not anim.has_animation(a_name) or _dead_played:
		return
	_rate = maxf(rate, 0.05)
	anim.play(a_name, 0.06)
	anim.speed_scale = maxf(time_scale * _rate, 0.01)
	_oneshot_t = anim.get_animation(a_name).length / _rate


## Hero ability (called by the scene on the ability event).
func play_ability(time_scale: float = 1.0, key: String = "") -> void:
	var a_name := String(_ability_anims.get(key, _anim_ability))
	_play_once(a_name if anim != null and anim.has_animation(a_name) else _anim_ability, time_scale)


## Character gallery (sandbox): plays one animation of the unit: attack, ability, hit, death (the animation, not the
## ragdoll). Returns false when the unit has no such animation (the gallery reports it).
func play_kind(kind: String, time_scale: float = 1.0) -> bool:
	var names := {"attack": _anim_attack, "ability": _anim_ability, "hit": _anim_hit, "death": _anim_death, "block": _anim_block}
	var a_name := String(names.get(kind, ""))
	if anim == null or not anim.has_animation(a_name):
		return false
	_play_once(a_name, time_scale)
	return true


## Character gallery: switches the unit to another set of animations {idle, walk, attack, ability, hit, death}
## (library vs our own, style pilot 2.0s). Missing keys keep the current animation.
func use_anims(d: Dictionary) -> void:
	_anim_idle = String(d.get("idle", _anim_idle))
	_anim_walk = String(d.get("walk", _anim_walk))
	_anim_attack = String(d.get("attack", _anim_attack))
	_anim_ability = String(d.get("ability", _anim_ability))
	_anim_hit = String(d.get("hit", _anim_hit))
	_anim_death = String(d.get("death", _anim_death))
	_anim_stance = String(d.get("stance", ""))
	_anim_block = String(d.get("block", ""))
	_walk_ref = float(d.get("walk_speed", 2.4))
	if anim == null:
		return
	for a_name: String in anim.get_animation_list():
		anim.get_animation(a_name).loop_mode = Animation.LOOP_LINEAR if a_name in [_anim_idle, _anim_walk, _anim_stance] else Animation.LOOP_NONE
	_oneshot_t = 0.0
	if anim.has_animation(_anim_idle):
		anim.play(_anim_idle, 0.1)


## Is a one-shot animation still playing (gallery: repeat when it ends)?
func oneshot_playing() -> bool:
	return _oneshot_t > 0.0


# ---------------------------------------------------------------- hit feel (visual only)

## Spine flinch on top of whatever the animation does: the upper body bends away from the blow and springs back.
## Runs after the AnimationPlayer as a skeleton modifier, so it works with every animation.
class Recoil extends SkeletonModifier3D:
	var zones: Dictionary = {}   # zone -> [[bone index, weight]]
	var bones: Array = []        # bones of the current kick
	var axis := Vector3.RIGHT    # rotation axis in skeleton space
	var amount := 0.0            # peak angle (radians)
	var t := 99.0                # time since the kick
	const RISE := 0.045          # time to the peak

	func kick(ax: Vector3, deg: float, zone: String) -> void:
		if ax.length() < 0.001:
			return
		axis = ax.normalized()
		amount = deg_to_rad(deg)
		bones = zones.get(zone, zones.get("torso", []))
		t = 0.0

	func advance(dt: float) -> void:
		t += dt

	## Angle now: fast rise to the peak, then a soft return with a small overshoot.
	func angle() -> float:
		if t > 0.6:
			return 0.0
		var x := t / RISE
		return amount * x * exp(1.0 - x) * (1.0 if x < 3.0 else cos((x - 3.0) * 0.5))

	func _process_modification_with_delta(_delta: float) -> void:
		var a := angle()
		if absf(a) < 0.0005:
			return
		var sk := get_skeleton()
		if sk == null:
			return
		for bw: Array in bones:
			var b: int = bw[0]
			var par := sk.get_bone_parent(b)
			var local := axis
			if par >= 0:
				local = (sk.get_bone_global_pose(par).basis.inverse() * axis)
			if local.length() < 0.001:
				continue
			var q := Quaternion(local.normalized(), a * float(bw[1]))
			sk.set_bone_pose_rotation(b, q * sk.get_bone_pose_rotation(b))


## Where a blow can land and which bones flinch (procedural recoil) for each zone [bone, weight].
## Arms: the side as the figure sees it (it faces +Z, so its left is +X).
const RECOIL_ZONES := {
	"head": [["spine_03", 0.2], ["neck_01", 0.5], ["head", 0.9]],
	"torso": [["spine_01", 0.3], ["spine_02", 0.35], ["spine_03", 0.3], ["neck_01", 0.2], ["head", 0.35]],
	"arm_l": [["spine_03", 0.25], ["clavicle_l", 0.5], ["upperarm_l", 1.0], ["lowerarm_l", 0.4]],
	"arm_r": [["spine_03", 0.25], ["clavicle_r", 0.5], ["upperarm_r", 1.0], ["lowerarm_r", 0.4]],
	"legs": [["pelvis", 0.15], ["thigh_l", 0.45], ["thigh_r", 0.45], ["spine_01", 0.2], ["spine_02", 0.2]],
}
## Bones that go limp in a physical hit (partial ragdoll) and how strongly each takes the push.
const PHYS_ZONES := {
	"head": {"head": 1.0, "spine_03": 0.35},
	"torso": {"spine_03": 1.0, "head": 0.6, "upperarm_l": 0.4, "upperarm_r": 0.4, "lowerarm_l": 0.3, "lowerarm_r": 0.3},
	"arm_l": {"upperarm_l": 1.0, "lowerarm_l": 0.8},
	"arm_r": {"upperarm_r": 1.0, "lowerarm_r": 0.8},
	"legs": {"thigh_l": 0.7, "calf_l": 0.5, "thigh_r": 0.7, "calf_r": 0.5},
}


func _setup_recoil() -> void:
	var skels := _figure.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		return
	var sk := skels[0] as Skeleton3D
	var r := Recoil.new()
	for z: String in RECOIL_ZONES:
		var list: Array = []
		for bw: Array in RECOIL_ZONES[z]:
			var i := sk.find_bone(String(bw[0]))
			if i >= 0:
				list.append([i, float(bw[1])])
		r.zones[z] = list
	if (r.zones.get("torso", []) as Array).is_empty():
		return
	r.name = "HitRecoil"
	sk.add_child(r)
	_recoil = r


## Blade of the main weapon along its Y axis (weapon space): from the guard to the tip, for the slash trail.
func _measure_blade() -> void:
	if _weapon == null:
		return
	var lo := INF
	var hi := -INF
	for n in _weapon.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var tr := mi.transform
		var p := mi.get_parent()
		while p != null and p != _weapon:
			tr = (p as Node3D).transform * tr if p is Node3D else tr
			p = p.get_parent()
		var bb := tr * mi.get_aabb()
		lo = minf(lo, bb.position.y)
		hi = maxf(hi, bb.end.y)
	if hi > lo:
		_blade = Vector2(lo, hi)


## Two points on the blade in world space [inner, tip]; `from` = where the inner point sits (0 guard, 1 tip).
## Empty when the unit has no weapon model.
func blade_points(from: float = 0.35) -> Array:
	if _weapon == null or not _weapon.is_inside_tree() or _blade == Vector2.ZERO:
		return []
	var gt := _weapon.global_transform
	return [gt * Vector3(0, lerpf(_blade.x, _blade.y, from), 0), gt * Vector3(0, _blade.y, 0)]


## Attack whose blade lands `contact` s after the start: plays it and steps in so the step peaks at the contact.
## recover = animation that brings the blade back to guard when the attack ends (attack chains), "" = none.
func play_attack(a_name: String, time_scale: float, contact: float, lunge: float, recover: String = "", rate: float = 1.0) -> void:
	if anim == null or not anim.has_animation(a_name):
		a_name = _anim_attack
	_play_once(a_name, time_scale, rate)
	_attack_until = _clock + _oneshot_t   # an attack under way is not cut by a hit reaction
	_recover_after = recover if anim != null and anim.has_animation(recover) else ""
	_fight_t = 3.0
	_lunge_t = 0.0
	_lunge_contact = maxf(contact, 0.05)
	_lunge_dist = lunge


## Name of the attack animation from the data (lab default).
func attack_name() -> String:
	return _anim_attack


## Hit reaction animation by name, started `from` s in (so the frozen hitstop pose is already jolted).
func play_reaction(a_name: String, time_scale: float, from: float = 0.0, level: int = 1) -> void:
	if a_name == "" or anim == null or not anim.has_animation(a_name) or _dead_played:
		return
	_last_impact = _clock
	# priority: an attack under way, lying down or a stronger reaction still playing are not cut; light reactions at
	# most one per REACT_BUDGET s (the others show only as flash and recoil); none while walking (feet would slide)
	if _down or _clock < _attack_until or _walking:
		return
	if _clock < _react_until and level < _react_level:
		return
	if level <= 1 and _clock - _last_react < REACT_BUDGET:
		return
	_last_react = _clock
	_react_level = level
	_recover_after = ""
	_rate = 1.0
	anim.play(a_name, 0.03)
	anim.seek(clampf(from, 0.0, anim.get_animation(a_name).length), true)
	anim.speed_scale = maxf(time_scale, 0.01)
	_oneshot_t = anim.get_animation(a_name).length - from
	_react_until = _clock + _oneshot_t
	_fight_t = 3.0


## Hitstop: the animation stands still for `t` s of battle time.
func freeze(t: float) -> void:
	_freeze_t = maxf(_freeze_t, t)


func flash_hit(t: float, col: Color = Color(1, 1, 1, 0.9)) -> void:
	if t <= 0.0:
		return
	_flash_t = t
	_flash_len = t
	_flash_col = col


## The struck part bends away from the blow (dir = world direction of the blow, deg = peak angle, zone = RECOIL_ZONES).
func recoil(dir: Vector3, deg: float, zone: String = "torso") -> void:
	if _recoil == null or deg <= 0.0 or _figure == null:
		return
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var world_axis := Vector3.UP.cross(d)
	var sk := _recoil.get_skeleton()
	if sk == null or not sk.is_inside_tree():
		return
	_recoil.kick(sk.global_transform.basis.orthonormalized().inverse() * world_axis, deg, zone)


## Visual knockback: slides `dist` m along the blow and returns to where the simulation keeps the unit.
func knock(dir: Vector3, dist: float) -> void:
	if dist <= 0.0:
		return
	_kb_dir = Vector3(dir.x, 0.0, dir.z).normalized()
	_kb_dist = dist
	_kb_t = 0.0


## The fall (ragdoll) goes along the last blow: dir = world direction, power ≈ m/s of the struck part,
## zone = where it landed (that part takes the push first, the rest follows).
func set_death_push(dir: Vector3, power: float, zone: String = "torso") -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	_death_push = d * (power / 3.5)
	_death_zone = zone


## Physical hit: the struck part goes limp for a moment (partial ragdoll), takes the push along the blow and
## blends back into the animation; the rest of the body keeps animating. push = m/s, hold = s fully limp,
## back = s of the blend back.
func phys_hit(zone: String, dir: Vector3, push: float, hold: float, back: float) -> void:
	if push <= 0.0 or _ragdoll or _dead_played or not is_inside_tree():
		return
	if not _ensure_phys():
		return
	var parts: Dictionary = PHYS_ZONES.get(zone, PHYS_ZONES["torso"])
	var names: Array[StringName] = []
	for n: String in parts:
		if _phys_bones.has(n):
			names.append(StringName(n))
	if names.is_empty():
		return
	if _phys_t >= 0.0:
		_phys.physical_bones_stop_simulation()
	_sync_phys_bones()
	_phys.active = true
	_phys.influence = 1.0
	_phys.physical_bones_start_simulation(names)
	_phys_t = 0.0
	_phys_hold = hold
	_phys_back = maxf(back, 0.01)
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var kicks: Array = []
	for n: String in parts:
		if _phys_bones.has(n):
			kicks.append([_phys_bones[n], (d + Vector3(0, 0.15, 0)) * push * float(parts[n])])
	_push_later(kicks)


## Physical bones (made on the first physical hit or death, then kept): one simulator per figure, off until used.
func _ensure_phys() -> bool:
	if _phys != null:
		return true
	if _figure == null:
		return false
	var skels := _figure.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		return false
	var skel := skels[0] as Skeleton3D
	var sim3d := PhysicalBoneSimulator3D.new()
	sim3d.name = "Ragdoll"
	sim3d.active = false
	skel.add_child(sim3d)
	for spec: Array in RAGDOLL:
		var bname: String = spec[0]
		var idx := skel.find_bone(bname)
		if idx < 0:
			continue
		var pb := PhysicalBone3D.new()
		pb.name = "PB_" + bname
		pb.bone_name = bname
		pb.mass = float(spec[2])
		pb.linear_damp = 0.15
		pb.angular_damp = 1.2
		pb.friction = 0.9
		pb.collision_layer = RAGDOLL_LAYER
		pb.collision_mask = 1
		# bone length = distance to its first child (in the rest pose)
		var length := 0.2
		var kids := skel.get_bone_children(idx)
		if not kids.is_empty():
			length = maxf(skel.get_bone_rest(kids[0]).origin.length(), 0.08)
		var r: float = spec[1]
		var cs := CollisionShape3D.new()
		if bname == "head":
			var sp := SphereShape3D.new()
			sp.radius = r
			cs.shape = sp
		else:
			var cap := CapsuleShape3D.new()
			cap.radius = r
			cap.height = maxf(length, r * 2.0 + 0.01)
			cs.shape = cap
		cs.position = Vector3(0, length * 0.5, 0)   # the bone points along its Y axis
		pb.add_child(cs)
		if spec[3] == "hinge":
			pb.joint_type = PhysicalBone3D.JOINT_TYPE_HINGE
			pb.set("joint_constraints/angular_limit_enabled", true)
			pb.set("joint_constraints/angular_limit_upper", 0.0)
			pb.set("joint_constraints/angular_limit_lower", -130.0)
		else:
			pb.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
			pb.set("joint_constraints/swing_span", 55.0 if bname != "head" else 40.0)
			pb.set("joint_constraints/twist_span", 30.0)
		sim3d.add_child(pb)
		pb.global_transform = skel.global_transform * skel.get_bone_global_pose(idx)
		_phys_bones[bname] = pb
	if _phys_bones.is_empty():
		sim3d.queue_free()
		return false
	_phys = sim3d
	return true


## Physical bones take the pose the animation has now (they start from it, not from where they were left).
func _sync_phys_bones() -> void:
	var skel := _phys.get_skeleton()
	if skel == null:
		return
	for n: String in _phys_bones:
		var pb: PhysicalBone3D = _phys_bones[n]
		pb.global_transform = skel.global_transform * skel.get_bone_global_pose(skel.find_bone(n))
		pb.linear_velocity = Vector3.ZERO
		pb.angular_velocity = Vector3.ZERO


## Pushes the bodies one physics step later: right after the simulation starts the bodies are not in the physics
## world yet and an impulse would be lost (the old ragdoll then fell like a plank). kicks = [[body, velocity]].
func _push_later(kicks: Array) -> void:
	await get_tree().physics_frame
	for k: Array in kicks:
		var pb: PhysicalBone3D = k[0]
		if is_instance_valid(pb):
			pb.linear_velocity += k[1]


## Partial ragdoll: fully limp for _phys_hold, then the animation takes the part back over _phys_back.
func _advance_phys(dt: float) -> void:
	if _phys_t < 0.0 or _ragdoll:
		return
	_phys_t += dt
	var k := clampf((_phys_t - _phys_hold) / _phys_back, 0.0, 1.0)
	_phys.influence = 1.0 - k * k * (3.0 - 2.0 * k)
	if k >= 1.0:
		_phys.physical_bones_stop_simulation()
		_phys.active = false
		_phys.influence = 1.0
		_phys_t = -1.0


## Step in: rises to 1 at the contact, then returns.
static func _lunge_env(t: float, contact: float) -> float:
	if t <= contact:
		var x := t / contact
		return x * x * (3.0 - 2.0 * x)
	return maxf(0.0, 1.0 - (t - contact) / 0.3) ** 2


## Knockback: out in 0.07 s, back over ~0.8 s.
static func _kb_env(t: float) -> float:
	if t < 0.07:
		var x := t / 0.07
		return 1.0 - (1.0 - x) * (1.0 - x)
	return exp(-(t - 0.07) / 0.22)


func _build_foe(u: Sim.Unit) -> void:
	if _foe_mats.is_empty():
		_foe_mats["dark"] = Field.mat(Color("#2b2d31"), 0.8)
		_foe_mats["cloth"] = Field.mat(Color("#7a3029"), 0.9)
		_foe_mats["skin"] = Field.mat(Color("#9c7a5c"), 0.9)
		_foe_mats["steel"] = Field.mat(Color("#8a9099"), 0.35, 0.8)
		_foe_mats["wood"] = Field.mat(Color("#7a5230"), 0.9)
	body = Node3D.new()
	add_child(body)
	Field.box(body, Vector3(0.40, 0.80, 0.22), Vector3(0, 0.40, 0), _foe_mats["dark"])
	Field.box(body, Vector3(0.50, 0.62, 0.30), Vector3(0, 1.10, 0), _foe_mats["cloth"])
	Field.box(body, Vector3(0.26, 0.28, 0.26), Vector3(0, 1.56, 0), _foe_mats["skin"])
	Field.box(body, Vector3(0.34, 0.12, 0.34), Vector3(0, 1.74, 0), _foe_mats["cloth"])
	if u.ranged:
		Field.box(body, Vector3(0.04, 1.1, 0.04), Vector3(-0.34, 1.15, 0.14), _foe_mats["wood"], Vector3(0, 0, 0.15))
	elif u.vs_mounted > 1.0:
		# spearman: a long spear tilted forward and a metal helmet
		Field.box(body, Vector3(0.05, 0.05, 2.6), Vector3(0.3, 1.2, 0.7), _foe_mats["wood"], Vector3(-0.12, 0, 0))
		Field.box(body, Vector3(0.08, 0.08, 0.25), Vector3(0.3, 1.35, 1.98), _foe_mats["steel"], Vector3(-0.12, 0, 0))
		Field.box(body, Vector3(0.32, 0.14, 0.32), Vector3(0, 1.76, 0), _foe_mats["steel"])
	else:
		Field.box(body, Vector3(0.05, 0.9, 0.05), Vector3(0.32, 1.15, 0.14), _foe_mats["steel"], Vector3(0.5, 0, 0))


## Facing: the model looks along +Z, the simulation direction (x, y) is (x, -y) in the world.
static func yaw_for(face: Vector2) -> float:
	return atan2(face.x, -face.y)


func sync(u: Sim.Unit, delta: float, sim_running: bool, time_scale: float) -> void:
	visible = not u.fled
	if u.fled or _ragdoll:
		return   # the ragdoll is already driven by physics
	var ts := delta * time_scale if sim_running else 0.0   # battle time of this frame (stands in a pause)
	_clock += ts
	_walking = u.moving
	var frozen := _freeze_t > 0.0
	_freeze_t = maxf(0.0, _freeze_t - ts)
	var lunge := 0.0
	if _lunge_t >= 0.0:
		if not frozen:
			_lunge_t += ts
		lunge = _lunge_dist * _lunge_env(_lunge_t, _lunge_contact)
		if _lunge_t > _lunge_contact + 0.35:
			_lunge_t = -1.0
	elif u.atk > 0.0 and not event_driven:
		lunge = sin(u.atk / 0.25 * PI) * 0.3
	var p := u.pos + u.face * lunge
	position = Field.to_world(p, Diorama.ground_y(p) if look_lighting else 0.0)
	if _kb_t >= 0.0:
		if not frozen:
			_kb_t += ts
		position += _kb_dir * _kb_dist * _kb_env(_kb_t)
		if _kb_t > 1.2:
			_kb_t = -1.0
	rotation.y = yaw_for(u.face)
	if _recoil != null:
		_recoil.advance(0.0 if frozen else ts)
	_advance_phys(ts)
	if _contact != null:
		_contact.visible = u.alive()

	if not u.alive():
		if not _ragdoll and not _dead_played:
			_start_ragdoll(u)
		if _ragdoll:
			if palette_mat != null:
				palette_mat.set_shader_parameter("flash", Color(0, 0, 0, 0))
			return
		if anim != null and anim.has_animation(_anim_death):
			# the hero falls with an animation and stays down (last frame)
			if not _dead_played:
				_dead_played = true
				anim.play(_anim_death, 0.08)
			anim.speed_scale = maxf(time_scale, 0.01) if sim_running else 0.0
		else:
			_fall = minf(1.0, _fall + delta * 2.5)
			rotation.x = -_fall * PI * 0.5
			position.y = -_fall * 0.15
			if anim != null:
				anim.pause()
		if palette_mat != null:
			palette_mat.set_shader_parameter("flash", Color(0, 0, 0, 0))
		return

	_sync_mount(u, delta, sim_running, time_scale)
	_sync_stars(u, delta)
	if anim != null and event_driven:
		_sync_down(u, time_scale)
		# a hit HitFx did not show (abilities, fire): a light reaction within the budget
		if sim_running and u.hit > _prev_hit + 0.01 and _clock - _last_impact > 0.15:
			_fight_t = 3.0
			if _recoil != null:
				_recoil.kick(Vector3.RIGHT, 6.0, "torso")
			play_reaction(_anim_hit, time_scale, 0.03, 1)
			_last_impact = _clock
	if anim != null:
		# one-shot animations: attack (triggered by u.atk), hit (triggered by u.hit, only when not attacking)
		if sim_running and not event_driven:
			if u.atk > _prev_atk + 0.01:
				_play_once(_anim_attack, time_scale)
				_fight_t = 3.0
			elif u.hit > _prev_hit + 0.01:
				_fight_t = 3.0
				if _oneshot_t <= 0.0:
					# every other blow lands on the raised shield (tank), the rest are hit reactions
					_hits += 1
					var block := _anim_block != "" and anim.has_animation(_anim_block) and _hits % 2 == 0
					_play_once(_anim_block if block else _anim_hit, time_scale)
		if sim_running:
			if not frozen:
				_oneshot_t -= delta * time_scale
				if _oneshot_t <= 0.0 and _recover_after != "":
					var rec := _recover_after
					_recover_after = ""
					_play_once(rec, time_scale)   # the blade comes back to guard (attack chains)
			_fight_t -= delta * time_scale
		_prev_atk = u.atk
		_prev_hit = u.hit
		if _oneshot_t > 0.0:
			if not sim_running or frozen:
				anim.speed_scale = 0.0
			else:
				anim.speed_scale = time_scale * _rate
		else:
			var idle_now := _anim_idle
			if _anim_stance != "" and (_fight_t > 0.0 or u.locked or u.taunt_t > 0.0) and anim.has_animation(_anim_stance):
				idle_now = _anim_stance   # fighting: the guard stays up between blows
			var want := _anim_walk if u.moving and sim_running else idle_now
			if anim.current_animation != want and anim.has_animation(want):
				anim.play(want, 0.2)
			if not sim_running:
				anim.speed_scale = 1.0 if want == idle_now else 0.0
			elif want == _anim_walk:
				# a bigger figure (scale from the data) takes longer steps, so its walk plays slower (no sliding feet)
				anim.speed_scale = clampf(u.speed / (_walk_ref * maxf(scale.y, 0.1)), 0.5, 2.2) * time_scale
			else:
				anim.speed_scale = time_scale
			if frozen:
				anim.speed_scale = 0.0

	_heal_flash = maxf(0.0, _heal_flash - delta)
	_flash_t = maxf(0.0, _flash_t - ts)
	if palette_mat != null:
		if _flash_t > 0.0:
			# hit flash: full for the first half, then fades
			var k := clampf(_flash_t / maxf(_flash_len, 0.001) * 2.0, 0.0, 1.0)
			palette_mat.set_shader_parameter("flash", Color(_flash_col.r, _flash_col.g, _flash_col.b, _flash_col.a * k))
		elif u.hit > 0.0:
			palette_mat.set_shader_parameter("flash", Color(1.0, 0.25, 0.2, 0.45))
		elif _heal_flash > 0.0:
			palette_mat.set_shader_parameter("flash", Color(0.4, 1.0, 0.5, _heal_flash))
		else:
			palette_mat.set_shader_parameter("flash", Color(0, 0, 0, 0))
	else:
		var sc := 1.08 if u.hit > 0.0 else 1.0
		body.scale = Vector3.ONE * sc


## Knocked down (the simulation's down_t): falls with the knockback animation and lies on its last frame, gets up
## (A_Tank_UAL_GetUp, sped up to fit) so he stands when the simulation lets him act again.
const ANIM_DOWN := "A_Tank_UAL_Knockback"
const ANIM_GETUP := "A_Tank_UAL_GetUp"
const GETUP_START := 0.9    # s before the end of lying down when the getting up starts


func _sync_down(u: Sim.Unit, time_scale: float) -> void:
	if u.down_t > 0.0 and not _down:
		_down = true
		_getting_up = false
		_recover_after = ""
		_attack_until = -1.0
		_lunge_t = -1.0
		if anim.has_animation(ANIM_DOWN):
			_rate = 1.0
			anim.play(ANIM_DOWN, 0.05)
			anim.speed_scale = time_scale
			_oneshot_t = 999.0   # lies on the last frame until the getting up
	elif _down and not _getting_up and u.down_t <= GETUP_START:
		_getting_up = true
		if anim.has_animation(ANIM_GETUP):
			var length := anim.get_animation(ANIM_GETUP).length
			_play_once(ANIM_GETUP, time_scale, length / maxf(u.down_t, 0.3))
		else:
			_oneshot_t = 0.0
	if _down and u.down_t <= 0.0:
		_down = false
		_getting_up = false
		_react_until = -1.0


## Stunned (not lying or lying): stars circle above the head.
func _sync_stars(u: Sim.Unit, delta: float) -> void:
	var on := u.stun_t > 0.2 and u.alive()
	if not on:
		if _stars != null:
			_stars.visible = false
		return
	if _stars == null:
		_stars = _make_stars()
		add_child(_stars)
	_stars.visible = true
	var lying := _down and not _getting_up
	var want := 0.55 if lying else 2.05
	_stars.position.y = lerpf(_stars.position.y, want, minf(1.0, delta * (3.0 if _getting_up else 12.0)))
	_stars.rotate_y(delta * 4.0)


static var _star_mat: StandardMaterial3D = null


func _make_stars() -> Node3D:
	if _star_mat == null:
		_star_mat = StandardMaterial3D.new()
		_star_mat.albedo_color = Color("#ffe27a")
		_star_mat.emission_enabled = true
		_star_mat.emission = Color("#ffcf3d")
		_star_mat.emission_energy_multiplier = 1.6
		_star_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var root := Node3D.new()
	root.name = "Stars"
	root.position.y = 2.05
	var star := _star_mesh()
	for i in 3:
		var a := TAU * float(i) / 3.0
		var mi := MeshInstance3D.new()
		mi.mesh = star
		mi.material_override = _star_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(cos(a) * 0.32, 0.0, sin(a) * 0.32)
		mi.rotation = Vector3(0.0, -a + PI * 0.5, 0.0)
		root.add_child(mi)
	return root


static var _star_shape: ArrayMesh = null


## A flat five-pointed star (both sides), 0.17 m across.
static func _star_mesh() -> ArrayMesh:
	if _star_shape != null:
		return _star_shape
	var verts := PackedVector3Array()
	var pts: Array[Vector3] = []
	for i in 10:
		var r := 0.085 if i % 2 == 0 else 0.036
		var a := PI * 0.5 + TAU * float(i) / 10.0
		pts.append(Vector3(cos(a) * r, sin(a) * r, 0.0))
	for i in 10:
		var p0: Vector3 = pts[i]
		var p1: Vector3 = pts[(i + 1) % 10]
		verts.append_array([Vector3.ZERO, p0, p1, Vector3.ZERO, p1, p0])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	_star_shape = ArrayMesh.new()
	_star_shape.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _star_shape


## Staggered without a blow of its own shown (a rider thrown in the saddle, a heavy commander): a strong flinch.
func stagger(time_scale: float) -> void:
	if _recoil != null:
		_recoil.kick(Vector3.RIGHT, 18.0, "torso")
	play_reaction(_anim_hit, time_scale, 0.0, 2)
	if _mount_anim != null and _mount_anim.has_animation(_mount_names["hit"]):
		_mount_hit_t = _mount_anim.get_animation(_mount_names["hit"]).length
		_mount_anim.play(_mount_names["hit"], 0.05)


## Is the unit lying on the ground (for hits on the downed)?
func is_down() -> bool:
	return _down


## Death as a ragdoll: the hero gets physics bones and falls according to where the blow came from.
## An enemy without a model (blocky figure) falls as one rigid body. When that is not possible, the death animation stays.
func _start_ragdoll(u: Sim.Unit) -> void:
	var push := Vector3(-u.face.x, 0.0, u.face.y)   # backwards from the direction he faced (towards the enemy)
	if _death_push != Vector3.ZERO:
		push = _death_push   # the last blow knows where it came from (hit feel)
	if _recoil != null:
		_recoil.active = false
	if _figure != null:
		_ragdoll = _knight_ragdoll(push)
		if _mount_anim != null and _mount_anim.has_animation(_mount_names["death"]):
			_mount_anim.play(_mount_names["death"], 0.1)   # the horse falls on its side, the rider falls off
			_mount_anim.speed_scale = 1.0
	else:
		_ragdoll = _foe_ragdoll(push)


func _knight_ragdoll(push: Vector3) -> bool:
	if not _ensure_phys():
		return false
	if _phys_t >= 0.0:
		_phys.physical_bones_stop_simulation()
		_phys_t = -1.0
	_sync_phys_bones()   # the fall starts from the pose the animation has right now
	if anim != null:
		anim.pause()
		anim.active = false
	_phys.active = true
	_phys.influence = 1.0
	_phys.physical_bones_start_simulation()
	# the struck part takes the blow, the rest follows less: the body falls the way the blow went
	var lead: Dictionary = PHYS_ZONES.get(_death_zone, PHYS_ZONES["torso"])
	var kicks: Array = []
	for n: String in _phys_bones:
		var pb: PhysicalBone3D = _phys_bones[n]
		var w := 0.45 if n.begins_with("spine") or n == "pelvis" or n == "head" else 0.25
		if lead.has(n):
			w = maxf(w, float(lead[n]))
		kicks.append([pb, (push * 3.5 * w + Vector3(0, 0.6, 0))])
	_push_later(kicks)
	return true


func _foe_ragdoll(push: Vector3) -> bool:
	if body == null:
		return false
	var rb := RigidBody3D.new()
	rb.collision_layer = RAGDOLL_LAYER
	rb.collision_mask = 1
	rb.mass = 30.0
	rb.angular_damp = 2.0
	rb.linear_damp = 0.4
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(0.5, 1.75, 0.3)
	cs.shape = bx
	cs.position = Vector3(0, 0.88, 0)
	rb.add_child(cs)
	var gt := body.global_transform
	remove_child(body)
	rb.add_child(body)
	rb.top_level = true   # moving the unit node must not pull the body back
	add_child(rb)
	rb.global_transform = gt
	body.transform = Transform3D.IDENTITY
	_foe_body = rb
	# a push backwards and up at the head: the figure topples over
	# velocity instead of an impulse: the body is not in the physics world yet, an impulse would be lost
	rb.linear_velocity = push * 1.2 + Vector3(0, 0.6, 0)
	rb.angular_velocity = Vector3.UP.cross(push).normalized() * 3.5
	return true


func flash_heal() -> void:
	_heal_flash = 0.5
