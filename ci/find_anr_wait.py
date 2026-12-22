import re, sys, xml.etree.ElementTree as ET
# بيرجّع إحداثيات زرار "Wait"/"انتظار" في ديالوج ANR، أو فاضي لو مفيش ديالوج.
path = sys.argv[1]
try:
    root = ET.parse(path).getroot()
except Exception:
    sys.exit(0)
texts = []
for n in root.iter('node'):
    t = (n.get('text') or '').strip()
    if t:
        texts.append(t)
    if t in ('Wait', 'انتظار', 'انتظر'):
        b = re.findall(r'\d+', n.get('bounds') or '')
        if len(b) == 4:
            x = (int(b[0]) + int(b[2])) // 2
            y = (int(b[1]) + int(b[3])) // 2
            print(x, y)
            sys.exit(0)
if any('responding' in t or 'يستجيب' in t for t in texts):
    print('', end='')
sys.exit(0)
