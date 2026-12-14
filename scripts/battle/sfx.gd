extends Node3D
## Sound mix of a fight (hit feel): many units strike at once, so sounds go through rules, not straight out.
## - priority: a blow with a hero in it, a heavy blow and a death win; a full category pushes out its least
##   important sound (or the new one is dropped when it matters less than all that play)
## - budget per category (impact, whoosh, clang) and merging: blows of one category within `merge_ms` become one
##   sound, a little louder, instead of a smear
## - position: 3D players, quieter with distance from the camera, off screen much quieter, left and right
## - variation: several variants per sound, never the same one twice in a row, pitch and volume vary
## - buses: SFX (compressor + limiter, so stacking never clips) and SFX_small under it, which ducks for a moment
##   when a big moment plays
## Numbers in data/hit_feel.json `sound`. Placeholder sounds are generated here until recordings exist
## (audio/sfx/<name>_01.wav … replace them when present).

const BUS := "SFX"
const BUS_SMALL := "SFX_small"
const CATEGORY := {"cut": "impact", "cut_heavy": "impact", "clang": "clang", "whoosh": "whoosh"}
const BIG_PRIO := 4        # this priority and above ducks the small sounds

var cfg: Dictionary = {}   # hit_feel.json `sound`
var time_scale := 1.0      # battle speed (pitch follows slow motion a little)
var _streams: Dictionary = {}     # name -> Array[AudioStreamWAV]
var _last_variant: Dictionary = {}
var _pool: Array[AudioStreamPlayer3D] = []
var _info: Dictionary = {}        # player -> {cat, prio, t, base_db}
var _clock := 0.0
var _duck_t := 0.0
var _bed: AudioStreamPlayer = null   # the sound of the fight: a loop whose loudness follows how many fight
var _bed_level := 0.0                # 0..1, smoothed
var bed_target := 0.0                # 0..1, set by the battle every frame (fighting units near the camera)
var played := 0                   # sounds started (test, info)
var merged := 0                   # blows merged into a sound already playing
var dropped := 0                  # sounds not played (budget full of more important ones)


func _ready() -> void:
	_ensure_buses()
	var n := int(_cfg("voices", 12))
	for i in n:
		var p := AudioStreamPlayer3D.new()
		p.bus = BUS_SMALL
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.unit_size = float(_cfg("unit_size", 18.0))
		p.max_distance = float(_cfg("max_distance", 90.0))
		p.panning_strength = 0.8
		p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		# far away a sound loses its highs too, not just loudness
		p.attenuation_filter_cutoff_hz = float(_cfg("far_cutoff_hz", 3500.0))
		p.attenuation_filter_db = -18.0
		add_child(p)
		_pool.append(p)
	_bed = AudioStreamPlayer.new()
	_bed.bus = BUS_SMALL
	_bed.stream = _make_bed()
	_bed.volume_db = -80.0
	add_child(_bed)
	var nv := int(_cfg("variants", 4))
	for name: String in CATEGORY:
		_streams[name] = _load_or_synth(name, nv)


func _cfg(key: String, def: Variant) -> Variant:
	return cfg.get(key, def)


## Buses made at runtime when the project has none: SFX (compressor, limiter) → Master, SFX_small → SFX.
static func _ensure_buses() -> void:
	if AudioServer.get_bus_index(BUS) < 0:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, BUS)
		AudioServer.set_bus_send(i, "Master")
		var comp := AudioEffectCompressor.new()
		comp.threshold = -16.0
		comp.ratio = 4.0
		comp.attack_us = 5000.0
		comp.release_ms = 120.0
		AudioServer.add_bus_effect(i, comp)
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -1.0
		AudioServer.add_bus_effect(i, lim)
	if AudioServer.get_bus_index(BUS_SMALL) < 0:
		AudioServer.add_bus()
		var j := AudioServer.bus_count - 1
		AudioServer.set_bus_name(j, BUS_SMALL)
		AudioServer.set_bus_send(j, BUS)
		# the small sounds keep no deep bass (it piles up into a hum); the big moments keep theirs on SFX
		var hp := AudioEffectHighPassFilter.new()
		hp.cutoff_hz = 140.0
		AudioServer.add_bus_effect(j, hp)


func _process(delta: float) -> void:
	_clock += delta
	# ducking: the small sounds dip under a big moment and come back
	var j := AudioServer.get_bus_index(BUS_SMALL)
	if j >= 0:
		_duck_t = maxf(0.0, _duck_t - delta)
		var target := float(_cfg("duck_db", -6.0)) if _duck_t > 0.0 else 0.0
		var now := AudioServer.get_bus_volume_db(j)
		AudioServer.set_bus_volume_db(j, lerpf(now, target, minf(1.0, delta * (30.0 if target < now else 6.0))))
	_update_bed(delta)


