"""Check every relative Markdown link (and #anchor) in the knowledge base resolves.
Usage: python3 scripts/check_links.py"""
import re, pathlib, sys
root = pathlib.Path(__file__).resolve().parent.parent
gh = lambda t: re.sub(r'[^a-z0-9 -]', '', t.lower()).replace(' ', '-')
def anchors(p):
    text = re.sub(r'(?s)```.*?```', '', p.read_text(encoding='utf-8'))
    return {gh(re.sub(r'\[([^\]]*)\]\([^)]*\)', r'\1', m)) for m in re.findall(r'(?m)^#{1,6} (.+)$', text)}
files = [root/'index.md', root/'cleaned-master.md', root/'coverage-map.md', root/'review-needed.md',
         root/'change-log.md', root/'progress.md', *sorted((root/'topics').glob('*.md'))]
bad, n = [], 0
for f in files:
    text = re.sub(r'(?s)```.*?```', '', f.read_text(encoding='utf-8'))
    for target in re.findall(r'\]\(([^)\s]+)\)', text):
        if re.match(r'[a-z]+:', target): continue
        n += 1
        path, _, frag = target.partition('#')
        dest = (f.parent/path).resolve() if path else f
        if path.endswith('/'):
            ok = dest.is_dir()
        else:
            ok = dest.exists() and (not frag or frag in anchors(dest))
        if not ok: bad.append(f"{f.relative_to(root)} -> {target}")
print(f"files: {len(files)}, relative links checked: {n}, broken: {len(bad)}")
for b in bad: print("  BROKEN", b)
sys.exit(1 if bad else 0)
