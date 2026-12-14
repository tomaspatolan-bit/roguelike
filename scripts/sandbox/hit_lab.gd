extends Node3D
## Hit lab (sandbox, testing tool): the tank strikes a brigand over and over on The River Bridge, so the feel of
## one hit can be tuned in isolation: hitstop, flash, reaction, spine recoil, knockback, step in, slash trail,
## sparks, blood, stain, camera shake, sound. Each layer switches off; the numbers of the tier being edited are
## sliders; Save writes data/hit_feel.json, which the battle reads. Visual only, the simulation is not stepped.
##
## Keys: Space = one strike, P = pause, 1-4 = speed 0.1 / 0.25 / 0.5 / 1, Esc = back.

const Sim := preload("res://scripts/sim/battle_sim.gd")
const Field := preload("res://scripts/battle/battlefield.gd")
const UnitView := preload("res://scripts/battle/unit_view.gd")
const HitFx := preload("res://scripts/battle/hit_fx.gd")
const UI := preload("res://scripts/ui/ui_theme.gd")

signal back_pressed

const SCENARIO := "most_pres_reku"
const TANK_POS := Vector2(0.0, -3.2)
const FOE_GAP := 1.45                      # distance of the brigand from the tank (m), within the tank's reach
const MODES := [["cycle", "Cycle: normal, normal, heavy … kill"], ["normal", "Normal only"], ["heavy", "Heavy only"], ["knockdown", "Knockdown (lies, stars, gets up)"], ["kill", "Kill only"]]
const DOWN_TIME := 1.8                     # knockdown in the lab: as long as a Charge with Crushing Charge
const CYCLE := ["normal", "normal", "heavy", "normal", "normal", "heavy", "kill"]
const SPEEDS := [0.1, 0.25, 0.5, 1.0]
const REACTIONS := ["zone", "", "A_Tank_UAL_Hit", "A_Tank_UAL_HitHead", "A_Knight_Hit", "A_Tank_UAL_Knockback"]
const ZONE_PICKS := [["", "Zone: where the blade lands"], ["random", "Zone: random"], ["head", "Zone: head"], ["torso", "Zone: torso"], ["arm_l", "Zone: left arm"], ["arm_r", "Zone: right arm"], ["legs", "Zone: legs"]]
const LAYER_NAMES := {"hitstop": "Hitstop", "flash": "Flash", "reaction": "Reaction anim", "recoil": "Zone recoil", "physics": "Physics hit", "knockback": "Knockback", "lunge": "Step in", "trail": "Slash trail", "sparks": "Sparks", "blood": "Blood", "stain": "Ground stain", "shake": "Camera shake", "sound": "Sound"}
## Sliders of the tier being edited: key, label, min, max, step, unit shown (ms = seconds shown as ms)
const TIER_SLIDERS := [
	["hitstop", "Hitstop", 0.0, 0.3, 0.005, "ms"], ["flash", "Flash", 0.0, 0.25, 0.005, "ms"],
	["reaction_from", "Reaction from", 0.0, 0.25, 0.005, "ms"], ["recoil", "Spine recoil", 0.0, 35.0, 0.5, "°"],
	["knockback", "Knockback", 0.0, 1.5, 0.01, "m"], ["sparks", "Sparks", 0.0, 60.0, 1.0, ""],
	["blood", "Blood drops", 0.0, 40.0, 1.0, ""], ["stain", "Stain size", 0.0, 1.2, 0.05, "m"],
	["shake", "Shake", 0.0, 1.0, 0.01, ""], ["slowmo", "Slow-mo (unused)", 0.0, 0.5, 0.01, "s"],
	["ragdoll_push", "Fall push", 0.0, 15.0, 0.25, "m/s"],
	["phys_push", "Physics push", 0.0, 10.0, 0.1, "m/s"], ["phys_hold", "Physics limp", 0.0, 0.4, 0.01, "ms"],
	["phys_back", "Physics return", 0.05, 1.0, 0.01, "ms"],
]

