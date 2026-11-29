extends SceneTree
## TAG-EDITOR；纯草稿独立运行，-- --playable 启用公共Loader与试玩集成。
const Document = preload("res://scripts/editor/editor_document.gd")
const Repository = preload("res://scripts/editor/editor_repository.gd")
const Codec = preload("res://scripts/core/state_codec.gd")
const Page = preload("res://scripts/editor/editor_page.gd")
var failed: int = 0
var checks: int = 0
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		print("FAIL: " + label)
func brush(doc: Document, cell: Vector3i, tool: String, tag: String, toggle: bool = false) -> Dictionary:
	return doc.paint(cell, tool, "R", 3, 1, "pair_a", "bond", 0, tag) if toggle else doc.place(cell, tool, "R", 3, 1, "pair_a", "bond", 0, tag)
func reject(doc: Document, bad: Dictionary, label: String) -> void:
	var before: Dictionary = doc.export_definition()
	check(not doc.load_draft(bad).ok and doc.export_definition() == before, label)
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var doc: Document = Document.new()
	doc.new_level(9, 7, false, false, false)
	var base: Dictionary = doc.export_definition()
	check(not base.required_features.has("tagged_goals"), "普通新建neutral无新能力")
	var data: Dictionary = base.duplicate(true)
	data.required_features.append("tagged_goals")
	data.boxes[0].tag = "circle"
	check(doc.load_draft(data).ok, "合法标签草稿允许暂时不平衡")
	for tag: String in Document.TAGS:
		check(brush(doc, Vector3i(3, 2, 0), "box", tag).ok, "四枚举覆画 " + tag)
		check(doc.export_definition().boxes[0].tag == tag, "覆画保留标签 " + tag)
	check(doc.export_definition().required_features.back() == "tagged_goals", "能力最后后缀")
	check(brush(doc, Vector3i(3, 2, 0), "box", "neutral").ok, "恢复neutral")
	check(not doc.export_definition().required_features.has("tagged_goals"), "全部neutral移除能力")
	for tool: String in ["water_box", "fire_box", "ice_box", "metal_box"]:
		doc.new_level(9, 7, false, false, false)
		check(doc.place(Vector3i(3, 2, 0), tool).ok, "配置箱种 " + tool)
		var original: Dictionary = doc.export_definition().boxes[0].duplicate(true)
		check(brush(doc, Vector3i(3, 2, 0), "box", "triangle").ok, "跨箱笔刷仅改tag " + tool)
		var expected: Dictionary = original.duplicate(true)
		expected.tag = "triangle"
		check(doc.export_definition().boxes[0] == expected, "保ID/元素/材质 " + tool)
		check(brush(doc, Vector3i(3, 2, 0), "box", "circle", true).ok, "paint改tag不toggle删除")
		check(doc.export_definition().boxes[0].id == original.id, "paint保ID")
	doc.new_level(9, 7, false, false, false)
	var before: Dictionary = doc.export_definition()
	doc.begin_stroke()
	brush(doc, Vector3i(3, 2, 0), "box", "circle")
	brush(doc, Vector3i(7, 5, 0), "goal", "circle")
	doc.end_stroke()
	var after: Dictionary = doc.export_definition()
	check(after.goals[0].id == before.goals[0].id, "目标覆画保ID")
	check(doc.undo() and doc.export_definition() == before, "一笔整体撤销")
	check(doc.redo() and doc.export_definition() == after, "一笔整体重做")
	check(brush(doc, Vector3i(3, 2, 0), "box", "circle").ok and doc.export_definition() == after, "同tag place幂等")
	check(brush(doc, Vector3i(3, 2, 0), "box", "circle", true).ok and doc.export_definition().boxes.is_empty(), "同tag paint保原toggle")
	doc.undo()
	var invalid: Dictionary = doc.export_definition()
	check(not brush(doc, Vector3i(2, 2, 0), "wall", "red").ok and doc.export_definition() == invalid, "非法tag所有工具原子拒绝")
	check(brush(doc, Vector3i(2, 2, 0), "wall", "square").ok, "其他工具忽略合法tag")
	var roundtrip: Document = Document.new()
	check(roundtrip.load_draft(JSON.parse_string(JSON.stringify(doc.export_definition()))).ok, "JSON草稿往返")
	check(Codec.canonical(roundtrip.export_definition()) == Codec.canonical(doc.export_definition()), "JSON语义一致")
	data = doc.export_definition()
	for key: String in ["tag", "accept_tag"]:
		var bad: Dictionary = data.duplicate(true)
		bad["boxes" if key == "tag" else "goals"][0][key] = "red"
		reject(doc, bad, "坏枚举原子拒绝 " + key)
	var bad: Dictionary = data.duplicate(true)
	bad.required_features.erase("tagged_goals")
	reject(doc, bad, "缺cap原子拒绝")
	bad = data.duplicate(true)
	bad.required_features.push_front(bad.required_features.pop_back())
	reject(doc, bad, "能力顺序原子拒绝")
	bad = data.duplicate(true)
	bad.required_features.append("tagged_goals")
	reject(doc, bad, "重复能力原子拒绝")
	var directory: String = "res://../.dev-logs/tag_editor_%d" % Time.get_ticks_usec()
	var repo: RefCounted = Repository.new(directory)
	check(repo.save_draft(data).ok, "隔离草稿磁盘保存")
	var loaded: Dictionary = repo.load_draft()
	check(loaded.ok and roundtrip.load_draft(loaded.definition).ok, "磁盘加载草稿")
	check(Codec.canonical(roundtrip.export_definition()) == Codec.canonical(data), "磁盘恢复标签")
	if "--playable" in OS.get_cmdline_user_args():
		check(doc.validate().ok, "配对平衡可玩Loader校验")
		check(repo.save_level(data).ok, "可玩保存")
		check(repo.list_levels().entries.size() == 1, "自定义列表加载")
		var unbalanced: Dictionary = data.duplicate(true)
		unbalanced.goals[0].accept_tag = "square"
		check(not Document.new().load_definition(unbalanced).ok, "可玩每标签数量拒绝")
		await page_checks(directory, data)
	else:
		print("SKIP: 可玩Loader/页面试玩（运行 -- --playable 启用）")
	print("TAG-EDITOR checks: %d failures: %d" % [checks, failed])
	quit(1 if failed else 0)
func page_checks(directory: String, data: Dictionary) -> void:
	var page: Control = Page.new()
	page.save_directory = directory
	root.add_child(page)
	await process_frame
	check(page.document.load_definition(data).ok, "Page载入标签关")
	page._refresh()
	page._tool.select(Page.TOOLS.find("box"))
	page._sync_palette()
	page._tag.select(3)
	page._place(Vector3i(3, 2, 0), false)
	check(page.document.export_definition().boxes[0].tag == "square", "Page._place传末尾tag")
	page._tag.select(2)
	page._paint(Vector3i(3, 2, 0))
	check(page.document.export_definition().boxes[0].tag == "triangle", "Page._paint传末尾tag")
	page.document.load_definition(data)
	page._refresh()
	var snapshot: Dictionary = page.document.export_definition()
	page._play_draft()
	check(is_instance_valid(page._game), "Page试玩建立独立会话")
	page._return_from_play()
	check(page.document.export_definition() == snapshot and page._tag.selected == 2 and page._tool.selected == Page.TOOLS.find("box"), "试玩返回保留草稿/工具/标签")
	page.free()
	await process_frame
