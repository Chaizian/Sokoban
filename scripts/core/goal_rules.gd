class_name GoalRules
extends RefCounted
## 标签只读静态定义；运行态仅提供箱子位置，不复制标签。
const Space = preload("res://scripts/core/cell_space.gd")
const TAGS: Array[String] = ["neutral", "circle", "triangle", "square"]

static func box_matches_goal(box: Dictionary, goal: Dictionary) -> bool:
	return box.get("tag") is String and box.get("tag") in TAGS and box.get("tag") == goal.get("accept_tag")

static func matched_count(definition: Dictionary, state: Dictionary) -> int:
	var count: int = 0
	for goal: Dictionary in definition.goals:
		for box: Dictionary in definition.boxes:
			if box.map_id == goal.map_id and state.boxes.get(box.id) == Space.from_array(goal.position) and box_matches_goal(box, goal):
				count += 1
				break
	return count

static func all_matched(definition: Dictionary, state: Dictionary) -> bool:
	return not definition.goals.is_empty() and matched_count(definition, state) == definition.goals.size()