var sim: Sim
var data: Dictionary
var field_root: Node3D
var cam: Camera3D
var outline: MeshInstance3D
var fx: HitFx
var tank_id := ""
var foe_id := ""
var foe_key := "lapka"
var tank_view: UnitView
var foe_view: UnitView
var mode := "cycle"
var attack_anim := "chain"                 # "chain" = the tank's attack chain from the data, otherwise one animation
var interval := 1.1                        # the tank attacks every 1.1 s in battle (cd)
var speed := 1.0
var paused := false
var loop := true
var strikes_back := false
var edit_tier := "normal"
var cam_mode := "close"
var strikes := 0                           # tank strikes so far (cycle position)
var chains_done := 0                       # finished attack chains (every third ends with a kill in the cycle)
var last := ""                             # what the last strike was (info, test)
var _next := 0.4                           # time to the next tank strike
var _pending: Array = []                   # [time left, Callable] in lab time
var _foe_dead := false
var _foe_turn := 0
var _sliders: Dictionary = {}              # key -> [HSlider, value Label, unit]
var _reaction_pick: OptionButton
var _info: Label
var _saved: Label
var _yaw := 0.0
var _pitch := 0.0
var _dist := 6.0
var _target := Vector3.ZERO
var _drag := false


func _ready() -> void:
	cam = Camera3D.new()
	cam.fov = 40.0
	cam.far = 200.0
	add_child(cam)
	cam.make_current()
	fx = HitFx.new()
	add_child(fx)
	_build_world()
	_build_panel()
	set_camera(cam_mode)


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _build_world() -> void:
	data = Sim.load_data(SCENARIO)
	data["scenario"]["look"] = "morning"
	field_root = Node3D.new()
	add_child(field_root)
	Field.build(field_root, data["scenario"], data["units"].get("camera", {}))
	UnitView.look_lighting = true
	_clear_props()
	outline = Field.Diorama.attach_outline(cam)
	var st := Sim.default_setup(data)
	st["sandbox"] = {"no_foes": true, "foes_idle": true, "endless": true}
	sim = Sim.new(data, st, 1)
	for k in sim.knights():
		if k.key == "tank":
			tank_id = k.id
		else:
			k.fled = true   # only the tank stands in the lab (fled units are hidden and never synced)
	var tu := sim.by_id(tank_id)
	tu.pos = TANK_POS
	tu.home = TANK_POS
	tu.face = Vector2(0, 1)
	tank_view = UnitView.new()
	tank_view.event_driven = true   # as in battle: reactions with priorities, lying down from down_t
	tank_view.setup(tu)
	add_child(tank_view)
	_spawn_foe()


## Trees, bushes and rocks around the pair are hidden so they never block the camera.
func _clear_props() -> void:
	for n in field_root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var gp := mi.global_position
		var big := mi.get_aabb().size.length() * mi.global_transform.basis.get_scale().x > 8.0
		if not big and absf(gp.x) < 7.0 and gp.z > -1.5 and gp.z < 9.0:
			mi.visible = false


func _spawn_foe() -> void:
	if foe_view != null:
		foe_view.queue_free()
		foe_view = null
	var p := TANK_POS + Vector2(0, FOE_GAP)
	foe_id = sim.sandbox_spawn(foe_key, p)
	var fu := sim.by_id(foe_id)
	fu.pos = p
	fu.home = p
	fu.face = Vector2(0, -1)
	sim.events.clear()
	foe_view = UnitView.new()
	foe_view.event_driven = true
	foe_view.setup(fu)
	add_child(foe_view)
	_foe_dead = false


func _process(delta: float) -> void:
	var ld := delta   # lab time (Engine.time_scale already applied)
	if not paused:
		for i in range(_pending.size() - 1, -1, -1):
			_pending[i][0] -= ld
			if _pending[i][0] <= 0.0:
				var cb: Callable = _pending[i][1]
				_pending.remove_at(i)
				cb.call()
		if loop:
			_next -= ld
			if _next <= 0.0:
				_next = interval
				strike()
	var tu := sim.by_id(tank_id)
	if foe_view != null and not paused:
		var fu := sim.by_id(foe_id)
		fu.down_t = maxf(0.0, fu.down_t - delta)   # the simulation is not stepped: the lab counts the knockdown down
		fu.stun_t = maxf(0.0, fu.stun_t - delta)
	tank_view.sync(tu, delta, not paused, 1.0)
	if foe_view != null:
		foe_view.sync(sim.by_id(foe_id), delta, not paused, 1.0)
	_apply_cam()
	var sh := fx.shake_offset(delta if not paused else 0.0)
	var off: Vector2 = sh[0]
	cam.h_offset = off.x
	cam.v_offset = off.y
	cam.rotate_object_local(Vector3(0, 0, 1), deg_to_rad(float(sh[1])))


