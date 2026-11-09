"""Check that every non-blank source line falls in at least one coverage.tsv range,
and report overlaps. Usage: python3 scripts/check_coverage.py"""
import csv, sys, pathlib
root = pathlib.Path(__file__).resolve().parent.parent
lines = (root/'source/aiscend-notes.txt').read_text(encoding='utf-8').split('\n')
n = len(lines)
rows = list(csv.DictReader(open(root/'work/coverage.tsv', encoding='utf-8'), delimiter='\t'))
cover = [0]*(n+2)
bad = []
for r in rows:
    a, b = int(r['start']), int(r['end'])
    if a > b or a < 1: bad.append(r)
    for i in range(a, min(b, n)+1): cover[i] += 1
gaps = [i for i in range(1, n+1) if lines[i-1].strip() and cover[i] == 0]
overl = [i for i in range(1, n+1) if lines[i-1].strip() and cover[i] > 1]
assert not bad, bad
print(f"source lines: {n}, rows: {len(rows)}, uncovered non-blank lines: {len(gaps)}, multiply-covered: {len(overl)}")
def runs(xs):
    out=[]; 
    for x in xs:
        if out and x==out[-1][1]+1: out[-1][1]=x
        else: out.append([x,x])
    return out
for a,b in runs(gaps)[:50]: print("GAP", a, b, lines[a-1][:70])
for a,b in runs(overl)[:50]: print("OVERLAP", a, b)
sys.exit(1 if gaps else 0)
