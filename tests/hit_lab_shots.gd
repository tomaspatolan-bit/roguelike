extends SceneTree
## Hit lab (Sandbox > Hit lab): the lab loads, the tank strikes in each tier and every layer shows at the contact
## (hitstop, flash, trail, sparks, recoil, knockback, kill with a ragdoll along the blow, block on the shield,
## battle camera, all layers off), hit zones (each zone forced: zone recoil, head reaction), the physical hit
## (partial ragdoll that blends back), the fall that moves at once (not a stiff plank) and the tank's attack chain
## A -> B -> C with its recovery. Snapshots of the moments around the contact, in slow motion.
## Run (with a window): godot --path . --script res://tests/hit_lab_shots.gd -- <folder>

const HitLab := preload("res://scripts/sandbox/hit_lab.gd")

var out_dir := ""
var lab: Node3D
var fails: Array = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
		DirAccess.make_dir_recursive_absolute(out_dir)
	lab = HitLab.new()
	root.add_child(lab)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## Waits `t` s of lab time (slow motion counts).
func _wait(t: float) -> void:
	await create_timer(t, true, false, false).timeout


func _shot(name: String) -> void:
	if out_dir != "" and DisplayServer.get_name() != "headless":
		root.get_texture().get_image().save_png(out_dir.path_join("hit_%s.png" % name))
		print("Snímek: hit_%s.png" % name)


func _check(ok: bool, what: String) -> void:
	print("%s: %s" % [what, "OK" if ok else "CHYBA"])
	if not ok:
		fails.append(what)


func _foe() -> Node3D:
	return lab.get("foe_view")


func _tank() -> Node3D:
	return lab.get("tank_view")


## One strike of a tier, snapshots before, at and after the contact.
func _strike_tier(tier: String, cam: String) -> void:
	lab.set("mode", tier)
	lab.call("set_camera", cam)
	await _wait(0.6)
	var fx: Node = lab.get("fx")
	var c: float = fx.call("contact_time", _tank(), String(lab.get("attack_anim")))
	lab.call("strike")
	await _wait(c - 0.05)
	await _shot("%s_%s_1_pred" % [tier, cam])
	await _wait(0.06)   # just after the contact: inside the hitstop
	await _frames(1)
	var foe := _foe()
	_check(float(foe.get("_flash_t")) > 0.0 or not fx.on["flash"], "%s: flash při kontaktu" % tier)
	_check(float(foe.get("_freeze_t")) > 0.0 or float(fx.call("tier", tier).get("hitstop", 0.0)) <= 0.0, "%s: hitstop při kontaktu" % tier)
	_check(not (fx.get("_trails") as Array).is_empty(), "%s: stopa meče" % tier)
	var parts := fx.find_children("*", "CPUParticles3D", true, false)
	_check(not parts.is_empty(), "%s: jiskry" % tier)
	await _shot("%s_%s_2_kontakt" % [tier, cam])
	# the largest flinch over the next 0.15 s (one sample could fall between frames)
	var rc: Object = foe.get("_recoil")
	var peak := 0.0
	var until := Time.get_ticks_msec() + int(0.15 / maxf(Engine.time_scale, 0.01) * 1000.0)
	while Time.get_ticks_msec() < until:
		await process_frame
		if rc != null:
			peak = maxf(peak, absf(float(rc.call("angle"))))
	if tier != "kill":
		_check(rc == null or peak > 0.001, "%s: cuknutí páteře (%.1f°)" % [tier, rad_to_deg(peak)])
		_check(float(foe.get("_kb_t")) >= 0.0, "%s: knockback" % tier)
	await _shot("%s_%s_3_po" % [tier, cam])
	await _wait(0.35)
	if tier == "kill":
		_check(bool(foe.get("_ragdoll")), "kill: ragdoll")
		var push: Vector3 = foe.get("_death_push")
		_check(push.z < -0.1, "kill: pád ve směru rány (pryč od tanka)")
	await _shot("%s_%s_4_pozdeji" % [tier, cam])
	await _wait(2.8)


