extends RefCounted
## Battlefield look "medieval diorama" (style test 2.0s, decision 07.11.2026): the map is a piece of land whose edges
## drop as cliffs into fog (as in Bad North), flat-shaded low-poly, soft light and fog by time of day (data/looks.json),
## a thin dark outline around silhouettes, water with foam. Used for scenarios with a "look" key; the simulation
## does not know about any of it (purely visual, coordinates as in battlefield.gd: Vector3(x, height, -y)).

const ENV_SHADER := preload("res://art/look/env.gdshader")
const WATER_SHADER := preload("res://art/look/water.gdshader")
const FALL_SHADER := preload("res://art/look/fall.gdshader")
const OUTLINE_SHADER := preload("res://art/look/outline.gdshader")
const GROUND_SHADER := preload("res://art/look/ground.gdshader")

const CELL := 1.0           # terrain grid (m)
const WATER_Y := -0.32      # water surface
const BED_Y := -0.95        # river bed in the middle
const CLIFF_BOTTOM := -11.0

const DECK_Y := 0.18        # bridge deck (underside of the planks)
const DECK_TOP := 0.27      # where feet stand on the bridge

static var _mats := {}
static var _river: Dictionary = {}      # river of the battlefield built last (ground_y)
static var _rock_meshes: Array = []


static func load_look(scenario: Dictionary) -> Dictionary:
	var looks: Dictionary = {}
	var f := FileAccess.open("res://data/looks.json", FileAccess.READ)
	if f != null:
		var parsed: Variant = JSON.parse_string(f.get_as_text())
		if parsed is Dictionary:
			looks = parsed
	var key := String(scenario.get("look", "morning"))
	return looks.get(key, looks.get("morning", {}))


static func c(look: Dictionary, key: String, i: int = -1, fallback: String = "#ff00ff") -> Color:
	var v: Variant = look.get(key, fallback)
	if v is Array:
		v = (v as Array)[clampi(i, 0, (v as Array).size() - 1)] if i >= 0 else (v as Array)[0]
	return Color(String(v))


## Shared environment material for a colour (flat facets, soft wrap light).
static func env_mat(color: Color, vertex_colors: bool = false, sway: float = 0.0, ground_darken: float = 0.0, flat: bool = true) -> ShaderMaterial:
	var key := "%s|%s|%.2f|%.2f|%s" % [color.to_html(), vertex_colors, sway, ground_darken, flat]
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = ENV_SHADER
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("use_vertex_color", vertex_colors)
	m.set_shader_parameter("sway", sway)
	m.set_shader_parameter("ground_darken", ground_darken)
	m.set_shader_parameter("flat_normals", flat)
	_mats[key] = m
	return m


# ------------------------------------------------------------------ noise helpers (deterministic, no textures)

static func _hash(x: float, y: float) -> float:
	return fposmod(sin(x * 127.1 + y * 311.7) * 43758.5453, 1.0)


static func _noise(x: float, y: float) -> float:
	var ix := floorf(x)
	var iy := floorf(y)
	var fx := x - ix
	var fy := y - iy
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	var a := lerpf(_hash(ix, iy), _hash(ix + 1.0, iy), fx)
	var b := lerpf(_hash(ix, iy + 1.0), _hash(ix + 1.0, iy + 1.0), fx)
	return lerpf(a, b, fy)


# ------------------------------------------------------------------ build

static func build(root: Node3D, scenario: Dictionary, camera_defaults: Dictionary = {}) -> void:
	var look := load_look(scenario)
	_environment(root, look)
	var area := _area(scenario, camera_defaults)
	var river: Dictionary = scenario.get("river", {})
	_river = river
	var terrain := _terrain(root, scenario, look, area, river)
	if not river.is_empty():
		_water(root, look, area, river, terrain)
		_crossings(root, look, river)
		_bank_rocks(root, look, area, river)
	_forests(root, scenario, look, river)
	_houses(root, scenario, look, river)
	_vegetation(root, scenario, look, area, river)
	_camp(root, scenario, look)
	_merge_static(root)


## Static environment pieces (trees, bushes, rocks, the bridge, tents, camp stones: every MeshInstance3D with an
## env_mat material) merged into one mesh per shader setting (audit 11.12.2026: each piece was its own draw call,
## ~1,400 on The River Bridge). The colour goes into the vertex colours (linear^(1/2.2), the shader raises it back
## by 2.2, so it is exact), the sway weight of each vertex into UV.x (sway × height in the piece, as before). The
## look does not change; the pieces must not be needed as nodes later (nothing refers to them).
static var last_merge := {}   # {"pieces", "verts_in", "verts_out", "meshes"} of the last _merge_static (tests)


