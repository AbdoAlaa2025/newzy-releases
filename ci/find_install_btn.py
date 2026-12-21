#!/usr/bin/env python3
"""يلاقي زرار التثبيت في XML بتاع uiautomator ويطبع مركزه 'x y'."""
import re, sys, xml.etree.ElementTree as ET

WANT = ('تثبيت', 'تحديث', 'install', 'update', 'انتظار', 'wait')

def main(path):
    try:
        root = ET.parse(path).getroot()
    except Exception as e:
        sys.stderr.write('xml fail %s\n' % e)
        return 1
    for node in root.iter('node'):
        txt = (node.get('text') or '') + ' ' + (node.get('content-desc') or '')
        low = txt.strip().lower()
        if not low:
            continue
        if any(w in low for w in WANT):
            b = node.get('bounds') or ''
            m = re.findall(r'-?\d+', b)
            if len(m) == 4:
                x1, y1, x2, y2 = map(int, m)
                print('%d %d' % ((x1+x2)//2, (y1+y2)//2))
                sys.stderr.write('btn=%r bounds=%s\n' % (txt.strip(), b))
                return 0
    sys.stderr.write('no install button found\n')
    return 1

sys.exit(main(sys.argv[1]))
