#!/usr/bin/env python3
"""بصمة أصول الإصدار: هل الملفات (assets) اتغيّرت ولا لأ.

تعديل الوصف مش تعديل على الـAPK. الحارس بيستخدم السكربت ده عشان يتخطى
فحص التتابع وفحص الإثبات لما البصمة زي ما هي.

    GITHUB_TOKEN=... python3 tools/asset_manifest.py --tag v0.9.129-vc173 --check
    GITHUB_TOKEN=... python3 tools/asset_manifest.py --tag v0.9.129-vc173 --write
"""
import argparse
import base64
import hashlib
import json
import os
import sys
import urllib.error
import urllib.request


def api(url, tok, data=None, method=None):
    body = json.dumps(data).encode() if data is not None else None
    req = urllib.request.Request(url, data=body, method=method, headers={
        'Authorization': 'Bearer ' + tok,
        'Accept': 'application/vnd.github+json',
        'Content-Type': 'application/json',
    })
    try:
        with urllib.request.urlopen(req) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        if e.code == 404:
            return None
        raise


def release_digest(rel):
    items = sorted('%s:%s' % (a.get('name', ''), a.get('digest') or '') for a in rel.get('assets', []))
    return hashlib.sha256('\n'.join(items).encode()).hexdigest(), items


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--tag', required=True)
    ap.add_argument('--check', action='store_true')
    ap.add_argument('--write', action='store_true')
    a = ap.parse_args()

    tok = os.environ.get('GITHUB_TOKEN') or os.environ.get('GH_TOKEN')
    if not tok:
        print('مفيش توكن', file=sys.stderr)
        return 1
    repo = os.environ.get('GITHUB_REPOSITORY') or 'AbdoAlaa2025/newzy-releases'

    rel = api('https://api.github.com/repos/%s/releases/tags/%s' % (repo, a.tag), tok)
    if rel is None:
        print('assets_unchanged=false')
        print('مفيش إصدار بالتاج ده', file=sys.stderr)
        return 1

    cur, items = release_digest(rel)
    path = 'proof/assets-%s.json' % a.tag
    stored = api('https://api.github.com/repos/%s/contents/%s' % (repo, path), tok)
    prev = None
    if stored:
        try:
            prev = json.loads(base64.b64decode(stored['content']).decode()).get('digest')
        except Exception:
            prev = None

    if a.check:
        same = prev is not None and prev == cur
        print('assets_digest=%s stored=%s unchanged=%s' % (cur[:16], (prev or 'none')[:16], str(same).lower()))
        print('assets_unchanged=%s' % str(same).lower())
        return 0

    if a.write:
        if prev == cur:
            print('manifest already current')
            return 0
        data = {'digest': cur, 'assets': items}
        payload = {
            'message': 'assets baseline %s' % a.tag,
            'content': base64.b64encode(json.dumps(data, ensure_ascii=False, indent=2).encode()).decode(),
        }
        if stored:
            payload['sha'] = stored['sha']
        api('https://api.github.com/repos/%s/contents/%s' % (repo, path), tok, payload, 'PUT')
        print('manifest written %s' % path)
        return 0

    print('لازم --check أو --write', file=sys.stderr)
    return 1


if __name__ == '__main__':
    sys.exit(main())