static func _merge_static(root: Node3D) -> void:
	var verts_in := 0
	var buckets := {}   # key -> {"v", "n", "c", "uv", "i", "mat_args", "shadow"}
	var done: Array[MeshInstance3D] = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		for ch: Node in nd.get_children():
			stack.append(ch)
		var mi := nd as MeshInstance3D
		if mi == null or mi.mesh == null or not (mi.material_override is ShaderMaterial):
			continue
		var m := mi.material_override as ShaderMaterial
		if m.shader != ENV_SHADER or mi.mesh.get_surface_count() != 1:
			continue
		var xf := mi.transform
		var par := mi.get_parent()
		while par != root and par is Node3D:
			xf = (par as Node3D).transform * xf
			par = par.get_parent()
		if par != root:
			continue
		var sway := float(m.get_shader_parameter("sway"))
		var vc := bool(m.get_shader_parameter("use_vertex_color"))
		var gd := float(m.get_shader_parameter("ground_darken"))
		var flat := bool(m.get_shader_parameter("flat_normals"))
		var shadow := int(mi.cast_shadow)
		var key := "%s|%.2f|%s|%d" % [sway > 0.0, gd, flat, shadow]
		if not buckets.has(key):
			buckets[key] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(),
				"uv": PackedVector2Array(), "i": PackedInt32Array(), "sway": sway > 0.0, "gd": gd, "flat": flat, "shadow": shadow}
		var bk: Dictionary = buckets[key]
		var arr := mi.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		if verts.is_empty():
			continue
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR] if arr[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var lin := (m.get_shader_parameter("albedo") as Color).srgb_to_linear()
		var nb := xf.basis.inverse().transposed()
		var sc := (xf.basis.x.length() + xf.basis.y.length() + xf.basis.z.length()) / 3.0
		# packed arrays are values in GDScript: take them out, append, put them back
		verts_in += verts.size()
		var bv: PackedVector3Array = bk["v"]
		var bn: PackedVector3Array = bk["n"]
		var bc: PackedColorArray = bk["c"]
		var buv: PackedVector2Array = bk["uv"]
		var bi: PackedInt32Array = bk["i"]
		var base := bv.size()
		for k in verts.size():
			var lv := verts[k]
			bv.append(xf * lv)
			bn.append((nb * norms[k]).normalized() if k < norms.size() else Vector3.UP)
			var col := lin
			if vc and k < cols.size():
				col = Color(lin.r * pow(cols[k].r, 2.2), lin.g * pow(cols[k].g, 2.2), lin.b * pow(cols[k].b, 2.2))
			bc.append(Color(pow(col.r, 1.0 / 2.2), pow(col.g, 1.0 / 2.2), pow(col.b, 1.0 / 2.2)))
			buv.append(Vector2(sway * maxf(lv.y, 0.0) * sc, 0.0))
		if idx.is_empty():
			for k in verts.size():
				bi.append(base + k)
		else:
			for k in idx:
				bi.append(base + k)
		bk["v"] = bv
		bk["n"] = bn
		bk["c"] = bc
		bk["uv"] = buv
		bk["i"] = bi
		done.append(mi)
	for mi in done:
		var par := mi.get_parent()
		par.remove_child(mi)
		mi.free()
		while par != root and par is Node3D and par.get_child_count() == 0 and par.get_script() == null:
			var up := par.get_parent()
			up.remove_child(par)
			par.free()
			par = up
	var verts_out := 0
	var meshes := 0
	for key: String in buckets.keys():
		var bk: Dictionary = buckets[key]
		if (bk["v"] as PackedVector3Array).is_empty():
			continue
		verts_out += (bk["v"] as PackedVector3Array).size()
		meshes += 1
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = bk["v"]
		arrays[Mesh.ARRAY_NORMAL] = bk["n"]
		arrays[Mesh.ARRAY_COLOR] = bk["c"]
		arrays[Mesh.ARRAY_TEX_UV] = bk["uv"]
		arrays[Mesh.ARRAY_INDEX] = bk["i"]
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mat := env_mat(Color.WHITE, true, 0.0, float(bk["gd"]), bool(bk["flat"])).duplicate() as ShaderMaterial
		mat.set_shader_parameter("sway_from_uv", bool(bk["sway"]))
		var out := MeshInstance3D.new()
		out.name = "MergedStatic"
		out.mesh = am
		out.material_override = mat
		out.cast_shadow = bk["shadow"]
		root.add_child(out)
	last_merge = {"pieces": done.size(), "verts_in": verts_in, "verts_out": verts_out, "meshes": meshes}


## The diorama's extent (sim coordinates): scenario "diorama" [x0, x1, y0, y1], otherwise the camera's pan bounds
## plus what the camera sees around them.
static func _area(scenario: Dictionary, camera_defaults: Dictionary) -> Rect2:
	if scenario.has("diorama"):
		var d: Array = scenario["diorama"]
		return Rect2(float(d[0]), float(d[2]), float(d[1]) - float(d[0]), float(d[3]) - float(d[2]))
	var cam: Dictionary = camera_defaults.duplicate()
	cam.merge(scenario.get("camera", {}), true)
	var b: Array = cam.get("bounds", [-6, 6, 0, 10])
	return Rect2(float(b[0]) - 18.0, float(b[2]) - 10.0, float(b[1]) - float(b[0]) + 36.0, float(b[3]) - float(b[2]) + 28.0)


static func _environment(root: Node3D, look: Dictionary) -> void:
	var env := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = c(look, "bg", 0)
	sky_mat.sky_horizon_color = c(look, "bg", 1)
	sky_mat.ground_horizon_color = c(look, "fog")
	sky_mat.ground_bottom_color = c(look, "fog").darkened(0.08)
	sky_mat.sun_angle_max = 0.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = c(look, "ambient")
	env.ambient_light_energy = float(look.get("ambient_energy", 0.6))
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = {"agx": Environment.TONE_MAPPER_AGX, "filmic": Environment.TONE_MAPPER_FILMIC, "aces": Environment.TONE_MAPPER_ACES, "linear": Environment.TONE_MAPPER_LINEAR}.get(String(look.get("tonemap", "filmic")), Environment.TONE_MAPPER_FILMIC)
	env.tonemap_exposure = float(look.get("exposure", 1.0))
	env.ssao_enabled = bool(look.get("ssao", false))
	env.ssao_radius = 0.6
	env.ssao_intensity = float(look.get("ssao_intensity", 0.9))
	env.ssao_light_affect = 0.1
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = c(look, "fog")
	env.fog_density = float(look.get("fog_density", 0.012))
	env.fog_sky_affect = 0.0
	env.fog_height = -1.5
	env.fog_height_density = 0.45
	var g: Array = look.get("grade", [1.0, 1.0, 1.0])
	env.adjustment_enabled = true
	env.adjustment_saturation = float(g[0])
	env.adjustment_contrast = float(g[1])
	env.adjustment_brightness = float(g[2])
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)

	var sun := DirectionalLight3D.new()
	var s: Array = look.get("sun", [-52, 32])
	sun.rotation_degrees = Vector3(float(s[0]), float(s[1]), 0)
	sun.light_color = c(look, "sun_color")
	sun.light_energy = float(look.get("sun_energy", 1.4))
	sun.shadow_enabled = true
	sun.shadow_blur = float(look.get("shadow_blur", 1.3))
	sun.shadow_opacity = float(look.get("shadow_opacity", 0.62))
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 60.0
	sun.directional_shadow_blend_splits = true
	root.add_child(sun)


## How far the river bank is pushed into the river at x (0..~0.8 m). The simulation's river is the straight band
## y0..y1; the visible bank only ever moves into that band (never onto the land heroes walk on), and stays straight
## by the crossings so bridges sit on their abutments.
static func _bank_in(x: float, river: Dictionary, seed: float) -> float:
	var k := 1.0
	for cr: Dictionary in river.get("crossings", []):
		var d := maxf(float(cr["x0"]) - x, x - float(cr["x1"]))
		k = minf(k, smoothstep(0.3, 2.6, d))
	return _noise(x * 0.2 + seed, seed * 0.37) * 1.25 * k


## Height of the land at a sim point: gentle undulation, a sandy beach of varying width sloping to the water line,
## then the channel (shallow at fords).
static func _height(p: Vector2, river: Dictionary) -> float:
	var h := (_noise(p.x * 0.12, p.y * 0.12) - 0.5) * 0.18 + (_noise(p.x * 0.4 + 7.0, p.y * 0.4) - 0.5) * 0.025
	if river.is_empty():
		return h
	var lo := float(river["y0"]) + _bank_in(p.x, river, 21.0)
	var hi := float(river["y1"]) - _bank_in(p.x, river, 5.0)
	var near_lo := p.y - lo < hi - p.y
	var s := minf(p.y - lo, hi - p.y)                      # > 0 inside the river
	var beach := 0.7 + _noise(p.x * 0.23 + (40.0 if near_lo else 80.0), 1.5) * 1.3
	if s <= -beach:
		return h
	if s <= 0.0:
		return lerpf(h, -0.27, smoothstep(-beach, 0.0, s))
	var bed := BED_Y
	for cr: Dictionary in river.get("crossings", []):
		if String(cr.get("kind", "")) == "brod" and p.x > float(cr["x0"]) - 0.5 and p.x < float(cr["x1"]) + 0.5:
			bed = WATER_Y - 0.12   # ford: shallow
	return lerpf(-0.27, bed, smoothstep(0.0, 0.9, s))


## Where a unit's feet are at a sim point: the land, or the deck of a bridge or footbridge (with a short ramp at
## both ends). Purely visual; the simulation is flat.
static func ground_y(p: Vector2) -> float:
	var h := _height(p, _river)
	if _river.is_empty():
		return h
	var lo := float(_river["y0"])
	var hi := float(_river["y1"])
	for cr: Dictionary in _river.get("crossings", []):
		if String(cr.get("kind", "most")) == "brod":
			continue
		var half := (float(cr["x1"]) - float(cr["x0"])) / 2.0
		var cx := (float(cr["x0"]) + float(cr["x1"])) / 2.0
		if absf(p.x - cx) > half * 1.15 + 0.2:
			continue
		var inside := minf(p.y - (lo - 1.7), (hi + 1.7) - p.y)   # ramps start 1.7 m before the water
		if inside > 0.0:
			h = maxf(h, lerpf(h, DECK_TOP, smoothstep(0.0, 0.7, inside)))
	return maxf(h, WATER_Y - 0.2)


