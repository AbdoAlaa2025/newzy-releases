#!/usr/bin/env python3
"""يلاقي زرار التثبيت في XML بتاع uiautomator ويطبع مركزه 'x y'.

بيقدّم عناصر android.widget.Button على أي عنصر نصي تاني — لأن شاشة
«Do you want to update this app?» فيها نص كتير، والدوسة لازم تروح على الزرار.
"""
import re
import sys
import xml.etree.ElementTree as ET

WANT = ('تثبيت', 'تحديث', 'install', 'update', 'open', 'فتح')
SKIP = ('cancel', 'إلغاء', 'الغاء')


def center(node):
    bounds = node.get('bounds') or ''
    nums = re.findall(r'-?\d+', bounds)
    if len(nums) != 4:
        return None
    x1, y1, x2, y2 = map(int, nums)
    return ((x1 + x2) // 2, (y1 + y2) // 2)


def matches(node):
    text = ((node.get('text') or '') + ' ' + (node.get('content-desc') or '')).strip().lower()
    if not text:
        return False
    if any(bad in text for bad in SKIP):
        return False
    return any(want in text for want in WANT)


def main(path):
    try:
        root = ET.parse(path).getroot()
    except Exception as exc:
        sys.stderr.write('xml fail %s\n' % exc)
        return 1
    buttons = []
    others = []
    for node in root.iter('node'):
        if not matches(node):
            continue
        pos = center(node)
        if pos is None:
            continue
        cls = (node.get('class') or '').lower()
        if 'button' in cls:
            buttons.append((pos, node))
        else:
            others.append((pos, node))
    for pos, node in buttons + others:
        sys.stderr.write('btn=%r class=%s bounds=%s\n' % (
            (node.get('text') or node.get('content-desc') or '').strip(),
            node.get('class'), node.get('bounds')))
        print('%d %d' % pos)
        return 0
    sys.stderr.write('no install button found\n')
    return 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1]))
