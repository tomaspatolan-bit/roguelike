extends SceneTree
## Battle simulation tests without a window.
## Run: godot --headless --path . --script res://tests/test_battle_sim.gd
## Exit code 0 = all passed, 1 = something failed.

const Sim := preload("res://scripts/sim/battle_sim.gd")
const RUNS := 40
const DT := 1.0 / 30.0

var failures: Array[String] = []


func _init() -> void:
	var data := Sim.load_data()
	if data["units"].is_empty() or data["house"].is_empty() or data["scenario"].is_empty():
		print("FAIL: data se nenačetla")
		quit(1)
		return

	for sid: String in Sim.scenario_list():
		_balance(sid)

	_test_abilities(data)
	_test_ability_limits(data)
	_test_slots(data)
	_test_priest_combat(data)
	_test_passives(data)
	_test_groups(data)
	_test_orders(data)
	_test_target_priority(data)
	_test_morale(data)
	_test_decided(data)
	_test_waves()
	for sid: String in Sim.scenario_list():
		_test_calm(sid)
		_test_mode(sid)
	_test_oath(data)
	_test_oaths_and_stats(data)
	_test_interaction_ratio(data)
	_test_bonds_and_combos(data)
	_test_new_abilities(data)
	_test_new_combos(data)
	# each alternative ability alone (the others default): a clash, a defense and the boss
	for sid: String in ["most_pres_reku", "lesni_ves", "zaverecna_bitva"]:
		for cls: String in data["units"]["knights"]:
			for ab: String in (data["units"]["knights"][cls]["abilities"] as Array).slice(1):
				_alt_balance(sid, cls, ab)
	_test_stand_firm(data)
	var brod := Sim.load_data("brod_a_les")
	_test_terrain(brod)
	_test_retreat_order(brod)
	_test_spears_and_traits(brod)
	_test_pods(brod)
	_test_sandbox(data)
	_test_commanders(data)
	_test_blows(data)

	if failures.is_empty():
		print("OK: všechny testy prošly")
		quit(0)
	else:
		for f in failures:
			print("FAIL: " + f)
		quit(1)


## Scenario balance: without abilities mostly a loss, with abilities mostly a win, 30–180 s, no stalemate.
## The automatic commander (auto_command) leads the squad group by group like a player.
func _balance(sid: String) -> void:
	var data := Sim.load_data(sid)
	var without := _run_batch(data, false)
	var with_ab := _run_batch(data, true)
	print("[%s] Bez schopností: výhry %d/%d, průměrná délka %.0f s" % [sid, without["wins"], RUNS, without["avg_t"]])
	print("[%s] Se schopnostmi: výhry %d/%d, průměrná délka %.0f s, přeživší %.1f, úkol splněn %d×, sláva od: %s" % [sid, with_ab["wins"], RUNS, with_ab["avg_t"], with_ab["avg_alive"], with_ab["task"], with_ab["glory_by"]])
	_check(without["wins"] <= RUNS / 4, "[%s] bez schopností by se měla bitva většinou prohrát" % sid)
	# an elite is harder: with abilities half the wins is enough (a fresh squad without passives)
	var need: int = RUNS / 2 if bool(data["scenario"].get("elite", false)) else RUNS * 3 / 4
	_check(with_ab["wins"] >= need, "[%s] se schopnostmi by se měla bitva většinou vyhrát (%d/%d, potřeba %d)" % [sid, with_ab["wins"], RUNS, need])
	_check(with_ab["avg_t"] > 30.0 and with_ab["avg_t"] < 180.0, "[%s] bitva by měla trvat 30–180 s" % sid)
	_check(without["stuck"] == 0 and with_ab["stuck"] == 0, "[%s] žádná bitva nesmí uvíznout (pat)" % sid)


func _check(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)


## Deployment for auto-play: orders from the simple commander (suggest_orders).
func _new_sim(data: Dictionary, seed: int) -> Sim:
	var s := Sim.new(data, Sim.default_setup(data), seed)
	s.auto_command()
	return s


## Auto-play: each hero uses his ability when the hint (ability_hint) recommends it.
func _auto_abilities(s: Sim) -> void:
	for u in s.living(Sim.SIDE_KNIGHT):
		var h: Array = s.ability_hint(u.id)
		if h[0]:
			s.use_ability(u.id, h[1])


func _run_batch(data: Dictionary, abilities: bool) -> Dictionary:
	var wins := 0
	var total_t := 0.0
	var alive := 0
	var task := 0
	var stuck := 0
	var glory_by := {}
	for i in RUNS:
		var s := _new_sim(data, 1000 + i)
		while s.over == "" and s.t < 400.0:
			s.step(DT)
			s.events.clear()
			s.auto_command()
			if abilities:
				_auto_abilities(s)
		total_t += s.t
		if s.over == "":
			stuck += 1
		elif s.over == "win":
			wins += 1
			alive += s.living(Sim.SIDE_KNIGHT).size()
			if s.task_ok:
				task += 1
		for k in s.knights():
			glory_by[k.id] = float(glory_by.get(k.id, 0.0)) + float(k.glory_earned) / RUNS
	return {"wins": wins, "avg_t": total_t / RUNS, "avg_alive": float(alive) / maxi(wins, 1), "task": task, "stuck": stuck, "glory_by": glory_by}


## Each ability does what it promises and takes a use.
func _test_abilities(data: Dictionary) -> void:
	var s := Sim.new(data, Sim.default_setup(data), 51)
	var tank := s.by_id("tank")
	var lapka := s.by_id("e0")
	lapka.pos = tank.pos + Vector2(0, 3)
	lapka.asleep = false
	var uses := tank.uses
	_check(s.use_ability("tank") and tank.uses == uses - 1 and tank.taunt_t > 0.0, "Výzva se použije a ubere použití")
	_check(is_equal_approx(s._taken_mult(tank), (1.0 - tank.armor) * 0.5), "Výzva: poloviční zranění")
	_check(s._taunter_for(lapka, s.living(Sim.SIDE_KNIGHT)) == tank, "Výzva: nepřítel v dosahu útočí na tanka")

	var knez := s.by_id("knez")
	var luc := s.by_id("lucistnik")
	luc.pos = knez.pos + Vector2(2, 0)
	luc.hp = 50.0
	_check(not s.use_ability("knez", knez.pos + Vector2(0, 30)), "Požehnání nejde mimo dosah")
	_check(s.use_ability("knez", luc.pos) and luc.hp > 50.0 + luc.maxhp * 0.29, "Požehnání léčí hrdiny v mířeném kruhu")
	_check(not s.can_use_ability("knez"), "Požehnání má jen jedno použití")

	var target := Vector2(luc.pos.x, luc.pos.y + 8.0)
	for f in s.living(Sim.SIDE_FOE):
		f.pos = target + Vector2(randf_range(-0.5, 0.5), randf_range(-0.5, 0.5))
	var hp0 := 0.0
	for f in s.living(Sim.SIDE_FOE):
		hp0 += f.hp
	_check(s.use_ability("lucistnik", target), "Salva jde na místo v dosahu")
	var hp1 := 0.0
	for f in s.living(Sim.SIDE_FOE):
		hp1 += f.hp
	_check(hp0 - hp1 > 40.0, "Salva zraní nepřátele v kruhu (%.0f)" % (hp0 - hp1))
	_check(not s.use_ability("lucistnik", luc.pos + Vector2(0, 30)), "Salva mimo dosah nejde")

	var s2 := Sim.new(data, Sim.default_setup(data), 52)
	var jezdec := s2.by_id("jezdec")
	var f0 := s2.by_id("e0")
	f0.asleep = false
	f0.pos = jezdec.pos + Vector2(0, 3)
	_check(s2.use_ability("jezdec", jezdec.pos + Vector2(0, 6)) and jezdec.dashing, "Nájezd se rozjede")
	for i in 30:
		s2.step(DT)
		s2.events.clear()
	_check(f0.hp < f0.maxhp and (f0.stun_t > 0.0 or not f0.alive() or f0.hp < f0.maxhp), "Nájezd zasáhne nepřítele v cestě")
	_check(not jezdec.dashing, "Nájezd skončí v cíli")
	_check(not s2.use_ability("jezdec", Vector2(-3.0, 6.0)), "Nájezd do vody nejde")

	var s3 := Sim.new(data, Sim.default_setup(data), 53)
	var asasin := s3.by_id("asasin")
	var victim := s3.by_id("e1")
	victim.pos = asasin.pos + Vector2(0, 5)
	var vh := victim.hp
	_check(s3.use_ability("asasin", victim.id) and asasin.pos.distance_to(victim.pos) < 1.5, "Úder ze stínu: skok k nepříteli")
	_check(vh - victim.hp >= asasin.dmg * 3.0 - 0.1 or not victim.alive(), "Úder ze stínu: trojnásobný úder")
	_check(not s3.use_ability("asasin", "tank"), "Úder ze stínu jen na nepřítele")
	_check(asasin.focus_id == victim.id or not victim.alive(), "po Úderu ze stínu dobojuje s cílem (nevrací se hned k rozkazu)")


## Fixed number of uses and recharge; glory does not buy abilities.
func _test_ability_limits(data: Dictionary) -> void:
	var s := Sim.new(data, Sim.default_setup(data), 54)
	var tank := s.by_id("tank")
	_check(tank.uses == 3 and s.by_id("knez").uses == 3 and s.by_id("jezdec").uses == 3 and s.by_id("lucistnik").uses == 3 and s.by_id("asasin").uses == 3, "každá schopnost má 3 použití za bitvu")
	s.glory = 100.0
	_check(s.use_ability("tank") and not s.can_use_ability("tank") and s.ability_problem("tank").contains("recharging"), "po použití se Výzva nabíjí")
	var cd: float = s.ability_of("tank").get("cooldown", 0.0)
	while s.t < cd + 0.5:
		s.step(DT)
		s.events.clear()
	_check(s.can_use_ability("tank") and tank.uses == 2, "po nabití jde Výzva znovu")
	tank.uses = 0
	tank.ability_cd = 0.0
	var g := s.glory
	_check(not s.use_ability("tank") and is_equal_approx(s.glory, g) and s.ability_problem("tank").contains("spent"), "bez použití schopnost nejde (ani za slávu)")


## At most melee_slots melee enemies attack a hero at once, the others wait aside; bodies do not overlap.
func _test_slots(data: Dictionary) -> void:
	var s := Sim.new(data, Sim.default_setup(data), 70)
	var tank := s.by_id("tank")
	for k in s.knights():
		if k != tank:
			k.pos = Vector2(-20.0 + k.pos.x, -20.0)   # the others far away so everyone goes for the tank
			k.home = k.pos
	var n := 0
	for f in s.units:
		if f.side == Sim.SIDE_FOE:
			f.asleep = false
			f.ranged = false
			f.pos = tank.pos + Vector2(-3.0 + n * 1.0, 4.0 + (n % 2) * 1.0)
			f.home = f.pos
			n += 1
	var worst := 0
	var overlap := INF
	for i in 120:
		s.step(DT)
		s.events.clear()
		if s.t > 2.0:
			worst = maxi(worst, s._attackers_on(tank))
		for a in s.living(Sim.SIDE_FOE):
			for b in s.living(Sim.SIDE_FOE):
				if a != b:
					overlap = minf(overlap, a.pos.distance_to(b.pos) / (a.radius + b.radius))
	var slots := int(data["units"]["orders"]["melee_slots"])
	_check(worst <= slots and worst >= 2, "na tanka útočí nejvýš %d pěší najednou (nejvíc %d)" % [slots, worst])
	_check(overlap >= 0.8, "nepřátelé se do sebe nezanoří (nejmenší odstup %.2f součtu poloměrů)" % overlap)


## The priest heals on his own only in combat (nothing refills between groups).
func _test_priest_combat(data: Dictionary) -> void:
	var s := Sim.new(data, Sim.default_setup(data), 71)
	for f in s.units:
		if f.side == Sim.SIDE_FOE:
			_park(f)
	var tank := s.by_id("tank")
	tank.hp = tank.maxhp * 0.5
	for i in 150:
		s.step(DT)
		s.events.clear()
	_check(is_equal_approx(tank.hp, tank.maxhp * 0.5), "bez boje kněz neléčí")
	var e := s.by_id("e0")
	e.asleep = false
	e.speed = 0.0
	e.pos = s.by_id("knez").pos + Vector2(0.0, 6.0)
	for i in 150:
		s.step(DT)
		s.events.clear()
	_check(tank.hp > tank.maxhp * 0.5, "v boji kněz léčí")


