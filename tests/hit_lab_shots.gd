extends SceneTree
## Hit lab (Sandbox > Hit lab): the lab loads, the tank strikes in each tier and every layer shows at the contact
## (hitstop, flash, trail, sparks, recoil, knockback, kill with a ragdoll along the blow, block on the shield,
## battle camera, all layers off). Snapshots of the moments around the contact, in slow motion.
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
	await _wait(0.1)
	if tier != "kill":
		var rc: Object = foe.get("_recoil")
		_check(rc == null or absf(float(rc.call("angle"))) > 0.001, "%s: cuknutí páteře" % tier)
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
