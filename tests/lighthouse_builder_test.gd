class_name LighthouseBuilderTest
extends GdUnitTestSuite
## LT-217 S3 (docs/design/LT-217-lighthouse-3d.md §3, §4, §6, §7, §11): the lighthouse building
## as pure geometry (LighthouseBuilder) and as a node (Lighthouse3D), look A. Written from the
## spec's limits: the whole building at most 500 triangles, a roof tip at most 4.5 cells (the
## rock-band rule), the plinth inside the footprint's hexes, the lens turned by -beam angle.

const HEX_R := 1.0 / 1.7320508075688772  ## the hex circumradius (flat-to-flat 1)
const PLINTH_TOP := 0.34
const EPS := 1e-4

var _grid := HexGrid.new(6, 6)


## The 4-hex diamond of §7: west, east, and the top and bottom cells between them.
func _diamond() -> Array[Vector2i]:
	var cells: Array[Vector2i] = [Vector2i(2, 2), Vector2i(3, 2), Vector2i(3, 1), Vector2i(2, 3)]
	return cells


func _centre_of(cells: Array[Vector2i]) -> Vector2:
	var sum := Vector2.ZERO
	for c in cells:
		sum += _grid.centre(c)
	return sum / cells.size()


func _rel(cells: Array[Vector2i], centre: Vector2) -> Array[Vector2]:
	var rel: Array[Vector2] = []
	for c in cells:
		rel.append(_grid.centre(c) - centre)
	return rel


func _near_colour(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < EPS and absf(a.g - b.g) < EPS and absf(a.b - b.b) < EPS


func _lighthouse() -> Lighthouse3D:
	var cells := _diamond()
	var lh := Lighthouse3D.new()
	add_child(lh)
	auto_free(lh)
	lh.build(_grid, cells, _centre_of(cells))
	return lh


func _mat(lh: Lighthouse3D, path: String) -> StandardMaterial3D:
	return (lh.get_node(path) as MeshInstance3D).material_override as StandardMaterial3D


func _vertices(mi: MeshInstance3D) -> PackedVector3Array:
	return mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]


# --- builder ------------------------------------------------------------------------------

func test_roof_tip_is_4_40_and_within_the_band_limit() -> void:
	assert_float(LighthouseBuilder.top_h()).is_equal_approx(4.40, 1e-6)
	assert_bool(LighthouseBuilder.top_h() <= LighthouseBuilder.TOP_LIMIT).is_true()
	assert_float(LighthouseBuilder.TOP_LIMIT).is_equal(4.5)


func test_plinth_vertices_stay_inside_the_footprint_hexes() -> void:
	var cells := _diamond()
	var rel := _rel(cells, _centre_of(cells))
	var verts: PackedVector3Array = LighthouseBuilder.build_plinth(rel)[Mesh.ARRAY_VERTEX]
	assert_int(verts.size()).is_greater(0)
	for v in verts:
		var d := INF
		for c in rel:
			d = minf(d, Vector2(v.x, v.z).distance_to(c))
		assert_bool(d <= HEX_R + EPS).override_failure_message(
			"vertex %s is %.4f from the nearest hex centre (limit %.4f)" % [v, d, HEX_R]).is_true()
		assert_bool(v.y >= -EPS and v.y <= PLINTH_TOP + EPS).is_true()


func test_plinth_diamond_is_44_triangles_and_reaches_the_plinth_top() -> void:
	var cells := _diamond()
	var arrays := LighthouseBuilder.build_plinth(_rel(cells, _centre_of(cells)))
	assert_int(LighthouseBuilder.tris(arrays)).is_equal(44)
	var top := 0.0
	for v: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		top = maxf(top, v.y)
	assert_float(top).is_equal_approx(PLINTH_TOP, EPS)