func _later(t: float, cb: Callable) -> void:
	_pending.append([t, cb])


## One strike of the tank: the attack plays, the blade lands at the contact time and the chosen tier hits.
func strike() -> void:
	if _foe_dead or foe_view == null:
		return
	var ch := fx.chain("tank")
	var attacks: Array = ch.get("attacks", [])
	var a_name := attack_anim
	var recover := ""
	var heavy_blow := false
	if attack_anim == "chain" and not attacks.is_empty():
		var i := strikes % attacks.size()
		a_name = String(attacks[i])
		recover = String((ch.get("recover", {}) as Dictionary).get(a_name, ""))
		heavy_blow = i + 1 == int(ch.get("heavy_at", 0))
		if i == attacks.size() - 1:
			chains_done += 1
	var tier_name: String = mode
	if mode == "cycle":
		if attack_anim == "chain" and not attacks.is_empty():
			tier_name = "heavy" if heavy_blow else "normal"
			if heavy_blow and chains_done % 3 == 0:
				tier_name = "kill"
		else:
			tier_name = CYCLE[strikes % CYCLE.size()]
	strikes += 1
	var c := fx.attack(tank_view, a_name, 1.0, recover)
	if heavy_blow:
		_next = interval + 0.9   # the big blow gets its follow-through before the chain starts again
	last = "%s (%s, contact %.2f s)" % [tier_name, a_name, c]
	_update_info()
	var knock := tier_name == "knockdown"
	var t := fx.tier("heavy" if knock else tier_name)
	if knock:
		_next = maxf(_next, DOWN_TIME + 0.8)   # lets him get up before the next blow
	_later(c, func() -> void:
		if foe_view == null or _foe_dead:
			return
		var kill := tier_name == "kill"
		fx.impact(tank_view, foe_view, t, 1.0, kill)
		if knock:
			var fu := sim.by_id(foe_id)
			fu.down_t = DOWN_TIME
			fu.stun_t = DOWN_TIME
		last += " · " + fx.last_zone
		_update_info()
		if kill:
			_foe_dead = true
			var hs := float(t.get("hitstop", 0.0)) if fx.on["hitstop"] else 0.0
			_later(hs, func() -> void: sim.by_id(foe_id).hp = 0.0)   # falls after the hitstop
			_later(hs + 2.6, _spawn_foe))
	if strikes_back:
		_later(interval * 0.55, _foe_strike)


## The brigand strikes back: every other blow lands on the tank's shield (clang, sparks, no blood).
func _foe_strike() -> void:
	if _foe_dead or foe_view == null:
		return
	_foe_turn += 1
	var a_name := foe_view.attack_name()
	var c := fx.attack(foe_view, a_name, 1.0)
	var blocked := _foe_turn % 2 == 0
	var t := (fx.tier("normal") as Dictionary).duplicate()
	if blocked:
		var b := String(tank_view.get("_anim_block"))
		t["reaction"] = b if b != "" else "A_Tank_UAL_Hit"
		t["reaction_from"] = 0.0
	_later(c, func() -> void:
		if foe_view != null and not _foe_dead:
			fx.impact(foe_view, tank_view, t, 1.0, false, blocked))


func set_speed(s: float) -> void:
	speed = s
	Engine.time_scale = s


func set_paused(p: bool) -> void:
	paused = p
	Engine.time_scale = 0.0 if p else speed
	_update_info()


func reset() -> void:
	fx.clear_stains()
	_pending.clear()
	strikes = 0
	chains_done = 0
	_foe_turn = 0
	_next = 0.4
	_spawn_foe()


## Camera presets: battle (the game's angle and closest zoom), close (3/4 from the front), side (the blade's plane).
func set_camera(m: String) -> void:
	cam_mode = m
	var mid := Field.to_world(TANK_POS + Vector2(0, FOE_GAP * 0.5))
	match m:
		"battle":
			var c: Dictionary = data["units"].get("camera", {})
			var z: Array = c.get("zoom", [24.0, 36.0])
			_yaw = deg_to_rad(float(c.get("yaw", 25.0)))
			_pitch = deg_to_rad(float(c.get("pitch", 48.0)))
			_dist = float(z[0])
			_target = mid
		"side":
			_yaw = deg_to_rad(90.0)
			_pitch = deg_to_rad(6.0)
			_dist = 4.2
			_target = mid + Vector3(0, 1.0, 0)
		_:
			_yaw = deg_to_rad(105.0)
			_pitch = deg_to_rad(14.0)
			_dist = 5.2
			_target = mid + Vector3(0, 1.0, 0)
	_apply_cam()


