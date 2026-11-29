# c05_02 精确体素及对象表

状态：由当前运行时JSON生成；坐标0起、x右、y下、h上，体素层与对象层分离。更新：2026-11-29。

尺寸11×11；min_h=-1，height=6。`S`石、`#`墙、`B`可破坏、`L`熔岩、`F`霜、`W`水、`I`冰、`.`空体素。空体素不等于可通行，须结合其下方支撑与对象。

## h=-1

```text
   01234567890
00|SSSSSSSSSSS
01|SSSSSSSSSSS
02|SSSSSSSSSSS
03|SSSSSSSSSSS
04|SSSSSSSSSSS
05|SSSSSSSSSSS
06|SSSSSSSSSSS
07|SSSSSSSSSSS
08|SSSSSSSSSSS
09|SSSSSSSSSSS
10|SSSSSSSSSSS
```

## h=0

```text
   01234567890
00|###########
01|#SSS.#....#
02|#SSS.#....#
03|#....B....#
04|#....BF...#
05|#....#....#
06|#....#....#
07|#....#....#
08|#.........#
09|#.........#
10|###########
```

## h=1

```text
   01234567890
00|###########
01|#....#....#
02|#....#....#
03|#.........#
04|#.........#
05|#....#....#
06|#....#....#
07|#....#....#
08|#.........#
09|#.........#
10|###########
```

## h=2

```text
   01234567890
00|###########
01|#....#....#
02|#....#....#
03|#.........#
04|#.........#
05|#....#....#
06|#....#....#
07|#....#....#
08|#.........#
09|#.........#
10|###########
```

## h=3

```text
   01234567890
00|...........
01|...........
02|...........
03|...........
04|...........
05|...........
06|...........
07|...........
08|...........
09|#.........#
10|###########
```

## h=4

```text
   01234567890
00|...........
01|...........
02|...........
03|...........
04|...........
05|...........
06|...........
07|...........
08|...........
09|#.........#
10|###########
```

## actors

```json
[
  {
    "id": "actor_1",
    "map_id": "main",
    "position": [
      3,
      5,
      0
    ],
    "base_strength": 1,
    "abilities": []
  }
]
```

## boxes

```json
[
  {
    "id": "box_1",
    "map_id": "main",
    "position": [
      4,
      4,
      0
    ],
    "tag": "neutral",
    "weight": 1,
    "handles": []
  },
  {
    "id": "box_2",
    "map_id": "main",
    "position": [
      3,
      2,
      1
    ],
    "tag": "neutral",
    "weight": 1,
    "handles": []
  },
  {
    "id": "fire",
    "map_id": "main",
    "position": [
      7,
      6,
      0
    ],
    "tag": "neutral",
    "weight": 1,
    "handles": [],
    "element": "fire"
  },
  {
    "id": "shield",
    "map_id": "main",
    "position": [
      8,
      7,
      0
    ],
    "tag": "neutral",
    "weight": 1,
    "handles": []
  }
]
```

## goals

```json
[
  {
    "id": "goal_1",
    "map_id": "main",
    "position": [
      8,
      4,
      0
    ],
    "accept_tag": "neutral"
  },
  {
    "id": "goal_2",
    "map_id": "main",
    "position": [
      7,
      8,
      0
    ],
    "accept_tag": "neutral"
  },
  {
    "id": "fire_goal",
    "map_id": "main",
    "position": [
      6,
      8,
      0
    ],
    "accept_tag": "neutral"
  },
  {
    "id": "shield_goal",
    "map_id": "main",
    "position": [
      9,
      7,
      0
    ],
    "accept_tag": "neutral"
  }
]
```

## rocks

```json
[
  {
    "id": "rock_1",
    "map_id": "main",
    "position": [
      5,
      3,
      1
    ]
  }
]
```

## hazards

```json
[
  {
    "id": "jet",
    "map_id": "main",
    "position": [
      10,
      7,
      0
    ],
    "direction": "L",
    "range": 5
  }
]
```

## stations

```json
[
  {
    "id": "detonator",
    "map_id": "main",
    "position": [
      4,
      4,
      0
    ],
    "action": "wall_bomb",
    "target_position": [
      5,
      4,
      0
    ]
  }
]
```
