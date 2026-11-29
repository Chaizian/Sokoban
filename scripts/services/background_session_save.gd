extends RefCounted
## 单个低优先级保存线程。线程只接触深拷贝的纯数据与自己的Store；不访问Node。
const Store = preload("res://scripts/services/campaign_store.gd")
const Session = preload("res://scripts/game/game_session.gd")
var _owner: RefCounted
var _worker: RefCounted
var _thread: Thread
var _queued: Dictionary = {}
var _last_result: Dictionary = {"ok":true,"error":""}

func _init(store: RefCounted) -> void:
	_owner = store
	_worker = Store.new(store._directory, store._catalog_path)
	_worker.entries.assign(store.entries.duplicate(true))
	store._background_guard = weakref(self)

func submit(index: int, session: RefCounted) -> Dictionary:
	# 活跃任务最多一个，待执行快照最多一个；新快照替换旧快照。
	var snapshot := Session.new()
	snapshot.definition = session.definition.duplicate(true)
	snapshot.state = session.state.duplicate(true)
	snapshot.commands.assign(session.commands.duplicate(true))
	snapshot.used_hint = session.used_hint
	_queued = {"index":index,"session":snapshot}
	if _thread == null:
		return _start_next()
	return {"ok":true,"error":""}

func _start_next() -> Dictionary:
	if _queued.is_empty(): return {"ok":true,"error":""}
	_thread = Thread.new()
	var error: Error = _thread.start(_worker.save_session.bind(_queued.index,_queued.session),Thread.PRIORITY_LOW)
	if error != OK:
		_thread = null
		_last_result = {"ok":false,"error":"无法启动后台保存："+error_string(error)}
		return _last_result
	_queued = {}
	return {"ok":true,"error":""}

func is_busy() -> bool:
	return _thread != null or not _queued.is_empty()

func poll() -> Dictionary:
	if _thread == null or _thread.is_alive(): return {"changed":false,"ok":true,"error":""}
	_join()
	if not _queued.is_empty(): _start_next()
	return {"changed":true,"ok":_last_result.ok,"error":_last_result.error}

func _join() -> void:
	_last_result = _thread.wait_to_finish()
	_thread = null
	# join是数据所有权交接点，读取工作线程数据前必须完成它。
	if _last_result.ok:
		_owner._resume = _worker._resume.duplicate(true)
		_owner._pending.erase("resume")
	elif _worker._pending.has("resume"):
		_owner._pending["resume"] = _worker._pending.resume.duplicate(true)

func finish() -> Dictionary:
	while is_busy():
		if _thread != null: _join()
		if not _queued.is_empty() and not _start_next().ok: return _last_result
	return _last_result.duplicate()

func acknowledge_sync_save() -> void:
	# 调用方已finish且把最新局面同步保存；不能让旧失败快照随后覆盖新槽。
	assert(_thread == null)
	_queued = {}
	_worker._pending.erase("resume")
	_last_result = {"ok":true,"error":""}

func _notification(what: int) -> void:
	# 正常生命周期由AppRoot._exit_tree调用finish，处理待保存的最新快照。
	# 析构时不能再调用本对象的脚本方法；只做线程安全兜底回收。
	if what == NOTIFICATION_PREDELETE and _thread != null:
		_thread.wait_to_finish()
		_thread = null
