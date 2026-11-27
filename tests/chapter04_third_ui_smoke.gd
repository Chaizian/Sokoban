extends "res://tests/chapter04_first_ui_smoke.gd"
func _initialize() -> void:
	preview_id = "chapter04_third_preview"
	report_path = "res://docs/chapter04/c04_03-witness.json"
	capture_prefix = "ch04-third"
	require_conflict_feedback = true
	super._initialize()