func test_building_is_at_most_500_triangles_and_tops_out_at_top_h() -> void:
	var cells := _diamond()
	var plinth := LighthouseBuilder.build_plinth(_rel(cells, _centre_of(cells)))
	var tower := LighthouseBuilder.build_tower()
	assert_int(LighthouseBuilder.tris(plinth) + LighthouseBuilder.tris(tower)).is_less_equal(500)
	var top := 0.0
	for v: Vector3 in tower[Mesh.ARRAY_VERTEX]:
		top = maxf(top, v.y)
	assert_float(top).is_equal_approx(LighthouseBuilder.top_h(), EPS)


func test_lantern_point_is_on_the_axis_at_3_7_and_inside_the_lantern() -> void:
	var p := LighthouseBuilder.lantern_point()
	assert_bool(p.is_equal_approx(Vector3(0.0, 3.7, 0.0))).override_failure_message(
		"lantern point %s" % p).is_true()
	var box := LighthouseBuilder.lantern_mesh().get_aabb()
	box.position += p
	assert_bool(box.has_point(p)).is_true()
	assert_float(box.position.y).is_less(p.y)
	assert_float(box.end.y).is_greater(p.y)
	assert_float(box.end.y).is_less(LighthouseBuilder.top_h())  # the roof sits above it


# --- node ---------------------------------------------------------------------------------

func test_build_places_the_node_and_the_plinth_relative_to_the_centre() -> void:
	var cells := _diamond()
	var centre := _centre_of(cells)
	var lh := _lighthouse()
	assert_bool(lh.position.is_equal_approx(Vector3(centre.x, 0.0, centre.y))).is_true()
	var verts := _vertices(lh.get_node("Plinth") as MeshInstance3D)
	# The plinth is centred on the node: the diamond's extent is symmetric about the origin.
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for v in verts:
		lo = lo.min(Vector2(v.x, v.z))
		hi = hi.max(Vector2(v.x, v.z))
	assert_float(lo.x + hi.x).is_equal_approx(0.0, EPS)
	assert_float(lo.y + hi.y).is_equal_approx(0.0, EPS)


func test_apply_light_day_colours_follow_the_ambient() -> void:
	var lh := _lighthouse()
	var amb := Color(0.5, 0.6, 0.7)
	lh.apply_light(0.0, amb)
	assert_bool(_near_colour(_mat(lh, "Plinth").albedo_color, amb)).is_true()
	assert_bool(_near_colour(_mat(lh, "Visual/Lantern").albedo_color,
		Color(0.32 * 0.5, 0.36 * 0.6, 0.38 * 0.7))).is_true()
	assert_bool(lh.get_node("Visual/Lenses").visible).is_false()


func test_apply_light_night_lantern_takes_the_beam_colour_and_body_a_little_glow() -> void:
	var lh := _lighthouse()
	var amb := Color(0.2, 0.2, 0.3)
	var flare := Color(0.1, 0.0, 0.05)
	lh.apply_light(1.0, amb, flare)
	var beam := LightLook.BEAM_COLOR
	assert_bool(_near_colour(_mat(lh, "Visual/Lantern").albedo_color, beam)).is_true()
	var body := _mat(lh, "Plinth").albedo_color
	# Dark silhouette: the glow is a quarter of the beam colour, added to ambient and flare.
	assert_bool(_near_colour(body, Color(amb.r + 0.25 * beam.r + flare.r,
		amb.g + 0.25 * beam.g + flare.g, amb.b + 0.25 * beam.b + flare.b))).is_true()
	assert_bool(lh.get_node("Visual/Lenses").visible).is_true()
	lh.set_beam_angles(PackedFloat32Array([0.0]))
	assert_bool(_near_colour(_mat(lh, "Visual/Lenses/LensPivot0/Lens").albedo_color,
		Color(1.0, 1.0, 0.95))).is_true()


func test_lenses_show_only_while_night_is_above_zero() -> void:
	var lh := _lighthouse()
	var lenses := lh.get_node("Visual/Lenses") as Node3D
	lh.apply_light(0.3, Color.WHITE)
	assert_bool(lenses.visible).is_true()
	lh.apply_light(0.0, Color.WHITE)
	assert_bool(lenses.visible).is_false()


