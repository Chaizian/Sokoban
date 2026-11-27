"""审核布局的几何校验与基础关推箱搜索。只读输入，JSON输出，不改运行时数据。"""
import json
import sys
import time
from collections import deque
from pathlib import Path

DIRECTIONS = ((0, -1, "U"), (0, 1, "D"), (-1, 0, "L"), (1, 0, "R"))

def solve(m, seconds=3):
    w, h = m["width"], m["height"]
    walls = set(map(tuple, m.get("walls", [])))
    walls |= {(x, y) for x in range(w) for y in range(h) if x in (0, w-1) or y in (0, h-1)}
    goals = frozenset(tuple(o["at"]) for o in m["goals"])
    boxes = frozenset(tuple(o["at"]) for o in m["boxes"])
    player = tuple(m["actors"][0]["at"])
    queue = deque([(player, boxes, "", 0)])
    seen = set()
    started = time.monotonic()
    while queue:
        p, bs, path, pushes = queue.popleft()
        if bs == goals:
            return {"status": "solvable", "pushes": pushes, "moves": len(path), "witness": path, "states": len(seen)}
        if time.monotonic()-started > seconds or len(seen) >= 60000:
            return {"status": "unknown", "states": len(seen)}
        reachable = {p: ""}
        walk = deque([p])
        while walk:
            x, y = walk.popleft()
            for dx, dy, name in DIRECTIONS:
                q = (x+dx, y+dy)
                if q not in walls and q not in bs and q not in reachable:
                    reachable[q] = reachable[(x,y)] + name.lower()
                    walk.append(q)
        key = (tuple(sorted(bs)), min(reachable))
        if key in seen:
            continue
        seen.add(key)
        for bx, by in sorted(bs):
            for dx, dy, name in DIRECTIONS:
                behind, to = (bx-dx, by-dy), (bx+dx, by+dy)
                if behind not in reachable or to in walls or to in bs:
                    continue
                new_boxes = (bs - {(bx,by)}) | {to}
                queue.append(((bx,by), frozenset(new_boxes), path + reachable[behind] + name, pushes+1))
    return {"status": "unsolvable", "states": len(seen)}

def main():
    source = Path(__file__).with_name("layouts.json")
    data = json.loads(source.read_text(encoding="utf-8"))
    errors, sections, reports = [], [], {}
    for level in data["levels"]:
        sections.append("## %s %s\n" % (level["id"], level["title"]))
        for m in level["maps"]:
            w,h = m["width"],m["height"]
            grid = [["#" if x in (0,w-1) or y in (0,h-1) else "-" for x in range(w)] for y in range(h)]
            for x,y in m.get("walls", []):
                grid[y][x] = "#"
            for x,y in m.get("breakable", []):
                if grid[y][x] != "-": errors.append(level["id"]+": breakable overlap")
                grid[y][x] = ":"
            locations, ids = {}, set()
            table=[]
            for group, symbol in [("goals","."),("plates","="),("levers","!"),("gates","|"),("items","i"),("containers","O"),("boxes","$"),("actors","@")]:
                for index,obj in enumerate(m.get(group, [])):
                    x,y=obj["at"]
                    if not (0<x<w-1 and 0<y<h-1) or grid[y][x] in ("#",":"):
                        errors.append(f'{level["id"]}/{m["id"]}: invalid {obj["id"]} {x,y}')
                    if obj["id"] in ids: errors.append(level["id"]+": duplicate id")
                    ids.add(obj["id"])
                    if (x,y) in locations:
                        errors.append(level["id"]+": overlapping initial objects")
                    locations[(x,y)] = obj["id"]
                    grid[y][x] = "&" if group=="actors" and index else symbol
                    table.append("|%s|%s|(%d,%d)|%s|"%(obj["id"],group,x,y,json.dumps({k:v for k,v in obj.items() if k not in ("id","at")},ensure_ascii=False)))
                    if "variant_at" in obj:
                        ax,ay=obj["variant_at"]
                        if not(0<ax<w-1 and 0<ay<h-1) or grid[ay][ax] in ("#",":"): errors.append(level["id"]+": invalid alternate goal")
            if len(m["goals"]) != len(m["boxes"]): errors.append(level["id"]+": box goal mismatch")
            ruler="    "+"".join(str(x%10) for x in range(w))
            drawing=ruler+"\n"+"\n".join("%02d |%s"%(y,"".join(row)) for y,row in enumerate(grid))
            sections.append("### %s：%d×%d，1格=1逻辑格\n\n\x60\x60\x60text\n%s\n\x60\x60\x60\n\n|对象|类型|坐标|属性/关联|\n|---|---|---|---|\n%s\n"%(m["id"],w,h,drawing,"\n".join(table)))
        if level["id"] == "L01":
            reports[level["id"]]=solve(level["maps"][0])
        elif level["id"] == "L02":
            reports[level["id"]]=planned_replay(level["maps"][0])
        else:
            reports[level["id"]]={"status":"geometry_checked_only","reason":"特殊机制未建模，不能以忽略机制的求解冒充验证"}
    print(json.dumps({"errors":errors,"reports":reports,"markdown":"# 逐关精确布局图\n\n坐标(x,y)左上原点，x右y下；图与对象表由layouts.json生成。#墙，-地板，.目标，$箱子，@第一角色，&第二角色，:破坏墙，=板，!杆，|门，i道具，O容器。目标备用位置只在对象表，非当前激活对象。图只表示初态，属性以对象表为准。\n\n"+"\n".join(sections)},ensure_ascii=False))
    return 1 if errors else 0

def planned_replay(m):
    w,h=m["width"],m["height"]
    walls=set(map(tuple,m["walls"]))|{(x,y) for x in range(w) for y in range(h) if x in (0,w-1) or y in (0,h-1)}
    boxes={o["id"]:tuple(o["at"]) for o in m["boxes"]}
    p=tuple(m["actors"][0]["at"]); path=""; pushes=0
    for box_id, commands in [("B1","RRRR"),("B2","DDRRRRUUR"),("B3","UURRRRRUR")]:
        for command in commands:
            dx,dy,_=next(v for v in DIRECTIONS if v[2]==command)
            bx,by=boxes[box_id]; behind=(bx-dx,by-dy); to=(bx+dx,by+dy)
            routes={p:""}; queue=deque([p])
            while queue:
                x,y=queue.popleft()
                for ax,ay,name in DIRECTIONS:
                    q=(x+ax,y+ay)
                    if q not in walls and q not in boxes.values() and q not in routes:
                        routes[q]=routes[(x,y)]+name.lower();queue.append(q)
            if behind not in routes or to in walls or to in boxes.values():
                return {"status":"invalid_witness","box":box_id,"command":command}
            path+=routes[behind]+command;p=boxes[box_id];boxes[box_id]=to;pushes+=1
    solved=set(boxes.values())=={tuple(g["at"]) for g in m["goals"]}
    return {"status":"solvable_by_replay" if solved else "invalid_witness","witness":path,"moves":len(path),"pushes":pushes,"optimality":"not_proven"}

if __name__ == "__main__":
    sys.exit(main())