## The sound of the fight: loudness follows bed_target (0 = silence, 1 = a full melee near the camera), rising faster
## than it falls; under -50 dB it stops.
func _update_bed(delta: float) -> void:
	if _bed == null:
		return
	var b: Dictionary = _cfg("bed", {})
	var rate := float(b.get("attack", 1.5)) if bed_target > _bed_level else float(b.get("release", 0.6))
	_bed_level = move_toward(_bed_level, clampf(bed_target, 0.0, 1.0), delta * rate)
	if _bed_level <= 0.01:
		if _bed.playing:
			_bed.stop()
		return
	if not _bed.playing:
		_bed.play(randf() * 3.0)
	_bed.volume_db = float(b.get("max_db", -12.0)) + float(_cfg("volume_db", -4.0)) + linear_to_db(sqrt(_bed_level))
	_bed.pitch_scale = clampf(time_scale * Engine.time_scale, 0.5, 1.0)


## Stops the sound of the fight (pause, end of the battle) without fading.
func bed_pause(paused: bool) -> void:
	if _bed != null:
		_bed.stream_paused = paused


## Plays sound `name` at `pos` with priority `prio` (0 = only if nothing else plays in its category, 5 = a hero's
## death). db = loudness on top of the sound's level. Returns true when it plays (or merged into one that plays).
func play(name: String, pos: Vector3, prio: int, db: float = 0.0) -> bool:
	if not _streams.has(name) or prio < 0:
		return false
	var cat := String(CATEGORY.get(name, "impact"))
	var budget := int((_cfg("budget", {}) as Dictionary).get(cat, 3))
	var merge := float(_cfg("merge_ms", 50.0)) / 1000.0
	var active: Array[AudioStreamPlayer3D] = []
	for p in _pool:
		if p.playing and _info.has(p) and String(_info[p]["cat"]) == cat:
			active.append(p)
	# merging: a blow of the same category a moment ago and nearby → that sound gets a little louder instead
	for p in active:
		var inf: Dictionary = _info[p]
		if _clock - float(inf["t"]) <= merge and p.global_position.distance_to(pos) < 8.0:
			if prio > int(inf["prio"]):
				inf["prio"] = prio
			p.volume_db = minf(p.volume_db + 1.5, float(inf["base_db"]) + 4.0)
			merged += 1
			return true
	var voice: AudioStreamPlayer3D = null
	if active.size() >= budget:
		# the category is full: push out its least important (and oldest) sound, if the new one matters more
		var worst: AudioStreamPlayer3D = null
		for p in active:
			if worst == null or _less(p, worst):
				worst = p
		if worst == null or int(_info[worst]["prio"]) >= prio:
			dropped += 1
			return false
		worst.stop()
		voice = worst
	if voice == null:
		voice = _free_voice(prio)
		if voice == null:
			dropped += 1
			return false
	var on_screen := true
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null and not cam.is_position_in_frustum(pos):
		on_screen = false
	var vol := float(_cfg("volume_db", -4.0)) + db + randf_range(-1.0, 1.0) * float(_cfg("vol_var_db", 2.0))
	if not on_screen:
		vol += float(_cfg("offscreen_db", -10.0))
	var pv := float(_cfg("pitch_var", 0.15))
	voice.stream = _pick(name)
	voice.global_position = pos
	voice.volume_db = vol
	voice.pitch_scale = maxf(0.2, (1.0 + randf_range(-pv, pv)) * clampf(time_scale * Engine.time_scale, 0.35, 1.0))
	voice.bus = BUS if prio >= BIG_PRIO else BUS_SMALL
	voice.unit_size = float(_cfg("unit_size", 18.0))
	voice.play()
	_info[voice] = {"cat": cat, "prio": prio, "t": _clock, "base_db": vol}
	if prio >= BIG_PRIO:
		_duck_t = float(_cfg("duck_time", 0.3))
	played += 1
	return true


## Is sound a less important than b (lower priority, or the same and older)?
func _less(a: AudioStreamPlayer3D, b: AudioStreamPlayer3D) -> bool:
	var pa := int(_info[a]["prio"])
	var pb := int(_info[b]["prio"])
	if pa != pb:
		return pa < pb
	return float(_info[a]["t"]) < float(_info[b]["t"])


## A free voice; all busy → the least important of all, if it matters less than the new sound.
func _free_voice(prio: int) -> AudioStreamPlayer3D:
	var worst: AudioStreamPlayer3D = null
	for p in _pool:
		if not p.playing:
			return p
		if _info.has(p) and (worst == null or _less(p, worst)):
			worst = p
	if worst != null and int(_info[worst]["prio"]) < prio:
		worst.stop()
		return worst
	return null


## A variant, never the one played last.
func _pick(name: String) -> AudioStream:
	var list: Array = _streams[name]
	if list.size() == 1:
		return list[0]
	var last := int(_last_variant.get(name, -1))
	var i := randi() % (list.size() - 1)
	if i >= last and last >= 0:
		i += 1
	_last_variant[name] = i
	return list[i]


## Sounds currently playing in a category (test, info).
func playing_count(cat: String) -> int:
	var n := 0
	for p in _pool:
		if p.playing and _info.has(p) and String(_info[p]["cat"]) == cat:
			n += 1
	return n