## Terrain: a grid of flat-shaded triangles with vertex colours, edges pushed out and in by noise, corners cut,
## and cliff walls down into the fog. Returns {"edge_x": [left x at the river, right x at the river]}.
static func _terrain(root: Node3D, scenario: Dictionary, look: Dictionary, area: Rect2, river: Dictionary) -> Dictionary:
	var nx := int(ceilf(area.size.x / CELL))
	var ny := int(ceilf(area.size.y / CELL))
	var lo := float(river.get("y0", 1e9))
	var hi := float(river.get("y1", -1e9))
	# grid points (sim x, sim y, height); the outer ring moves along its outward normal
	var pts := []
	for j in ny + 1:
		var row := []
		for i in nx + 1:
			var p := Vector2(area.position.x + i * CELL, area.position.y + j * CELL)
			var edge := i == 0 or j == 0 or i == nx or j == ny
			if edge:
				var out := Vector2(-1.0 if i == 0 else (1.0 if i == nx else 0.0), -1.0 if j == 0 else (1.0 if j == ny else 0.0))
				var in_river := p.y > lo - 1.2 and p.y < hi + 1.2 and (i == 0 or i == nx)
				var amp := 0.0 if in_river else 0.9
				var off := (_noise(p.x * 0.35 + 3.0, p.y * 0.35) - 0.45) * amp
				# cut the corners (rounded island)
				var ci := mini(i, nx - i)
				var cj := mini(j, ny - j)
				var corner := 0.0
				if ci <= 4 and cj <= 4:
					corner = (4.0 - float(maxi(ci, cj))) * 0.55 + 0.6
				p += out.normalized() * (off - corner)
			row.append(p)
		pts.append(row)
	var hf := func(p: Vector2) -> float:
		return _height(p, river)
	# ground: one smooth surface, coloured by the ground shader (no per-triangle colours)
	var sg := SurfaceTool.new()
	sg.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in ny + 1:
		for i in nx + 1:
			var p: Vector2 = pts[j][i]
			var e := 0.5
			var dx: float = float(hf.call(p + Vector2(e, 0))) - float(hf.call(p - Vector2(e, 0)))
			var dy: float = float(hf.call(p + Vector2(0, e))) - float(hf.call(p - Vector2(0, e)))
			sg.set_normal(Vector3(-dx, 2.0 * e, dy).normalized())
			sg.add_vertex(Vector3(p.x, hf.call(p), -p.y))
	for j in ny:
		for i in nx:
			var a := j * (nx + 1) + i
			var b := a + 1
			var d := a + nx + 1
			var cc := d + 1
			for idx: int in [a, d, cc, a, cc, b]:
				sg.add_index(idx)
	var ground := MeshInstance3D.new()
	ground.mesh = sg.commit()
	var gm := ShaderMaterial.new()
	gm.shader = GROUND_SHADER
	gm.set_shader_parameter("grass_a", c(look, "ground", 0))
	gm.set_shader_parameter("grass_b", c(look, "ground", 1))
	gm.set_shader_parameter("grass_dark", c(look, "ground_dark"))
	gm.set_shader_parameter("bank", c(look, "bank"))
	gm.set_shader_parameter("path", c(look, "path", -1, "#c7ad80"))
	gm.set_shader_parameter("water_y", WATER_Y)
	var path_x := 1e9
	for cr: Dictionary in river.get("crossings", []):
		if String(cr.get("kind", "most")) in ["most", "lavka"] and path_x > 1e8:
			path_x = (float(cr["x0"]) + float(cr["x1"])) / 2.0
			gm.set_shader_parameter("path_x", path_x)
			gm.set_shader_parameter("path_strength", float(look.get("path_strength", 0.5)))
	var rects := PackedVector4Array()   # forest floor: x0, z0, x1, z1 in world space (up to 4)
	for f: Dictionary in scenario.get("forests", []):
		if rects.size() < 4:
			rects.append(Vector4(float(f["x0"]), -float(f["y1"]), float(f["x1"]), -float(f["y0"])))
	if not rects.is_empty():
		while rects.size() < 4:
			rects.append(Vector4(1e6, 1e6, 1e6, 1e6))
		gm.set_shader_parameter("forest_rects", rects)
		gm.set_shader_parameter("forest_n", mini(scenario.get("forests", []).size(), 4))
		var floor_col := c(look, "ground_dark").darkened(0.36).lerp(c(look, "trunk"), 0.32)
		if look.has("forest_floor"):
			floor_col = c(look, "forest_floor")
		gm.set_shader_parameter("forest_floor", floor_col)
	for f: Dictionary in scenario.get("forests", []):
		var fp: Array = f.get("path", [])
		if fp.size() != 2:
			continue
		var fx := (float(fp[0]) + float(fp[1])) / 2.0
		if absf(fx - path_x) < 1.5:
			continue   # the trail continues the path to the crossing
		gm.set_shader_parameter("path2_x", fx)
		gm.set_shader_parameter("path2_z", Vector2(-float(f["y1"]) - 1.5, -float(f["y0"]) + 1.5))
		gm.set_shader_parameter("path2_strength", float(look.get("path_strength", 0.5)))
	ground.material_override = gm
	ground.name = "Ground"
	root.add_child(ground)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# cliff walls along the outer ring (counter-clockwise seen from above)
	var ring: Array = []
	for i in nx + 1:
		ring.append(pts[0][i])
	for j in range(1, ny + 1):
		ring.append(pts[j][nx])
	for i in range(nx - 1, -1, -1):
		ring.append(pts[ny][i])
	for j in range(ny - 1, 0, -1):
		ring.append(pts[j][0])
	var ctr_area := area.get_center()
	var cl0 := c(look, "cliff", 0)
	var cl1 := c(look, "cliff", 1)
	var cl2 := c(look, "cliff", 2)
	var levels := [[0.0, 0.0, cl0], [-0.45, 0.22, cl0], [-0.6, 0.18, cl1], [-3.4, 0.35, cl1], [-3.6, 0.1, cl2], [CLIFF_BOTTOM, -0.9, cl2]]
	for k in ring.size():
		var p0: Vector2 = ring[k]
		var p1: Vector2 = ring[(k + 1) % ring.size()]
		var o0 := (p0 - ctr_area).normalized()
		var o1 := (p1 - ctr_area).normalized()
		var top0: float = hf.call(p0)
		var top1: float = hf.call(p1)
		for li in levels.size() - 1:
			var la: Array = levels[li]
			var lb: Array = levels[li + 1]
			var jit0 := (_hash(p0.x + li, p0.y) - 0.5) * 0.25
			var jit1 := (_hash(p1.x + li, p1.y) - 0.5) * 0.25
			var a0 := Vector3(p0.x + o0.x * (float(la[1]) + jit0), (top0 if li == 0 else 0.0) + float(la[0]), -(p0.y + o0.y * (float(la[1]) + jit0)))
			var a1 := Vector3(p1.x + o1.x * (float(la[1]) + jit1), (top1 if li == 0 else 0.0) + float(la[0]), -(p1.y + o1.y * (float(la[1]) + jit1)))
			var b0 := Vector3(p0.x + o0.x * float(lb[1]), float(lb[0]) + minf(top0, 0.0) * (1.0 if li == 0 else 0.0), -(p0.y + o0.y * float(lb[1])))
			var b1 := Vector3(p1.x + o1.x * float(lb[1]), float(lb[0]) + minf(top1, 0.0) * (1.0 if li == 0 else 0.0), -(p1.y + o1.y * float(lb[1])))
			var col: Color = la[2]
			col = col.lightened((_hash(p0.x * 3.0, p0.y + li) - 0.5) * 0.06)
			for tri: Array in [[a0, b0, b1], [a0, b1, a1]]:
				var nrm: Vector3 = (tri[2] - tri[0]).cross(tri[1] - tri[0]).normalized()
				var outw := Vector3(o0.x, 0.0, -o0.y)
				if nrm.dot(outw) < 0.0:
					nrm = -nrm
					tri = [tri[0], tri[2], tri[1]]
				for v: Vector3 in [tri[0], tri[2], tri[1]]:
					st.set_color(col)
					st.set_normal(nrm)
					st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = env_mat(Color.WHITE, true)
	mi.name = "Cliffs"
	root.add_child(mi)
	var edge_x := [area.position.x, area.end.x]
	return {"edge_x": edge_x}


