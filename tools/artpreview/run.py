#!/usr/bin/env python3
"""Art preview: runs the Luau art builders (src/server/Art) under a Roblox mock and renders
each model to a PNG so proportions can be checked without Studio.

  python3 tools/artpreview/run.py Facilities 1        # build + render one target
  python3 tools/artpreview/run.py all                  # every model in the manifest

Targets come from ArtManifest in the driver below: "<Module> <arg>" calls Module.Build(arg).
Output: tools/artpreview/out/<name>.png (git-ignored).
Needs: the `luau` CLI (LUAU env var or on PATH), matplotlib, numpy.
"""
import json, math, os, subprocess, sys
import numpy as np
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from mpl_toolkits.mplot3d.art3d import Poly3DCollection

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "out")
MODULE_DIRS = [os.path.join(ROOT, "src", "server", "Art"), os.path.join(ROOT, "src", "shared")]
LUAU = os.environ.get("LUAU", "luau")


def module_sources():
    chunks = []
    for d in MODULE_DIRS:
        for f in sorted(os.listdir(d)):
            if f.endswith(".lua") and not f.endswith(".client.lua") and not f.endswith(".server.lua"):
                name = f[:-4]
                src = open(os.path.join(d, f)).read()
                chunks.append(f"__modules[{json.dumps(name)}] = function()\n{src}\nend\n")
    return "\n".join(chunks)


def build(calls):
    """calls: list of (module, arg) -> list of exported model dicts"""
    driver = "\n".join(
        f'print(ExportModel(require(script.Parent.{m}).Build({json.dumps(a) if not isinstance(a, (int, float)) else a})))'
        for m, a in calls)
    script = open(os.path.join(HERE, "mock.luau")).read() + "\n" + module_sources() + "\n" + driver
    path = os.path.join(OUT, "_run.luau")
    os.makedirs(OUT, exist_ok=True)
    open(path, "w").write(script)
    res = subprocess.run([LUAU, path], capture_output=True, text=True)
    if res.returncode != 0 or "error" in res.stderr.lower():
        print(res.stdout[-3000:], res.stderr[-3000:])
        sys.exit(1)
    models = [json.loads(line) for line in res.stdout.splitlines() if line.startswith("{")]
    for m in models:
        # Pivot check: everything but products pivots at the base centre facing −Z
        px, py, pz = m["pivot"]
        lx, ly, lz = m["pivotLook"]
        if abs(lx) > 1e-3 or abs(ly) > 1e-3 or lz > -0.999:
            print(f"PIVOT WARNING {m['model']}: pivot is rotated (look {m['pivotLook']})")
        if m.get("checkOrigin", True) and (abs(px) > 1e-3 or abs(pz) > 1e-3 or (abs(py) > 1e-3 and not m["model"].islower())):
            print(f"PIVOT WARNING {m['model']}: pivot at {m['pivot']}, expected the base centre (0, 0, 0)")
    return models


# Geometry -------------------------------------------------------------------------------
def rot(p):
    r = p["rot"]
    return np.array([[r[0], r[1], r[2]], [r[3], r[4], r[5]], [r[6], r[7], r[8]]])


def box_faces(sx, sy, sz):
    x, y, z = sx / 2, sy / 2, sz / 2
    v = np.array([[-x, -y, -z], [x, -y, -z], [x, y, -z], [-x, y, -z], [-x, -y, z], [x, -y, z], [x, y, z], [-x, y, z]])
    f = [[0, 1, 2, 3], [4, 5, 6, 7], [0, 1, 5, 4], [2, 3, 7, 6], [1, 2, 6, 5], [0, 3, 7, 4]]
    return [v[i] for i in f]


def wedge_faces(sx, sy, sz):
    # Roblox wedge: tall at +Z, slopes down to the front (−Z)
    x, y, z = sx / 2, sy / 2, sz / 2
    v = np.array([[-x, -y, -z], [x, -y, -z], [x, -y, z], [-x, -y, z], [-x, y, z], [x, y, z]])
    f = [[0, 1, 2, 3], [3, 2, 5, 4], [0, 1, 5, 4], [0, 3, 4], [1, 2, 5]]
    return [v[i] for i in f]


def cyl_faces(sx, sy, sz, n=14):
    r = min(sy, sz) / 2
    x = sx / 2
    ring = [(r * math.cos(2 * math.pi * i / n), r * math.sin(2 * math.pi * i / n)) for i in range(n)]
    a = np.array([[-x, c, s] for c, s in ring])
    b = np.array([[x, c, s] for c, s in ring])
    faces = [a, b[::-1]]
    for i in range(n):
        j = (i + 1) % n
        faces.append(np.array([a[i], a[j], b[j], b[i]]))
    return faces


def ball_faces(sx, sy, sz, n=10):
    r = min(sx, sy, sz) / 2
    faces = []
    for i in range(n):
        t0, t1 = math.pi * i / n, math.pi * (i + 1) / n
        for j in range(2 * n):
            p0, p1 = 2 * math.pi * j / (2 * n), 2 * math.pi * (j + 1) / (2 * n)
            pts = [(t0, p0), (t0, p1), (t1, p1), (t1, p0)]
            faces.append(np.array([[r * math.sin(t) * math.cos(p), r * math.cos(t), r * math.sin(t) * math.sin(p)] for t, p in pts]))
    return faces