## Defense: waves arrive one by one, the battle does not end until all have come, a hero without orders holds his place.
func _test_waves() -> void:
	var data := Sim.load_data("lesni_ves")
	var s := Sim.new(data, Sim.default_setup(data), 9)
	var first := s.living(Sim.SIDE_FOE).size()
	_check(s.mode == "obrana" and s.pending.size() > 0 and s.waves_left == 2, "obrana: na začátku je jen první vlna, další dvě čekají")
	_check(s.groups.size() >= 4, "skupiny jsou i pro vlny, které ještě nepřišly (%d)" % s.groups.size())
	# the first wave vanishes: the battle does not end because more are coming
	for f in s.living(Sim.SIDE_FOE):
		f.hp = 0.0
	s.step(DT)
	_check(s.over == "", "bitva neskončí, dokud nepřijdou všechny vlny")
	var arrived := 0
	var far := 0.0
	while s.t < 40.0 and s.over == "":
		s.step(DT)
		for e in s.events:
			if e["type"] == "arrive":
				arrived += 1
		s.events.clear()
		var tank := s.by_id("tank")
		if tank.alive():
			far = maxf(far, tank.pos.distance_to(tank.home))
	_check(arrived > 0, "druhá vlna dorazila (%d nepřátel, první vlna měla %d)" % [arrived, first])
	var hr: float = data["units"]["orders"]["hold_radius"]
	_check(far <= hr * 2.0 + 2.0, "hrdina bez rozkazu nevybíhá dál než pár metrů od místa (%.1f m)" % far)


## Assault: with orders at groups contact happens soon (no one stands idle).
func _test_mode(sid: String) -> void:
	var data := Sim.load_data(sid)
	var s := _new_sim(data, 3)
	var first_contact := -1.0
	while s.over == "" and s.t < 20.0:
		s.step(DT)
		s.events.clear()
		s.auto_command()
		for u in s.living(Sim.SIDE_KNIGHT):
			if first_contact < 0.0 and s.t - u.combat_t < 0.2:
				first_contact = s.t
	if s.mode == "utok" and String(data["scenario"].get("auto_plan", "attack")) != "hold":
		print("[%s] útok: první kontakt %.1f s" % [sid, first_contact])
		_check(first_contact >= 0.0 and first_contact < 20.0, "[%s] v útoku dojde ke kontaktu do 20 s (nikdo nestojí)" % sid)


func _nearest_foe_dist(s: Sim, p: Vector2) -> float:
	var best := INF
	for f in s.living(Sim.SIDE_FOE):
		best = minf(best, f.pos.distance_to(p))
	return best


## No one jitters: a resting hero does not keep alternating step and stand (a change within 0.5 s of the previous one); the priest heals.
func _test_calm(sid: String) -> void:
	var data := Sim.load_data(sid)
	var s := _new_sim(data, 7)
	var toggles := {}
	var last := {}
	var last_t := {}
	var heals := 0
	while s.over == "" and s.t < 60.0:
		s.step(DT)
		for e in s.events:
			if e["type"] == "heal":
				heals += 1
		s.events.clear()
		s.auto_command()
		_auto_abilities(s)
		for u in s.living(Sim.SIDE_KNIGHT):
			var calm := s.t - u.combat_t > 1.5   # in combat chasing a moving target is allowed
			if last.has(u.id) and last[u.id] != u.moving:
				# jitter = starting and stopping in quick succession; following a moving ally is allowed
				if calm and s.t - float(last_t.get(u.id, -10.0)) < 0.5:
					toggles[u.id] = int(toggles.get(u.id, 0)) + 1
				last_t[u.id] = s.t
			last[u.id] = u.moving
	var worst := 0
	for id: String in toggles:
		worst = maxi(worst, int(toggles[id]))
	print("[%s] kmitání mimo boj (rozjezdy a zastavení): %s, léčení %d×" % [sid, toggles, heals])
	_check(worst <= 16, "[%s] hrdinové nekmitají (nejvíc %d změn)" % [sid, worst])
	_check(heals > 0, "[%s] kněz u spojence léčí" % sid)


## Enemy groups: the Bridge has melee and bowmen separately, a name with a count, the enemy knows its group.
func _test_groups(data: Dictionary) -> void:
	var s := Sim.new(data, Sim.default_setup(data), 55)
	var archer := s.by_id("e3")
	var lapka := s.by_id("e0")
	_check(archer.ranged and s.group_of(archer.id) != s.group_of(lapka.id), "střelci jsou jiná skupina než pěší")
	var names := []
	for g in s.groups.size():
		names.append(s.group_name(g))
	print("Skupiny (Most): %s" % [names])
	_check(names.has("Brigands at the bridge (3)") and names.has("Bowmen on the bank (2)") and names.has("Brigand camp (3)"), "Most: skupinky ze scénáře jsou skupiny pro rozkazy")
	lapka.hp = 0.0
	_check(s.group_name(s.group_of("e1")) == "Brigands at the bridge (2)", "počet ve skupině ubývá s padlými")


## Orders: to a place, at a group, with an ally, none; Blood Debt does not obey.
func _test_orders(data: Dictionary) -> void:
	var s := Sim.new(data, Sim.default_setup(data), 57)
	for id: String in ["e0", "e1", "e2"]:
		_park(s.by_id(id))   # the brigands at the bridge would attack the assassin on the way (he would defend himself)
	_check(s.unordered().size() == 5, "na začátku jsou všichni bez rozkazu")
	var jezdec := s.by_id("jezdec")
	var spot := jezdec.pos + Vector2(-3.0, 0.0)
	_check(not s.set_order("jezdec", "point", Vector2(-4.0, 6.0)) and s.order_problem("jezdec", "point", Vector2(-4.0, 6.0)) != "", "na místo ve vodě rozkaz nejde")
	_check(s.set_order("jezdec", "point", spot) and s.order_text("jezdec") == "To a place", "rozkaz na místo")
	_check(not s.set_order("knez", "ally", "knez") and not s.set_order("knez", "ally", "e0"), "ke spojenci jen k jinému hrdinovi")
	_check(s.set_order("knez", "ally", "tank") and s.order_text("knez") == "With ally: Sir Bořek", "rozkaz ke spojenci")
	_check(not s.set_order("asasin", "group", 99), "na neznámou skupinu rozkaz nejde")
	var shooters := s.group_of("e3")
	_check(s.set_order("asasin", "group", "e4") and s.by_id("asasin").order_group == shooters, "rozkaz na skupinu podle nepřítele")
	_check(s.unordered().size() == 2, "bez rozkazu zbývají dva (%s)" % [s.unordered()])
	var tank := s.by_id("tank")
	var tank_home := tank.pos
	s.set_order("lucistnik", "point", tank.pos + Vector2(0.0, -12.0))
	var asasin := s.by_id("asasin")
	var hit_shooter := false
	for i in 300:
		s.step(DT)
		s.events.clear()
		if s.t - asasin.combat_t < 0.1 and asasin.alive():
			var tg := s._nearest(s.living(Sim.SIDE_FOE), asasin.pos)
			hit_shooter = hit_shooter or (tg != null and tg.ranged)
	_check(jezdec.order_done and jezdec.pos.distance_to(spot) < 1.5 or s.t - jezdec.combat_t < 1.0, "na místo: hrdina dojde a drží ho")
	_check(s.by_id("knez").pos.distance_to(tank.pos) < 6.0, "ke spojenci: kněz se drží u tanka (%.1f m)" % s.by_id("knez").pos.distance_to(tank.pos))
	_check(hit_shooter or not asasin.alive(), "na skupinu: asasín jde po střelcích")
	_check(tank.pos.distance_to(tank_home) < 9.0, "tank bez rozkazu drží místo (%.1f m)" % tank.pos.distance_to(tank_home))

	# without an order: leaves a distant enemy alone, attacks a near one
	var s2 := Sim.new(data, Sim.default_setup(data), 58)
	for u in s2.units:
		if u.side == Sim.SIDE_FOE and u.id != "e0" and u.id != "e1":
			_park(u)
	s2.by_id("lucistnik").hp = 0.0   # a ranged hero would hit the distant one and he would start running
	var t2 := s2.by_id("tank")
	var far := s2.by_id("e0")
	var near := s2.by_id("e1")
	for f in [far, near]:
		f.speed = 0.0
		f.asleep = false   # stands still (speed 0); a hero would not attack a sleeping one on his own
	far.pos = t2.pos + Vector2(0.0, 8.0)
	near.pos = t2.pos + Vector2(2.5, 1.0)
	far.home = far.pos   # the alarm after hitting the near one (within alarm_radius of its spot) must not release the distant one
	near.home = near.pos
	for i in 120:
		s2.step(DT)
		s2.events.clear()
	_check(near.hp < near.maxhp and far.pos.distance_to(t2.pos) > 5.0, "bez rozkazu: bojuje s tím, kdo přijde blízko, a za vzdáleným nejde (blízký %.0f/%.0f, vzdálený %.1f m, tank %s, rozhodnuto %s)" % [near.hp, near.maxhp, far.pos.distance_to(t2.pos), t2.pos, s2.decided])

	# an order to a place pulls the hero out of combat (no fighting on the way)
	var s6 := Sim.new(data, Sim.default_setup(data), 65)
	for u in s6.units:
		if u.side == Sim.SIDE_FOE and u.id != "e0":
			_park(u)
	var j6 := s6.by_id("jezdec")
	var e6 := s6.by_id("e0")
	e6.pos = j6.pos + Vector2(0.0, 1.2)
	e6.home = e6.pos
	e6.asleep = false
	e6.hp = 800.0
	e6.maxhp = 800.0
	for i in 30:
		s6.step(DT)
		s6.events.clear()
	var fighting := s6.t - j6.combat_t < 0.5
	var away := j6.pos + Vector2(6.0, -4.0)
	s6.set_order("jezdec", "point", away)
	for i in 90:
		s6.step(DT)
		s6.events.clear()
	_check(fighting and j6.pos.distance_to(away) < 1.5, "rozkaz na místo stáhne hrdinu z boje (%.1f m od cíle)" % j6.pos.distance_to(away))

	# whoever walks goes around a hero standing in his way (not through him)
	var s7 := Sim.new(data, Sim.default_setup(data), 66)
	for u in s7.units:
		if u.side == Sim.SIDE_FOE:
			_park(u)
	var a7 := s7.by_id("asasin")
	var t7 := s7.by_id("tank")
	a7.pos = Vector2(2.0, -12.0)
	t7.pos = Vector2(2.0, -9.0)
	t7.home = t7.pos
	var goal := Vector2(2.0, -6.0)
	s7.set_order("asasin", "point", goal)
	var closest := INF
	for i in 120:
		s7.step(DT)
		s7.events.clear()
		closest = minf(closest, a7.pos.distance_to(t7.pos))
	_check(a7.pos.distance_to(goal) < 1.0 and closest >= (a7.radius + t7.radius) * 0.85, "hrdina obejde spojence v cestě (nejblíž %.2f m, došel %.1f m od cíle)" % [closest, a7.pos.distance_to(goal)])

	# the group falls: the order is done, the hero holds his place
	var s3 := Sim.new(data, Sim.default_setup(data), 59)
	s3.set_order("jezdec", "group", "e3")
	for f in s3.group_members(s3.group_of("e3")):
		f.hp = 0.0
	s3.step(DT)
	_check(s3.by_id("jezdec").order_done and s3.order_text("jezdec") == "Group fell, holds place", "po pádu skupiny drží místo")

	# the automatic commander's hint gives everyone an order
	var s4 := Sim.new(data, Sim.default_setup(data), 60)
	var plan := s4.suggest_orders()
	_check(plan.size() == 5 and String(plan["knez"][0]) == "ally", "automatický velitel rozhodne o všech (%s)" % [plan])
	s4.auto_command()
	var tk4 := s4.by_id("tank")
	var first := tk4.order_group
	for f in s4.living(Sim.SIDE_FOE):
		if not f.asleep:
			f.hp = 0.0   # the awake group has fallen
	s4.step(DT)
	s4.auto_command()
	_check(tk4.order == "group" and tk4.order_group != first, "po pádu skupinky jde automatický velitel na další")

	# Blood Debt: while the culprit lives, he goes after him and orders do not apply
	var s5 := Sim.new(data, Sim.default_setup(data), 64)
	s5.set_passive("asasin", "pomsta", true)
	var culprit := s5.by_id("e3")
	s5._hurt(culprit, s5.by_id("knez"), 5.0)
	var tk := s5.by_id("asasin")
	var d0 := tk.pos.distance_to(culprit.pos)
	for i in 60:
		s5.step(DT)
		s5.events.clear()
	_check(tk.pos.distance_to(culprit.pos) < d0 - 2.0 or s5.t - tk.combat_t < 0.5, "přísaha pomsty: jde po viníkovi")