static func _water(root: Node3D, look: Dictionary, area: Rect2, river: Dictionary, terrain: Dictionary) -> void:
	var lo := float(river["y0"]) - 0.6
	var hi := float(river["y1"]) + 0.6
	var x0: float = terrain["edge_x"][0]
	var x1: float = terrain["edge_x"][1]
	var m := ShaderMaterial.new()
	m.shader = WATER_SHADER
	m.set_shader_parameter("shallow", c(look, "water", 0))
	m.set_shader_parameter("deep", c(look, "water", 1))
	m.set_shader_parameter("foam", c(look, "water", 2))
	m.set_shader_parameter("flow", Vector2(1.0, 0.0))
	var w := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(x1 - x0, hi - lo)
	pm.subdivide_width = 0
	w.mesh = pm
	w.position = Vector3((x0 + x1) / 2.0, WATER_Y, -(lo + hi) / 2.0)
	w.material_override = m
	w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	w.name = "Water"
	root.add_child(w)
	# falls off both edges of the diorama
	var fm := ShaderMaterial.new()
	fm.shader = FALL_SHADER
	fm.set_shader_parameter("water", c(look, "water", 0).lightened(0.1))
	fm.set_shader_parameter("foam", c(look, "water", 2))
	for side: float in [-1.0, 1.0]:
		var f := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(hi - lo - 0.6, 7.0)
		f.mesh = q
		var x := x0 if side < 0.0 else x1
		f.position = Vector3(x + side * 0.12, WATER_Y - 3.5, -(lo + hi) / 2.0)
		f.rotation_degrees = Vector3(0, 90.0 * side, 0)
		f.material_override = fm
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(f)


## Bridge (planks on stringers, trestles on stone piers, abutments, ramps, rails), footbridge, ford stones.
static func _crossings(root: Node3D, look: Dictionary, river: Dictionary) -> void:
	var lo := float(river["y0"])
	var hi := float(river["y1"])
	var wood := c(look, "trunk").lightened(0.08)
	var plank_c := c(look, "planks", -1, "#b48a5c")
	var stone := c(look, "rock")
	for cr: Dictionary in river.get("crossings", []):
		var x0 := float(cr["x0"])
		var x1 := float(cr["x1"])
		var cx := (x0 + x1) / 2.0
		var half := (x1 - x0) / 2.0
		var kind := String(cr.get("kind", "most"))
		if kind == "brod":
			var rng := RandomNumberGenerator.new()
			rng.seed = 11
			var y := lo + 0.2
			while y < hi:
				var p := Vector2(rng.randf_range(x0 + 0.3, x1 - 0.3), y)
				_rock(root, p, rng.randf_range(0.25, 0.45), stone, rng, WATER_Y)
				y += rng.randf_range(0.35, 0.6)
			continue
		var br := Node3D.new()
		br.name = "Bridge"
		root.add_child(br)
		var y_a := lo - 1.0            # deck ends
		var y_b := hi + 1.0
		var length := y_b - y_a
		var mid := -(y_a + y_b) / 2.0
		var deck_w := half * 2.3
		var beam_m := env_mat(wood.darkened(0.28))
		var post_m := env_mat(wood.darkened(0.14))
		var rail_m := env_mat(wood.lightened(0.04))
		# planks across, three tones only (a calm deck), small gaps
		var n := int(length / 0.36)
		for k in n:
			var y := y_a + (k + 0.5) * (length / n)
			var tone := floorf(_hash(float(k), 3.0) * 3.0) * 0.045
			var plank := _box(br, Vector3(deck_w + (_hash(float(k), 7.0) - 0.5) * 0.08, 0.09, length / n - 0.035),
				Vector3(cx, DECK_Y + 0.045, -y), env_mat(plank_c.darkened(tone)))
			plank.rotation.y = (_hash(float(k), 5.0) - 0.5) * 0.02
		# ramps down to the land at both ends
		for end: float in [-1.0, 1.0]:
			var ye := y_a if end < 0.0 else y_b
			var ramp := _box(br, Vector3(deck_w, 0.09, 0.95), Vector3(cx, DECK_Y - 0.08, -(ye + end * 0.42)), env_mat(plank_c.darkened(0.09)))
			ramp.rotation.x = end * 0.3
		# stringers under the planks
		for sx: float in ([-1.0, 0.0, 1.0] if kind == "most" else [-1.0, 1.0]):
			_box(br, Vector3(0.2, 0.2, length), Vector3(cx + sx * half * 0.9, DECK_Y - 0.1, mid), beam_m)
		# stone abutments on both banks
		for ye: float in [lo - 0.55, hi + 0.55]:
			_block(br, Vector3(deck_w + 0.5, 0.75, 1.0), Vector3(cx, DECK_Y - 0.55, -ye), env_mat(stone.darkened(0.06)), 0.12)
			_block(br, Vector3(deck_w + 0.2, 0.2, 0.8), Vector3(cx, DECK_Y - 0.13, -ye), env_mat(stone), 0.06)
		# trestles on stone piers in the water
		for py: float in [lo + 1.25, hi - 1.25]:
			_box(br, Vector3(deck_w + 0.3, 0.2, 0.24), Vector3(cx, DECK_Y - 0.3, -py), beam_m)          # cap beam
			for sx: float in [-1.0, 1.0]:
				var px := cx + sx * half * 0.9
				_box(br, Vector3(0.2, 0.75, 0.2), Vector3(px, DECK_Y - 0.72, -py), post_m)
				var brace := _box(br, Vector3(0.1, 0.75, 0.1), Vector3(px - sx * 0.3, DECK_Y - 0.66, -py), post_m)
				brace.rotation.z = sx * 0.75
				_block(br, Vector3(0.75, 0.75, 0.85), Vector3(px, WATER_Y - 0.2, -py), env_mat(stone), 0.14)
				_block(br, Vector3(0.95, 0.3, 1.05), Vector3(px, WATER_Y - 0.55, -py), env_mat(stone.darkened(0.08)), 0.1)
		if kind == "most":
			# rails: posts with caps, a top rail and a lower rail; taller posts at the ends
			for sx: float in [-1.0, 1.0]:
				var rx := cx + sx * (deck_w * 0.5 - 0.06)
				var posts := 5
				for k in posts:
					var y := y_a + 0.25 + (length - 0.5) * k / float(posts - 1)
					var end_post := k == 0 or k == posts - 1
					var ph := 1.05 if end_post else 0.85
					_box(br, Vector3(0.16, ph, 0.16), Vector3(rx, DECK_Y + 0.09 + ph / 2.0, -y), post_m)
					_box(br, Vector3(0.22, 0.07, 0.22), Vector3(rx, DECK_Y + 0.09 + ph + 0.03, -y), rail_m)
				_box(br, Vector3(0.11, 0.11, length - 0.5), Vector3(rx, DECK_Y + 0.84, mid), rail_m)
				_box(br, Vector3(0.07, 0.09, length - 0.5), Vector3(rx, DECK_Y + 0.48, mid), post_m)


