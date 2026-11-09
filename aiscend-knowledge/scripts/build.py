"""Build cleaned-master.md from work/sections, then split it into topics/ by H1.
Re-runnable: python3 scripts/build.py"""
import re, pathlib
root = pathlib.Path(__file__).resolve().parent.parent
sec = root/'work/sections'

def blocks(name):
    """Split a section file into (preamble, [(h2 title, text)])."""
    text = (sec/name).read_text(encoding='utf-8').rstrip('\n')
    parts = re.split(r'(?m)^(?=## )', text)
    pre, rest = parts[0], parts[1:]
    return pre, [(p.splitlines()[0][3:].strip(), p.rstrip('\n')) for p in rest]

def demote(text):
    return re.sub(r'(?m)^(#{1,5}) ', lambda m: '#' + m.group(1) + ' ', text)

def strip_h1(pre):
    return '\n'.join(l for l in pre.splitlines() if not l.startswith('# ')).strip('\n')

def pick(name, titles=None, drop=None):
    pre, bl = blocks(name)
    if titles is not None:
        bl = [next(b for b in bl if b[0] == t) for t in titles]
    if drop:
        bl = [b for b in bl if b[0] not in drop]
    return pre, [b[1] for b in bl]

def single(name, **kw):
    pre, bl = pick(name, **kw)
    return '\n\n'.join([strip_h1(pre)] + bl)

def multi(*items):
    out = []
    for name, kw in items:
        pre, bl = pick(name, **kw)
        out.append(demote('\n\n'.join([pre.strip('\n')] + bl) if pre.strip() else '\n\n'.join(bl)))
    return '\n\n'.join(out)

_, eye_bl = blocks('06-eyes.md'); eye_titles = [t for t, _ in eye_bl]
split = eye_titles.index('Eyebrows')
_, hair_bl = blocks('08-hair.md')

TOPICS = [
 ('01-attractiveness-framework', 'Attractiveness Framework, Facial Ratios and Colouring',
  multi(('01-framework.md', {}), ('20-facial-ratios-photos.md', {}), ('24-colouring-style.md', {})),
  ['02-dimorphism-archetypes-voice', '05-facial-structure-angularity', '09-brows-lashes-eye-colour']),
 ('02-dimorphism-archetypes-voice', 'Dimorphism, Archetypes and Voice',
  multi(('15-dimorphism-youth-health.md', {}), ('18-voice.md', {})),
  ['01-attractiveness-framework', '07-fat-loss-training-nutrition', '15-posture-neck-fascia']),
 ('03-mindset-confidence', 'Mental Frame, Depression and Social Confidence',
  single('02-mindset.md'), ['04-sleep', '15-posture-neck-fascia', '16-skincare']),
 ('04-sleep', 'Sleep', single('03-sleep.md'), ['03-mindset-confidence', '06-debloating', '14-mewing-chewing-symmetry']),
 ('05-facial-structure-angularity', 'Facial Structure, Hollow Cheeks and Angularity',
  multi(('04-facial-structure.md', {}), ('19-angularity.md', {})),
  ['06-debloating', '07-fat-loss-training-nutrition', '13-jaw-chin-lips', '14-mewing-chewing-symmetry']),
 ('06-debloating', 'Debloating', single('05-debloating.md'),
  ['05-facial-structure-angularity', '07-fat-loss-training-nutrition', '04-sleep']),
 ('07-fat-loss-training-nutrition', 'Fat Loss, Training and Nutrition',
  multi(('13-fat-loss.md', {}), ('12-training.md', {}), ('21-nutrition.md', {})),
  ['06-debloating', '02-dimorphism-archetypes-voice', '16-skincare']),
 ('08-eye-area-under-eyes', 'Eye Area: Anatomy, Canthal Tilt and Under-Eyes',
  single('06-eyes.md', titles=eye_titles[:split]), ['09-brows-lashes-eye-colour', '16-skincare', '04-sleep']),
 ('09-brows-lashes-eye-colour', 'Brows, Lashes, Eye Colour and Sclera',
  '\n\n'.join(b for _, b in eye_bl[split:]), ['08-eye-area-under-eyes', '11-hair-hair-loss', '01-attractiveness-framework']),
 ('10-nose', 'Nose', single('07-nose.md'), ['01-attractiveness-framework', '05-facial-structure-angularity']),
 ('11-hair-hair-loss', 'Hairline and Hair Loss',
  single('08-hair.md', titles=['Temple Points — The Most Important Hairline Feature', 'Square Hairline and Facial Thirds',
         'What a Natural Hairline Looks Like', 'Anti-Hair-Loss Guide', 'Hair Loss: Minoxidil']),
  ['12-facial-hair-grooming', '09-brows-lashes-eye-colour']),
 ('12-facial-hair-grooming', 'Facial Hair and Grooming',
  multi(('16-facial-hair.md', {}), ('08-hair.md', {'titles': ['Grooming Notes']})),
  ['11-hair-hair-loss', '13-jaw-chin-lips', '01-attractiveness-framework']),
 ('13-jaw-chin-lips', 'Jaw, Chin and Lips', single('09-jaw-chin-lips.md'),
  ['05-facial-structure-angularity', '14-mewing-chewing-symmetry', '12-facial-hair-grooming']),
 ('14-mewing-chewing-symmetry', 'Mewing, Chewing and Facial Symmetry',
  multi(('14-mewing-oral-habits.md', {}), ('17-symmetry.md', {})),
  ['13-jaw-chin-lips', '15-posture-neck-fascia', '04-sleep']),
 ('15-posture-neck-fascia', 'Posture, Neck Training and Fascia',
  multi(('10-posture-neck.md', {}), ('11-fascia-facial-massage.md', {})),
  ['14-mewing-chewing-symmetry', '02-dimorphism-archetypes-voice']),
 ('16-skincare', 'Skincare, Collagen, Acne and Nasolabial Folds', single('22-skincare.md'),
  ['08-eye-area-under-eyes', '07-fat-loss-training-nutrition', '06-debloating']),
 ('17-teeth-oral-care', 'Teeth, Gums and Oral Care', single('23-teeth-oral.md'),
  ['01-attractiveness-framework', '14-mewing-chewing-symmetry']),
]
TITLE = {slug: t for slug, t, _, _ in TOPICS}
anchor = lambda t: re.sub(r'[^a-z0-9 -]', '', t.lower()).replace(' ', '-')

