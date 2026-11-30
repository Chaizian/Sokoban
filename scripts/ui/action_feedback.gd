extends AudioStreamPlayer
## 临时合成音效可替换为资源；只响应已提交动作，预览/取消不发声。
const SAMPLE_RATE: int = 22050
const NOTES: Dictionary = {"glue": [349.23, 440.0], "walk": [220.0], "push": [130.81], "climb": [329.63, 440.0], "spring": [261.63, 523.25], "portal": [440.0, 880.0], "completed": [523.25, 659.25, 783.99], "failed": [196.0, 146.83], "undo": [329.63, 220.0]}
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

func play_result(result: Dictionary) -> void:
	play_kind(result_kind(result))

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