## A tank with Never Retreat does not leave a fight once he has clashed (decision 07.11.2026): while locked he never moves away from the enemy.
func _test_stand_firm(data: Dictionary) -> void:
	var max_back := 0.0
	var locked_t := 0.0
	for i in 10:
		var s := Sim.new(data, Sim.default_setup(data), 200 + i)
		var tank := s.by_id("tank")
		var away := 0.0
		while s.over == "" and s.t < 400.0:
			var was_locked := tank.locked and tank.alive() and s.has_oath("tank") and s.decided == "" and not s.charging
			var foe: Sim.Unit = null
			var d_before := 0.0
			if was_locked:
				var near: Array[Sim.Unit] = s._foes_near(tank, s.living(Sim.SIDE_FOE), 50.0)
				foe = s._nearest(near, tank.pos)
				if foe != null:
					d_before = tank.pos.distance_to(foe.pos)
			var foe_pos := foe.pos if foe != null else Vector2.ZERO
			s.step(DT)
			s.events.clear()
			s.auto_command()
			_auto_abilities(s)
			if was_locked and foe != null:
				locked_t += DT
				away += maxf(0.0, tank.pos.distance_to(foe_pos) - d_before)
		max_back = maxf(max_back, away)
	print("Nikdy neustoupí: v boji nejvíc od nepřítele %.2f m za bitvu, v boji %.0f s (10 bitev)" % [max_back, locked_t])
	_check(locked_t > 10.0, "tank s přísahou se v bitvách opravdu zaklesne do boje")
	_check(max_back < 1.5, "zaklesnutý tank s přísahou necouvá od nepřítele (tlačenice do 1,5 m za bitvu tolerovaná)")


## Fords slow, the footbridge and fords cross the river, the forest slows everyone except the assassin, the trail does not.
func _test_terrain(data: Dictionary) -> void:
	var s := Sim.new(data, Sim.default_setup(data), 29)
	var tank := s.by_id("tank")
	var asasin := s.by_id("asasin")
	_check(is_equal_approx(s.terrain_speed(tank, Vector2(-8.5, 6.5)), 0.55), "brod zpomalí")
	_check(s._in_water(Vector2(-3.0, 6.5)) and not s._in_water(Vector2(0.0, 6.5)) and not s._in_water(Vector2(8.0, 6.5)), "voda mimo brody a lávku")
	_check(s.terrain_speed(tank, Vector2(3.0, 12.0)) < 1.0 and is_equal_approx(s.terrain_speed(asasin, Vector2(3.0, 12.0)), 1.0), "les zpomalí, asasína ne")
	_check(is_equal_approx(s.terrain_speed(tank, Vector2(0.0, 12.0)), 1.0), "stezka lesem nezpomaluje")
	# a knight from the left side crosses the river to the other bank and never steps into the water
	for u in s.units:
		if u.side == Sim.SIDE_FOE:
			u.hp = 0.0
	s.by_id("e0").hp = 120.0
	s.by_id("e0").pos = Vector2(-8.0, 20.0)
	s.by_id("e0").speed = 0.0
	s.charging = true   # everyone goes at the enemy
	var wet := false
	for i in 900:
		s.step(DT)
		s.events.clear()
		if s._in_water(tank.pos):
			wet = true
		if tank.pos.y > 9.0:
			break
	_check(tank.pos.y > 9.0 and not wet, "rytíř přejde řeku brodem a nevstoupí do vody (y = %.1f)" % tank.pos.y)


## An order to a place behind him: a knight with Never Retreat does not move away from the enemy (holds where he stands).
## An enemy parked far away (stands, holds, attacks no one): the test concerns only the others.
func _park(u: Sim.Unit) -> void:
	u.pos = Vector2(u.pos.x, 60.0)
	u.home = u.pos
	u.speed = 0.0
	u.asleep = true
	u.pod = -1
	u.ranged = false


func _test_retreat_order(data: Dictionary) -> void:
	var s := Sim.new(data, Sim.default_setup(data), 31)
	var tank := s.by_id("tank")
	for u in s.units:
		if u.side == Sim.SIDE_FOE and u.id != "e0":
			_park(u)
	var e0 := s.by_id("e0")
	_park(e0)
	s.step(DT)
	# before the clash he moves freely, even back
	var back := tank.pos + Vector2(0.0, -6.0)
	_check(s.has_oath("tank") and s.order_oath_conflict("tank", "point", back) == "", "Nikdy neustoupí: před střetem jde i dozadu bez porušení")
	_check(s.engage_warning("tank", "group") != "" and s.engage_warning("tank", "point") == "", "rozkaz na nepřítele varuje, že ze střetu už neodejde")
	s.set_order("tank", "point", back)
	var y0 := tank.pos.y
	for i in 60:
		s.step(DT)
		s.events.clear()
	_check(tank.pos.y < y0 - 3.0, "před střetem rozkaz dozadu poslechne (y %.1f -> %.1f)" % [y0, tank.pos.y])
	# an order back given before the clash, then an enemy steps next to him: the lock wins over the pending order
	s.set_order("tank", "point", tank.pos + Vector2(0.0, -8.0))
	e0.asleep = false
	e0.pod = 0
	e0.pos = tank.pos + Vector2(0.0, 2.0)
	e0.home = e0.pos
	for i in 6:
		s.step(DT)
		s.events.clear()
	_check(tank.locked, "po střetu je tank zaklesnutý v boji")
	for i in 60:
		s.step(DT)
		s.events.clear()
	_check(tank.pos.distance_to(e0.pos) < 4.0 or not e0.alive(), "zaklesnutý tank boj neopustí, i když měl rozkaz dozadu (vzdálenost %.1f m)" % tank.pos.distance_to(e0.pos))
	_check(s.order_oath_conflict("tank", "point", tank.pos + Vector2(0.0, -6.0)) != "" and s.order_oath_conflict("tank", "ally", "knez") != "", "zaklesnutý: rozkaz na místo i ke spojenci by přísahu porušil")
	_check(s.order_oath_conflict("tank", "group", "e0") == "", "zaklesnutý: rozkaz na skupinu, se kterou bojuje, je v pořádku")
	# the enemy falls: free again
	e0.hp = 0.0
	for i in 6:
		s.step(DT)
		s.events.clear()
	_check(not tank.locked, "když nepřítel padne, tank je volný")
	# locked again, an order out of the fight breaks the oath and is obeyed
	var e1 := s.by_id("e1")
	e1.asleep = false
	e1.pod = 0
	e1.speed = 0.0
	e1.pos = tank.pos + Vector2(0.0, 2.0)
	e1.home = e1.pos
	for i in 6:
		s.step(DT)
		s.events.clear()
	_check(tank.locked, "druhý střet tank znovu zaklesne")
	var back2 := tank.pos + Vector2(0.0, -6.0)
	s.set_order("tank", "point", back2)
	_check(not s.has_oath("tank"), "rozkaz ze střetu přísahu poruší")
	for i in 120:
		s.step(DT)
		s.events.clear()
	_check(tank.pos.distance_to(back2) < 1.0 and not tank.locked, "po porušení přísahy rozkaz z boje poslechne")


## Spearmen are stronger against cavalry and do not break; a Coward flees even as a footman.
func _test_spears_and_traits(data: Dictionary) -> void:
	var s := Sim.new(data, Sim.default_setup(data), 37)
	var spear := s.by_id("e2")
	var jezdec := s.by_id("jezdec")
	var tank := s.by_id("tank")
	_check(spear.key == "kopinik" and is_equal_approx(spear.vs_mounted, 2.0) and jezdec.mounted and not tank.mounted, "kopiník má bonus proti jízdě, jezdec je jízda")
	# the blow lands after its windup: compare the damage it carries (multiplier fixed at the swing)
	spear.t = 0.0
	s._attack(spear, jezdec)
	var hit_j := spear.dmg * spear.strike_m * (1.0 - jezdec.armor)
	spear.t = 0.0
	spear.strike_t = -1.0
	s._attack(spear, tank)
	var hit_t := spear.dmg * spear.strike_m * (1.0 - tank.armor)
	_check(hit_j > hit_t * 1.5, "kopiník zraní jezdce víc než tanka (%.1f vs %.1f)" % [hit_j, hit_t])
	# alive remain a spearman (Fanatic), a brigand with Coward and one bowman (5 of 8 losses, threshold 0.6)
	s.scenario["enemy_morale"]["break_losses"] = 0.6
	s.by_id("e5").traits.append("zbabelec")
	for i in s.living(Sim.SIDE_FOE).size():
		if i != 2 and i != 5 and i != 6:
			s.by_id("e%d" % i).hp = 0.0
	s.step(DT)
	_check(s.foes_broken, "po ztrátách se morálka zlomí")
	_check(not s.by_id("e2").desperate and not s.by_id("e2").fleeing, "Fanatik (kopiník) se nezlomí")
	_check(s.by_id("e5").fleeing, "Zbabělec uteče, i když je pěšák")
	_check(s.by_id("e6").fleeing, "střelec uteče")
	var ss := Sim.new(Sim.load_data(), Sim.default_setup(Sim.load_data()), 37)
	var lapka := ss.by_id("e0")
	lapka.desperate = true
	_check(is_equal_approx(ss._dmg_mult(lapka), 1.3), "lapka se Zoufalcem: zoufalství 20 % + 10 %")
	s.by_id("tank").hp = 0.0
	s._hurt(null, s.by_id("knez"), 99999.0)
	_check(not s.task_ok, "úkol Nikdo nepadne selže, když padne kdokoli")


## Groups (battle phases) at the Ford: asleep until you approach; approach, a hit and the noise of battle wake them.
func _test_pods(data: Dictionary) -> void:
	var s := Sim.new(data, Sim.default_setup(data), 43)
	var lapka := s.by_id("e0")
	var l0 := lapka.pos
	for i in 150:
		s.step(DT)
		s.events.clear()
	_check(lapka.asleep and lapka.pos.distance_to(l0) < 0.5, "hlídka u brodu spí, dokud k ní nikdo nepřijde")
	_check(s.sleeping_pods() == 3, "na začátku čekají tři skupinky")
	var tank := s.by_id("tank")
	tank.pos = lapka.pos + Vector2(0.0, -5.0)
	s.step(DT)
	_check(not lapka.asleep and not s.by_id("e1").asleep and s.by_id("e2").asleep, "přiblížení probudí jen tu skupinku")
	var spear := s.by_id("e3")
	s._hurt(s.by_id("lucistnik"), spear, 1.0)
	s.step(DT)
	_check(not s.by_id("e2").asleep, "zásah probudí celou skupinku")
	# noise of battle: an awake enemy fights near the camp
	var camp := s.by_id("e4")
	lapka.pos = camp.home + Vector2(0.0, -4.0)
	lapka.combat_t = s.t
	s.step(DT)
	_check(not camp.asleep, "boj u tábora probudí tábor (poplach)")


