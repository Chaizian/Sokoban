extends SceneTree
const Document = preload("res://scripts/editor/editor_document.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
const Page = preload("res://scripts/editor/editor_page.gd")
var failed: int = 0
var checks: int = 0
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		print("FAIL: " + label)
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var doc: Document = Document.new()
	doc.new_level(9, 7, false, false, false)
	check(doc.place(Vector3i(3, 2, 0), "heavy_box").ok, "重箱工具可覆画")
	check(doc.export_definition().boxes[0].weight == 2, "重箱覆画质量2")
	doc.place(Vector3i(3, 2, 0), "heavy_box", "R", 3, 1, "pair_a", "bond", 0, "circle")
	check(doc.export_definition().boxes[0].tag == "circle" and doc.export_definition().boxes[0].weight == 2, "既有重箱可直接覆画标签且不减重")
	var cell := Vector3i(3, 2, 0)
	for tool: String in ["water_box", "fire_box", "ice_box", "metal_box"]:
		doc.new_level(9, 7, false, false, false)
		doc.place(cell, tool)
		doc.place(cell, "box", "R", 3, 1, "pair_a", "bond", 0, "triangle")
		var original: Dictionary = doc.export_definition().boxes[0]
		doc.place(cell, "heavy_box")
		var expected: Dictionary = original.duplicate(true)
		expected.weight = 2
		check(doc.export_definition().boxes[0] == expected, "重刷仅改质量保ID标签元素材质 " + tool)
		doc.place(cell, "box")
		check(doc.export_definition().boxes[0] == original, "轻刷优先质量保其他属性 " + tool)
		doc.place(cell, "heavy_box")
		doc.place(cell, tool, "R", 3, 1, "pair_a", "bond", 0, "triangle")
		check(doc.export_definition().boxes[0].weight == 2, "元素材质刷不清质量 " + tool)
		check(doc.export_definition().boxes[0].id == original.id, "覆画保ID " + tool)
		doc.place(cell, "metal_box", "R", 3, 1, "pair_a", "bond", 0, "square")
		check(doc.export_definition().boxes[0].weight == 2, "标签刷保质量 " + tool)
	doc.new_level(9, 7, false, false, false)
	doc.place(cell, "metal_box")
	doc.place(cell, "fire_box")
	check(doc.export_definition().boxes[0].get("material") == "metal" and doc.export_definition().boxes[0].get("element") == "fire", "元素刷不清除金属材质")
	doc.new_level(9, 7, false, false, false)
	doc.place(cell, "ice_box")
	doc.place(cell, "metal_box")
	check(doc.export_definition().boxes[0].get("material") == "metal" and doc.export_definition().boxes[0].get("element") == "ice", "金属刷不清除冰元素")
	doc.new_level(9, 7, false, false, false)
	var before: Dictionary = doc.export_definition()
	doc.begin_stroke()
	doc.place(cell, "heavy_box")
	doc.place(Vector3i(1, 1, 0), "strong_actor")
	doc.end_stroke()
	var after: Dictionary = doc.export_definition()
	check(after.actors.size() == 1 and after.actors[0].base_strength == 2 and after.actors[0].id == before.actors[0].id, "强力仍单角色同ID")
	check(doc.undo() and doc.export_definition() == before, "整笔完整撤销")
	check(doc.redo() and doc.export_definition() == after, "整笔完整重做")
	doc.place(cell, "box")
	check(doc.export_definition().required_features.has("weighted_boxes"), "力量2保留能力")
	doc.place(Vector3i(1, 1, 0), "actor")
	check(not doc.export_definition().required_features.has("weighted_boxes"), "全归1移除能力")
	var restored: Document = Document.new()
	check(restored.load_draft(JSON.parse_string(JSON.stringify(after))).ok, "JSON草稿往返")
	check(Codec.canonical(restored.export_definition()) == Codec.canonical(after), "JSON往返语义完整")
	for group: String in ["boxes", "actors"]:
		for value: Variant in [true, false, 0, 3, -1, 1.5, "2", null]:
			var bad: Dictionary = after.duplicate(true)
			bad[group][0]["weight" if group == "boxes" else "base_strength"] = value
			check(not restored.load_draft(bad).ok and Codec.canonical(restored.export_definition()) == Codec.canonical(after), "坏草稿原子拒绝 %s %s" % [group, str(value)])
	for mode: String in ["missing", "duplicate", "order", "unused"]:
		var bad: Dictionary = after.duplicate(true)
		if mode == "missing": bad.required_features.erase("weighted_boxes")
		if mode == "duplicate": bad.required_features.append("weighted_boxes")
		if mode == "order": bad.required_features.push_front(bad.required_features.pop_back())
		if mode == "unused":
			bad.boxes[0].weight = 1
			bad.actors[0].base_strength = 1
		check(not restored.load_draft(bad).ok and Codec.canonical(restored.export_definition()) == Codec.canonical(after), "能力坏草稿原子拒绝 " + mode)
	doc.place(cell, "heavy_box")
	doc.place(cell, "metal_box", "R", 3, 1, "pair_a", "bond", 0, "circle")
	doc.place(cell, "metal_box", "R", 3, 1, "pair_a", "bond", 0, "circle")
	var caps: Array = doc.export_definition().required_features
	check(caps.slice(caps.size() - 3) == ["magnetic_tools", "weighted_boxes", "tagged_goals"], "磁力重量标签顺序")
	check(restored.load_draft(doc.export_definition()).ok, "组合草稿合法")
	check(Page.TOOLS.size() == 33 and Page.TOOLS[22] == "heavy_box" and Page.TOOLS[23] == "strong_actor", "追加工具旧索引固定")
	if "--playable" in OS.get_cmdline_user_args():
		check(Document.new().load_definition(after).ok, "Loader可玩加载")
		var imported: Document = Document.new()
		check(imported.load_definition(JSON.parse_string(JSON.stringify(after))).ok, "可玩JSON导入")
		check(Codec.canonical(imported.export_definition()) == Codec.canonical(after), "可玩JSON语义一致")
		await page_checks(after)
	else:
		print("SKIP: Loader/页面试玩需 -- --playable")
	print("WEIGHT-EDITOR checks: %d failures: %d" % [checks, failed])
	quit(1 if failed else 0)

func page_checks(data: Dictionary) -> void:
	var page: Control = Page.new()
	page.save_directory = "res://../.dev-logs/weight_editor_%d" % Time.get_ticks_usec()
	root.add_child(page)
	await process_frame
	check(page.document.load_definition(data).ok, "页面加载")
	page._refresh()
	check(page._palette_buttons.size() == 33, "24图形按钮")
	check(page._palette_buttons[22].text.strip_edges() == "重箱" and page._palette_buttons[23].text.strip_edges() == "强力角色", "按钮文本")
	page._palette_buttons[23].pressed.emit()
	page._grid.painted.emit(Vector3i(2, 1, 0), false)
	check(page.document.export_definition().actors[0].base_strength == 2 and page.document.export_definition().actors[0].position == [2, 1, 0], "强角色按钮信号传参")
	page._palette_buttons[22].pressed.emit()
	page._grid.painted.emit(Vector3i(4, 2, 0), false)
	var boxes: Array = page.document.export_definition().boxes
	check(boxes.any(func(e: Dictionary) -> bool: return e.position == [4, 2, 0] and e.weight == 2 and e.tag == "neutral" and e.get("material", "wood") == "wood" and e.get("element", "none") == "none"), "重箱按钮传参及默认属性")
	page._tool.select(0)
	page._grid.painted.emit(Vector3i(4, 2, 0), true)
	page._tool.select(22)
	page._tag.select(2)
	page._refresh()
	var snapshot: Dictionary = page.document.export_definition()
	page._play_draft()
	check(is_instance_valid(page._game), "试玩会话建立")
	if is_instance_valid(page._game): page._return_from_play()
	check(page.document.export_definition() == snapshot and page._tool.selected == 22 and page._tag.selected == 2, "试玩返回保草稿工具标签")
	page.free()
	await process_frame
