extends SceneTree
## Sound mix (scripts/battle/sfx.gd): buses with a compressor and a limiter, budget per category with the least
## important pushed out, merging of blows that land together, variants never twice in a row, silent priority,
## no deep bass on the small sounds, the sound of the fight rising and falling with the fighting.
## Run: godot --headless --path . --script res://tests/sfx_mix.gd

const Sfx := preload("res://scripts/battle/sfx.gd")
const HitFx := preload("res://scripts/battle/hit_fx.gd")

var fails: Array = []


func _initialize() -> void:
	_run()


func _check(ok: bool, what: String) -> void:
	print("%s: %s" % [what, "OK" if ok else "CHYBA"])
	if not ok:
		fails.append(what)


func _new_sfx() -> Sfx:
	var s := Sfx.new()
	s.cfg = (HitFx.load_cfg().get("sound", {}) as Dictionary).duplicate(true)
	root.add_child(s)
	return s


func _run() -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	await process_frame
	cam.look_at_from_position(Vector3(0, 20, 30), Vector3.ZERO)
	cam.make_current()
	var s := _new_sfx()
	var bi := AudioServer.get_bus_index(Sfx.BUS)
	_check(bi >= 0 and AudioServer.get_bus_effect_count(bi) >= 2, "Sběrnice SFX s kompresorem a limiterem")
	_check(AudioServer.get_bus_index(Sfx.BUS_SMALL) >= 0 and AudioServer.get_bus_send(AudioServer.get_bus_index(Sfx.BUS_SMALL)) == Sfx.BUS, "Sběrnice drobných zvuků vede do SFX")
	# ten blows in one frame, far apart (no merging): at most the budget plays
	var budget := int((s.cfg.get("budget", {}) as Dictionary).get("impact", 4))
	for i in 10:
		s.play("cut", Vector3(i * 10.0 - 45.0, 0, 0), 1)
	_check(s.playing_count("impact") <= budget, "Rozpočet: nejvýš %d zásahů naráz (%d)" % [budget, s.playing_count("impact")])
	_check(s.dropped >= 10 - budget, "Rozpočet: méně důležité zásahy se zahodí (%d)" % s.dropped)
	# a more important one pushes out the least important
	var ok := s.play("cut_heavy", Vector3(0, 0, 0), 5)
	_check(ok and s.playing_count("impact") <= budget, "Priorita: smrt hrdiny vytlačí méně důležitý zvuk")
	# merging: the same category in the same spot within merge_ms becomes one sound
	var s2 := _new_sfx()
	s2.play("cut", Vector3.ZERO, 2)
	s2.play("cut", Vector3(1, 0, 0), 2)
	_check(s2.merged == 1 and s2.playing_count("impact") == 1, "Slévání: dvě rány v jednu chvíli = jeden zvuk")
	# silent priority
	_check(not s2.play("whoosh", Vector3.ZERO, -1), "Švih s prioritou -1 nehraje")
	# variants never twice in a row
	var last: AudioStream = null
	var repeat := false
	for i in 30:
		var st := s2._pick("cut")
		if st == last:
			repeat = true
		last = st
	_check(not repeat and (s2._streams["cut"] as Array).size() >= 3, "Varianty: nikdy dvakrát stejná za sebou")
	# the sound of the fight follows how many fight; the small sounds lose their deep bass
	var si := AudioServer.get_bus_index(Sfx.BUS_SMALL)
	var has_hp := false
	for k in AudioServer.get_bus_effect_count(si):
		if AudioServer.get_bus_effect(si, k) is AudioEffectHighPassFilter:
			has_hp = true
	_check(has_hp, "Drobné zvuky bez hlubokých basů (high-pass)")
	s2.bed_target = 1.0
	for i in 60:
		await process_frame
		s2._process(1.0 / 60.0)
	_check(s2._bed.playing and s2._bed_level > 0.5, "Vřava: s bojem zesílí (%.2f)" % s2._bed_level)
	s2.bed_target = 0.0
	for i in 240:
		s2._process(1.0 / 60.0)
	_check(not s2._bed.playing, "Vřava: bez boje utichne")
	print("VÝSLEDEK: %s" % ("OK" if fails.is_empty() else "CHYBA " + ", ".join(fails)))
	quit(0 if fails.is_empty() else 1)
