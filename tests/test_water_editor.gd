extends SceneTree
const Document = preload("res://scripts/editor/editor_document.gd")
const Page = preload("res://scripts/editor/editor_page.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
var checks: int = 0
var failures: int = 0
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("WATER EDITOR FAIL: " + message)
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var doc := Document.new()
	doc.new_level(9, 7, false, false, false)
	var before: Dictionary = doc.export_definition()
	check(not before.required_features.has("water_elements") and not before.boxes[0].has("element"), "legacy box unchanged")
	doc.begin_stroke()
	check(doc.place(Vector3i(4, 3, 0), "water_box").ok, "water box brush")
	check(not doc.place(Vector3i(4, 3, 0), "water_box").changed, "idempotent water placement")
	check(doc.place(Vector3i(5, 3, -1), "lava").ok, "lava support brush")
	check(doc.place(Vector3i(6, 4, 0), "goal").ok, "water box matching goal")
	doc.end_stroke()
	var water: Dictionary = doc.export_definition()
	check(water.required_features == ["voxel_grid", "voxel_height", "water_elements"], "water suffix with height")
	check(water.boxes.back().element == "water", "water element serialized")
	check(doc.undo() and doc.definition == before, "stroke undo")
	check(doc.redo() and doc.definition == water, "stroke redo")
	var restored := Document.new()
	check(restored.load_draft(JSON.parse_string(JSON.stringify(water))).ok and Codec.canonical(restored.definition) == Codec.canonical(water), "draft JSON roundtrip")
	var snapshot: Dictionary = restored.definition
	for variant: int in range(12):
		var bad: Dictionary = water.duplicate(true)
		match variant:
			0: bad.boxes.back().element = "fire"
			1: bad.boxes.back().element = 1
			2: bad.boxes.back().element = null
			3: bad.required_features.erase("water_elements")
			4: bad.required_features.erase("voxel_height")
			5: bad.required_features.append("water_elements")
			6: bad.required_features = ["voxel_grid", "water_elements", "voxel_height"]
			7: bad.boxes.back().extra = true
			8: bad.maps[0].voxels.back().position = [5, 3, -1.5]
			9: bad.maps[0].voxels.back().kind = "water"
			10:
				bad.boxes.back().erase("element")
				bad.maps[0].voxels.back().kind = "stone"
			11: bad.maps[0].voxels.back().position = [99, 3, -1]
		check(not restored.load_draft(bad).ok and restored.definition == snapshot, "invalid draft atomic %d" % variant)
	var explicit_none: Dictionary = before.duplicate(true)
	explicit_none.boxes[0].element = "none"
	check(restored.load_draft(explicit_none).ok, "explicit none accepted without water capability")
	var ordinary: Dictionary = before.duplicate(true)
	ordinary.required_features = ["voxel_grid", "voxel_height", "water_elements"]
	ordinary.boxes[0].element = "none"
	for voxel: Dictionary in ordinary.maps[0].voxels:
		if voxel.position == [5, 3, -1]: voxel.kind = "lava"
	var cleanup := Document.new()
	check(cleanup.load_definition(ordinary).ok, "explicit none plus lava imports")
	check(cleanup.place(Vector3i(5, 3, -1), "stone").ok and cleanup.validate().ok, "last lava removal stays publicly valid")
	check(not cleanup.definition.required_features.has("water_elements") and not cleanup.definition.boxes[0].has("element"), "unused none field removed with capability")
	check(cleanup.undo() and cleanup.validate().ok and cleanup.definition.boxes[0].element == "none", "undo restores valid explicit none and lava")
	check(cleanup.redo() and cleanup.validate().ok, "redo remains playable")
	doc.place(Vector3i(4, 3, 0), "box")
	check(not doc.definition.boxes.back().has("element"), "ordinary brush replaces water")
	doc.place(Vector3i(5, 3, -1), "stone")
	check(doc.definition.required_features == before.required_features, "remove unused water capability")
	doc.new_level(9, 7, false, false, false)
	check(doc.load_draft(before).ok and Codec.canonical(doc.export_definition()) == Codec.canonical(before), "legacy canonical stable")
	doc.place(Vector3i(4, 3, 0), "water_box")
	doc.place(Vector3i(6, 4, 0), "goal")
	doc.place(Vector3i(6, 3, 0), "glue", "L", 3, 1, "pair_a", "anchor", 4)
	doc.set_impact_enabled(true)
	var combined: Dictionary = doc.definition
	check(combined.required_features == ["voxel_grid", "voxel_height", "voxel_collapse", "glue_boxes", "impact_breaking", "water_elements"], "water last after impact")
	check(restored.load_draft(JSON.parse_string(JSON.stringify(combined))).ok and restored.definition.features[0].turns == 4, "impact and timed glue preserved")
	# 公共Loader是强制集成断言；未完成时明确失败，不能跳过。
	var validation: Dictionary = doc.validate()
	check(validation.ok, "public Loader supports water: " + str(validation.errors))
	var imported: Dictionary = restored.load_definition(JSON.parse_string(JSON.stringify(water)))
	check(imported.ok, "playable JSON import: " + str(imported.errors))
	var repository := Page.Repository.new("res://.dev-logs/water_editor_%d" % Time.get_ticks_usec())
	var saved: Dictionary = repository.save_draft(water)
	check(saved.ok and repository.load_draft().ok, "draft disk roundtrip: " + str(saved.get("error", "")))
	var path: String = repository.directory.path_join("water.json")
	check(repository.export_level(path, water).ok and Document.Loader.load_file(path).ok, "JSON file export/import")
	var page := Page.new()
	page.save_directory = "user://water_page_%d" % Time.get_ticks_usec()
	root.add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	var page_before: Dictionary = page.document.definition
	check(page._palette_buttons.size() == 33, "15 tools")
	page._palette_buttons[14].pressed.emit()
	check(page._tool.selected == 14 and page._palette_buttons[14].button_pressed, "real water brush binding")
	page._grid.stroke_started.emit()
	page._grid.painted.emit(Vector3i(4, 3, 0), false)
	page._grid.painted.emit(Vector3i(5, 3, 0), false)
	page._grid.stroke_ended.emit()
	check(page.document.definition.boxes.size() == 3 and page.document.definition.boxes.back().element == "water", "real stroke water boxes")
	check(page.document.undo() and page.document.definition == page_before, "page stroke undo")
	page._palette_buttons[13].pressed.emit()
	page._grid.painted.emit(Vector3i(4, 3, 0), false)
	check(page._tool.selected == 13 and page.document.definition.maps[0].voxels.back().kind == "lava", "real lava brush binding")
	page._grid.painted.emit(Vector3i(4, 3, 0), true)
	check(not page.document.definition.required_features.has("water_elements"), "real erase removes water capability")
	await process_frame
	await process_frame
	for button: Button in page._palette_buttons:
		check(button.get_global_rect().end.x <= 1280, "palette within 1280")
	# 强制验证公共试玩入口，不在Loader缺失时静默跳过。
	check(page.document.load_draft(water).ok, "play fixture draft")
	page._refresh()
	page._play_draft()
	check(is_instance_valid(page._game), "public Game playable entry")
	if is_instance_valid(page._game):
		check(page._game._session != null, "public session created")
		check(page.document.definition == water, "play keeps draft isolated")
		page._return_from_play()
		check(page.document.definition == water and page._scroll.visible, "return restores draft")
	page._palette_buttons[14].pressed.emit()
	page._refresh()
	# 图形运行可观察图标；试玩仍经公共Game/Rules，不实现编辑器专用规则。
	if OS.get_cmdline_user_args().has("--visual"):
		await create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png("res://.dev-logs/water-editor.png") == OK, "visual capture")
	page.free()
	print("WATER EDITOR: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
