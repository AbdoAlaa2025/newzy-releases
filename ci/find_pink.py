#!/usr/bin/env python3
"""يلاقي أكبر مستطيل وردي (الزرار الأساسي) في لقطة ويطبع مركزه 'x y'."""
import sys
from PIL import Image

PINK = (255, 122, 156)
TOL = 26

def main(path):
    im = Image.open(path).convert('RGB')
    w, h = im.size
    px = im.load()
    best = None
    seen = set()
    for y in range(0, h, 4):
        for x in range(0, w, 4):
            if (x, y) in seen:
                continue
            r, g, b = px[x, y]
            if abs(r-PINK[0]) > TOL or abs(g-PINK[1]) > TOL or abs(b-PINK[2]) > TOL:
                continue
            # نمو بسيط (flood fill على شبكة 4 بكسل)
            stack = [(x, y)]
            x0 = x1 = x
            y0 = y1 = y
            n = 0
            while stack:
                cx, cy = stack.pop()
                if (cx, cy) in seen or cx < 0 or cy < 0 or cx >= w or cy >= h:
                    continue
                rr, gg, bb = px[cx, cy]
                if abs(rr-PINK[0]) > TOL or abs(gg-PINK[1]) > TOL or abs(bb-PINK[2]) > TOL:
                    continue
                seen.add((cx, cy))
                n += 1
                x0, x1, y0, y1 = min(x0, cx), max(x1, cx), min(y0, cy), max(y1, cy)
                stack += [(cx+4, cy), (cx-4, cy), (cx, cy+4), (cx, cy-4)]
            if n > 400 and (best is None or n > best[0]):
                best = (n, x0, x1, y0, y1)
    if not best:
        print("0 0")
        return 1
    n, x0, x1, y0, y1 = best
    print("%d %d" % ((x0+x1)//2, (y0+y1)//2))
    sys.stderr.write("pink region n=%d box=(%d,%d)-(%d,%d)\n" % (n, x0, y0, x1, y1))
    return 0

sys.exit(main(sys.argv[1]))
