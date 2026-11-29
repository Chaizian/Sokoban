# c05_04 精确体素及对象表

状态：由当前运行时JSON生成；坐标0起、x右、y下、h上，体素层与对象层分离。更新：2026-11-29。

尺寸13×11；min_h=-2，height=6。`S`石、`#`墙、`B`可破坏、`L`熔岩、`F`霜、`W`水、`I`冰、`.`空体素。空体素不等于可通行，须结合其下方支撑与对象。

## h=-2

```text
   0123456789012
00|SSSSSSSSSSSSS
01|SSSSSSSSSSSSS
02|SSSSSSSSSSSSS
03|SSSSSSSSSSSSS
04|SSSSSSSSSSSSS
05|SSSSSSSSSSSSS
06|SSSSSSSSSSSSS
07|SSSSSSSSSSSSS
08|SSSSSSSSSSSSS
09|SSSSSSSSSSSSS
10|SSSSSSSSSSSSS
```

## h=-1

```text
   0123456789012
00|SSSSSSSSSSSSS
01|SSSSSSSSSSSSS
02|SSSSSSSSSSSSS
03|SSSSSSSSSSSSS
04|SSSSS.WSSSSSS
05|SSSSSSSSSSSSS
06|SSSSSSSSSSSSS
07|SSSSSSSSSSSSS
08|SSSSSSSSSSSSS
09|SSSSSSSSSSSSS
10|SSSSSSSSSSSSS
```

## h=0

```text
   0123456789012
00|#############
01|#.....#.....#
02|#.....#.....#
03|#.##F.#...#.#
04|#...........#
05|#.##..#.....#
06|#.....#.....#
07|#.....#.....#
08|#.....#.....#
09|#.....#.....#
10|#############
```

## h=1

```text
   0123456789012
00|#############
01|#.....#.....#
02|#.....#.....#
03|#.##..#...#.#
04|#...........#
05|#.##..#.....#
06|#.....#.....#
07|#.....#.....#
08|#.....#.....#
09|#.....#.....#
10|#############
```

## h=2

```text
   0123456789012
00|.............
01|.............
02|.............
03|.............
04|.............
05|.............
06|.............
07|.............
08|.............
09|.............
10|.............
```

## h=3

```text
   0123456789012
00|.............
01|.............
02|.............
03|.............
04|.............
05|.............
06|.............
07|.............
08|.............
09|.............
10|.............
```

## actors

```json
[
  {
    "id": "actor_1",
    "map_id": "main",
    "position": [
      5,
      2,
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
    "id": "fire",
    "map_id": "main",
    "position": [
      4,
      2,
      0
    ],
    "tag": "neutral",
    "weight": 1,
    "handles": [],
    "material": "wood",
    "element": "fire"
  },
  {
    "id": "ice",
    "map_id": "main",
    "position": [
      5,
      3,
      0
    ],
    "tag": "neutral",
    "weight": 1,
    "handles": [],
    "material": "wood",
    "element": "ice"
  },
  {
    "id": "metal",
    "map_id": "main",
    "position": [
      7,
      3,
      0
    ],
    "tag": "neutral",
    "weight": 1,
    "handles": [],
    "material": "metal"
  },
  {
    "id": "timber",
    "map_id": "main",
    "position": [
      9,
      3,
      0
    ],
    "tag": "neutral",
    "weight": 1,
    "handles": [],
    "material": "wood"
  }
]
```

## goals

```json
[
  {
    "id": "fire_goal",
    "map_id": "main",
    "position": [
      2,
      8,
      0
    ],
    "accept_tag": "neutral"
  },
  {
    "id": "ice_goal",
    "map_id": "main",
    "position": [
      5,
      4,
      -1
    ],
    "accept_tag": "neutral"
  },
  {
    "id": "metal_goal",
    "map_id": "main",
    "position": [
      2,
      4,
      0
    ],
    "accept_tag": "neutral"
  },
  {
    "id": "timber_goal",
    "map_id": "main",
    "position": [
      3,
      4,
      0
    ],
    "accept_tag": "neutral"
  }
]
```

## features

```json
[
  {
    "id": "work_magnet",
    "kind": "magnet",
    "map_id": "main",
    "position": [
      10,
      3,
      0
    ],
    "direction": "L",
    "mode": "attract",
    "range": 5
  }
]
```
