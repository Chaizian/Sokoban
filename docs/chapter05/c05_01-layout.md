# c05_01 精确体素及对象表

状态：由当前运行时JSON生成；坐标0起、x右、y下、h上，体素层与对象层分离。更新：2026-11-29。

尺寸11×8；min_h=-2，height=6。`S`石、`#`墙、`B`可破坏、`L`熔岩、`F`霜、`W`水、`I`冰、`.`空体素。空体素不等于可通行，须结合其下方支撑与对象。

## h=-2

```text
   01234567890
00|...........
01|...........
02|...........
03|...........
04|...........
05|...........
06|..SSSS.....
07|...........
```

## h=-1

```text
   01234567890
00|SSSSSSSSSSS
01|SSSSSSSSSSS
02|SSSSSSSSSSS
03|SSSSSSSSSSS
04|SSSSSSSSSSS
05|SSSLSSSSSSS
06|SS....SSSSS
07|SSSSSSSSSSS
```

## h=0

```text
   01234567890
00|###########
01|#SSSSSS...#
02|#SSSSSS...#
03|#SSSSSS#..#
04|#SSSSSS.#.#
05|#.........#
06|#.........#
07|###########
```

## h=1

```text
   01234567890
00|###########
01|#.........#
02|#.........#
03|##.....#..#
04|#.#.....#.#
05|#.........#
06|#.........#
07|###########
```

## h=2

```text
   01234567890
00|###########
01|#.........#
02|#.........#
03|#.........#
04|#.........#
05|#.........#
06|#.........#
07|###########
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
```

## actors

```json
[
  {
    "abilities": [],
    "base_strength": 1.0,
    "id": "actor_1",
    "map_id": "main",
    "position": [
      5,
      6,
      -1
    ]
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
      2,
      2,
      1
    ],
    "tag": "neutral",
    "weight": 1,
    "handles": []
  },
  {
    "id": "box_2",
    "map_id": "main",
    "position": [
      6,
      2,
      1
    ],
    "tag": "neutral",
    "weight": 1,
    "handles": []
  },
  {
    "id": "water",
    "map_id": "main",
    "position": [
      4,
      6,
      -1
    ],
    "tag": "neutral",
    "weight": 1,
    "handles": [],
    "element": "water"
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
      5,
      1,
      1
    ],
    "accept_tag": "neutral"
  },
  {
    "id": "goal_2",
    "map_id": "main",
    "position": [
      8,
      3,
      0
    ],
    "accept_tag": "neutral"
  },
  {
    "id": "water_goal",
    "map_id": "main",
    "position": [
      4,
      6,
      -1
    ],
    "accept_tag": "neutral"
  }
]
```

## features

```json
[
  {
    "id": "spring",
    "kind": "spring",
    "map_id": "main",
    "position": [
      1,
      3,
      1
    ],
    "direction": "R",
    "range": 2,
    "capacity": 1
  },
  {
    "id": "ice_a",
    "kind": "ice",
    "map_id": "main",
    "position": [
      4,
      3,
      1
    ]
  },
  {
    "id": "ice_b",
    "kind": "ice",
    "map_id": "main",
    "position": [
      5,
      3,
      1
    ]
  },
  {
    "id": "portal_a",
    "kind": "portal",
    "map_id": "main",
    "position": [
      6,
      4,
      1
    ],
    "pair_id": "route"
  },
  {
    "id": "portal_b",
    "kind": "portal",
    "map_id": "main",
    "position": [
      8,
      2,
      0
    ],
    "pair_id": "route"
  }
]
```