head = """# AIscend Knowledge Base — Cleaned Master

A cleaned, de-duplicated and reorganised edition of the AIscend notes document (`../AIscend_notes.rtfd`, converted to `source/aiscend-notes.txt`). It is organised by topic, not by original order; the same text is split into `topics/` (one file per top-level heading below).

**How to read it**

- ⚠️ **R-xx** marks a contradiction, risk or open decision recorded in `review-needed.md`.
- Hidden `<!-- src: Lx-y -->` comments give source line ranges; `coverage-map.md` maps every source range to its outcome.
- Hardmaxxing (cosmetic surgery, injectables and other invasive cosmetic procedures, unprescribed hormones and drugs for appearance, self-injury such as bone smashing) has been removed; short "(… removed)" notes mark where. Details: `change-log.md`.
- Most content is forum material. Claims are reported as the sources made them and are **not medically verified**; nothing here is medical advice.

## Contents

""" + '\n'.join(f"{i}. [{t}](#{anchor(t)})" for i, (_, t, _, _) in enumerate(TOPICS, 1)) + '\n'

XREF = {'dimorphism': '02-dimorphism-archetypes-voice', 'skincare': '16-skincare', 'under-eyes': '08-eye-area-under-eyes',
        'eye colour': '09-brows-lashes-eye-colour', 'mewing': '14-mewing-chewing-symmetry', 'sleep': '04-sleep',
        'photos and lens distortion': '01-attractiveness-framework', 'fat loss': '07-fat-loss-training-nutrition',
        'symmetry': '14-mewing-chewing-symmetry', 'stubble': '12-facial-hair-grooming', 'posture and neck': '15-posture-neck-fascia',
        'posture': '15-posture-neck-fascia', 'jaw and symmetry': '13-jaw-chin-lips', 'jaw': '13-jaw-chin-lips',
        'facial structure': '05-facial-structure-angularity', 'minoxidil': '11-hair-hair-loss', 'hair-loss': '11-hair-hair-loss',
        'hair loss': '11-hair-hair-loss', 'framework': '01-attractiveness-framework', 'debloating': '06-debloating',
        'angularity': '05-facial-structure-angularity', 'hair — grooming': '12-facial-hair-grooming'}
XRE = re.compile(r'([Ss]ee (?:the )?)(' + '|'.join(sorted(map(re.escape, XREF), key=len, reverse=True)) + r')(?=(?: topics?| section)?[).;,]| —)')
def link(text, in_topic):
    def sub(m):
        slug = XREF[m.group(2)]
        target = f"{slug}.md" if in_topic else f"#{anchor(TITLE[slug])}"
        return f"{m.group(1)}[{m.group(2)}]({target})"
    return XRE.sub(sub, text)

body = [f"# {t}\n\n{link(content.strip(), False)}\n" for _, t, content, _ in TOPICS]
master = head + '\n' + '\n'.join(body)
(root/'cleaned-master.md').write_text(master, encoding='utf-8')

out = root/'topics'; out.mkdir(exist_ok=True)
for p in out.glob('*.md'): p.unlink()
parts = [p for p in re.split(r'(?m)^(?=# )', master[len(head):]) if p.strip()]  # split the master's body by H1
assert len(parts) == len(TOPICS)
for (slug, t, _, rel), part in zip(TOPICS, parts):
    assert part.startswith(f"# {t}\n"), t
    nav = ("> Part of the AIscend knowledge base — [index](../index.md) · Related: "
           + ' · '.join(f"[{TITLE[r]}]({r}.md)" for r in rel) + "\n")
    h1, rest = part.split('\n', 1)
    topic_text = link(dict((s_, c) for s_, _, c, _ in TOPICS)[slug].strip(), True)
    assert re.sub(r'\]\([^)]*\)', ']', rest.strip()) == re.sub(r'\]\([^)]*\)', ']', topic_text)  # topic body == master section
    (out/f"{slug}.md").write_text(f"{h1}\n\n{nav}\n{topic_text}\n", encoding='utf-8')
print("wrote cleaned-master.md and", len(parts), "topic files")
