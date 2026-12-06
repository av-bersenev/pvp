#!/usr/bin/env python3
"""Находит центры цветных кружков на слоях клеток и обновляет маркеры в scenes/game_board.tscn.
Запуск: python3 tools/place_cells.py [--check]   (нужны pillow, numpy, scipy)
Маркеры получают абсолютные координаты (Patch_* стоят в (0,0))."""
import re, sys, json
import numpy as np
from PIL import Image
from scipy import ndimage

W = 1080.0
MOUNT = "assets/PvP_Mountain_Cells_Upright.png"
DUNG = "assets/PvP_Dungeon_Cells_4074x2576.png"
SCENE = "scenes/game_board.tscn"

def circles(path):
    a = np.array(Image.open(path).convert("RGBA")).astype(int)
    r, g, b, al = a[..., 0], a[..., 1], a[..., 2], a[..., 3]
    # заливка кружка: яркая и насыщенная, непрозрачная (контур и цифры тёмные)
    mx, mn = a[..., :3].max(-1), a[..., :3].min(-1)
    fill = (al > 200) & (mx > 120) & (mx - mn > 50)
    fill = ndimage.binary_opening(fill, iterations=2)
    lab, n = ndimage.label(fill)
    boxes = []
    for sl in ndimage.find_objects(lab):
        boxes.append([sl[1].start, sl[0].start, sl[1].stop, sl[0].stop])
    # кружок, рассечённый цифрой, распадается на куски: склеиваем пересекающиеся рамки
    merged = True
    while merged:
        merged = False
        for i in range(len(boxes)):
            for j in range(i + 1, len(boxes)):
                A, B = boxes[i], boxes[j]
                iw = min(A[2], B[2]) - max(A[0], B[0]); ih = min(A[3], B[3]) - max(A[1], B[1])
                small = min((A[2]-A[0])*(A[3]-A[1]), (B[2]-B[0])*(B[3]-B[1]))
                if iw > 0 and ih > 0 and iw * ih > 0.3 * small:
                    boxes[i] = [min(A[0], B[0]), min(A[1], B[1]), max(A[2], B[2]), max(A[3], B[3])]
                    del boxes[j]; merged = True; break
            if merged: break
    out = []
    for x0, y0, x1, y1 in boxes:
        w, h = x1 - x0, y1 - y0
        if w * h < 600 or h > 1.6 * w or w > 1.6 * h:
            continue
        out.append(((x0 + x1) / 2, (y0 + y1) / 2, w, h))
    return out, a.shape[1], a.shape[0]

def snap(seed, comps, used):
    best = min((c for c in comps if id(c) not in used), key=lambda c: (c[0]-seed[0])**2 + (c[1]-seed[1])**2)
    d = ((best[0]-seed[0])**2 + (best[1]-seed[1])**2) ** .5
    return best, d

def mountain():
    comps, w, h = circles(MOUNT)
    s = W / w
    # примерные центры кружков по рисунку (пиксели слоя) — только чтобы выбрать нужный кружок
    L = [(680,1085),(565,993),(473,993),(385,993),(292,990),(177,993),(94,993),(89,922),(117,852),(204,845),(283,845),(361,847),(447,848),(546,849),(642,773),(573,714),(505,711),(396,714),(312,714),(238,649),(195,566),(123,495),(104,410),(150,318),(228,316),(302,321),(355,404),(340,467),(352,570),(428,567),(501,580),(578,593)]
    R = [(680,1085),(769,997),(861,970),(952,990),(1017,993),(1180,993),(1248,975),(1298,937),(1233,853),(1130,847),(1042,846),(952,848),(855,847),(770,846),(720,773),(768,713),(887,707),(970,705),(1059,706),(1226,42),(1226,100),(1226,167),(1228,248),(1296,356),(1229,353),(1159,355),(1111,471),(1067,537),(978,572),(918,570),(854,576),(795,594)]
    S = [(679,660),(682,562)]
    res = {}
    used = set()
    for name, seeds in (("L", L), ("R", R), ("S", S)):
        pts = []
        for k, sd in enumerate(seeds):
            if name != "S" and k == 0:  # старт: текст «СТАРТ» перекрывает кружок, берём центр кружка вручную
                pts.append((680.0, 1085.0)); continue
            c, d = snap(sd, comps, used if name == "S" else set())
            if d > 25: print("!! mountain", name, k, "далеко от рисунка:", d)
            pts.append((c[0], c[1])); 
            if name == "S": used.add(id(c))
        res[name] = [(x * s, y * s) for x, y in pts]
    print("mountain circles found:", len(comps), "(ожидалось 64 + старт)")
    return res, h * s