func _apply_cam() -> void:
	var off := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch)) * _dist
	cam.look_at_from_position(_target + off, _target, Vector3.UP)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		match (event as InputEventKey).keycode:
			KEY_SPACE:
				strike()
			KEY_P:
				set_paused(not paused)
			KEY_1:
				set_speed(0.1)
			KEY_2:
				set_speed(0.25)
			KEY_3:
				set_speed(0.5)
			KEY_4:
				set_speed(1.0)
			KEY_ESCAPE:
				back_pressed.emit()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			_drag = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_dist = clampf(_dist * 0.9, 1.5, 60.0)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_dist = clampf(_dist * 1.1, 1.5, 60.0)
	elif event is InputEventMouseMotion and _drag:
		var mm := event as InputEventMouseMotion
		_yaw -= mm.relative.x * 0.008
		_pitch = clampf(_pitch + mm.relative.y * 0.006, deg_to_rad(-5.0), deg_to_rad(85.0))


# ---------------------------------------------------------------- saving

## Writes the tuned numbers to data/hit_feel.json (the battle reads them); when the project folder is read-only
## (exported game), to user://hit_feel.json. Returns the path written, or "".
func save() -> String:
	var txt := JSON.stringify(fx.cfg, "\t", false)
	for path: String in [HitFx.CFG_PATH, "user://hit_feel.json"]:
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f != null:
			f.store_string(txt + "\n")
			f.close()
			return path
	return ""


func reload() -> void:
	fx.cfg = HitFx.load_cfg()
	fx.sfx.cfg = fx.cfg.get("sound", {})
	_refresh_sliders()


# ---------------------------------------------------------------- panel