## After losing 70 % the enemy breaks: bowmen flee the battlefield, footmen fight on desperately.
func _test_morale(data: Dictionary) -> void:
	var s := Sim.new(data, Sim.default_setup(data), 19)
	for i in [0, 1, 2, 3, 5, 6]:
		s.by_id("e%d" % i).hp = 0.0   # 6 of 8 losses = 75 %
	s.step(DT)
	var lapka := s.by_id("e7")
	var strelec := s.by_id("e4")
	_check(s.foes_broken, "po ztrátě 70 % se morálka nepřítele zlomí")
	_check(lapka.desperate and not lapka.fleeing and s._dmg_mult(lapka) > 1.0 and not lapka.asleep, "pěšák se zlomenou morálkou zoufale útočí silněji (a spící skupinka se probudí)")
	_check(strelec.fleeing and not strelec.desperate, "střelec se zlomenou morálkou prchá")
	for i in 600:
		s.step(DT)
		s.events.clear()
		if strelec.fled:
			break
	_check(strelec.fled and not strelec.alive(), "prchající střelec opustí bojiště")
	print("Morálka: střelec utekl za %.1f s" % s.t)
	var tank := s.by_id("tank")
	_check(s.decided == "", "po zlomení morálky se automatické dobojování nespustí, rozhoduje hráč")
	var ms := s.morale_state()
	_check(ms["state"] == "broken" and float(ms["auto_in"]) >= 0.0 and float(ms["loss"]) >= float(ms["threshold"]) - 0.001, "morale_state: zlomená morálka, odpočet do samostatného útoku")
	_check(s.can_charge() and s.charge_all() and not s.can_charge(), "povel Do boje! jde po zlomení morálky použít jen jednou")
	_check(s.morale_state()["state"] == "given" and not s.charge_auto, "morale_state: povel dal hráč (stav D)")
	var before := tank.pos
	for i in 60:
		s.step(DT)
		s.events.clear()
	_check(tank.pos.distance_to(before) > 0.5 or s.over != "", "po povelu Do boje! jde i tank s přísahou dobojovat")
	var fresh := Sim.new(data, Sim.default_setup(data), 19)
	_check(not fresh.can_charge(), "bez zlomené morálky povel Do boje! nejde")
	var fm := fresh.morale_state()
	_check(fm["state"] == "steady" and is_zero_approx(float(fm["loss"])) and is_equal_approx(float(fm["threshold"]), 0.7), "morale_state: před bojem měřák prázdný, hranice 70 %")
	# without the command the heroes go on their own after auto_charge_after (state E)
	var lazy := Sim.new(data, Sim.default_setup(data), 19)
	lazy._break_morale()
	lazy.t += float(lazy.units_data["morale"].get("auto_charge_after", 25.0)) + 1.0
	lazy._check_decided()
	_check(lazy.charging and lazy.charge_auto and lazy.morale_state()["state"] == "auto", "morale_state: bez povelu jdou hrdinové sami (stav E)")


## When the battle is decided, the heroes go on the attack.
func _test_decided(data: Dictionary) -> void:
	# the guard by itself: a scenario where morale does not break (a copy of the data, other tests unchanged)
	var d2 := data.duplicate(true)
	d2["scenario"]["enemy_morale"]["break_losses"] = 1.1
	var s := Sim.new(d2, Sim.default_setup(d2), 23)
	for f in s.living(Sim.SIDE_FOE):
		if not f.ranged:
			f.hp = 0.0   # only bowmen remain
	s.by_id("e3").hp = 0.0   # one bowman remains (stronger enemies: two would be too many)
	for f in s.living(Sim.SIDE_FOE):
		f.asleep = false   # only awake enemies count for the decision
	s.step(DT)
	var ev := false
	for e in s.events:
		if e["type"] == "decided":
			ev = true
	_check(s.decided == "k" and ev, "při převaze rytířů je bitva rozhodnutá a ohlásí se")
	var luc := s.by_id("lucistnik")
	var before := luc.pos
	for i in 90:
		s.step(DT)
		s.events.clear()
	_check(luc.pos.distance_to(before) > 1.0 or s.over == "win", "v rozhodnuté bitvě jdou hrdinové dobojovat")


## An order away from the enemy is a retreat; breaking an oath costs glory.
func _test_oath(data: Dictionary) -> void:
	var s := Sim.new(data, Sim.default_setup(data), 3)
	var tank := s.by_id("tank")
	_check(s.is_retreat("tank", tank.pos + Vector2(0, -5)), "přesun od nepřítele je ústup")
	_check(not s.is_retreat("tank", tank.pos + Vector2(0, 2)), "přesun k nepříteli není ústup")
	s.glory = 50.0
	s.break_oath("tank")
	_check(not s.has_oath("tank") and s.oaths_broken() == 1 and is_equal_approx(s.glory, 30.0), "porušení přísahy stojí 20 slávy")


## The assassin picks bowmen among the reachable enemies.
func _test_target_priority(data: Dictionary) -> void:
	var s := Sim.new(data, Sim.default_setup(data), 13)
	var asasin := s.by_id("asasin")
	var tg := s._choose_target(asasin, s.living(Sim.SIDE_FOE))
	_check(tg != null and tg.ranged, "asasín má přednostně cílit na střelce")
	var tank := s.by_id("tank")
	var tg2 := s._choose_target(tank, s.living(Sim.SIDE_FOE))
	_check(tg2 != null and not tg2.ranged, "ostatní cílí na nejbližšího")



## Passives and oaths: rules for adding them and their effects.
func _test_passives(data: Dictionary) -> void:
	var s := Sim.new(data, Sim.default_setup(data), 61)
	var tank := s.by_id("tank")
	var knez := s.by_id("knez")
	var luc := s.by_id("lucistnik")
	var jezdec := s.by_id("jezdec")
	var asasin := s.by_id("asasin")
	_check(s.has_oath("tank") and s.oath_of("tank")["name"] == "Never Retreat", "tank má na zkoušku přísahu z rodu")
	_check(not s.set_passive("tank", "rychle_ruce", true), "pasivka jiné třídy nejde")
	_check(not s.set_passive("tank", "ochrana", true), "hrdina má nejvýš jednu přísahu")
	_check(not s.set_passive("tank", "pomsta", true), "osobní přísaha jiné třídy nejde")
	_check(s.set_passive("tank", "veteran", true) and is_equal_approx(tank.maxhp, 375.0 * 1.15), "Veterán: +15 % zdraví")
	_check(s.set_passive("knez", "milosrdenstvi", true) and is_equal_approx(knez.heal, 14.0 * 1.5), "Milosrdenství: léčení +50 %")
	_check(s.set_passive("lucistnik", "rychle_ruce", true) and is_equal_approx(luc.cd, 1.3 * 0.8), "Rychlé ruce: rychlejší střelba")
	_check(s.set_passive("jezdec", "druhy_najezd", true) and jezdec.uses == 4, "Druhý nájezd: 4 použití")
	_check(s.set_passive("tank", "hlasita_vyzva", true) and is_equal_approx(float(s.ability_of("tank")["radius"]), 9.0), "Hlasitá výzva: dosah 9 m")
	_check(s.set_passive("asasin", "prisaha_mlceni", true) and asasin.uses == 4, "Přísaha mlčení: použití navíc")
	var foe := s.by_id("e0")
	_check(s.set_passive("knez", "chudoba", true), "Slib chudoby jde knězi")
	knez.hp = knez.maxhp * 0.5
	s.use_ability("knez", knez.pos)
	_check(is_equal_approx(knez.hp, knez.maxhp * 0.5), "Slib chudoby: kněz neléčí sám sebe (ani Požehnáním)")
	knez.hp = knez.maxhp
	s.set_passive("knez", "chudoba", false)
	s.set_passive("asasin", "prisaha_mlceni", false)
	_check(s.set_passive("asasin", "lovec", true) and is_equal_approx(s._dmg_mult(asasin, s.by_id("e3")), 1.3), "Lovec: +30 % proti střelcům")
	_check(s.set_passive("tank", "ochrance", true), "Ochránce jde tankovi")
	luc.pos = tank.pos + Vector2(1.0, 0.0)
	_check(is_equal_approx(s._taken_mult(luc), (1.0 - luc.armor) * 0.8), "Ochránce: spojenec u tanka dostává méně")
	s.set_passive("tank", "druhy_dech", true)
	tank.hp = tank.maxhp * 0.32
	s._hurt(foe, tank, 30.0)
	_check(tank.second_wind_used and tank.hp > tank.maxhp * 0.4, "Druhý dech: pod 30 % se tank vzchopí")
	_check(s.order_problem("tank") == "", "bez přísahy pomsty rozkaz platí")
	s.set_passive("knez", "posledni_pomazani", true)
	knez.pos = luc.pos + Vector2(1.0, 0.0)
	s._hurt(foe, luc, 99999.0)
	_check(luc.alive() and knez.revive_used, "Poslední pomazání: kněz zvedne padlého")
	s.set_passive("jezdec", "mstitel", true)
	s._hurt(foe, luc, 99999.0)
	_check(not luc.alive() and jezdec.avenger, "Mstitel: po smrti spojence silnější")

	var s2 := Sim.new(data, Sim.default_setup(data), 62)
	s2.set_passive("lucistnik", "ohniva_salva", true)
	var l2 := s2.by_id("lucistnik")
	var spot := l2.pos + Vector2(0, 8)
	for f in s2.living(Sim.SIDE_FOE):
		f.pos = spot
		f.asleep = true
		f.speed = 0.0
	s2.use_ability("lucistnik", spot)
	_check(s2.zones.size() == 1, "Ohnivá salva zapálí zem")
	var hp_a := s2.by_id("e5").hp
	for i in 30:
		s2.step(DT)
		s2.events.clear()
	_check(s2.by_id("e5").hp < hp_a, "oheň pálí nepřátele")
	var g_fire := s2.glory
	for i in 30:
		s2.step(DT)
		s2.events.clear()
	_check(s2.glory <= g_fire + float(data["house"]["glory"]["per_kill"]) * 3.0, "oheň nedává slávu za každý zásah (%.0f -> %.0f)" % [g_fire, s2.glory])
	s2.set_passive("tank", "ochrance", false)
	var s3 := Sim.new(data, Sim.default_setup(data), 63)
	s3.set_passive("tank", "nikdy_neustoupi", false)
	_check(s3.set_passive("tank", "ochrana", true), "přísahu jde vyměnit")
	_check(s3.set_passive("asasin", "pomsta", true), "Krevní dluh jde asasínovi")
	s3._hurt(s3.by_id("e0"), s3.by_id("knez"), 5.0)
	_check(s3.order_problem("asasin") != "" and not s3.order_move("asasin", Vector2.ZERO), "Krevní dluh: neposlechne rozkaz, dokud viník žije")
	_check(is_equal_approx(s3._dmg_mult(s3.by_id("asasin"), s3.by_id("e0")), 1.4), "Krevní dluh: +40 % proti viníkovi")
	s3.set_passive("asasin", "ukryt", true)
	var a3 := s3.by_id("asasin")
	var v3 := s3.by_id("e1")
	v3.pos = a3.pos + Vector2(0, 4)
	s3.use_ability("asasin", v3.id)
	_check(a3.hidden_t > 0.0 and not s3._visible_knights().has(a3), "Úkryt: po úderu ho nikdo necílí")