func test_beam_angles_make_one_pivot_each_turned_by_minus_the_angle() -> void:
	var lh := _lighthouse()
	var lenses := lh.get_node("Visual/Lenses") as Node3D
	var angles := PackedFloat32Array([0.0, 0.7, 2.5])
	lh.set_beam_angles(angles)
	assert_int(lenses.get_child_count()).is_equal(3)
	for i in 3:
		assert_float((lenses.get_child(i) as Node3D).rotation.y).is_equal_approx(-angles[i], EPS)


func test_lens_points_along_the_beam_in_board_coordinates() -> void:
	# A beam at 2D rotation a (board x right, y down) points along (cos a, sin a) = world
	# (cos a, 0, sin a): the lens bar must sit on that side of the lantern.
	var lh := _lighthouse()
	var a := 0.7
	lh.set_beam_angles(PackedFloat32Array([a]))
	var pivot := lh.get_node("Visual/Lenses/LensPivot0") as Node3D
	var lens := pivot.get_child(0) as Node3D
	var offset := pivot.transform * lens.position
	assert_float(offset.x).is_greater(0.0)
	assert_float(offset.z).is_greater(0.0)  # +angle in board y-down means +z, not -z
	assert_float(atan2(offset.z, offset.x)).is_equal_approx(a, EPS)


func test_beam_pivot_count_follows_the_array() -> void:
	var lh := _lighthouse()
	var lenses := lh.get_node("Visual/Lenses") as Node3D
	lh.set_beam_angles(PackedFloat32Array([0.0, 1.0, 2.0, 3.0]))
	assert_int(lenses.get_child_count()).is_equal(4)
	lh.set_beam_angles(PackedFloat32Array([0.5]))
	await get_tree().process_frame  # freed pivots leave the tree at once; this only settles them
	assert_int(lenses.get_child_count()).is_equal(1)
	assert_float((lenses.get_child(0) as Node3D).rotation.y).is_equal_approx(-0.5, EPS)
	lh.set_beam_angles(PackedFloat32Array())
	assert_int(lenses.get_child_count()).is_equal(0)


func test_node_lantern_point_adds_the_position_and_top_h_matches_the_builder() -> void:
	var lh := _lighthouse()
	var expected := lh.position + Vector3(0.0, 3.7, 0.0)
	assert_bool(lh.lantern_point().is_equal_approx(expected)).is_true()
	assert_float(lh.top_h()).is_equal_approx(4.40, 1e-6)


func test_screen_box_spans_plinth_top_to_roof_tip() -> void:
	var lh := _lighthouse()
	var proj := BoardProjection.new()
	var box := lh.screen_box(proj)
	var foot := proj.to_screen(Vector3(lh.position.x, PLINTH_TOP, lh.position.z))
	var tip := proj.to_screen(Vector3(lh.position.x, 4.40, lh.position.z))
	assert_bool(box.has_point(foot)).is_true()
	assert_bool(box.has_point(tip)).is_true()
	assert_float(box.size.x).is_greater(0.0)
	assert_float(box.size.y).is_greater(absf(foot.y - tip.y) - EPS)


# --- S22 light shaft (design §6): the drawn beam comes from the lantern, not the ground ------

const SHAFT_LAMP_Y := 3.7  ## lantern_point() height, the shaft's top in the lighthouse's frame


func _shafts(lh: Lighthouse3D) -> MultiMeshInstance3D:
	return lh.get_node("Shafts") as MultiMeshInstance3D


func _shaft_mesh_arrays(lh: Lighthouse3D) -> Array:
	return _shafts(lh).multimesh.mesh.surface_get_arrays(0)