func _build_panel() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var p := PanelContainer.new()
	p.theme = UI.make_theme()
	p.add_theme_stylebox_override("panel", UI.panel_box(12, UI.BATTLE))
	p.position = Vector2(12, 12)
	layer.add_child(p)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(340, minf(get_viewport().get_visible_rect().size.y - 40.0, 1000.0))
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 5)
	sc.add_child(v)
	v.add_child(UI.eyebrow("Sandbox", UI.OATH, 12))
	v.add_child(UI.title("Hit lab", 20))
	v.add_child(UI.label("Space strike · P pause · 1–4 speed · right mouse rotate · wheel zoom", 12, UI.TEXT_MUTED, true))

	# what happens
	var row := HBoxContainer.new()
	var strike_b := _button("Strike", strike)
	row.add_child(strike_b)
	var lp := CheckBox.new()
	lp.text = "Loop"
	lp.button_pressed = loop
	lp.toggled.connect(func(x: bool) -> void: loop = x)
	row.add_child(lp)
	var pb := CheckBox.new()
	pb.text = "Pause"
	pb.toggled.connect(set_paused)
	row.add_child(pb)
	row.add_child(_button("Reset", reset))
	v.add_child(row)
	var mo := OptionButton.new()
	for m: Array in MODES:
		mo.add_item(String(m[1]))
		mo.set_item_metadata(mo.item_count - 1, m[0])
	mo.item_selected.connect(func(i: int) -> void:
		mode = String(mo.get_item_metadata(i))
		strikes = 0)
	v.add_child(mo)
	var at := OptionButton.new()
	for a: Array in [["chain", "Attack: chain A → B → C (heavy C)"], ["A_Tank_UAL_Attack", "Attack: A only"], ["A_Tank_UAL_Attack_B", "Attack: B only"], ["A_Tank_UAL_Attack_C", "Attack: C only"]]:
		at.add_item(String(a[1]))
		at.set_item_metadata(at.item_count - 1, a[0])
	at.item_selected.connect(func(i: int) -> void:
		attack_anim = String(at.get_item_metadata(i))
		strikes = 0)
	v.add_child(at)
	var zp := OptionButton.new()
	for z: Array in ZONE_PICKS:
		zp.add_item(String(z[1]))
		zp.set_item_metadata(zp.item_count - 1, z[0])
	zp.item_selected.connect(func(i: int) -> void: fx.zone_override = String(zp.get_item_metadata(i)))
	v.add_child(zp)
	var fo := OptionButton.new()
	var fkeys: Array = (data["units"]["foes"] as Dictionary).keys()
	for k: String in fkeys:
		fo.add_item("Target: " + String(data["units"]["foes"][k].get("name", k)))
		fo.set_item_metadata(fo.item_count - 1, k)
		if k == foe_key:
			fo.select(fo.item_count - 1)
	fo.item_selected.connect(func(i: int) -> void:
		foe_key = String(fo.get_item_metadata(i))
		reset())
	v.add_child(fo)
	var sb := CheckBox.new()
	sb.text = "Brigand strikes back (every other on the shield)"
	sb.toggled.connect(func(x: bool) -> void: strikes_back = x)
	v.add_child(sb)
	v.add_child(_slider_row("Interval", 0.8, 3.0, 0.05, interval, "s", func(x: float) -> void: interval = x))
	var srow := HBoxContainer.new()
	srow.add_child(UI.label("Speed", 13))
	for s: float in SPEEDS:
		srow.add_child(_button("%s×" % str(s), func() -> void: set_speed(s)))
	v.add_child(srow)
	var crow := HBoxContainer.new()
	crow.add_child(UI.label("Camera", 13))
	for c: Array in [["battle", "Battle"], ["close", "Close"], ["side", "Side"]]:
		var cm := String(c[0])
		crow.add_child(_button(String(c[1]), func() -> void: set_camera(cm)))
	v.add_child(crow)

	# layers
	v.add_child(UI.eyebrow("Layers"))
	var grid := GridContainer.new()
	grid.columns = 2
	for l: String in HitFx.LAYERS:
		var cb := CheckBox.new()
		cb.text = String(LAYER_NAMES.get(l, l))
		cb.button_pressed = bool(fx.on.get(l, true))
		cb.add_theme_font_size_override("font_size", 13)
		var key := l
		cb.toggled.connect(func(x: bool) -> void: fx.on[key] = x)
		grid.add_child(cb)
	v.add_child(grid)

	# numbers of one tier
	v.add_child(UI.eyebrow("Tier numbers"))
	var tr := HBoxContainer.new()
	for tn: String in ["normal", "heavy", "kill"]:
		var name_ := tn
		tr.add_child(_button(tn.capitalize(), func() -> void:
			edit_tier = name_
			_refresh_sliders()))
	v.add_child(tr)
	_reaction_pick = OptionButton.new()
	for r: String in REACTIONS:
		_reaction_pick.add_item("Reaction: " + (r if r != "" else "none"))
		_reaction_pick.set_item_metadata(_reaction_pick.item_count - 1, r)
	_reaction_pick.item_selected.connect(func(i: int) -> void:
		_tier_dict()["reaction"] = String(_reaction_pick.get_item_metadata(i)))
	v.add_child(_reaction_pick)
	for s: Array in TIER_SLIDERS:
		var key := String(s[0])
		var setter := func(x: float) -> void: _tier_dict()[key] = int(x) if key in ["sparks", "blood"] else x
		v.add_child(_slider_row(String(s[1]), float(s[2]), float(s[3]), float(s[4]), 0.0, String(s[5]), setter, key))

	# shared numbers
	v.add_child(UI.eyebrow("All tiers"))
	var trl: Dictionary = fx.cfg.get("trail", {})
	var shk: Dictionary = fx.cfg.get("shake", {})
	var snd: Dictionary = fx.cfg.get("sound", {})
	var shared := [
		["Step in", 0.0, 0.7, 0.01, float(fx.cfg.get("lunge", 0.2)), "m", "lunge"],
		["Flash strength", 0.0, 1.0, 0.05, float(fx.cfg.get("flash_alpha", 0.85)), "", "flash_alpha"],
		["Trail life", 0.03, 0.4, 0.01, float(trl.get("life", 0.14)), "ms", "trail.life"],
		["Trail alpha", 0.0, 1.0, 0.05, float(trl.get("alpha", 0.75)), "", "trail.alpha"],
		["Shake max", 0.0, 1.0, 0.01, float(shk.get("max_offset", 0.35)), "m", "shake.max_offset"],
		["Volume", -30.0, 6.0, 1.0, float(snd.get("volume_db", -4.0)), "dB", "sound.volume_db"],
	]
	for e: Array in shared:
		var path := String(e[6])
		var setter := func(x: float) -> void: _set_shared(path, x)
		v.add_child(_slider_row(String(e[0]), float(e[1]), float(e[2]), float(e[3]), float(e[4]), String(e[5]), setter, path))

	var brow := HBoxContainer.new()
	var save_b := _button("Save", func() -> void:
		var path := save()
		_saved.text = ("Saved to " + path) if path != "" else "Could not save")
	UI.primary(save_b, UI.OATH, 14)
	brow.add_child(save_b)
	brow.add_child(_button("Reload file", reload))
	brow.add_child(_button("Clear stains", fx.clear_stains))
	v.add_child(brow)
	_saved = UI.label("", 12, UI.TEXT_MUTED, true)
	v.add_child(_saved)
	_info = UI.label("", 12, UI.TEXT_MUTED, true)
	v.add_child(_info)
	var back := _button("Back to the sandbox", func() -> void: back_pressed.emit())
	v.add_child(back)
	for n in p.find_children("*", "BaseButton", true, false):
		(n as Control).focus_mode = Control.FOCUS_NONE
	for n in p.find_children("*", "Slider", true, false):
		(n as Control).focus_mode = Control.FOCUS_NONE
	_refresh_sliders()
	_update_info()


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 13)
	b.pressed.connect(cb)
	return b