## Hero stats and the new oaths (house and personal): bonuses, restrictions and breaking.
func _test_oaths_and_stats(data: Dictionary) -> void:
	print("Přísahy a vlastnosti")
	var s := Sim.new(data, _setup_with(data, {"knez": ["milost"], "tank": ["stit"], "lucistnik": ["bdelost"]}), 71)
	var knez := s.by_id("knez")
	var tank := s.by_id("tank")
	var luc := s.by_id("lucistnik")
	_check(is_equal_approx(s.stat(knez, "utok"), 0.25) and is_equal_approx(s.stat(knez, "moc"), 0.25), "Přísaha milosti: Síla = Útok i Moc +25 %")
	_check(is_equal_approx(knez.heal, 14.0 * 1.25), "Moc zvětší léčení kněze")
	_check(is_equal_approx(float(s.ability_of("knez")["heal_frac"]), 0.3 * 1.25), "Moc zvětší Požehnání")
	_check(is_equal_approx(tank.maxhp, 375.0 * 1.4) and tank.uses == 4 and is_equal_approx(s._dmg_mult(tank), 0.6), "Přísaha štítu: Odolnost +40 %, +1 použití, Útok −40 %")
	_check(is_equal_approx(luc.reach, 9.0 * 1.4), "Přísaha bdělosti: dostřel +40 %")
	_check(s.order_oath_conflict("lucistnik", "point", luc.pos + Vector2(0, 2)) == "", "před bitvou se bdělý lučištník smí přesunout")
	var y0 := luc.pos
	s.step(DT)
	s.events.clear()
	_check(s.order_oath_conflict("lucistnik", "point", luc.pos + Vector2(2, 0)) != "", "v bitvě rozkaz bdělost poruší")
	s._walk(luc, luc.pos + Vector2(3, 0), 0.5)
	_check(luc.pos.distance_to(y0) < 0.01, "bdělý lučištník se v bitvě nepohne")
	s.set_order("lucistnik", "point", luc.pos + Vector2(2, 0))
	_check(not s.has_oath("lucistnik") and luc.oath_broken, "rozkaz v bitvě bdělost porušil")
	# mercy: a Volley into a fleeing enemy breaks the oath, he does not target the fleeing himself
	var s2 := Sim.new(data, _setup_with(data, {"lucistnik": ["milost"]}), 72)
	var l2 := s2.by_id("lucistnik")
	var f2 := s2.by_id("e0")
	f2.fleeing = true
	_check(s2._choose_target(l2, [f2] as Array[Sim.Unit]) == null, "s Přísahou milosti necílí prchající")
	for f in s2.living(Sim.SIDE_FOE):
		if f != f2:
			_park(f)
	f2.pos = l2.pos + Vector2(0, 6)
	f2.speed = 0.0
	s2.use_ability("lucistnik", f2.pos)
	_check(l2.oath_broken, "Salva do prchajícího Přísahu milosti poruší")
	# ancestors: bonus for fallen ancestors, breaks after a win without a kill
	var st3 := _setup_with(data, {"jezdec": ["predku"]})
	st3["ancestors"] = 2
	var s3 := Sim.new(data, st3, 73)
	var j3 := s3.by_id("jezdec")
	_check(is_equal_approx(s3.stat(j3, "utok"), 0.2) and is_equal_approx(j3.maxhp, 285.0 * 1.2), "Přísaha předků: +10 % Síla a Odolnost za předka")
	s3._end_oaths()
	_check(j3.oath_broken, "Přísaha předků: bez zabití se poruší")
	# under the banner: alone for more than 5 s
	var s4 := Sim.new(data, _setup_with(data, {"asasin": ["pod_korouhvi"]}), 74)
	var a4 := s4.by_id("asasin")
	_check(is_equal_approx(s4.stat(a4, "utok"), 0.2), "Pod korouhví: u oddílu Síla +20 %")
	a4.pos = Vector2(40.0, -6.0)
	a4.home = a4.pos
	for i in int(6.0 / DT):
		s4._watch_oaths(a4, DT)
	_check(a4.oath_broken, "Pod korouhví: sám déle než 5 s přísahu poruší")
	# Oath of Silence: 3 orders in battle, the fourth breaks it
	var s5 := Sim.new(data, _setup_with(data, {"asasin": ["prisaha_mlceni"], "knez": ["slib_mlceni"]}), 75)
	s5.step(DT)
	s5.events.clear()
	var a5 := s5.by_id("asasin")
	for i in 3:
		s5.set_order("asasin", "point", a5.pos + Vector2(0.5 * (i + 1), 0))
	_check(s5.has_oath("asasin") and s5.order_oath_conflict("asasin", "point", a5.pos) != "", "Přísaha mlčení: po 3 rozkazech čtvrtý poruší")
	_check(s5.order_oath_conflict("knez", "ally", "tank") != "", "Slib mlčení: v bitvě rozkaz poruší")
	# shadow: does not attack an attacker, double against the unaware
	var s6 := Sim.new(data, _setup_with(data, {"asasin": ["stin"]}), 76)
	var a6 := s6.by_id("asasin")
	var e6 := s6.by_id("e1")
	e6.target_id = ""
	_check(is_equal_approx(s6._dmg_mult(a6, e6), 2.0), "Přísaha stínu: Útok ×2 na nečekajícího")
	e6.target_id = "asasin"
	_check(s6._choose_target(a6, [e6] as Array[Sim.Unit]) == null and s6.ability_oath_conflict("asasin", e6.id) != "", "Přísaha stínu: na útočníka neútočí, Úder by ji porušil")
	# protection: the tank takes half the priest's damage, breaks it when the priest falls
	var s7 := Sim.new(data, _setup_with(data, {"tank": ["ochrana"]}), 77)
	var t7 := s7.by_id("tank")
	var k7 := s7.by_id("knez")
	_check(t7.ward == "knez" and is_equal_approx(t7.maxhp, 375.0 * 1.2), "Přísaha ochrany: chrání kněze, Odolnost +20 %")
	k7.pos = t7.pos + Vector2(1.0, 0.0)
	var th := t7.hp
	var kh := k7.hp
	s7._hurt(s7.by_id("e0"), k7, 40.0)
	_check(t7.hp < th and kh - k7.hp < 40.0 * (1.0 - k7.armor) * 0.6, "Přísaha ochrany: tank bere polovinu zranění")
	s7._hurt(s7.by_id("e0"), k7, 99999.0)
	_check(t7.oath_broken, "Přísaha ochrany: chráněný padl, přísaha porušena")
	# martyr: when he falls, heals the heroes near him
	var s8 := Sim.new(data, _setup_with(data, {"knez": ["mucednik"]}), 78)
	var k8 := s8.by_id("knez")
	var l8 := s8.by_id("lucistnik")
	_check(is_equal_approx(k8.maxhp, 185.0 * 0.8), "Přísaha mučedníka: Odolnost −20 %")
	l8.pos = k8.pos + Vector2(2.0, 0.0)
	l8.hp = 10.0
	s8._hurt(s8.by_id("e0"), k8, 99999.0)
	_check(is_equal_approx(l8.hp, l8.maxhp), "Přísaha mučedníka: smrt kněze vyléčí druhy")
	# Hunter's Honor, Knightly Challenge, Oath of the Standard
	var s9 := Sim.new(data, _setup_with(data, {"lucistnik": ["lovecka_cest"], "jezdec": ["rytirska_vyzva"]}), 79)
	var e9: Sim.Unit = null
	for f in s9.living(Sim.SIDE_FOE):
		if e9 == null and not f.leader and f.skill == "":
			e9 = f
	e9.hp = e9.maxhp * 0.2
	_check(s9._choose_target(s9.by_id("lucistnik"), [e9] as Array[Sim.Unit]) == null, "Lovecká čest: nestřílí na zraněné pod 30 %")
	e9.hp = e9.maxhp
	_check(not e9.leader and e9.skill == "" and s9._choose_target(s9.by_id("jezdec"), [e9] as Array[Sim.Unit]) == null, "Rytířská výzva: před první ranou jen na velitele")
	var s10 := Sim.new(data, _setup_with(data, {"jezdec": ["korouhve"]}), 80)
	var j10 := s10.by_id("jezdec")
	_check(j10.uses == 4, "Přísaha korouhve: +1 použití")
	j10.pos = s10.by_id("tank").pos + Vector2(12.0, 0.0)
	for i in int(3.0 / DT):
		s10._watch_oaths(j10, DT)
	_check(j10.oath_broken, "Přísaha korouhve: daleko od tanka se poruší")
	var s11 := Sim.new(data, _setup_with(data, {"lucistnik": ["rychle_ruce"], "tank": ["veteran"]}), 81)
	_check(is_equal_approx(s11.stats_of("lucistnik")["pohotovost"], 0.25) and is_equal_approx(s11.by_id("lucistnik").cd, 1.3 / 1.25), "Rychlé ruce = Pohotovost +25 %")
	_check(is_equal_approx(s11.stats_of("tank")["odolnost"], 0.15), "Veterán = Odolnost +15 %")


## Setup with given passives (other heroes without passives, the tank without the trial oath).
func _setup_with(data: Dictionary, pas: Dictionary) -> Dictionary:
	var st := Sim.default_setup(data)
	var all := {}
	for k: String in data["units"]["knights"]:
		all[k] = pas.get(k, [])
	st["passives"] = all
	return st


## Ratio of ability × oath interactions: roughly 35 % good, 45 % neutral, 20 % bad
## (decision 07.11.2026). House oaths against all abilities, personal ones against their class's abilities.
func _test_interaction_ratio(data: Dictionary) -> void:
	var knights: Dictionary = data["units"]["knights"]
	var all_ab: Array = []
	for k: String in knights:
		for a: String in knights[k]["abilities"]:
			all_ab.append(a)
	var good := 0
	var bad := 0
	var total := 0
	var pas: Dictionary = data["units"]["passives"]
	for key: String in pas:
		if key.begins_with("_") or pas[key].get("kind", "") != "oath":
			continue
		var o: Dictionary = pas[key]
		var abs_: Array = all_ab if bool(o.get("rod", false)) else knights[o["class"]]["abilities"]
		for a: String in abs_:
			total += 1
			if (o.get("fits", {}) as Dictionary).has(a):
				good += 1
			elif (o.get("clashes", {}) as Dictionary).has(a):
				bad += 1
	var gp := 100.0 * good / maxi(total, 1)
	var bp := 100.0 * bad / maxi(total, 1)
	print("Interakce: %d kombinací, dobré %.0f %%, neutrální %.0f %%, špatné %.0f %%" % [total, gp, 100.0 - gp - bp, bp])
	_check(total == 90 and gp >= 30.0 and gp <= 40.0 and bp >= 15.0 and bp <= 25.0, "poměr interakcí kolem 35/45/20")


func _bond_pair(a: String, b: String, type: String, level: int) -> Dictionary:
	return {a: {"with": b, "type": type, "level": level}, b: {"with": a, "type": type, "level": level}}


