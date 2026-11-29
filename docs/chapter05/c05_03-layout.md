# c05_03 精确体素及对象表

状态：由当前运行时JSON生成；坐标0起、x右、y下、h上，体素层与对象层分离。更新：2026-11-29。

尺寸13×10；min_h=-1，height=6。`S`石、`#`墙、`B`可破坏、`L`熔岩、`F`霜、`W`水、`I`冰、`.`空体素。空体素不等于可通行，须结合其下方支撑与对象。

## h=-1

```text
   0123456789012
00|#############
01|#SSSSSSSSSSS#
02|#SSS..SSSSSS#
03|#SSS..SSSSSS#
04|#SSS..SSSSSS#
05|#SSSSSSSSSSS#
06|#SSSSSSSSSSS#
07|#SSSSSSSSSSS#
08|#SSSSSSSSSSS#
09|#############
```

## h=0

```text
   0123456789012
00|#############
01|#SSSS.......#
02|#SSS..SSS...#
03|#SSS..SSS...#
04|#SSS..SSS...#
05|#SSSS..S...##
06|#..SS.......#
07|#..SS.......#
08|#...S.......#
09|#############
```

## h=1

```text
   0123456789012
00|#############
01|#...S.......#
02|#...........#
03|#.#.........#
04|#.#.....#...#
05|#...S.......#
06|#...S.......#
07|#...S.......#
08|#...S.......#
09|#############
```

## h=2

```text
   0123456789012
00|#############
01|#...........#
02|#...........#
03|#...........#
04|#...........#
05|#...........#
06|#...........#
07|#...........#
08|#...........#
09|#############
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
```

## h=4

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
      1,
      5,
      1
    ]
  }
]
```

## boxes

```json
[
  {
    "id": "metal",
    "map_id": "main",
    "position": [
      3,
      2,
      1
    ],
    "tag": "neutral",
    "weight": 1,
    "handles": [],
    "material": "metal"
  },
  {
    "id": "wood",
    "map_id": "main",
    "position": [
      3,
      5,
      1
    ],
    "tag": "neutral",
    "weight": 1,
    "handles": [],
    "material": "wood"
  },
  {
    "id": "tool",
    "map_id": "main",
    "position": [
      10,
      6,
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
    "id": "wood_home",
    "map_id": "main",
    "position": [
      10,
      1,
      0
    ],
    "accept_tag": "neutral"
  },
  {
    "id": "metal_home",
    "map_id": "main",
    "position": [
      9,
      6,
      0
    ],
    "accept_tag": "neutral"
  },
  {
    "id": "tool_home",
    "map_id": "main",
    "position": [
      10,
      7,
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
    "id": "bond",
    "kind": "glue",
    "map_id": "main",
    "position": [
      2,
      3,
      1
    ],
    "direction": "R",
    "mode": "bond"
  },
  {
    "id": "launch",
    "kind": "spring",
    "map_id": "main",
    "position": [
      2,
      4,
      1
    ],
    "direction": "R",
    "range": 4,
    "capacity": 2
  },
  {
    "id": "split",
    "kind": "glue",
    "map_id": "main",
    "position": [
      8,
      4,
      1
    ],
    "direction": "L",
    "mode": "split"
  },
  {
    "id": "magnet",
    "kind": "magnet",
    "map_id": "main",
    "position": [
      11,
      5,
      0
    ],
    "direction": "L",
    "mode": "attract",
    "range": 5
  },
  {
    "id": "entry",
    "kind": "portal",
    "map_id": "main",
    "position": [
      7,
      5,
      1
    ],
    "pair_id": "home"
  },
  {
    "id": "exit",
    "kind": "portal",
    "map_id": "main",
    "position": [
      10,
      2,
      0
    ],
    "pair_id": "home"
  }
]
```