## Label, slider, value. key = where the value lives (tier key, or "group.key" / "key" in the config) for refresh.
func _slider_row(text: String, lo: float, hi: float, step: float, value: float, unit: String, cb: Callable, key: String = "") -> Control:
	var h := HBoxContainer.new()
	var l := UI.label(text, 13)
	l.custom_minimum_size = Vector2(108, 0)
	h.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size = Vector2(120, 0)
	h.add_child(s)
	var vl := UI.label(_fmt(value, unit), 13, UI.TEXT_MUTED)
	vl.custom_minimum_size = Vector2(62, 0)
	h.add_child(vl)
	s.value_changed.connect(func(x: float) -> void:
		vl.text = _fmt(x, unit)
		cb.call(x))
	if key != "":
		_sliders[key] = [s, vl, unit]
	return h


static func _fmt(x: float, unit: String) -> String:
	match unit:
		"ms":
			return "%d ms" % int(round(x * 1000.0))
		"":
			return str(snappedf(x, 0.01))
		_:
			return "%s %s" % [str(snappedf(x, 0.01)), unit]


## Shared number: "key" or "group.key" in the config.
func _set_shared(path: String, x: float) -> void:
	if "." in path:
		var parts := path.split(".")
		if not fx.cfg.has(parts[0]):
			fx.cfg[parts[0]] = {}
		(fx.cfg[parts[0]] as Dictionary)[parts[1]] = x
	else:
		fx.cfg[path] = x


func _tier_dict() -> Dictionary:
	var tiers: Dictionary = fx.cfg.get("tiers", {})
	if not tiers.has(edit_tier):
		tiers[edit_tier] = {}
	return tiers[edit_tier]


## Sliders show the tier being edited (and the shared numbers from the file after Reload).
func _refresh_sliders() -> void:
	var t := _tier_dict()
	for s: Array in TIER_SLIDERS:
		var key := String(s[0])
		if _sliders.has(key):
			var e: Array = _sliders[key]
			(e[0] as HSlider).set_value_no_signal(float(t.get(key, 0.0)))
			(e[1] as Label).text = _fmt(float(t.get(key, 0.0)), String(e[2]))
	for key: String in _sliders.keys():
		if "." in key or key in ["lunge", "flash_alpha"]:
			var val := 0.0
			if "." in key:
				var parts := key.split(".")
				val = float((fx.cfg.get(parts[0], {}) as Dictionary).get(parts[1], 0.0))
			else:
				val = float(fx.cfg.get(key, 0.0))
			var e: Array = _sliders[key]
			(e[0] as HSlider).set_value_no_signal(val)
			(e[1] as Label).text = _fmt(val, String(e[2]))
	if _reaction_pick != null:
		var r := String(t.get("reaction", ""))
		for i in _reaction_pick.item_count:
			if String(_reaction_pick.get_item_metadata(i)) == r:
				_reaction_pick.select(i)
	_update_info()


func _update_info() -> void:
	if _info == null:
		return
	_info.text = "Editing: %s.%s\nLast strike: %s" % [edit_tier, "  PAUSED" if paused else "", last if last != "" else "–"]