## Bonds (effects by level, grief) and combos (Q/E, use consumption, effects).
func _test_bonds_and_combos(data: Dictionary) -> void:
	print("Pouta a komba")
	var st := _setup_with(data, {})
	st["bonds"] = _bond_pair("tank", "lucistnik", "stitonos", 2)
	st["bonds"].merge(_bond_pair("jezdec", "asasin", "bratri", 1))
	var s := Sim.new(data, st, 91)
	var tank := s.by_id("tank")
	var luc := s.by_id("lucistnik")
	var jez := s.by_id("jezdec")
	var asa := s.by_id("asasin")
	jez.pos = asa.pos + Vector2(1.0, 0.0)
	_check(is_equal_approx(s.stat(jez, "utok"), 0.1), "Bratři ve zbrani (úr. 1): u sebe Útok +10 %")
	jez.pos = asa.pos + Vector2(10.0, 0.0)
	_check(is_equal_approx(s.stat(jez, "utok"), 0.0), "Bratři ve zbrani: daleko od sebe nic")
	luc.pos = tank.pos + Vector2(1.0, 0.0)
	var th := tank.hp
	var lh := luc.hp
	var foe := s.by_id("e0")
	s._hurt(foe, luc, 100.0)
	_check(tank.hp < th and absf((lh - luc.hp) - 100.0 * 0.7 * (1.0 - luc.armor)) < 0.01, "Štítonoš (úr. 2): tank bere 30 % zranění druha")
	var cl := s.combos()
	_check(cl.size() == 1 and String(cl[0]["id"]) == "navnada" and String(cl[0]["key"]) == "Q", "kombo jen od úrovně 2: Návnada na Q")
	for f in s.living(Sim.SIDE_FOE):
		_park(f)
	var near: Array[Sim.Unit] = []
	for i in 2:
		var f := s.by_id("e%d" % i)
		f.pos = tank.pos + Vector2(1.5 * (i + 1) - 2.0, 2.0)
		near.append(f)
	var hp0 := near[0].hp + near[1].hp
	var tu := tank.uses
	var lu := luc.uses
	_check(s.combo_problem("navnada") == "" and s.use_combo("navnada"), "Návnada jde spustit")
	_check(tank.taunt_t > 0.0 and tank.uses == tu - 1 and luc.uses == lu - 1 and near[0].hp + near[1].hp < hp0, "Návnada: Výzva + Salva kolem tanka, po jednom použití")
	_check(s.combo_problem("navnada") != "", "po kombu se obě schopnosti nabíjejí")
	tank.uses = 2
	s._hurt(foe, luc, 99999.0)
	_check(tank.uses == 0, "žal Štítonoše: tank přijde o použití schopnosti")
	_check(s.combos().is_empty() or s.combo_problem("navnada") != "", "po smrti druha kombo nejde")
	s._hurt(foe, jez, 99999.0)
	_check(asa.rage_t > 3.9 and asa.rage_t < 4.1 and s.order_problem("asasin") != "", "žal Bratrů (úr. 1 poloviční): asasín 4 s zuří a neposlouchá")
	# Hammer and Anvil: the assassin finishes off a footman knocked down by the Charge
	var st2 := _setup_with(data, {})
	st2["bonds"] = _bond_pair("jezdec", "asasin", "bratri", 2)
	var s2 := Sim.new(data, st2, 92)
	var j2 := s2.by_id("jezdec")
	var pawn: Sim.Unit = null
	for f in s2.living(Sim.SIDE_FOE):
		if pawn == null and not f.leader and f.skill == "" and f.key == "lapka":
			pawn = f
		else:
			_park(f)
	pawn.pos = j2.pos + Vector2(0.0, 5.0)
	pawn.home = pawn.pos
	pawn.speed = 0.0
	pawn.asleep = false
	_check(s2.combos().size() == 1 and String(s2.combos()[0]["id"]) == "kladivo" and s2.combo_aimer("kladivo") == "jezdec", "Kladivo a kovadlina se míří Nájezdem")
	_check(s2.use_combo("kladivo", pawn.pos + Vector2(0.0, 1.5)), "Kladivo a kovadlina jde spustit")
	for i in 120:
		s2.step(DT)
		s2.events.clear()
		if not pawn.alive():
			break
	_check(not pawn.alive(), "Kladivo a kovadlina: sražený pěšák padl")
	# Confessor, Blood Brothers, Hunting Pair, Lance and Shield, Rivals
	var st3 := _setup_with(data, {})
	st3["bonds"] = _bond_pair("knez", "tank", "zpovednik", 3)
	st3["bonds"].merge(_bond_pair("lucistnik", "asasin", "lovci", 2))
	var s3 := Sim.new(data, st3, 93)
	var k3 := s3.by_id("knez")
	var t3 := s3.by_id("tank")
	t3.hp = 100.0
	s3._heal(k3, t3, 10.0)
	_check(is_equal_approx(t3.hp, 117.5), "Zpovědník (úr. 3): kněz léčí druha o 75 % víc")
	var a3 := s3.by_id("asasin")
	var l3 := s3.by_id("lucistnik")
	var e3 := s3.by_id("e1")
	e3.pos = a3.pos + Vector2(0.0, 4.0)
	e3.hp = 9999.0
	s3.use_ability("asasin", e3.id)
	_check(e3.mark_t > 0.0 and is_equal_approx(s3._dmg_mult(l3, e3), 2.0), "Lovecká dvojice (úr. 2): na cíl Úderu střílí lučištník ×2")
	s3._hurt(s3.by_id("e0"), k3, 99999.0)
	_check(is_equal_approx(s3.stat(t3, "utok"), -0.15), "žal na úrovni 3: druh do konce bitvy Síla −15 %")
	var st4 := _setup_with(data, {})
	st4["bonds"] = _bond_pair("jezdec", "tank", "kopi", 3)
	st4["bonds"].merge(_bond_pair("lucistnik", "asasin", "krev", 1))
	var s4 := Sim.new(data, st4, 94)
	var j4 := s4.by_id("jezdec")
	_check(j4.uses == 4, "Kopí a štít (úr. 3): jezdec +1 použití")
	j4.ability_cd = 20.0
	s4.use_ability("tank")
	_check(is_zero_approx(j4.ability_cd), "Kopí a štít: po schopnosti tanka má jezdec Nájezd nabitý")
	_check(s4.combos().size() == 1 and String(s4.combos()[0]["id"]) == "stit_a_kopi", "Štít a kopí je v kombech")
	var l4 := s4.by_id("lucistnik")
	var a4 := s4.by_id("asasin")
	l4.hp = 50.0
	a4.hp = 50.0
	s4._heal(null, l4, 20.0)
	_check(is_equal_approx(a4.hp, 55.0), "Pokrevní bratrství (úr. 1): léčení jednoho léčí druha z 25 %")
	var st5 := _setup_with(data, {})
	st5["bonds"] = _bond_pair("tank", "jezdec", "souperi", 1)
	var s5 := Sim.new(data, st5, 95)
	s5.by_id("tank").kills = 3
	s5.by_id("jezdec").kills = 1
	var g5 := s5.glory
	s5._end_oaths()
	_check(is_equal_approx(s5.glory, g5 + 15.0) and is_equal_approx(s5.stat(s5.by_id("tank"), "utok"), 0.1), "Soupeři: Útok +10 %, kdo zabil víc, přinese +15 slávy")


## Sandbox for ability tests: every enemy parked far away, heroes with the given abilities (and passives, bonds).
func _lab(data: Dictionary, abilities: Dictionary, pas: Dictionary = {}, bonds: Dictionary = {}, seed: int = 200) -> Sim:
	var st := _setup_with(data, pas)
	st["abilities"] = abilities
	st["bonds"] = bonds
	var s := Sim.new(data, st, seed)
	for f in s.living(Sim.SIDE_FOE):
		_park(f)
	return s


## Brings a parked enemy back: stands at `p`, awake, does not walk (speed 0).
func _foe_at(s: Sim, i: int, p: Vector2, hp: float = 500.0) -> Sim.Unit:
	var f := s.by_id("e%d" % i)
	f.pos = p
	f.home = p
	f.asleep = false
	f.hp = hp
	f.maxhp = hp
	f.speed = 0.0
	return f


func _steps(s: Sim, sec: float) -> void:
	for i in int(sec / DT):
		s.step(DT)
		s.events.clear()


## The ten new abilities (2.3d), ability swap and refinements (decision 05.11.2026).
func _test_new_abilities(data: Dictionary) -> void:
	print("Nové schopnosti")
	# data: refinements belong to an existing ability of their class, combos join two different classes
	var kn: Dictionary = data["units"]["knights"]
	var cls_of := {}
	for c: String in kn:
		for a: String in kn[c]["abilities"]:
			cls_of[a] = c
			_check((data["units"]["abilities"] as Dictionary).has(a), "schopnost %s je v datech" % a)
	var refines := {}
	for k: String in data["units"]["passives"]:
		var d: Variant = data["units"]["passives"][k]
		if d is Dictionary and String((d as Dictionary).get("kind", "")) == "refine":
			var ab := String(d["ability"])
			_check(String(cls_of.get(ab, "")) == String(d["class"]), "zušlechtění %s patří schopnosti své třídy" % k)
			refines[ab] = int(refines.get(ab, 0)) + 1
	for a: String in cls_of:
		_check(int(refines.get(a, 0)) == 2, "schopnost %s má 2 zušlechtění (má %d)" % [a, int(refines.get(a, 0))])
	var ncombo := 0
	for cid: String in data["units"]["combos"]:
		if cid.begins_with("_"):
			continue
		ncombo += 1
		var c: Dictionary = data["units"]["combos"][cid]
		_check(cls_of.has(c["a"]) and cls_of.has(c["b"]) and cls_of[c["a"]] != cls_of[c["b"]], "kombo %s spojuje dvě různé třídy" % cid)
	_check(ncombo == 15, "15 komb (je %d)" % ncombo)

	# swap: only before the battle, only from the class, refinements of the old ability fall away
	var s := _lab(data, {"tank": "hradba"}, {"tank": ["hlasita_vyzva", "ochrance"]})
	var tank := s.by_id("tank")
	_check(tank.ability == "hradba" and tank.uses == 3, "setup abilities: tank má Hradbu")
	_check(not tank.passives.has("hlasita_vyzva") and tank.passives.has("ochrance"), "zušlechtění Výzvy odpadne, ostatní pasivky zůstanou")
	_check(s.passives_for("tank").has("siroka_hradba") and not s.passives_for("tank").has("pevny_postoj"), "nabízí se jen zušlechtění vlastní schopnosti")
	_check(not s.set_ability("tank", "salva"), "schopnost cizí třídy nejde")
	_check(s.set_ability("tank", "uder_stitem") and tank.ability == "uder_stitem", "výměna před bitvou jde")

	# Bulwark
	s = _lab(data, {"tank": "hradba"}, {"tank": ["siroka_hradba"]})
	tank = s.by_id("tank")
	var luc := s.by_id("lucistnik")
	luc.pos = tank.pos + Vector2(3.5, 0.0)
	var base := 1.0 - luc.armor
	_check(s.use_ability("tank"), "Hradba jde použít")
	_check(is_equal_approx(s._taken_mult(luc), base * 0.5) and s._no_move(tank), "Hradba: druh do 4 m (Široká hradba) bere −50 %, tank stojí")
	luc.pos = tank.pos + Vector2(6.0, 0.0)
	_check(is_equal_approx(s._taken_mult(luc), base), "Hradba: daleko nic")
	_steps(s, 5.2)
	_check(not s._no_move(tank), "po Hradbě se tank zase hýbe")

	# Shield Bash (+ Repel)
	s = _lab(data, {"tank": "uder_stitem"}, {"tank": ["odrazeni"]})
	tank = s.by_id("tank")
	var f0 := _foe_at(s, 0, tank.pos + Vector2(0.3, 1.5))
	var f1 := _foe_at(s, 1, tank.pos + Vector2(-0.5, 1.6))
	var f2 := _foe_at(s, 2, tank.pos + Vector2(0.0, -1.9))
	var y0 := f0.pos.y
	_check(s.use_ability("tank"), "Úder štítem jde použít")
	_check(f0.stun_t > 1.4 and f1.stun_t > 1.4 and f0.hp < 500.0 and f2.stun_t == 0.0, "Úder štítem omráčí ty před tankem, za zády ne")
	_check(f0.pos.y > y0 + 0.5, "Odražení: nepřítel odletí dozadu")

	# Sacred Circle
	s = _lab(data, {"knez": "kruh"})
	var knez := s.by_id("knez")
	tank = s.by_id("tank")
	f0 = _foe_at(s, 0, tank.pos + Vector2(8.0, 3.0))
	f0.speed = 2.0
	var spot := tank.pos
	_check(s.use_ability("knez", spot), "Ochranný kruh jde použít")
	tank.hp = tank.maxhp * 0.5
	var th := tank.hp
	f0.pos = spot + Vector2(1.0, 0.0)
	_check(is_equal_approx(s._speed(f0), 2.0 * 0.7), "Ochranný kruh zpomalí nepřítele o 30 %")
	f0.pos = tank.pos + Vector2(8.0, 3.0)
	_steps(s, 1.1)
	_check(tank.hp >= th + 3.0, "Ochranný kruh léčí hrdiny uvnitř")

	# Holy Light (+ Purge)
	s = _lab(data, {"knez": "svetlo"}, {"knez": ["ocista"]})
	tank = s.by_id("tank")
	f0 = _foe_at(s, 0, tank.pos + Vector2(0.0, 1.0))
	f0.casting = true
	f0.cast_t = 5.0
	_check(s.use_ability("knez", f0.pos), "Svaté světlo jde použít")
	_check(f0.blind_t > 2.9 and not f0.casting, "Svaté světlo oslepí, Očista přeruší velitele")
	th = tank.hp
	_steps(s, 1.0)
	_check(is_equal_approx(tank.hp, th), "oslepený nepřítel neútočí")

	# Aimed Shot (+ Broken Will)
	s = _lab(data, {"lucistnik": "mirena"}, {"lucistnik": ["zlomena_vule"]})
	luc = s.by_id("lucistnik")
	f0 = _foe_at(s, 0, luc.pos + Vector2(0.0, 10.0))
	f0.casting = true
	f0.cast_t = 5.0
	var hp0 := f0.hp
	_check(s.use_ability("lucistnik", f0.id), "Mířená rána jde použít")
	var want := luc.dmg * 4.0 * (1.0 - f0.armor)
	_check(absf((hp0 - f0.hp) - want) < 0.5 and not f0.casting, "Mířená rána: 4× útok, přeruší velitele")
	_check(f0.fleeing or s._is_commander(f0), "Zlomená vůle: zasažený prchá")

	# Retreating Fire
	s = _lab(data, {"lucistnik": "ustup"})
	luc = s.by_id("lucistnik")
	f0 = _foe_at(s, 0, luc.pos + Vector2(0.0, 1.2))
	var d0 := luc.pos.distance_to(f0.pos)
	_check(s.use_ability("lucistnik"), "Ústupová palba jde použít")
	_check(luc.pos.distance_to(f0.pos) > d0 + 3.0 and f0.hp < 500.0, "Ústupová palba: odskok a šípy")

	# Banner
	s = _lab(data, {"jezdec": "korouhev"})
	var jez := s.by_id("jezdec")
	tank = s.by_id("tank")
	tank.pos = jez.pos + Vector2(3.0, 0.0)
	var u0 := s.stat(tank, "utok")
	_check(s.use_ability("jezdec"), "Korouhev jde použít")
	_check(is_equal_approx(s.stat(tank, "utok"), u0 + 0.2), "Korouhev: Útok +20 % do 6 m")
	tank.pos = jez.pos + Vector2(9.0, 0.0)
	_check(is_equal_approx(s.stat(tank, "utok"), u0), "Korouhev: daleko nic")

	# Ride Through
	s = _lab(data, {"jezdec": "prujezd"})
	jez = s.by_id("jezdec")
	f0 = _foe_at(s, 0, jez.pos + Vector2(0.2, 3.0))
	var x0 := f0.pos.x
	_check(s.use_ability("jezdec", jez.pos + Vector2(0.0, 7.0)), "Průjezd jde použít")
	_steps(s, 1.5)
	_check(f0.hp < 500.0 and absf(f0.pos.x - x0) > 1.0 and f0.stun_t < 0.01, "Průjezd: zasáhne, odhodí stranou, neomráčí")

	# Smoke (+ Poison Smoke)
	s = _lab(data, {"asasin": "kour"}, {"asasin": ["jedovaty_kour"]})
	tank = s.by_id("tank")
	f0 = _foe_at(s, 0, tank.pos + Vector2(1.0, 0.0))
	_check(s.use_ability("asasin", tank.pos), "Kouř jde použít")
	_check(not s._visible_knights().has(tank), "v Kouři hrdinu nikdo nevidí")
	hp0 = f0.hp
	_steps(s, 1.0)
	_check(f0.hp < hp0 - 2.0, "Jedovatý kouř pálí nepřátele uvnitř")

	# Throwing Knives (+ Poisoned Blades)
	s = _lab(data, {"asasin": "noze"}, {"asasin": ["jed"]})
	var asa := s.by_id("asasin")
	f0 = _foe_at(s, 0, asa.pos + Vector2(2.0, 3.0))
	f1 = _foe_at(s, 1, asa.pos + Vector2(-2.0, 4.0))
	_check(s.use_ability("asasin"), "Vrhací nože jdou použít")
	_check(f0.hp < 500.0 and f1.hp < 500.0 and f0.poison_t > 0.0, "Vrhací nože: zásahy, Jed na čepeli otráví")

	# Shadow Step: a kill with Shadow Strike recharges it by half
	s = _lab(data, {}, {"asasin": ["stinovy_krok"]})
	asa = s.by_id("asasin")
	f0 = _foe_at(s, 0, asa.pos + Vector2(0.0, 4.0), 1.0)
	s.use_ability("asasin", f0.id)
	_check(not f0.alive() and absf(asa.ability_cd - float(s.ability_of("asasin")["cooldown"]) * 0.5) < 0.01, "Stínový krok: zabití nabije Úder z poloviny")