# ---------------------------------------------------------------- sounds: recordings if present, else generated

## audio/sfx/<name>_01.wav, _02.wav … when recorded; otherwise `n` generated variants.
static func _load_or_synth(name: String, n: int) -> Array:
	var out: Array = []
	for i in range(1, 21):
		var path := "res://audio/sfx/%s_%02d.wav" % [name, i]
		if ResourceLoader.exists(path):
			out.append(load(path))
	if not out.is_empty():
		return out
	for v in n:
		match name:
			"cut":
				out.append(_synth_impact(false, false, v))
			"cut_heavy":
				out.append(_synth_impact(true, false, v))
			"clang":
				out.append(_synth_impact(false, true, v))
			"whoosh":
				out.append(_synth_whoosh(v))
	return out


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


## The fight from a distance, 4 s loop: a scuffle of low noise, clanks of metal, dull knocks and wood, at random.
## Made seamless: events near the end wrap to the start.
static func _make_bed() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var dur := 4.0
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var env := 0.5
	for i in n:   # scuffle: brown-ish noise with a slow wobble
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.06
		if i % 2205 == 0:
			env = rng.randf_range(0.25, 0.7)
		out[i] = lp * env * 0.5
	var events := int(dur * 11.0)
	for e in events:
		var start := rng.randi() % n
		var kind := rng.randf()
		var amp := rng.randf_range(0.08, 0.3)
		var length := int(RATE * (0.12 if kind < 0.5 else 0.06))
		var f1 := rng.randf_range(1600.0, 3800.0)
		var f2 := f1 * rng.randf_range(1.35, 1.6)
		var fk := rng.randf_range(180.0, 320.0)
		var nz := 0.0
		for k in length:
			var t := float(k) / RATE
			var v := 0.0
			if kind < 0.5:   # metal clank
				v = (sin(TAU * f1 * t) * 0.6 + sin(TAU * f2 * t) * 0.4) * exp(-t / 0.035)
			else:   # knock: a short mid thud with a little noise
				nz += (rng.randf_range(-1.0, 1.0) - nz) * 0.4
				v = (sin(TAU * fk * t) * 0.7 + nz * 0.5) * exp(-t / 0.018)
			var idx := (start + k) % n
			out[idx] += v * amp
	var w := _to_wav(out)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	return w


## Blow: a short crack of noise, a body knock; metal = ringing partials. A normal blow is short and mid-range (no
## deep bass: overlapping basses hum); the heavy one keeps the low thump. Variant v shifts the noise, the body
## pitch and the decays, so two blows never sound the same.
static func _synth_impact(heavy: bool, metal: bool, v: int = 0) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = (11 if heavy else (23 if metal else 5)) * 97 + v * 131
	var dur := 0.45 if metal else (0.3 if heavy else 0.12)
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var f0 := (70.0 if heavy else 230.0) * rng.randf_range(0.85, 1.15)
	var crack_d := (0.02 if heavy else 0.01) * rng.randf_range(0.8, 1.3)
	var body_d := (0.09 if heavy else 0.022) * rng.randf_range(0.85, 1.2)
	var lpk := (0.55 if metal else 0.3) * rng.randf_range(0.8, 1.2)
	var parts: Array = []
	if metal:
		for base: float in [1730.0, 2710.0, 3950.0, 5230.0]:
			parts.append([base * rng.randf_range(0.93, 1.07), rng.randf_range(0.05, 0.17), rng.randf_range(0.12, 0.35)])
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += (rng.randf_range(-1.0, 1.0) - lp) * lpk
		var crack := lp * exp(-t / crack_d) * 0.9
		phase += TAU * f0 * (1.0 + 0.8 * exp(-t / 0.02)) / RATE
		var thump := sin(phase) * exp(-t / body_d) * (1.0 if heavy else 0.55)
		var ring := 0.0
		for pr: Array in parts:
			ring += sin(TAU * float(pr[0]) * t) * exp(-t / float(pr[1])) * float(pr[2])
		if metal:
			thump *= 0.4
		out[i] = (crack + thump + ring) * 0.8 * minf(1.0, t / 0.0015)
	return _to_wav(out)


## Swing: band-limited noise swelling and fading over ~0.2 s; variants differ in length and colour.
static func _synth_whoosh(v: int = 0) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3 + v * 17
	var dur := 0.24 * rng.randf_range(0.8, 1.15)
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp1 := 0.0
	var lp2 := 0.0
	var bright := rng.randf_range(0.28, 0.42)
	for i in n:
		var t := float(i) / dur / RATE
		var env := sin(PI * pow(t, 0.7)) ** 2
		var a := 0.04 + bright * env
		lp1 += (rng.randf_range(-1.0, 1.0) - lp1) * a
		lp2 += (lp1 - lp2) * a
		out[i] = (lp1 - lp2) * env * 2.2
	return _to_wav(out)
