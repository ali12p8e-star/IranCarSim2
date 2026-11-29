class_name NpcCarKit
extends RefCounted
# Builds cheap NPC car visuals from the same Pride / Peugeot 405 models the player
# drives. Every model is merged ONCE into a single ArrayMesh with one surface per
# material (Pride: 88 meshes -> ~12 surfaces), then shared by all NPC cars.
# Only the body surfaces get a per-car paint colour.

const PALETTE: Array[Color] = [
	Color(0.93, 0.93, 0.92), Color(0.93, 0.93, 0.92), Color(0.72, 0.74, 0.76),
	Color(0.42, 0.44, 0.46), Color(0.09, 0.09, 0.1), Color(0.1, 0.18, 0.42),
	Color(0.62, 0.08, 0.08), Color(0.9, 0.72, 0.1), Color(0.12, 0.38, 0.22),
	Color(0.78, 0.7, 0.55), Color(0.35, 0.55, 0.75),
]

static var _kits := {}
static var _paints := {}
static var _glass: StandardMaterial3D

static func pick_color(idx: float) -> Color:
	return PALETTE[clampi(int(idx * float(PALETTE.size())), 0, PALETTE.size() - 1)]

# Returns {"mesh": ArrayMesh, "body": Array[int], "glass": Array[int]} or {} if the model is missing.
static func get_kit(id: String) -> Dictionary:
	if _kits.has(id):
		return _kits[id]
	var kit := _build(id)
	_kits[id] = kit
	return kit

static func _collect(node: Node, xf: Transform3D, hide_list: Array, groups: Dictionary, order: Array) -> void:
	for ch in node.get_children():
		if not (ch is Node3D):
			continue
		var n3 := ch as Node3D
		var low := String(n3.name).to_lower()
		var skip := false
		for h: String in hide_list:
			if low.contains(h):
				skip = true
		if skip or not n3.visible:
			continue
		var cxf := xf * n3.transform
		if n3 is MeshInstance3D:
			var mi := n3 as MeshInstance3D
			if mi.mesh != null and not low.contains("collision") and not low.contains("shadow"):
				for s in mi.mesh.get_surface_count():
					var mat := mi.mesh.surface_get_material(s)
					if mat == null:
						mat = StandardMaterial3D.new()
					if not groups.has(mat):
						var st := SurfaceTool.new()
						st.begin(Mesh.PRIMITIVE_TRIANGLES)
						groups[mat] = st
						order.append(mat)
					var stl: SurfaceTool = groups[mat]
					stl.append_from(mi.mesh, s, cxf)
		_collect(n3, cxf, hide_list, groups, order)

static func _build(id: String) -> Dictionary:
	var cfg: Dictionary = PlayerCar.MODELS[id]
	var path: String = cfg["path"]
	if not ResourceLoader.exists(path):
		return {}
	var packed := load(path) as PackedScene
	if packed == null:
		return {}
	var root := packed.instantiate() as Node3D
	if root == null:
		return {}
	var off: Vector3 = cfg["offset"]
	var base := Transform3D(Basis.from_scale(Vector3.ONE * float(cfg["scale"])), off)
	var hide_list: Array = cfg["hide"]
	var groups := {}
	var order := []
	_collect(root, base * root.transform, hide_list, groups, order)
	root.free()
	var am := ArrayMesh.new()
	var body: Array[int] = []
	var glass: Array[int] = []
	for mat: Material in order:
		var st: SurfaceTool = groups[mat]
		st.commit(am)
		var idx := am.get_surface_count() - 1
		am.surface_set_material(idx, mat)
		var mname := String(mat.resource_name).to_lower()
		if mname.contains("body"):
			body.append(idx)
		elif mname.contains("window"):
			glass.append(idx)
	if am.get_surface_count() == 0:
		return {}
	return {"mesh": am, "body": body, "glass": glass, "solid": bool(cfg["solid_body"]), "use_glass": bool(cfg["glass"])}

static func _glass_mat() -> StandardMaterial3D:
	if _glass == null:
		_glass = StandardMaterial3D.new()
		_glass.albedo_color = Color(0.08, 0.11, 0.14, 0.38)
		_glass.metallic = 0.5
		_glass.roughness = 0.05
		_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return _glass

# Paints the body surfaces of one NPC car instance (materials are cached per colour).
static func apply_paint(mi: MeshInstance3D, kit: Dictionary, id: String, col: Color) -> void:
	var mesh: ArrayMesh = kit["mesh"]
	var solid: bool = kit["solid"]
	var body: Array = kit["body"]
	for s: int in body:
		var key := "%s_%d_%s" % [id, s, col.to_html(false)]
		if not _paints.has(key):
			var src := mesh.surface_get_material(s)
			if src is BaseMaterial3D:
				var nm := (src as BaseMaterial3D).duplicate() as BaseMaterial3D
				nm.albedo_color = col
				if solid:
					nm.albedo_texture = null
					nm.metallic_texture = null
					nm.roughness_texture = null
					nm.ao_enabled = false
				nm.metallic = 0.6
				nm.roughness = 0.25
				_paints[key] = nm
			else:
				_paints[key] = null
		var pm: Material = _paints[key]
		if pm != null:
			mi.set_surface_override_material(s, pm)
	if bool(kit["use_glass"]):
		var glass: Array = kit["glass"]
		for g: int in glass:
			mi.set_surface_override_material(g, _glass_mat())
