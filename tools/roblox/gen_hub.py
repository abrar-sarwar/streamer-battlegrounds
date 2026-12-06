import json, math, os

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "src", "workspace", "Hub.model.json")
def c(h): return [int(h[i:i+2], 16) / 255 for i in (1, 3, 5)]

kids = []
def part(name, size, pos, color, mat=None, shape=None, rot=None, cls="Part", extra=None):
    p = {"Size": size, "Position": pos, "Anchored": True, "Color": c(color),
         "TopSurface": "Smooth", "BottomSurface": "Smooth"}
    if mat: p["Material"] = mat
    if shape: p["Shape"] = shape
    if rot: p["Orientation"] = rot
    if extra: p.update(extra)
    kids.append({"name": name, "className": cls, "properties": p})

A = 160.0                      # apothem: centre of plaza to the middle of each side
T = math.tan(math.radians(22.5))
SIDE = 2 * A * T               # length of one side of the octagon
FLOOR_TOP = 1.0

part("Ground", [900, 2, 900], [0, -1, 0], "#7FB05E", "Grass")

# octagon floor from four overlapping strips (no booleans in a model file)
for i in range(4):
    part(f"PlazaFloor_{i+1}", [2 * A, 2, 2 * A * T], [0, 0 + i * 0.01, 0], "#E3D8C0", "Limestone", rot=[0, i * 45, 0])

# inner paved ring around the fountain
part("FountainPaving", [1, 150, 150], [0, FLOOR_TOP + 0.1, 0], "#D6C9AC", "Sandstone", "Cylinder", [0, 0, 90])

# fountain placeholder until the Blender model is imported
part("FountainBasin", [8, 56, 56], [0, FLOOR_TOP + 4, 0], "#E9DFC8", "Sandstone", "Cylinder", [0, 0, 90])
part("FountainWater", [1, 51, 51], [0, FLOOR_TOP + 7.6, 0], "#6CC6DE", "Glass", "Cylinder", [0, 0, 90], extra={"Transparency": 0.3})
part("FountainColumn", [26, 8, 8], [0, FLOOR_TOP + 13, 0], "#E9DFC8", "Sandstone", "Cylinder", [0, 0, 90])
part("FountainBowl", [3, 26, 26], [0, FLOOR_TOP + 19, 0], "#E9DFC8", "Sandstone", "Cylinder", [0, 0, 90])
part("FountainOrb", [8, 8, 8], [0, FLOOR_TOP + 33, 0], "#E9DFC8", "Sandstone", "Ball")

# eight wings, one per side, each with an entrance gap in the middle
DEPTH, HEIGHT, DOOR_W, DOOR_H = 50.0, 70.0, 24.0, 30.0
block_len = (SIDE - DOOR_W) / 2
for k in range(8):
    th = math.radians(k * 45)
    n = (math.cos(th), math.sin(th))          # outward
    t = (-math.sin(th), math.cos(th))         # along the side
    yaw = -(k * 45 + 90)
    rad = A + DEPTH / 2
    for sgn, tag in ((-1, "L"), (1, "R")):
        off = sgn * (DOOR_W / 2 + block_len / 2)
        pos = [n[0] * rad + t[0] * off, FLOOR_TOP + HEIGHT / 2, n[1] * rad + t[1] * off]
        part(f"Wing_{k+1}_{tag}", [block_len, HEIGHT, DEPTH], pos, "#A9654E", "Brick", rot=[0, yaw, 0])
    lint_h = HEIGHT - DOOR_H
    pos = [n[0] * rad, FLOOR_TOP + DOOR_H + lint_h / 2, n[1] * rad]
    part(f"Entrance_{k+1}_Lintel", [DOOR_W + 4, lint_h, DEPTH], pos, "#F2EFE8", "Marble", rot=[0, yaw, 0])

# white colonnade and covered walk in front of every wing
COL_H, COL_D = 28.0, 3.6
for k in range(8):
    th = math.radians(k * 45)
    n = (math.cos(th), math.sin(th))
    t = (-math.sin(th), math.cos(th))
    yaw = -(k * 45 + 90)
    for j in range(-4, 5):
        if j == 0:
            continue
        off = j * 15.0
        r = A - 10
        part(f"Pillar_{k+1}_{j+5}", [COL_H, COL_D, COL_D], [n[0] * r + t[0] * off, FLOOR_TOP + COL_H / 2, n[1] * r + t[1] * off], "#F2EFE8", "Marble", "Cylinder", [0, 0, 90])
    r = A - 5
    part(f"ArcadeRoof_{k+1}", [SIDE, 3, 12], [n[0] * r, FLOOR_TOP + COL_H + 1.5, n[1] * r], "#F2EFE8", "Marble", rot=[0, yaw, 0])

# six spawn points spread in a ring so players do not stack
for i in range(6):
    a = math.radians(i * 60 + 30)
    kids.append({"name": f"Spawn_{i+1}", "className": "SpawnLocation", "properties": {
        "Size": [10, 1, 10], "Position": [math.cos(a) * 95, FLOOR_TOP + 0.6, math.sin(a) * 95],
        "Anchored": True, "Neutral": True, "Duration": 0, "Transparency": 1, "CanCollide": False}})

json.dump({"className": "Folder", "children": kids}, open(OUT, "w"), indent=1)
print("parts:", len(kids), "side length:", round(SIDE, 1))