def dungeon(y0):
    comps, w, h = circles(DUNG)
    s = W / w
    k = 1.69  # порог задан в координатах просмотра 2408 px
    P = [(c[0], c[1]) for c in comps]
    d = lambda x, y: (x / k, y / k)
    def sel(f): return [p for p in P if f(p[0] / k, p[1] / k)]
    c34 = sel(lambda x, y: y < 300)
    row1 = sorted(sel(lambda x, y: 300 <= y < 450))
    right = sorted(sel(lambda x, y: x > 2100 and 450 <= y < 800), key=lambda p: p[1])
    row3 = sorted(sel(lambda x, y: 760 <= y < 870 and x < 2300), reverse=True)
    left = sorted(sel(lambda x, y: x < 250 and 870 <= y < 1240), key=lambda p: p[1])
    row4 = sorted(sel(lambda x, y: y >= 1200 and x >= 250))
    seq = c34 + row1 + right + row3 + left + row4
    print("dungeon circles found:", len(comps), "в последовательности:", len(seq), "(ожидалось 56)",
          [len(c34), len(row1), len(right), len(row3), len(left), len(row4)])
    assert len(seq) == 56 and len(comps) == 56, "число кружков не совпало"
    pts = {34 + i: (x * s, y0 + y * s) for i, (x, y) in enumerate(seq)}
    # 90 (финиш) — правее 89 на том же Y, шаг как между 88 и 89
    x89, y89 = pts[89]; x88 = pts[88][0]
    pts[90] = (x89 + (x89 - x88), y89)
    return pts

def main():
    m, mh = mountain()
    dpts = dungeon(mh)
    cells = {"P1": m["L"], "P2": m["R"]}
    shared = {32: m["S"][0], 33: m["S"][1], **dpts}
    json.dump({"mountain_h": mh, "P1": m["L"], "P2": m["R"], "shared": shared}, open("/dev/stdout" if "--json" in sys.argv else "/dev/null", "w"))
    if "--check" in sys.argv: return
    t = open(SCENE, encoding="utf-8").read()
    def setpos(t, parent, name, xy):
        pat = re.compile(r'(\[node name="%s" type="Marker2D" parent="%s"[^\n]*\]\nposition = Vector2\()[^)]*(\))' % (name, re.escape(parent)))
        t, n = pat.subn(lambda mo: mo.group(1) + "%.1f, %.1f" % xy + mo.group(2), t)
        assert n == 1, (parent, name, n)
        return t
    for patch, pts in (("P1", cells["P1"]), ("P2", cells["P2"])):
        for i, xy in enumerate(pts): t = setpos(t, "Cells/Patch_" + patch, "Cell_%d" % i, xy)
    for i, xy in shared.items(): t = setpos(t, "Cells/Patch_Shared", "Cell_%d" % i, xy)
    for patch in ("P1", "P2", "Shared"):
        t = re.sub(r'(\[node name="Patch_%s" type="Node2D"[^\n]*\]\nposition = Vector2\()[^)]*(\))' % patch, r'\g<1>0, 0\2', t)
    open(SCENE, "w", encoding="utf-8").write(t)
    print("сцена обновлена; высота горы %.1f, общая высота %.1f" % (mh, mh + 2576 * W / 4074))

main()
