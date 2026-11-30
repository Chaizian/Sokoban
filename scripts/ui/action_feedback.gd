extends AudioStreamPlayer
## 临时合成音效可替换为资源；只响应已提交动作，预览/取消不发声。
const SAMPLE_RATE: int = 22050
const NOTES: Dictionary = {"goal": [392.0,523.25], "glue": [349.23, 440.0], "walk": [220.0], "push": [130.81], "climb": [329.63, 440.0], "spring": [261.63, 523.25], "portal": [440.0, 880.0], "completed": [523.25, 659.25, 783.99], "failed": [196.0, 146.83], "undo": [329.63, 220.0]}
const Goals = preload("res://scripts/core/goal_rules.gd")
const Space = preload("res://scripts/core/cell_space.gd")
var _clips: Dictionary = {}
var last_kind: String = ""

func _ready() -> void:
	ensure_bus()
	bus = &"SFX"
	max_polyphony = 2

static func ensure_bus() -> void:
	if AudioServer.get_bus_index(&"SFX") >= 0: return
	AudioServer.add_bus()
	var index: int = AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, &"SFX")
	AudioServer.set_bus_send(index, &"Master")

static func set_master(gain: float) -> void:
	gain = clampf(gain, 0.0, 1.0)
	AudioServer.set_bus_mute(0, gain <= 0.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(gain * gain, 0.0001)))

static func set_effects(gain: float) -> void:
	ensure_bus()
	var index: int = AudioServer.get_bus_index(&"SFX")
	AudioServer.set_bus_mute(index,gain<=0.0)
	AudioServer.set_bus_volume_db(index,linear_to_db(maxf(gain*gain,0.0001)))

static func result_kind(result: Dictionary) -> String:
	if not result.get("accepted", false): return ""
	var events: Array = result.get("events", [])
	for pair: Array in [["failed", "failed"], ["completed", "completed"], ["entity_teleported", "portal"], ["box_bonded", "glue"], ["box_released", "glue"], ["box_launched", "spring"], ["box_pushed", "push"], ["player_climbed", "climb"], ["player_moved", "walk"]]:
		if events.any(func(event: Dictionary) -> bool: return event.get("type") == pair[0]): return pair[1]
	return ""

func play_result(result: Dictionary, arrivals: int = 0) -> void:
	var kind: String = result_kind(result)
	if result.get("accepted",false) and arrivals > 0 and kind not in ["completed","failed"]: kind = "goal"
	play_kind(kind)

## 比较事务最终态；不把途经目标当作归位，也不把同数量的目标交换漏掉。
static func goal_arrivals(definition: Dictionary, before: Dictionary, after: Dictionary) -> int:
	var previous: Dictionary = _matched_goals(definition,before)
	var current: Dictionary = _matched_goals(definition,after)
	var count: int = 0
	for id: String in current:
		if not previous.has(id): count += 1
	return count

static func _matched_goals(definition: Dictionary, state: Dictionary) -> Dictionary:
	var by_map: Dictionary = {}
	for goal: Dictionary in definition.goals:
		if not by_map.has(goal.map_id): by_map[goal.map_id] = {}
		by_map[goal.map_id][Space.from_array(goal.position)] = goal
	var matched: Dictionary = {}
	for box: Dictionary in definition.boxes:
		var goal: Dictionary = by_map.get(box.map_id,{}).get(state.boxes.get(box.id),{})
		if not goal.is_empty() and Goals.box_matches_goal(box,goal): matched[goal.id] = true
	return matched

static func result_message(result: Dictionary, arrivals: int = 0, matched: int = 0, total: int = 0) -> String:
	if not result.get("accepted",false): return ""
	var events: Dictionary = {}
	var melted_to_water: bool = false
	for event: Dictionary in result.get("events",[]):
		events[event.get("type","")] = event
		if event.get("type") == "voxel_melted" and event.get("kind") == "pond": melted_to_water = true
	if events.has("failed"): return "搬运遇险，可撤销或重开。"
	if events.has("completed"): return "所有货箱已归位。"
	# 相消会保留原地形；优先解释这类容易被误认为未响应的结果。
	if events.has("element_conflict"): return "火冰同时作用，热冷相消：对应格保持原状。先移开一方。"
	var messages: Array[String] = []
	if arrivals > 0: messages.append("%d只货箱归位 · 目标%d/%d" % [arrivals,matched,total])
	for pair: Array in [["box_bonded","货箱已粘合"],["box_released","粘合已解除，可分别推动"],["box_launched","弹簧已弹射货箱"],["entity_teleported","已到达配对传送口"],["box_moved","磁力已牵引金属箱"],["voxel_cooled","岩浆已冷却成石路"],["voxel_frozen","水面已结冰，进入后会滑行"],["voxel_melted","冰障已融化"],["voxel_destroyed","可破坏方块已消失，落物已结算"],["entity_fell","物体已落到下层"]]:
		if not events.has(pair[0]): continue
		var text: String = pair[1]
		if pair[0] == "voxel_melted" and melted_to_water: text = "冻面已融回水域，不能直接踏入"
		messages.append(text)
		if messages.size() >= 2: break
	return "；".join(messages)

func play_kind(kind: String) -> void:
	if not NOTES.has(kind): return
	last_kind = kind
	if not _clips.has(kind): _clips[kind] = build_clip(kind)
	stream = _clips[kind]
	# 无显示服务不输出音频；规则/构建检查仍可检查相同事件与波形。
	if DisplayServer.get_name() != "headless": play()

func _exit_tree() -> void:
	stop()
	stream = null
	_clips.clear()

static func build_clip(kind: String) -> AudioStreamWAV:
	var notes: Array = NOTES.get(kind, NOTES.walk)
	var duration: float = 0.085 if kind in ["walk", "push"] else 0.11
	var frames: int = int(SAMPLE_RATE * duration)
	var pcm := PackedByteArray()
	pcm.resize(frames * notes.size() * 2)
	for note: int in range(notes.size()):
		for frame: int in range(frames):
			var progress: float = float(frame) / (frames - 1)
			var envelope: float = minf(1.0, progress * 12.0) * pow(1.0 - progress, 2.0)
			var sample: float = sin(TAU * float(notes[note]) * frame / SAMPLE_RATE) * envelope * 0.16
			pcm.encode_s16((note * frames + frame) * 2, int(sample * 32767))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = SAMPLE_RATE
	clip.stereo = false
	clip.data = pcm
	return clip
