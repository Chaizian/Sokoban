"""检查审核图与JSON一致，以及两处教学关系；不求解、不修改输入。"""
import json
from collections import deque
from pathlib import Path

ROOT = Path(__file__).parent
DIRECTIONS = {"U": (0, -1), "D": (0, 1), "L": (-1, 0), "R": (1, 0)}


def reachable(start, floors, blocked):
    seen, queue = {start}, deque([start])
    while queue:
        x, y = queue.popleft()
        for dx, dy in DIRECTIONS.values():
            cell = (x + dx, y + dy)
            if cell in floors and cell not in blocked and cell not in seen:
                seen.add(cell)
                queue.append(cell)
    return seen


def main():
    output = {"format_checks": {}, "intent_checks": {}}
    definitions = {}
    for level_id in ("c01_01", "c01_02", "c01_03"):
        data = json.loads((ROOT / (level_id + ".json")).read_text(encoding="utf-8"))
        definitions[level_id] = data
        terrain = data["maps"][0]["terrain"]
        drawing = [list(row.replace(".", "-")) for row in terrain]
        for group, symbol in (("goals", "."), ("boxes", "$"), ("actors", "@")):
            for obj in data[group]:
                x, y = obj["position"]
                assert drawing[y][x] == "-", (level_id, "overlap or wall", obj)
                drawing[y][x] = symbol
        actual = (ROOT / (level_id + ".txt")).read_text(encoding="utf-8").splitlines()
        assert actual == ["".join(row) for row in drawing], level_id
        output["format_checks"][level_id] = "json_grid_match"

    second = definitions["c01_02"]
    floors = {(x, y) for y, row in enumerate(second["maps"][0]["terrain"]) for x, c in enumerate(row) if c == "."}
    boxes = {tuple(box["position"]) for box in second["boxes"]}
    region = reachable(tuple(second["actors"][0]["position"]), floors, boxes)
    pushes = []
    for x, y in sorted(boxes):
        for name, (dx, dy) in DIRECTIONS.items():
            if (x-dx, y-dy) in region and (x+dx, y+dy) in floors - boxes:
                pushes.append({"box_at": [x, y], "direction": name})
    assert pushes == [{"box_at": [5, 3], "direction": "R"}], pushes
    output["intent_checks"]["c01_02"] = {"legal_first_pushes": pushes, "all_goal_x": [goal["position"][0] for goal in second["goals"]], "meaning": "only first push points away from all goals"}

    third = definitions["c01_03"]
    floors = {(x, y) for y, row in enumerate(third["maps"][0]["terrain"]) for x, c in enumerate(row) if c == "."}
    reachable_without_mouth = reachable((5, 3), floors, {(7, 3)})
    assert (8, 3) not in reachable_without_mouth and (9, 3) not in reachable_without_mouth
    assert all((x, 2) not in floors and (x, 4) not in floors for x in (7, 8, 9))
    output["intent_checks"]["c01_03"] = {"mouth": [7, 3], "far_goals_disconnected_if_mouth_occupied": True, "meaning": "a box parked at the near goal must advance before another can pass"}
    print(json.dumps(output, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