func _run() -> void:
	await _frames(10)
	lab.set("loop", false)
	lab.set("attack_anim", "A_Tank_UAL_Attack")
	await _shot("00_klid")
	_check(_tank() != null and _foe() != null, "Lab: tank a lapka stojí")
	_check((lab.get("fx").get("cfg") as Dictionary).has("tiers"), "Lab: hit_feel.json načtený")
	lab.call("set_speed", 0.25)
	for tier: String in ["normal", "heavy", "kill"]:
		await _strike_tier(tier, "close")
	await _strike_tier("heavy", "side")
	await _strike_tier("heavy", "battle")
	# the brigand strikes back: second blow lands on the shield (clang, no blood)
	lab.call("set_camera", "close")
	lab.set("strikes_back", true)
	lab.set("interval", 1.6)
	lab.set("mode", "normal")
	lab.call("strike")
	await _wait(1.6)
	lab.call("strike")
	await _wait(0.88 + 0.5)
	await _shot("blok_stit")
	lab.set("strikes_back", false)
	# all layers off: the strike still plays, nothing else
	var fx: Node = lab.get("fx")
	for l: String in (fx.get("on") as Dictionary).keys():
		fx.on[l] = false
	await _wait(1.0)
	lab.call("strike")
	await _wait(0.25)
	_check(float(_foe().get("_flash_t")) <= 0.0, "Vrstvy vypnuté: žádný flash")
	await _shot("vypnuto")
	for l: String in (fx.get("on") as Dictionary).keys():
		fx.on[l] = true
	# hit zones: each forced zone lands there and bends that part
	lab.call("set_speed", 0.25)
	lab.call("set_camera", "close")
	lab.set("mode", "normal")
	for z: String in ["head", "torso", "arm_l", "arm_r", "legs"]:
		fx.set("zone_override", z)
		await _wait(0.8)
		var c: float = fx.call("contact_time", _tank(), "A_Tank_UAL_Attack")
		lab.call("strike")
		await _wait(c + 0.06)
		_check(String(fx.get("last_zone")) == z, "Zóna %s: zásah tam dopadl" % z)
		var rc: Object = _foe().get("_recoil")
		_check(rc != null and (rc.get("bones") as Array).size() > 0 and absf(float(rc.call("angle"))) > 0.001, "Zóna %s: cuknutí té části" % z)
		if z == "head":
			var an: AnimationPlayer = _foe().get("anim")
			_check(an.current_animation == "A_Tank_UAL_HitHead", "Zóna hlava: reakce Hit_Head")
		await _shot("zona_%s" % z)
	# the blade decides by itself: the zone is one of the five
	fx.set("zone_override", "")
	await _wait(0.8)
	lab.call("strike")
	await _wait(0.3)
	_check(String(fx.get("last_zone")) in ["head", "torso", "arm_l", "arm_r", "legs"], "Zóna podle čepele: %s" % String(fx.get("last_zone")))
	# physical hit (heavy): the struck part goes limp and comes back
	lab.set("mode", "heavy")
	fx.set("zone_override", "head")
	await _wait(1.6)
	lab.call("strike")
	await _wait(0.22 + 0.06)
	_check(float(_foe().get("_phys_t")) >= 0.0, "Fyzika zásahu: hlava povolila")
	await _shot("fyzika_hlava")
	await _wait(1.2)
	_check(float(_foe().get("_phys_t")) < 0.0 and not bool(_foe().get("_ragdoll")), "Fyzika zásahu: vrátila se do animace")
	await _shot("fyzika_po")
	fx.set("zone_override", "arm_r")
	await _wait(0.5)
	lab.call("strike")
	await _wait(0.3)
	await _shot("fyzika_paze")
	await _wait(1.5)
	# the fall moves at once: the struck part flies, the body is not a stiff plank
	lab.set("mode", "kill")
	fx.set("zone_override", "head")
	await _wait(0.5)
	lab.call("strike")
	await _wait(0.22 + 0.15 + 0.12)
	var pbs: Dictionary = _foe().get("_phys_bones")
	var hv := 0.0
	var lv := 0.0
	if pbs.has("head"):
		hv = (pbs["head"] as PhysicalBone3D).linear_velocity.length()
	if pbs.has("calf_l"):
		lv = (pbs["calf_l"] as PhysicalBone3D).linear_velocity.length()
	_check(hv > 1.0, "Pád: hlava letí hned po ráně (%.1f m/s)" % hv)
	_check(hv > lv, "Pád: zasažená hlava rychlejší než nohy (%.1f > %.1f)" % [hv, lv])
	await _shot("pad_hlava")
	await _wait(3.0)
	fx.set("zone_override", "")
	# knockdown: falls, lies with stars above, gets up
	lab.set("mode", "knockdown")
	lab.set("attack_anim", "A_Tank_UAL_Attack")
	await _wait(0.6)
	lab.call("strike")
	await _wait(0.22 + 0.5)
	var st: Node3D = _foe().get("_stars")
	_check(bool(_foe().get("_down")) and st != null and st.visible, "Knockdown: leží a nad hlavou hvězdičky")
	await _shot("knockdown_lezi")
	await _wait(1.0)
	_check(bool(_foe().get("_getting_up")), "Knockdown: vstává")
	await _shot("knockdown_vstava")
	await _wait(1.0)
	_check(not bool(_foe().get("_down")), "Knockdown: zase stojí")
	# attack chain A -> B -> C, the third is heavy, recovery after A
	lab.set("mode", "cycle")
	lab.set("attack_anim", "chain")
	lab.call("reset")
	await _wait(1.0)
	var names: Array = []
	for i in 3:
		lab.call("strike")
		await _wait(0.62)
		names.append(String(lab.get("last")))
		if i == 0:
			var an2: AnimationPlayer = _tank().get("anim")
			_check(an2.current_animation == "A_Tank_UAL_Attack_A_Rec", "Řada: po úderu A dokončení A_Rec (%s)" % an2.current_animation)
		await _wait(0.5 if i < 2 else 0.3)
	await _shot("rada_c")
	_check(names[0].contains("(A_Tank_UAL_Attack,") and names[1].contains("Attack_B") and names[2].contains("Attack_C"), "Řada: A, B, C (%s)" % ", ".join(names))
	_check(names[2].begins_with("heavy") or names[2].begins_with("kill"), "Řada: třetí úder je heavy")
	await _wait(2.0)
	# loop at full speed for a while: cycle through all tiers, the foe respawns after the kill
	lab.call("set_speed", 1.0)
	lab.set("mode", "cycle")
	lab.set("loop", true)
	await _wait(12.0)
	_check(int(lab.get("strikes")) >= 6, "Smyčka: aspoň 6 úderů (%d)" % int(lab.get("strikes")))
	_check(_foe() != null and not bool(_foe().get("_ragdoll")) or bool(lab.get("_foe_dead")), "Smyčka: lapka po smrti znovu stojí")
	var txt := JSON.stringify(fx.get("cfg"), "\t", false)
	_check(JSON.parse_string(txt) is Dictionary, "Uložení: JSON se dá zapsat a přečíst")
	lab.call("set_speed", 1.0)
	print("VÝSLEDEK: %s" % ("OK" if fails.is_empty() else "CHYBA " + ", ".join(fails)))
	quit(0 if fails.is_empty() else 1)