## A stone block with chamfered top and bottom edges (bridge piers and abutments), flat shaded by the env shader.
static func _block(parent: Node3D, size: Vector3, pos: Vector3, m: Material, chamfer: float) -> MeshInstance3D:
	var hx := size.x / 2.0
	var hy := size.y / 2.0
	var hz := size.z / 2.0
	var ch := minf(chamfer, minf(hx, minf(hy, hz)) * 0.6)
	var rings: Array = []
	for r: Array in [[hx - ch, -hy, hz - ch], [hx, -hy + ch, hz], [hx, hy - ch, hz], [hx - ch, hy, hz - ch]]:
		var ring: Array = []
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			ring.append(Vector3(corner.x * float(r[0]), float(r[1]), corner.y * float(r[2])))
		rings.append(ring)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quads: Array = [[rings[0][3], rings[0][2], rings[0][1], rings[0][0]], [rings[3][0], rings[3][1], rings[3][2], rings[3][3]]]
	for i in 3:
		for k in 4:
			var k2 := (k + 1) % 4
			quads.append([rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]])
	for q: Array in quads:
		for idx: int in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(q[idx])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi


static func _box(parent: Node3D, size: Vector3, pos: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi


static func _sphere(parent: Node3D, r: float, pos: Vector3, m: Material, segs: int = 7, rings: int = 4, squash: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = segs
	sm.rings = rings
	mi.mesh = sm
	mi.material_override = m
	mi.position = pos
	mi.scale = squash
	parent.add_child(mi)
	return mi


## Boulder meshes: an icosphere (one subdivision) pushed in and out by noise and flattened underneath;
## five variants, built once. Flat shaded by the env shader, so the facets are few and deliberate.
static func _rock_mesh(variant: int) -> ArrayMesh:
	if _rock_meshes.is_empty():
		var t := (1.0 + sqrt(5.0)) / 2.0
		var base: Array = [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t), Vector3(0, 1, t),
			Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
		var faces: Array = [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
			[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
		for v in 5:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var shape := func(d: Vector3) -> Vector3:
				var n: Vector3 = d.normalized()
				var k: float = 0.78 + _hash(roundf(n.x * 3.0) + float(v) * 7.0, roundf(n.y * 3.0) + roundf(n.z * 3.0) * 5.0) * 0.36
				var q: Vector3 = n * k
				q.y = maxf(q.y, -0.38)            # sits on the ground
				return q
			for f: Array in faces:
				var a: Vector3 = base[f[0]]
				var b: Vector3 = base[f[1]]
				var cc: Vector3 = base[f[2]]
				var ab := (a + b) / 2.0
				var bc := (b + cc) / 2.0
				var ca := (cc + a) / 2.0
				for tri: Array in [[a, ab, ca], [ab, b, bc], [ca, bc, cc], [ab, bc, ca]]:
					for pnt: Vector3 in tri:
						st.add_vertex(shape.call(pnt))
			st.generate_normals()
			_rock_meshes.append(st.commit())
	return _rock_meshes[variant % _rock_meshes.size()]


static func _rock(parent: Node3D, p: Vector2, size: float, col: Color, rng: RandomNumberGenerator, base_y: float = 0.0) -> void:
	# a boulder and sometimes a smaller one leaning on it
	for k in (2 if rng.randf() < 0.5 else 1):
		var sz := size * (1.0 if k == 0 else 0.55)
		var off := Vector3.ZERO if k == 0 else Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized() * size * 0.95
		var r := MeshInstance3D.new()
		r.mesh = _rock_mesh(rng.randi_range(0, 4))
		r.material_override = env_mat(col.darkened(rng.randf() * 0.08))
		r.position = Vector3(p.x, base_y + sz * 0.3, -p.y) + off
		r.scale = Vector3(rng.randf_range(1.0, 1.3), rng.randf_range(0.7, 0.95), rng.randf_range(0.9, 1.2)) * sz
		r.rotation.y = rng.randf() * TAU
		parent.add_child(r)


## Boulders at the water line of both banks, in loose groups, none by the crossings. They sit inside the
## simulation's river band, where no unit walks.
static func _bank_rocks(root: Node3D, look: Dictionary, area: Rect2, river: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var stone := c(look, "rock")
	for side in 2:
		var x := area.position.x + 2.0 + rng.randf_range(0.0, 3.0)
		while x < area.end.x - 2.0:
			var near_crossing := false
			for cr: Dictionary in river.get("crossings", []):
				if x > float(cr["x0"]) - 2.2 and x < float(cr["x1"]) + 2.2:
					near_crossing = true
			if not near_crossing:
				for k in rng.randi_range(1, 3):
					var px := x + rng.randf_range(-0.7, 0.7)
					var y := float(river["y0"]) + _bank_in(px, river, 21.0) + rng.randf_range(0.05, 0.5)
					if side == 1:
						y = float(river["y1"]) - _bank_in(px, river, 5.0) - rng.randf_range(0.05, 0.5)
					var p := Vector2(px, y)
					_rock(root, p, rng.randf_range(0.28, 0.6), stone, rng, _height(p, river))
			x += rng.randf_range(3.5, 7.5)


## A round deciduous tree (trunk and two or three crowns) or a conifer (stacked cones).
static func _tree(parent: Node3D, p: Vector2, h: Vector2, look: Dictionary, rng: RandomNumberGenerator, conifer: bool) -> void:
	var t := Node3D.new()
	t.position = Vector3(p.x, h.y, -p.y)
	t.rotation.y = rng.randf() * TAU
	var s := rng.randf_range(0.85, 1.25)
	t.scale = Vector3.ONE * s
	parent.add_child(t)
	var leaf := c(look, "leaves", rng.randi_range(0, 2))
	var trunk := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.1
	cm.bottom_radius = 0.16
	cm.height = 1.4 if not conifer else 1.0
	cm.radial_segments = 6
	trunk.mesh = cm
	trunk.position = Vector3(0, cm.height / 2.0, 0)
	trunk.material_override = env_mat(c(look, "trunk"))
	t.add_child(trunk)
	if conifer:
		for k in 3:
			var cone := MeshInstance3D.new()
			var cc := CylinderMesh.new()
			cc.top_radius = 0.0
			cc.bottom_radius = 1.05 - k * 0.27
			cc.height = 1.6 - k * 0.2
			cc.radial_segments = 7
			cone.mesh = cc
			cone.position = Vector3(0, 1.3 + k * 0.85, 0)
			cone.material_override = env_mat(leaf.darkened(0.05), false, 0.04)
			t.add_child(cone)
	else:
		var n := rng.randi_range(2, 3)
		for k in n:
			var r := rng.randf_range(0.75, 1.05) - k * 0.12
			var off := Vector3(rng.randf_range(-0.35, 0.35), 1.7 + k * 0.6, rng.randf_range(-0.35, 0.35))
			var crown := _sphere(t, r, off, env_mat(leaf.lightened(k * 0.04), false, 0.05), 8, 5)
			crown.scale = Vector3(1.0, rng.randf_range(0.85, 1.0), 1.0)


## Trees, bushes, rocks and grass outside the play area, thicker towards the edges; scenario "trees"/"rocks" too.
static func _vegetation(root: Node3D, scenario: Dictionary, look: Dictionary, area: Rect2, river: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(String(scenario.get("name", "")).hash()) & 0xffff
	var cam: Dictionary = scenario.get("camera", {})
	var b: Array = cam.get("bounds", [-6, 6, 0, 10])
	var play := Rect2(float(b[0]) - 4.0, float(b[2]) - 6.0, float(b[1]) - float(b[0]) + 8.0, float(b[3]) - float(b[2]) + 9.0)
	var lo := float(river.get("y0", 1e9))
	var hi := float(river.get("y1", -1e9))
	var keep_clear: Array = []   # enemy positions and deployment
	for e: Variant in scenario.get("enemies", []):
		if e is Array and (e as Array).size() >= 3:
			keep_clear.append(Vector2(float(e[1]), float(e[2])))
	var no_grow: Array[Rect2] = []   # forests and houses (own trees, walls)
	for f: Dictionary in scenario.get("forests", []):
		no_grow.append(Rect2(float(f["x0"]) - 0.8, float(f["y0"]) - 0.8, float(f["x1"]) - float(f["x0"]) + 1.6, float(f["y1"]) - float(f["y0"]) + 1.6))
	for hz: Array in scenario.get("houses", []):
		var hr := maxf(float(hz[2]), float(hz[3])) * 0.5 + 2.6   # cottage and its yard
		no_grow.append(Rect2(float(hz[0]) - hr, float(hz[1]) - hr, hr * 2.0, hr * 2.0))
	var step := 2.1
	var y := area.position.y + 1.5
	while y < area.end.y - 1.0:
		var x := area.position.x + 1.5
		while x < area.end.x - 1.0:
			var p := Vector2(x + rng.randf_range(-0.8, 0.8), y + rng.randf_range(-0.8, 0.8))
			x += step
			if p.y > lo - 1.4 and p.y < hi + 1.4:
				continue
			var on_way := false   # nothing grows on the way to a bridge or ford
			for cr: Dictionary in river.get("crossings", []):
				if p.x > float(cr["x0"]) - 1.3 and p.x < float(cr["x1"]) + 1.3 and p.y > lo - 5.0 and p.y < hi + 5.0:
					on_way = true
			if on_way:
				continue
			var blocked := false
			for rr: Rect2 in no_grow:
				if rr.has_point(p):
					blocked = true
			if blocked:
				continue
			var dx := maxf(play.position.x - p.x, p.x - play.end.x)
			var dy := maxf(play.position.y - p.y, p.y - play.end.y)
			var dist := maxf(dx, dy)
			var near_enemy := false
			for q: Vector2 in keep_clear:
				if q.distance_to(p) < 3.0:
					near_enemy = true
			var edge_d := minf(minf(p.x - area.position.x, area.end.x - p.x), minf(p.y - area.position.y, area.end.y - p.y))
			if edge_d < 1.4:
				continue
			var chance := clampf(0.08 + dist * 0.09, 0.0, 0.7) if dist > 0.0 else 0.02
			if near_enemy:
				chance = 0.0
			var r := rng.randf()
			var hgt := _height(p, river)
			if r < chance:
				_tree(root, p, Vector2(0, hgt), look, rng, _noise(p.x * 0.15 + 40.0, p.y * 0.15) > 0.58)
			elif r < chance + 0.035:
				_rock(root, p, rng.randf_range(0.25, 0.5), c(look, "rock"), rng, hgt)
			elif r < chance + 0.2:
				# bush: a few small spheres
				var bm := env_mat(c(look, "leaves", 1).lightened(0.06), false, 0.03)
				for k in rng.randi_range(2, 4):
					_sphere(root, rng.randf_range(0.28, 0.45), Vector3(p.x + rng.randf_range(-0.4, 0.4), hgt + 0.2, -(p.y + rng.randf_range(-0.4, 0.4))), bm, 7, 4)
		y += step
	for t: Array in scenario.get("trees", []):
		var tp := Vector2(t[0], t[1])
		_tree(root, tp, Vector2(0, _height(tp, river)), look, rng, false)
	for rr: Array in scenario.get("rocks", []):
		var rp := Vector2(rr[0], rr[1])
		_rock(root, rp, float(rr[2]) * 0.5, c(look, "rock"), rng, _height(rp, river))
	_grass(root, look, area, river, rng, play)


## Forests (scenario "forests" [{x0, x1, y0, y1, speed, path: [x0, x1]}], the simulation slows units there): dense
## trees, mostly conifers, with a free trail along "path" and room around enemy posts. The trail is drawn by the
## ground shader (second path, see _terrain).
static func _forests(root: Node3D, scenario: Dictionary, look: Dictionary, river: Dictionary) -> void:
	var posts: Array[Vector2] = []
	for e: Variant in scenario.get("enemies", []):
		if e is Array and (e as Array).size() >= 3:
			posts.append(Vector2(float(e[1]), float(e[2])))
	var lo := float(river.get("y0", 1e9))
	var hi := float(river.get("y1", -1e9))
	var fi := 0
	for f: Dictionary in scenario.get("forests", []):
		var rng := RandomNumberGenerator.new()
		rng.seed = 911 + fi * 31
		fi += 1
		var path: Array = f.get("path", [])
		var yy := float(f["y0"]) + 0.5
		while yy < float(f["y1"]) - 0.2:
			var xx := float(f["x0"]) + 0.5
			while xx < float(f["x1"]) - 0.2:
				var p := Vector2(xx + rng.randf_range(-0.45, 0.45), yy + rng.randf_range(-0.45, 0.45))
				xx += 1.55
				if path.size() == 2 and p.x > float(path[0]) - 0.7 and p.x < float(path[1]) + 0.7:
					continue
				if p.y > lo - 1.4 and p.y < hi + 1.4:
					continue
				var near_post := false
				for q: Vector2 in posts:
					if q.distance_to(p) < 1.6:
						near_post = true
				if near_post or rng.randf() < 0.12:
					continue
				_tree(root, p, Vector2(0, _height(p, river)), look, rng, rng.randf() < 0.65)
			yy += 1.55
		# rim: bushes along the edge (the simulation slows units from here on), not on the trail, the river or posts
		var bm := env_mat(c(look, "leaves", 2).lightened(0.04), false, 0.03)
		var x0 := float(f["x0"])
		var x1 := float(f["x1"])
		var y0 := float(f["y0"])
		var y1 := float(f["y1"])
		var per := 2.0 * ((x1 - x0) + (y1 - y0))
		var t := 0.0
		while t < per:
			var q: Vector2
			if t < x1 - x0:
				q = Vector2(x0 + t, y0)
			elif t < (x1 - x0) + (y1 - y0):
				q = Vector2(x1, y0 + t - (x1 - x0))
			elif t < 2.0 * (x1 - x0) + (y1 - y0):
				q = Vector2(x1 - (t - (x1 - x0) - (y1 - y0)), y1)
			else:
				q = Vector2(x0, y1 - (t - 2.0 * (x1 - x0) - (y1 - y0)))
			t += rng.randf_range(0.8, 1.3)
			q += Vector2(rng.randf_range(-0.25, 0.25), rng.randf_range(-0.25, 0.25))
			if path.size() == 2 and q.x > float(path[0]) - 0.6 and q.x < float(path[1]) + 0.6:
				continue
			if q.y > lo - 1.2 and q.y < hi + 1.2:
				continue
			var near := false
			for pq: Vector2 in posts:
				if pq.distance_to(q) < 1.4:
					near = true
			if near:
				continue
			var hq := _height(q, river)
			for k in rng.randi_range(2, 3):
				_sphere(root, rng.randf_range(0.26, 0.4), Vector3(q.x + rng.randf_range(-0.3, 0.3), hq + 0.18, -(q.y + rng.randf_range(-0.3, 0.3))), bm, 7, 4)


## Village cottages (scenario "houses" [x, y, width, depth, rotation°]): stone plinth, whitewashed walls with a
## timber frame, door and shutters, thatched roof with the ridge along the longer side, stone chimney. Decoration
## only: the simulation does not know them (as before 11.12.2026).
static func _houses(root: Node3D, scenario: Dictionary, look: Dictionary, river: Dictionary) -> void:
	var wall := c(look, "wall", -1, "#e8dcc2")
	var timber := c(look, "timber", -1, "#6b4a32")
	var thatch := c(look, "thatch", -1, "#c9a257")
	var stone := c(look, "rock")
	var i := 0
	for hz: Array in scenario.get("houses", []):
		var w: float = hz[2]
		var d: float = hz[3]
		var p := Vector2(hz[0], hz[1])
		var h := Node3D.new()
		h.position = Vector3(p.x, _height(p, river), -p.y)
		h.rotation.y = deg_to_rad(float(hz[4]))
		root.add_child(h)
		var wh := 1.55                    # wall height above the plinth
		_block(h, Vector3(w + 0.16, 0.4, d + 0.16), Vector3(0, 0.12, 0), env_mat(stone.darkened(0.05)), 0.05)
		_box(h, Vector3(w, wh, d), Vector3(0, 0.32 + wh / 2.0, 0), env_mat(wall.darkened(0.03 * (i % 2))))
		var tm := env_mat(timber)
		for sx: float in [-1.0, 1.0]:      # corner posts and the top beams
			for sz: float in [-1.0, 1.0]:
				_box(h, Vector3(0.16, wh, 0.16), Vector3(sx * (w / 2.0 - 0.02), 0.32 + wh / 2.0, sz * (d / 2.0 - 0.02)), tm)
		for sz: float in [-1.0, 1.0]:
			_box(h, Vector3(w + 0.1, 0.14, 0.16), Vector3(0, 0.32 + wh - 0.05, sz * (d / 2.0 - 0.02)), tm)
			_box(h, Vector3(0.12, wh * 0.92, 0.14), Vector3(w * 0.18 * sz, 0.32 + wh / 2.0, -sz * (d / 2.0 + 0.0)), tm)   # mid posts
		for sx: float in [-1.0, 1.0]:
			_box(h, Vector3(0.16, 0.14, d + 0.1), Vector3(sx * (w / 2.0 - 0.02), 0.32 + wh - 0.05, 0), tm)
		# half-timbering on the long sides: sill and mid rail, braces from the corners (proud of the wall so they read)
		var dark_tm := env_mat(timber.darkened(0.12))
		for sz: float in [-1.0, 1.0]:
			var zf := sz * (d / 2.0 + 0.04)
			_box(h, Vector3(w + 0.04, 0.12, 0.08), Vector3(0, 0.38, zf), dark_tm)
			_box(h, Vector3(w + 0.04, 0.1, 0.08), Vector3(0, 0.32 + wh * 0.52, zf), dark_tm)
			for sx: float in [-1.0, 1.0]:
				var brace := _box(h, Vector3(0.1, wh * 0.62, 0.08), Vector3(sx * (w / 2.0 - 0.38), 0.32 + wh * 0.74, zf), dark_tm)
				brace.rotation.z = sx * 0.62
		# door and shutters on the side towards the camera (+z local: the camera looks from low y, Godot z = -y)
		var front := d / 2.0 + 0.03
		_box(h, Vector3(0.62, 1.05, 0.06), Vector3(-w * 0.18, 0.32 + 0.53, front), env_mat(timber.darkened(0.2)))
		for sx: float in [0.22, -0.4]:
			_box(h, Vector3(0.42, 0.36, 0.05), Vector3(w * sx + 0.12, 0.32 + 1.0, front), env_mat(timber.darkened(0.35)))
		# thatched roof: a prism, ridge along the longer side, overhanging eaves
		var roof := MeshInstance3D.new()
		var pm := PrismMesh.new()
		var long_x := w >= d
		var span := (d if long_x else w) + 0.7
		var length := (w if long_x else d) + 0.5
		pm.size = Vector3(span, 1.35, length)
		roof.mesh = pm
		roof.position = Vector3(0, 0.32 + wh + 0.62, 0)
		roof.rotation.y = PI / 2.0 if long_x else 0.0
		var th := thatch.darkened(0.05 * (i % 3)).lerp(Color("#a8935a"), 0.15 * ((i + 1) % 2))
		roof.material_override = env_mat(th)
		h.add_child(roof)
		# thatch courses: darker lines along each slope and a heavy eave band, children of a pivot turned like the roof
		var piv := Node3D.new()
		piv.position = roof.position
		piv.rotation.y = roof.rotation.y
		h.add_child(piv)
		var hs := span / 2.0
		var rh := 1.35
		var ln := sqrt(hs * hs + rh * rh)
		var course := env_mat(th.darkened(0.16))
		var eave := env_mat(th.darkened(0.3))
		for side: float in [-1.0, 1.0]:
			var nrm := Vector2(side * rh, hs) / ln
			for tt: float in [0.03, 0.36, 0.66]:
				var px := side * hs * (1.0 - tt)
				var py := -rh / 2.0 + rh * tt
				var b := _box(piv, Vector3(0.16 if tt < 0.1 else 0.09, 0.07, length + 0.02), Vector3(px + nrm.x * 0.035, py + nrm.y * 0.035, 0), eave if tt < 0.1 else course)
				b.rotation.z = atan2(rh, -side * hs)
		var ridge := MeshInstance3D.new()   # darker ridge cap
		var rc := BoxMesh.new()
		rc.size = Vector3(0.28, 0.16, length + 0.04)
		ridge.mesh = rc
		ridge.position = Vector3(0, 0.32 + wh + 1.28, 0)
		ridge.rotation.y = roof.rotation.y
		ridge.material_override = env_mat(thatch.darkened(0.25))
		h.add_child(ridge)
		var cx := (w * 0.28) if long_x else 0.0
		var cz := 0.0 if long_x else (d * 0.28)
		_block(h, Vector3(0.42, 1.1, 0.42), Vector3(cx, 0.32 + wh + 0.95, cz), env_mat(stone), 0.04)
		_yard(h, w, d, i, look, timber, th)
		i += 1


## A small yard in front of a cottage (local +z, towards the camera): wattle fence with a gate at the door, a haystack
## or a woodpile. Decoration only.
static func _yard(h: Node3D, w: float, d: float, i: int, look: Dictionary, timber: Color, thatch: Color) -> void:
	var fm := env_mat(timber.lightened(0.08))
	var z0 := d / 2.0 + 0.3
	var depth := 1.9
	var x0 := -w / 2.0 - 0.2
	var x1 := w / 2.0 + 0.2
	var gate := -w * 0.18
	var rails := [[Vector2(x0, z0), Vector2(x0, z0 + depth)], [Vector2(x0, z0 + depth), Vector2(x1, z0 + depth)], [Vector2(x1, z0 + depth), Vector2(x1, z0)]]
	for r: Array in rails:
		var a: Vector2 = r[0]
		var b: Vector2 = r[1]
		var lenr := a.distance_to(b)
		var n := maxi(int(lenr / 0.7), 1)
		for k in n + 1:
			var q := a.lerp(b, float(k) / float(n))
			_box(h, Vector3(0.08, 0.62, 0.08), Vector3(q.x, 0.31, q.y), fm)
		for yy: float in [0.24, 0.48]:
			var mid := (a + b) / 2.0
			var along_x := absf(b.x - a.x) > absf(b.y - a.y)
			if along_x:   # front rail: leave a gate in front of the door
				var left := minf(a.x, b.x)
				var right := maxf(a.x, b.x)
				var g0 := gate - 0.55
				var g1 := gate + 0.55
				_box(h, Vector3(g0 - left, 0.05, 0.05), Vector3((left + g0) / 2.0, yy, mid.y), fm)
				_box(h, Vector3(right - g1, 0.05, 0.05), Vector3((g1 + right) / 2.0, yy, mid.y), fm)
			else:
				_box(h, Vector3(0.05, 0.05, lenr), Vector3(mid.x, yy, mid.y), fm)
	if i % 2 == 0:   # haystack
		var hm := env_mat(thatch.lightened(0.05))
		_sphere(h, 0.55, Vector3(w * 0.28, 0.38, z0 + depth * 0.5), hm, 8, 5, Vector3(1.0, 1.15, 1.0))
		_sphere(h, 0.22, Vector3(w * 0.28, 0.98, z0 + depth * 0.5), env_mat(thatch.darkened(0.2)), 6, 3)
	else:            # woodpile against the fence
		var lm := env_mat(timber.lightened(0.15))
		for row in 3:
			for k in 4 - row:
				_box(h, Vector3(0.9, 0.16, 0.16), Vector3(w * 0.25, 0.09 + row * 0.15, z0 + depth - 0.3 - (float(k) - float(3 - row) / 2.0) * 0.17), lm)


## Grass tufts (one MultiMesh): small dark-green blades scattered on the land, fewer in the play area.
static func _grass(root: Node3D, look: Dictionary, area: Rect2, river: Dictionary, rng: RandomNumberGenerator, play: Rect2) -> void:
	var tuft := CylinderMesh.new()
	tuft.top_radius = 0.0
	tuft.bottom_radius = 0.055
	tuft.height = 0.26
	tuft.radial_segments = 3
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = tuft
	var xs: Array = []
	var lo := float(river.get("y0", 1e9))
	var hi := float(river.get("y1", -1e9))
	for k in 500:
		var p := Vector2(rng.randf_range(area.position.x + 1.0, area.end.x - 1.0), rng.randf_range(area.position.y + 1.0, area.end.y - 1.0))
		if p.y > lo - 0.9 and p.y < hi + 0.9:
			continue
		if play.has_point(p) and rng.randf() < 0.85:
			continue
		var tr := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.7, 1.4)), Vector3(p.x, _height(p, river) + 0.12, -p.y))
		xs.append(tr)
	mm.instance_count = xs.size()
	for i in xs.size():
		mm.set_instance_transform(i, xs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = env_mat(c(look, "ground", 1).darkened(0.18), false, 0.08)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)


## Brigand camp: tents and a fire by the group named like a camp (pods), purely decoration.
static func _camp(root: Node3D, scenario: Dictionary, look: Dictionary) -> void:
	var pods: Array = scenario.get("pods", [])
	var camp_pod := -1
	for i in pods.size():
		if String((pods[i] as Dictionary).get("name", "")).to_lower().contains("camp"):
			camp_pod = i
	if camp_pod < 0:
		return
	var sum := Vector2.ZERO
	var n := 0
	var maxy := -1e9
	for e: Variant in scenario.get("enemies", []):
		if e is Array and (e as Array).size() >= 4 and e[3] is Dictionary and int((e[3] as Dictionary).get("pod", -1)) == camp_pod:
			sum += Vector2(float(e[1]), float(e[2]))
			maxy = maxf(maxy, float(e[2]))
			n += 1
	if n == 0:
		return
	var ctr := sum / n
	var canvas := Color("#d8cdb4")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for k in 3:
		var p := ctr + Vector2(-3.2 + k * 3.2, 2.6 + rng.randf_range(-0.5, 0.5))
		var tent := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(1.9, 1.4, 2.2)
		tent.mesh = pm
		tent.position = Vector3(p.x, 0.7, -p.y)
		tent.rotation.y = rng.randf_range(-0.4, 0.4)
		tent.material_override = env_mat(canvas.darkened(k * 0.08))
		root.add_child(tent)
	# fire: stones in a ring and a warm glow
	for k in 7:
		var a := TAU * k / 7.0
		_sphere(root, 0.14, Vector3(ctr.x + cos(a) * 0.5, 0.06, -(ctr.y + sin(a) * 0.5)), env_mat(c(look, "rock").darkened(0.15)), 5, 3)
	var fire := OmniLight3D.new()
	fire.light_color = Color("#ffb060")
	fire.light_energy = 1.2
	fire.omni_range = 4.0
	fire.position = Vector3(ctr.x, 0.5, -ctr.y)
	root.add_child(fire)
	var flame := MeshInstance3D.new()
	var fc := CylinderMesh.new()
	fc.top_radius = 0.0
	fc.bottom_radius = 0.22
	fc.height = 0.55
	fc.radial_segments = 5
	flame.mesh = fc
	flame.position = Vector3(ctr.x, 0.3, -ctr.y)
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.albedo_color = Color("#ffae4a")
	flame.material_override = fmat
	root.add_child(flame)


## Thin dark outline around silhouettes: a full-screen quad attached to the camera.
static func attach_outline(cam: Camera3D) -> MeshInstance3D:
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(2.0, 2.0)
	q.mesh = qm
	q.extra_cull_margin = 16384.0
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = OUTLINE_SHADER
	m.render_priority = 100
	q.material_override = m
	q.name = "Outline"
	cam.add_child(q)
	q.position = Vector3(0, 0, -1.0)
	return q