def part_polys(p):
    sx, sy, sz = p["size"]
    if p["class"] == "WedgePart":
        faces = wedge_faces(sx, sy, sz)
    elif p["shape"] == "Cylinder":
        faces = cyl_faces(sx, sy, sz)
    elif p["shape"] == "Ball":
        faces = ball_faces(sx, sy, sz)
    else:
        faces = box_faces(sx, sy, sz)
    R, t = rot(p), np.array(p["pos"])
    return [(f @ R.T) + t for f in faces]


LIGHT = np.array([-0.45, 0.8, -0.4]); LIGHT /= np.linalg.norm(LIGHT)


def shade(color, poly, material, transparency):
    n = np.cross(poly[1] - poly[0], poly[2] - poly[0])
    norm = np.linalg.norm(n)
    k = 0.75 if norm == 0 else 0.55 + 0.45 * abs(np.dot(n / norm, LIGHT))
    if material == "Neon":
        k = 1.15
    c = np.clip(np.array(color) * k, 0, 1)
    return (*c, max(0.08, 1 - transparency))


def render(model, path, views=((24, 55), (24, 125), (70, 90)), title=None, zoom=1.0):
    polys, colors = [], []
    for p in model["parts"]:
        if p["t"] >= 0.99:
            continue
        for f in part_polys(p):
            # Roblox Y-up → matplotlib Z-up (x, z, y); flip so −Z (the front) faces the viewer
            polys.append(f[:, [0, 2, 1]] * np.array([1, -1, 1]))
            colors.append(shade(p["color"], f, p["material"], p["t"]))
    if not polys:
        print("no parts", model["model"])
        return
    allpts = np.vstack(polys)
    lo, hi = allpts.min(0), allpts.max(0)
    centre, span = (lo + hi) / 2, (hi - lo).max() / 2 / zoom
    fig = plt.figure(figsize=(6 * len(views), 6), dpi=110)
    for i, (elev, azim) in enumerate(views):
        ax = fig.add_subplot(1, len(views), i + 1, projection="3d", proj_type="ortho")
        coll = Poly3DCollection(polys, facecolors=colors, edgecolors=(0, 0, 0, 0.12), linewidths=0.25)
        ax.add_collection3d(coll)
        ax.set_xlim(centre[0] - span, centre[0] + span)
        ax.set_ylim(centre[1] - span, centre[1] + span)
        ax.set_zlim(centre[2] - span, centre[2] + span)
        ax.set_box_aspect((1, 1, 1))
        ax.view_init(elev=elev, azim=azim)
        ax.set_axis_off()
        ax.set_facecolor((0.93, 0.95, 0.98))
    fig.patch.set_facecolor((0.93, 0.95, 0.98))
    size = hi - lo
    fig.suptitle(f"{title or model['model']}  ·  {len(model['parts'])} parts  ·  "
                 f"{size[0]:.1f} W × {size[2]:.1f} H × {size[1]:.1f} D studs", fontsize=13)
    plt.tight_layout()
    fig.savefig(path)
    plt.close(fig)


def sheet(models, path, view=(22, 55), cols=4):
    """All models side by side (one view each), each framed to its own size"""
    rows = math.ceil(len(models) / cols)
    fig = plt.figure(figsize=(4.2 * cols, 4.4 * rows), dpi=110)
    for i, model in enumerate(models):
        polys, colors = [], []
        for p in model["parts"]:
            if p["t"] >= 0.99:
                continue
            for f in part_polys(p):
                polys.append(f[:, [0, 2, 1]] * np.array([1, -1, 1]))
                colors.append(shade(p["color"], f, p["material"], p["t"]))
        ax = fig.add_subplot(rows, cols, i + 1, projection="3d", proj_type="ortho")
        ax.add_collection3d(Poly3DCollection(polys, facecolors=colors, edgecolors=(0, 0, 0, 0.12), linewidths=0.25))
        pts = np.vstack(polys)
        lo, hi = pts.min(0), pts.max(0)
        c, span = (lo + hi) / 2, (hi - lo).max() / 2
        ax.set_xlim(c[0] - span, c[0] + span); ax.set_ylim(c[1] - span, c[1] + span); ax.set_zlim(c[2] - span, c[2] + span)
        ax.set_box_aspect((1, 1, 1)); ax.view_init(elev=view[0], azim=view[1]); ax.set_axis_off()
        size = hi - lo
        ax.set_title(f"{model['model']}\n{size[0]:.1f}W {size[2]:.1f}H {size[1]:.1f}D · {len(model['parts'])}p", fontsize=10)
    fig.patch.set_facecolor((0.93, 0.95, 0.98))
    plt.tight_layout()
    fig.savefig(path)
    plt.close(fig)


def main():
    args = sys.argv[1:]
    if not args:
        print(__doc__)
        return
    if "--sheet" in args:
        i = args.index("--sheet")
        name = args[i + 1]
        args = args[:i] + args[i + 2:]
        models = build([(args[0], int(a) if a.lstrip("-").isdigit() else a) for a in args[1:]])
        out = os.path.join(OUT, name + ".png")
        sheet(models, out)
        print(out, ", ".join(f"{m['model']}({len(m['parts'])}, primary={m['primary']})" for m in models))
        return
    calls = [(args[0], int(a) if a.lstrip("-").isdigit() else a) for a in args[1:]] or [(args[0], None)]
    for m in build(calls):
        name = m["model"].replace(" ", "_")
        out = os.path.join(OUT, name + ".png")
        render(m, out)
        att = ", ".join(f"{a['name']}({a['pos'][0]:.0f},{a['pos'][1]:.1f},{a['pos'][2]:.0f})" for a in m["attachments"])
        print(f"{out}  parts={len(m['parts'])}  primary={m['primary']}  {att}")


if __name__ == "__main__":
    main()