## The ten new combos (2.3d): each appears with the right pair and does what it promises.
func _test_new_combos(data: Dictionary) -> void:
	print("Nová komba")
	# Blessed Bulwark
	var s := _lab(data, {"tank": "hradba"}, {}, _bond_pair("tank", "knez", "zpovednik", 2))
	var tank := s.by_id("tank")
	var luc := s.by_id("lucistnik")
	luc.pos = tank.pos + Vector2(1.0, 0.0)
	luc.hp = luc.maxhp * 0.4
	var lh := luc.hp
	_check(s.combo_problem("phradba") == "" and s.use_combo("phradba"), "Požehnaná hradba jde spustit")
	_check(tank.bulwark_t > 0.0 and luc.hp > lh, "Požehnaná hradba: Hradba a léčení u tanka")
	# Sanctuary
	s = _lab(data, {"tank": "hradba", "knez": "kruh"}, {}, _bond_pair("tank", "knez", "zpovednik", 2))
	tank = s.by_id("tank")
	_check(s.use_combo("svatyne") and is_equal_approx(tank.bulwark_mult, 0.4), "Svatyně: Hradba −60 %")
	var has_circle := false
	for z: Dictionary in s.zones:
		has_circle = has_circle or String(z.get("kind", "")) == "kruh"
	_check(has_circle, "Svatyně: kruh pod tankem")
	# Toppled Commander
	s = _lab(data, {"tank": "uder_stitem", "lucistnik": "mirena"}, {}, _bond_pair("tank", "lucistnik", "stitonos", 2))
	tank = s.by_id("tank")
	_check(s.combo_problem("velitel") != "", "Sražený velitel bez nepřítele před tankem nejde")
	var f0 := _foe_at(s, 0, tank.pos + Vector2(0.0, 1.5))
	_check(s.use_combo("velitel"), "Sražený velitel jde spustit")
	_check(f0.stun_t > 1.0 and f0.hp < 500.0 - s.by_id("lucistnik").dmg * 6.0 * (1.0 - f0.armor), "Sražený velitel: omráčení a Mířená ×2")
	# Banner of Faith
	s = _lab(data, {"jezdec": "korouhev"}, {}, _bond_pair("jezdec", "knez", "zpovednik", 2))
	var jez := s.by_id("jezdec")
	tank = s.by_id("tank")
	tank.pos = jez.pos + Vector2(1.0, 0.0)
	_check(s.use_combo("zastava") and jez.banner_t > 0.0 and tank.buff_t > 0.0, "Korouhev víry: Korouhev a Útok z Požehnání")
	# Holy Blinding
	s = _lab(data, {"knez": "svetlo"}, {}, _bond_pair("knez", "jezdec", "zpovednik", 2))
	var knez := s.by_id("knez")
	jez = s.by_id("jezdec")
	f0 = _foe_at(s, 0, knez.pos + Vector2(2.0, 6.0))
	_check(s.combo_aimer("oslepeni") == "knez" and s.use_combo("oslepeni", f0.pos), "Svaté oslepení se míří Světlem")
	_check(f0.blind_t > 0.0 and jez.dashing and is_equal_approx(jez.dash_stun, 2.0), "Svaté oslepení: oslepí a jezdec vyrazí")
	_steps(s, 2.0)
	_check(f0.hp < 500.0, "Svaté oslepení: Nájezd zasáhne oslepené")
	# Scatter
	s = _lab(data, {"jezdec": "prujezd"}, {}, _bond_pair("jezdec", "lucistnik", "lovci", 2))
	jez = s.by_id("jezdec")
	f0 = _foe_at(s, 0, jez.pos + Vector2(0.2, 3.0))
	var f1 := _foe_at(s, 1, jez.pos + Vector2(-0.2, 3.5))
	_check(s.use_combo("rozpraseni", jez.pos + Vector2(0.0, 7.0)), "Rozprášení jde spustit")
	var shot := false
	for i in int(1.5 / DT):
		s.step(DT)
		for e: Dictionary in s.events:
			shot = shot or (String(e.get("type", "")) == "ability" and String(e.get("id", "")) == "lucistnik")
		s.events.clear()
	_check(shot and f0.hp + f1.hp < 1000.0 - 12.0, "Rozprášení: na konci Průjezdu dopadne Salva")
	# Smoke Screen
	s = _lab(data, {"asasin": "kour", "lucistnik": "mirena"}, {}, _bond_pair("asasin", "lucistnik", "lovci", 2))
	luc = s.by_id("lucistnik")
	_check(s.combo_problem("clona") != "", "Kouřová clona bez nepřítele na dostřel nejde")
	f0 = _foe_at(s, 0, luc.pos + Vector2(0.0, 9.0))
	_check(s.use_combo("clona", luc.pos), "Kouřová clona jde spustit")
	_check(luc.hidden_t > 0.0 and f0.hp < 500.0 and not s._visible_knights().has(luc), "Kouřová clona: lučištník schovaný, Mířená zasáhne")
	# Veil of Mercy
	s = _lab(data, {"asasin": "kour"}, {}, _bond_pair("asasin", "knez", "krev", 2))
	tank = s.by_id("tank")
	tank.hp = tank.maxhp * 0.4
	var th := tank.hp
	_check(s.use_combo("zavoj", tank.pos) and tank.hp > th and s._in_smoke(tank.pos), "Závoj milosti: kouř a léčení na jednom místě")
	# Hailstorm
	s = _lab(data, {}, {}, _bond_pair("lucistnik", "asasin", "lovci", 2))
	s.set_ability("asasin", "noze")
	luc = s.by_id("lucistnik")
	f0 = _foe_at(s, 0, luc.pos + Vector2(0.0, 8.0))
	s.by_id("asasin").pos = f0.pos + Vector2(0.0, -5.0)
	_check(s.use_combo("krupobiti", f0.pos), "Krupobití jde spustit")
	_check(f0.vuln_t > 0.0 and s._taken_mult(f0) > (1.0 - f0.armor), "Krupobití: zasažení berou víc")
	# Absolution from the Shadows
	s = _lab(data, {"knez": "svetlo"}, {}, _bond_pair("knez", "asasin", "zpovednik", 2))
	knez = s.by_id("knez")
	var asa := s.by_id("asasin")
	f0 = _foe_at(s, 0, knez.pos + Vector2(1.0, 6.0))
	_check(s.use_combo("rozhreseni_stin", f0.pos), "Rozhřešení ze stínu jde spustit")
	_check(f0.blind_t > 0.0 and f0.hp < 500.0 and asa.pos.distance_to(f0.pos) < 1.5, "Rozhřešení ze stínu: asasín skočí za oslepeného")


## An alternative ability in real battles (one hero swapped, the others default): the auto-commander with
## ability hints still wins at least half (an elite a third), no stalemate, and the hint really uses the ability.
func _alt_balance(sid: String, cls: String, ab: String) -> void:
	var data := Sim.load_data(sid)
	var wins := 0
	var stuck := 0
	var used := 0
	var n := 6
	for i in n:
		var st := Sim.default_setup(data)
		st["abilities"] = {cls: ab}
		var s := Sim.new(data, st, 3000 + i)
		s.auto_command()
		while s.over == "" and s.t < 400.0:
			s.step(DT)
			for e: Dictionary in s.events:
				if String(e.get("type", "")) == "ability" and String(e.get("id", "")) == cls:
					used += 1
			s.events.clear()
			s.auto_command()
			_auto_abilities(s)
		if s.over == "":
			stuck += 1
		elif s.over == "win":
			wins += 1
	print("[%s] %s = %s: výhry %d/%d, použití za bitvu %.1f" % [sid, cls, ab, wins, n, float(used) / n])
	# the boss and elites need a third (2.3e: Shield Bash and Sacred Circle strengthened, a tank without Challenge can beat the boss)
	var need: int = n / 3 if sid == "zaverecna_bitva" or bool(data["scenario"].get("elite", false)) else n / 2
	_check(wins >= need, "[%s] %s se schopností %s by se mělo vyhrávat (%d/%d, potřeba %d)" % [sid, cls, ab, wins, n, need])
	_check(stuck == 0, "[%s] %s = %s: žádný pat" % [sid, cls, ab])
	_check(used >= n, "[%s] nápověda schopnost %s opravdu používá" % [sid, ab])