func test_shaft_arrays_are_8_triangles_from_the_lantern_to_the_ground_foot_cells_out() -> void:
	var drop := 3.7
	var arrays := LighthouseBuilder.shaft_arrays(drop, 0.25)
	assert_int(LighthouseBuilder.tris(arrays)).is_equal(8)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var top_y := -INF
	var low_y := INF
	var max_x := -INF
	for i in 6:  # the across sheet, which lies in the ground's horizontal; the other one tilts
		top_y = maxf(top_y, verts[i].y)
		low_y = minf(low_y, verts[i].y)
		max_x = maxf(max_x, verts[i].x)
	assert_float(top_y).is_equal_approx(0.0, EPS)  # starts at the lantern, not on the ground
	assert_float(low_y).is_equal_approx(-drop, EPS)  # ends on the ground
	assert_float(max_x).is_equal_approx(LighthouseBuilder.SHAFT_FOOT, EPS)
	# The top's axis vertex is at the lantern's side, the foot's on the ground SHAFT_FOOT out.
	assert_bool(verts[1].is_equal_approx(Vector3(LighthouseBuilder.LANTERN_R, 0.0, 0.0))).is_true()
	assert_bool(verts[4].is_equal_approx(
		Vector3(LighthouseBuilder.SHAFT_FOOT, -drop, 0.0))).is_true()


func test_shaft_foot_width_matches_the_cone_and_follows_the_ratio() -> void:
	for ratio: float in [0.25, 0.5]:
		var verts: PackedVector3Array = LighthouseBuilder.shaft_arrays(3.7, ratio)[Mesh.ARRAY_VERTEX]
		# The across sheet is the first 6 vertices: foot corners are 3 and 5.
		assert_float(verts[5].z - verts[3].z).is_equal_approx(
			2.0 * ratio * LighthouseBuilder.SHAFT_FOOT, EPS)


func test_shaft_alpha_is_zero_on_the_edges_and_strongest_at_the_lamp() -> void:
	var cols: PackedColorArray = LighthouseBuilder.shaft_arrays(3.7, 0.25)[Mesh.ARRAY_COLOR]
	for sheet in 2:
		var b := sheet * 6
		for edge: int in [0, 2, 3, 5]:
			assert_float(cols[b + edge].a).is_equal_approx(0.0, EPS)
		assert_float(cols[b + 1].a).is_equal_approx(LighthouseBuilder.SHAFT_TOP_A, EPS)
		assert_float(cols[b + 4].a).is_equal_approx(LighthouseBuilder.SHAFT_FOOT_A, EPS)
	assert_float(LighthouseBuilder.SHAFT_TOP_A).is_greater(LighthouseBuilder.SHAFT_FOOT_A)


func test_build_adds_one_shaft_node_at_the_lantern_with_an_additive_material() -> void:
	var lh := _lighthouse()
	var shafts := _shafts(lh)
	assert_object(shafts).is_not_null()
	assert_bool(shafts.position.is_equal_approx(
		LighthouseBuilder.lantern_point(lh.look))).is_true()
	assert_float(shafts.position.y).is_equal_approx(SHAFT_LAMP_Y, EPS)
	var mat := shafts.material_override as StandardMaterial3D
	assert_int(mat.blend_mode).is_equal(BaseMaterial3D.BLEND_MODE_ADD)
	assert_int(mat.shading_mode).is_equal(BaseMaterial3D.SHADING_MODE_UNSHADED)
	assert_int(mat.cull_mode).is_equal(BaseMaterial3D.CULL_DISABLED)
	assert_int(mat.transparency).is_not_equal(BaseMaterial3D.TRANSPARENCY_DISABLED)
	# The mesh hangs the full lantern height: its ground end is at world y = 0.
	var verts: PackedVector3Array = _shaft_mesh_arrays(lh)[Mesh.ARRAY_VERTEX]
	var low_y := INF
	for i in 6:  # the across sheet
		low_y = minf(low_y, verts[i].y)
	assert_float(shafts.position.y + low_y).is_equal_approx(0.0, EPS)


func test_shaft_node_is_outside_the_visual_and_survives_a_rebuild_once() -> void:
	var lh := _lighthouse()
	var count := 0
	for c in lh.get_children():
		if c.name == "Shafts":
			count += 1
	assert_int(count).is_equal(1)
	assert_object(lh.get_node("Visual").get_node_or_null("Shafts")).is_null()
	var cells := _diamond()
	lh.build(_grid, cells, _centre_of(cells))
	var shaft_nodes := 0
	for c in lh.get_children():
		if c is MultiMeshInstance3D:
			shaft_nodes += 1
	assert_int(shaft_nodes).is_equal(1)
	lh.set_beam_angles(PackedFloat32Array([0.0, 1.0]))  # the rebuilt node is the live one
	assert_int(_shafts(lh).multimesh.instance_count).is_equal(2)


