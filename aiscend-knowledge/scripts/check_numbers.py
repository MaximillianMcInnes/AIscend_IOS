"""Lost-detail heuristic: every number+unit token in retained/merged source ranges
should appear somewhere in the cleaned text. Usage: python3 scripts/check_numbers.py [cleaned.md ...]"""
import csv, re, sys, pathlib
root = pathlib.Path(__file__).resolve().parent.parent
src = (root/'source/aiscend-notes.txt').read_text(encoding='utf-8').split('\n')
targets = sys.argv[1:] or sorted(str(p) for p in (root/'work/sections').glob('*.md'))
clean = ' '.join(pathlib.Path(t).read_text(encoding='utf-8') for t in targets)
norm = lambda s: re.sub(r'\s+', '', s.lower().replace('–', '-').replace('—', '-').replace(',', ''))
cn = norm(clean)
unit = r'(?:mg|mcg|g|iu|ml|l|%|mm|cm|kg|lbs?|hz|°|degrees?|min(?:utes)?|hours?|h|weeks?|days?|months?|years?|kcal|calories|n)\b'
pat = re.compile(r'(\d+(?:[.,]\d+)?(?:\s?[-–]\s?\d+(?:[.,]\d+)?)?)\s?(' + unit + ')', re.I)
rows = [r for r in csv.DictReader(open(root/'work/coverage.tsv', encoding='utf-8'), delimiter='\t')
        if r['outcome'] in ('retained', 'merged') and not r['destination'].startswith('(')]
missing = []
for r in rows:
    for i in range(int(r['start']), int(r['end'])+1):
        for m in pat.finditer(src[i-1]):
            num = norm(m.group(1))
            if num not in cn:
                missing.append((i, m.group(0)))
print(f"checked rows: {len(rows)}; number tokens missing from cleaned text: {len(missing)}")
for i, t in missing: print(f"L{i}: {t!r} :: {src[i-1][:110]}")