## Sandbox switches and commands (testing only): god, free uses, dummies, no end, spawn, kill, heal, refill,
## morale, combo presets for all combos.
func _test_sandbox(data: Dictionary) -> void:
	var st := Sim.default_setup(data)
	st["sandbox"] = {"god": true}
	var s := Sim.new(data, st, 81)
	var t := 0.0
	while s.over == "" and t < 120.0:
		s.auto_command()
		s.step(DT)
		t += DT
	var fallen := 0
	for k in s.knights():
		if not k.alive():
			fallen += 1
	_check(fallen == 0, "sandbox god: padl hrdina (%d)" % fallen)

	st = Sim.default_setup(data)
	st["sandbox"] = {"free_uses": true, "foes_idle": true, "endless": true, "no_foes": true}
	s = Sim.new(data, st, 82)
	_check(s.living(Sim.SIDE_FOE).is_empty(), "sandbox no_foes: na bojišti jsou nepřátelé")
	var id := s.sandbox_spawn("lapka", Vector2(0, 12))
	_check(id != "" and s.by_id(id) != null and s.group_of(id) >= 0, "sandbox spawn: nepřítel nevznikl nebo nemá skupinu")
	_check(s.sandbox_spawn("neexistuje", Vector2.ZERO) == "", "sandbox spawn: neznámý typ by neměl vzniknout")
	_check(s.sandbox_spawn("lapka", Vector2(8, 6)) == "", "sandbox spawn: nepřítel by neměl vzniknout ve vodě")
	var tank := s.by_id("tank")
	var uses := tank.uses
	_check(s.use_ability("tank") and s.use_ability("tank"), "sandbox free_uses: schopnost nejde použít dvakrát za sebou")
	_check(tank.uses == uses, "sandbox free_uses: ubylo použití (%d → %d)" % [uses, tank.uses])
	var foe := s.by_id(id)
	var p0 := foe.pos
	for i in 300:
		s.step(DT)
	_check(foe.pos.distance_to(p0) < 0.05 or not foe.alive(), "sandbox foes_idle: figurína se hnula")
	s.sandbox_kill_foes()
	s.step(DT)
	_check(s.living(Sim.SIDE_FOE).is_empty(), "sandbox kill: nepřátelé žijí")
	_check(s.over == "", "sandbox endless: bitva skončila")
	tank.hp = 5.0
	tank.uses = 0
	s.sandbox_heal()
	s.sandbox_refill()
	_check(tank.hp == tank.maxhp and tank.uses > 0, "sandbox heal/refill nefunguje")
	s.sandbox_spawn("strelec", Vector2(3, 10))
	s.sandbox_break_morale()
	_check(s.foes_broken, "sandbox: morálka se nezlomila")

	var n := 0
	for cid: String in data["units"]["combos"]:
		if cid.begins_with("_"):
			continue
		var cs := Sim.default_setup(data)
		cs["bonds"] = (data["house"].get("trial_bonds", {}) as Dictionary).duplicate(true)
		_check(Sim.combo_setup(data["units"], cs, cid), "sandbox kombo %s: předvolba selhala" % cid)
		var cs_sim := Sim.new(data, cs, 83)
		var found := false
		for c: Dictionary in cs_sim.combos():
			found = found or c["id"] == cid
		_check(found, "sandbox kombo %s: po předvolbě kombo chybí" % cid)
		if found:
			n += 1
	print("Sandbox: přepínače OK, předvolby komb %d" % n)


## Commanders differ by build and the build shows in the rules (decision 17.11.2026): the heavy one is pushed and
## stunned less, the shield catches blows from the front, the marksman backs away from a near hero (only so far).
func _test_commanders(data: Dictionary) -> void:
	var foes: Dictionary = data["units"]["foes"]
	var kuno: Dictionary = foes["vudce"]
	for k: String in ["vudce", "palic", "ostrostrelec", "setnik"]:
		var sc: Array = foes[k].get("scale", [])
		_check(sc.size() == 2, "%s: velitel má postavu (scale [šířka, výška])" % k)
	# the profile follows the build: heaviest = most health, slowest blows and steps; the burner fastest
	for k: String in ["palic", "ostrostrelec", "setnik"]:
		_check(float(kuno["hp"]) > float(foes[k]["hp"]) and float(kuno["mass"]) > float(foes[k].get("mass", 1.0)), "Hejtman je nejtěžší: nejvíc zdraví, nejvyšší hmotnost (proti %s)" % k)
		_check(float(foes["palic"]["speed"]) >= float(foes[k]["speed"]) and float(foes["palic"]["cd"]) <= float(foes[k]["cd"]), "Pálič je nejrychlejší (proti %s)" % k)
	for k: String in ["palic", "setnik"]:   # blows: only the melee commanders (the marksman's shots are slow anyway)
		_check(float(kuno["cd"]) > float(foes[k]["cd"]), "Hejtman má nejpomalejší údery z velitelů na blízko (proti %s)" % k)
	_check(float(foes["setnik"]["speed"]) <= float(kuno["speed"]) and float(kuno["speed"]) < float(foes["palic"]["speed"]), "Setník (zeď) a Hejtman chodí nejpomaleji")
	_check(float(foes["ostrostrelec"]["reach"]) > float(foes["strelec"]["reach"]), "Ostrostřelec střílí dál než střelec")
	var s := Sim.new(data, Sim.default_setup(data), 77)
	var tank := s.by_id("tank")
	var b := s.by_id("knez").pos + Vector2(0, -6)   # dry ground behind the squad, away from the river
	tank.pos = b
	for k in s.knights():
		if k != tank:
			k.pos = b + Vector2(-30, -10)   # the others out of the way
	var heavy := s.by_id(s.sandbox_spawn("vudce", b + Vector2(0, 1.2)))
	var light := s.by_id(s.sandbox_spawn("lapka", b + Vector2(3, 1.2)))
	_check(heavy != null and light != null, "Velitel a lapka se dají postavit na souš")
	if heavy == null or light == null:
		return
	# push: the same blow moves him 1/mass as far
	var p0 := heavy.pos
	s._push(heavy, Vector2(0, 3))
	var p1 := light.pos
	s._push(light, Vector2(0, 3))
	_check(is_equal_approx(heavy.pos.distance_to(p0) * float(kuno["mass"]), light.pos.distance_to(p1)), "Hmotnost: těžkého velitele odhodí úder méně (1/mass)")
	# stun: Shield Bash stuns him for stun_mult as long
	heavy.pos = tank.pos + Vector2(0, 1.0)
	light.pos = tank.pos + Vector2(0.4, 1.1)
	tank.face = Vector2(0, 1)
	var bash: Dictionary = data["units"]["abilities"]["uder_stitem"]
	var hit := s._shield_bash(tank, bash)
	_check(hit.has(heavy) and hit.has(light) and is_equal_approx(heavy.stun_t, float(bash["stun"]) * float(kuno["stun_mult"])) and is_equal_approx(light.stun_t, float(bash["stun"])), "Odolnost proti omráčení: Hejtman omráčený na stun_mult, lapka celý čas")
	# bodies: the lighter one gives way more
	heavy.pos = b + Vector2(8, 0)
	light.pos = b + Vector2(8.3, 0)
	var hp0 := heavy.pos
	var lp0 := light.pos
	s._separate()
	_check(light.pos.distance_to(lp0) > heavy.pos.distance_to(hp0) * 2.0, "Těla: lehčí uhne víc než těžký")
	# shield from the front: Sergeant takes mult of a blow from the front, all of it from behind
	var sg := s.by_id(s.sandbox_spawn("setnik", b + Vector2(-8, 0)))
	sg.face = Vector2(0, -1)
	tank.pos = sg.pos + Vector2(0, -1.0)
	var h0 := sg.hp
	s._hurt(tank, sg, 100.0, false)
	var front := h0 - sg.hp
	tank.pos = sg.pos + Vector2(0, 1.0)
	h0 = sg.hp
	s._hurt(tank, sg, 100.0, false)
	var back := h0 - sg.hp
	_check(is_equal_approx(front, back * float(foes["setnik"]["front_guard"]["mult"])), "Štít: zepředu %.0f, zezadu %.0f" % [front, back])
	# marksman: backs away from a near hero, never further than kite.limit from his post
	var mk := s.by_id(s.sandbox_spawn("ostrostrelec", b + Vector2(16, -4)))
	mk.asleep = false
	var lim := float(foes["ostrostrelec"]["kite"]["limit"])
	var start := mk.pos
	for i in 300:
		tank.pos = mk.pos + Vector2(0, 2.0)   # the hero keeps pressing him
		s._foe_shoot_or_walk(mk, tank, 1.0 / 30.0)
	_check(mk.pos.distance_to(start) > 2.0 and mk.pos.distance_to(mk.home) <= lim + 2.5, "Ostrostřelec ustupuje (%.1f m) a nejvýš do %.0f m od postu" % [mk.pos.distance_to(start), lim])


## Blows (decision 13.12.2026): damage lands at the contact after the windup, a blow at a target that left misses,
## the third blow of the tank's chain is heavy and staggers, knockdown lays down (a rider only staggers), the first
## exchange of a pair alternates, the hero archer backs away from a melee enemy.
func _test_blows(data: Dictionary) -> void:
	var s := _lab(data, {})
	var tank := s.by_id("tank")
	var f := _foe_at(s, 0, tank.pos + Vector2(0, 1.2))
	f.dmg = 0.0
	tank.t = 0.0
	var h0 := f.hp
	s._attack(tank, f)
	_check(is_equal_approx(f.hp, h0) and tank.strike_t > 0.0, "úder: při nápřahu zdraví ještě neubere")
	_steps(s, 0.4)
	_check(f.hp < h0, "úder: dopadne po nápřahu (%.0f → %.0f)" % [h0, f.hp])
	tank.t = 0.0
	tank.strike_t = -1.0
	s._attack(tank, f)
	f.pos += Vector2(0, 6)
	var h1 := f.hp
	_steps(s, 0.4)
	_check(is_equal_approx(f.hp, h1), "úder: cíl odešel z dosahu, rána propadne")
	f.pos -= Vector2(0, 6)
	# the chain: the third blow in a row is heavy and staggers the target out of its windup
	tank.chain_i = 0
	tank.last_swing_t = s.t
	var heavy := false
	for i in 3:
		tank.t = 0.0
		tank.strike_t = -1.0
		s._attack(tank, f)
		heavy = tank.strike_heavy
	_check(heavy and tank.chain_step == 2, "řada: třetí úder tanka je silný")
	f.strike_t = 0.3
	s._land(tank, f.id, 1.0, true, 0.0)
	_check(f.strike_t < 0.0 and f.t >= 0.5 - 0.001, "řada: silný úder zapotácí (cíl ztratí nápřah)")
	# knockdown: lies (in stun); a rider stays in the saddle
	s._knockdown(f, 1.5)
	_check(f.down_t > 1.0 and f.stun_t >= f.down_t, "knockdown: nepřítel leží a je omráčený")
	var j := s.by_id("jezdec")
	s._knockdown(j, 1.5)
	_check(j.down_t <= 0.0 and j.stun_t <= 0.0, "knockdown: jezdec zůstává v sedle (jen zapotácení)")
	# alternating: the first exchange of a pair moves the struck one's blow by half an interval
	var s2 := _lab(data, {})
	var t2 := s2.by_id("tank")
	var g := _foe_at(s2, 1, t2.pos + Vector2(0, 1.2))
	g.target_id = "tank"
	g.t = 0.0
	t2.t = 0.0
	s2._attack(t2, g)
	_check(g.t >= g.cd * 0.5 - 0.001, "střídání ran: zasažený čeká půl intervalu (%.2f)" % g.t)
	# the hero archer backs away from a melee enemy
	var s3 := _lab(data, {})
	var a := s3.by_id("lucistnik")
	var e := _foe_at(s3, 2, a.pos + Vector2(0, 1.5))
	e.dmg = 0.0
	_steps(s3, 0.6)
	_check(a.pos.distance_to(e.pos) > 2.0, "lučištník couvá před nepřítelem na blízko (%.1f m)" % a.pos.distance_to(e.pos))