func test_set_beam_angles_gives_one_shaft_instance_per_beam_turned_by_minus_the_angle() -> void:
	var lh := _lighthouse()
	var mm := _shafts(lh).multimesh
	assert_int(mm.instance_count).is_equal(0)
	var angles := PackedFloat32Array([0.0, 0.7, 2.5])
	lh.set_beam_angles(angles)
	assert_int(mm.instance_count).is_equal(3)
	# The dummy renderer of a headless run keeps no instance transforms (they read back as
	# identity), so the yaws can be read only under a real renderer.
	var probe := MultiMesh.new()
	probe.transform_format = MultiMesh.TRANSFORM_3D
	probe.instance_count = 1
	probe.set_instance_transform(0, Transform3D(Basis(Vector3.UP, 1.0), Vector3.ZERO))
	var readable := not probe.get_instance_transform(0).basis.is_equal_approx(Basis.IDENTITY)
	for i in 3:
		if not readable:
			break
		var dir := mm.get_instance_transform(i).basis * Vector3.RIGHT
		assert_float(dir.x).is_equal_approx(cos(angles[i]), EPS)
		assert_float(dir.y).is_equal_approx(0.0, EPS)
		assert_float(dir.z).is_equal_approx(sin(angles[i]), EPS)
	lh.set_beam_angles(PackedFloat32Array([0.5]))
	assert_int(mm.instance_count).is_equal(1)
	if readable:
		assert_float((mm.get_instance_transform(0).basis * Vector3.RIGHT).z).is_equal_approx(
			sin(0.5), EPS)
	lh.set_beam_angles(PackedFloat32Array())
	assert_int(mm.instance_count).is_equal(0)


func test_shafts_show_only_at_night_and_their_alpha_follows_night() -> void:
	var lh := _lighthouse()
	assert_bool(_shafts(lh).visible).is_false()  # build() starts at day
	lh.apply_light(0.6, Color.WHITE)
	assert_bool(_shafts(lh).visible).is_true()
	var mat := _shafts(lh).material_override as StandardMaterial3D
	assert_float(mat.albedo_color.a).is_equal_approx(0.6, EPS)
	assert_bool(_near_colour(mat.albedo_color, LightLook.BEAM_COLOR)).is_true()
	lh.apply_light(1.0, Color.WHITE)
	assert_float(mat.albedo_color.a).is_equal_approx(1.0, EPS)
	lh.apply_light(0.0, Color.WHITE)
	assert_bool(_shafts(lh).visible).is_false()
	assert_float(mat.albedo_color.a).is_equal_approx(0.0, EPS)


func test_set_beam_width_changes_the_foot_and_rebuilds_only_on_a_change() -> void:
	var lh := _lighthouse()
	var before := _shafts(lh).multimesh.mesh
	lh.set_beam_width(0.5)
	var wide := _shafts(lh).multimesh.mesh
	assert_bool(wide != before).is_true()
	var verts: PackedVector3Array = _shaft_mesh_arrays(lh)[Mesh.ARRAY_VERTEX]
	assert_float(verts[5].z - verts[3].z).is_equal_approx(
		2.0 * 0.5 * LighthouseBuilder.SHAFT_FOOT, EPS)
	lh.set_beam_width(0.5)
	assert_bool(_shafts(lh).multimesh.mesh == wide).is_true()  # equal value: same mesh kept
	lh.set_beam_width(0.125)
	verts = _shaft_mesh_arrays(lh)[Mesh.ARRAY_VERTEX]
	assert_float(verts[5].z - verts[3].z).is_equal_approx(
		2.0 * 0.125 * LighthouseBuilder.SHAFT_FOOT, EPS)
