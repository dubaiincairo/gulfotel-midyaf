#!/usr/bin/env python3
"""Copy the hotel features (menu bot, tickets, meetings, mailbox, white label, rules page ...) into Midyaf.

    python3 suite/import.py <checkout of the source repository>            everything again from the source
    python3 suite/import.py <checkout of the source repository> --save     first keeps what was changed by hand in suite/app and suite/bot
                                                                           as the new suite/hotels.patch, then the same

They are written and used first in the source system; Midyaf takes them over from there, so nothing is built twice.
What this does, every time from zero:
  1. copies the files to the place they have inside the app  -> suite/app (put on top of the image by the Dockerfile)
     the public pages -> suite/app/sb-site, the menu bot -> suite/bot, the inner web server -> suite/Caddyfile
  2. swaps the client's names, hotels, people, numbers and addresses for invented ones (list: deploy/client-words.tsv in
     the source repository, never kept here) and renames everything to Midyaf
  3. takes out what belongs to that one client and cannot be swapped: its branches, staff lists, phone queues and channel
     numbers (EDITS in edits.py). A change whose place is not found stops the import.
  4. adds Midyaf's own files from suite/overlay: its logo and icons, and the way in from the portal
  5. makes it one program with an account for every hotel (hotels.patch): in the source there is one hotel only, so its settings, bot and log
     are for the whole installation. A place that changed in the source stops the import, so nothing shared can slip in unseen.
  6. stops if one name or number of the client is left anywhere, in a file or in a file name, if its logo is drawn in a page,
     or if a picture came along that nobody has looked at (pictures.txt)
Screens, colours, menus and rules stay exactly as in the source (owner, 27 Dec 2026: "the exact chat without modifications").
Never leave a change by hand in suite/app or suite/bot: change the source, EDITS or suite/overlay and run this again, or keep it with --save.
"""
import hashlib, json, re, shutil, subprocess, sys, tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
SRC = Path(sys.argv[1]).resolve()
APP, BOT, OVER = HERE / 'app', HERE / 'bot', HERE / 'overlay'
TEXT = {'.rb', '.erb', '.js', '.ts', '.html', '.css', '.json', '.yml', '.tsv', '.jbuilder', '.webmanifest', '.txt', '.svg', '.xml', '.md', '.sh', ''}

# ---- not for Midyaf
SKIP = [
    r'/public/(?!brand-assets/swissblue/|sw\.js|sb-ar-ui\.js|browserconfig)',  # the client's icons and app list; Midyaf's own are in suite/overlay
    r'brand-assets/swissblue/(wordmark-|logo|lobby)',
    r'sb-site/og-banner', r'meet/bg/navy\.jpg', r'blue-ticket/app/og-', r'sb-site/help/(img|src|build\.py)', r'README', r'__pycache__', r'\.bak', r'/vite(/|$)',
]

def skipped(target):
    return any(re.search(p, target) for p in SKIP)

# ---- 1. where each file goes: the mounts of the source system
files = {}
for line in (SRC / 'deploy/docker-compose.yml').read_text().splitlines():
    m = re.match(r'\s+- \./(patches|branding|site)/?([^:]*):(/app/[^:]+)(?::ro)?\s*$', line)
    if not m:
        continue
    base = {'patches': 'deploy/patches', 'branding': 'deploy/chatwoot-branding', 'site': 'deploy/site'}[m[1]]
    src, target = SRC / base / m[2], m[3]
    assert src.exists(), f'{src} is mounted but missing'
    for f in ([src] if src.is_file() else sorted(p for p in src.rglob('*') if p.is_file())):
        files[target if src.is_file() else f'{target}/{f.relative_to(src)}'] = f

words = {}
for line in (SRC / 'deploy/client-words.tsv').read_text().splitlines():
    if line.strip() and not line.startswith('#'):
        a, b = line.split('\t')
        words[a] = b
order = sorted(words, key=len, reverse=True)
# Latin words count only when they stand alone ("hera" is not in "other", "sara" not in "hasArabic"); Arabic ones carry prefixes (و، ب، ال)
# and short numbers only when they are the whole number.
def pattern(w):
    if re.fullmatch(r'\d{1,5}', w):
        return r'(?<!\d)' + w + r'(?!\d)'
    return re.escape(w) if not re.match(r'[A-Za-z]', w) else r'(?<![A-Za-z])' + re.escape(w) + r'(?![A-Za-z])'
swap = re.compile('|'.join(map(pattern, order)))
NAMES = {'sb-faces.js'}   # a list of common first names (which drawing fits), nobody in particular
ASKED = {'moustafa', 'مصطفى'}   # a first name the owner asked for in the demo hotel (27 Dec 2026); allowed only in the files midyaf_demo*
RENAME = [('Swiss Blue', 'Midyaf'), ('SwissBlue', 'Midyaf'), ('Swissblue', 'Midyaf'), ('swissblue', 'midyaf'), ('SWISSBLUE', 'MIDYAF'),
          ('Swiss ?Blue', 'Midyaf'), ('swiss ?blue', 'midyaf')]   # inside search patterns

def clean(text, people=True):
    if people:
        text = swap.sub(lambda m: words[m[0]], text)
    for a, b in RENAME:
        text = text.replace(a, b)
    return text

def put(src, dest):
    dest.parent.mkdir(parents=True, exist_ok=True)
    if src.suffix.lower() in TEXT:
        dest.write_text(clean(src.read_text(encoding='utf-8'), src.name not in NAMES), encoding='utf-8')
    else:
        shutil.copyfile(src, dest)

PATCH, SAVE = HERE / 'hotels.patch', Path(tempfile.mkdtemp()) if '--save' in sys.argv else None
if SAVE:
    for d in (APP, BOT):
        shutil.copytree(d, SAVE / d.name)
for d in (APP, BOT):
    shutil.rmtree(d, ignore_errors=True)
for target, src in files.items():
    if not skipped(target):
        put(src, APP / clean(target.removeprefix('/app/')))
for f in sorted((SRC / 'bot').rglob('*')):
    rel = f.relative_to(SRC / 'bot')
    if f.is_file() and rel.parts[0] in ('src', 'test', 'package.json', 'Dockerfile') and 'node_modules' not in rel.parts:
        put(f, BOT / rel)

# the menu bot's own tests, on the copy, before Midyaf's changes take the invented branches out
print('testing the bot ...', flush=True)
done = subprocess.run(['node', '--test', *map(str, sorted((BOT / 'test').glob('*.test.ts')))], capture_output=True, text=True, cwd=BOT)
if done.returncode:
    sys.exit(done.stdout[-3000:] + '\nimport: the bot does not pass its tests')
shutil.rmtree(BOT / 'test')
# the source's bot rules, with the invented names, are the first rules of the invented hotel (its team ids are 101 ... here, setup/sample.rb puts the real ones)
(HERE / 'setup/sample-rules.json').write_text(subprocess.run(['node', '--input-type=module', '-e', '''
import { BRANCHES, loadConfig } from './src/config.ts'; import { defaultRules } from './src/rules.ts';
const env = { CHATWOOT_BOT_TOKEN: 'x', CHATWOOT_BOT_SECRET: 'x', NO_CHOICE_ASSIGNEE_ID: '22', NO_CHOICE_INBOX_IDS: '4', FORM_ALERT_TEAM_ID: '6' };
BRANCHES.forEach((b, i) => { env[`TEAM_ID_${b.key.toUpperCase()}`] = String(101 + i); });
const r = defaultRules(loadConfig(env), { personId: 22 }); console.log(JSON.stringify({ ...r, teams: BRANCHES.map((b) => b.key) }, null, 1));'''],
    capture_output=True, text=True, cwd=BOT, check=True).stdout, encoding='utf-8')

# the staff guide without pictures: they show the source system. Midyaf's own are made later.
for f in (APP / 'sb-site/help').glob('content.*.json'):
    text = json.dumps(json.loads(f.read_text(encoding='utf-8')), ensure_ascii=False)
    text = re.sub(r'<figure[^>]*>(?:(?!</figure>).)*?</figure>', '', text)
    f.write_text(text, encoding='utf-8')

# ---- 3. what belongs to one client: file, text (or re:pattern), new text
exec((HERE / 'edits.py').read_text(encoding='utf-8'))
for name, old, new in EDITS:
    path = HERE / name
    text = path.read_text(encoding='utf-8')
    if old.startswith('re:'):
        done, n = re.subn(old[3:], lambda m: new, text, flags=re.S)
    else:
        done, n = text.replace(old, new), text.count(old)
    if n != 1:
        sys.exit(f'import: {n} places instead of 1 in {name} for: {old[:90]}')
    path.write_text(done, encoding='utf-8')

# the inner web server: the block for one address of the source, on plain http behind the server's own web server
caddy = clean((SRC / 'deploy/Caddyfile').read_text(encoding='utf-8'))
block = re.search(r'^\(midyaf_app\) \{\n.*?^\}\n', caddy, re.S | re.M)[0]
for name in ('@og', '@vite', 'handle_path /midyaf-ai/'):   # a link-preview picture, pre-packed files and a helper Midyaf does not have
    at = block.index(name)
    start = block.rfind('\n\n', 0, at) + 1
    block = block[:start] + block[block.index('\n\t}\n', block.index('handle', at)) + 4:]
(HERE / 'Caddyfile').write_text(
    '# Made by suite/import.py. The web server inside Midyaf: which address goes to the app, the menu bot or a page.\n'
    '# TLS and the public name are handled by the web server of the machine, in front of this one.\n'
    '{\n\tadmin off\n\tauto_https off\n\tservers {\n\t\ttrusted_proxies static private_ranges\n\t}\n}\n\n' + block + '\n:80 {\n\timport midyaf_app\n}\n', encoding='utf-8')

# ---- 4. Midyaf's own files
for f in sorted(OVER.rglob('*')):
    if f.is_file():
        dest = (HERE / f.relative_to(OVER))
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(f, dest)

# ---- 5. every hotel for itself
if SAVE:
    shutil.copytree(OVER, SAVE, dirs_exist_ok=True)   # Midyaf's own files are not part of the patch
    for d in (APP, BOT):
        shutil.copytree(d, SAVE / 'was' / d.name)
    out = subprocess.run(['diff', '-ruN', 'was/app', 'app'], cwd=SAVE, capture_output=True, text=True).stdout + subprocess.run(['diff', '-ruN', 'was/bot', 'bot'], cwd=SAVE, capture_output=True, text=True).stdout
    PATCH.write_text(re.sub(r'^diff -ruN .*\n', '', re.sub(r'^((?:---|\+\+\+) [^\t\n]+)\t.*$', r'\1', out, flags=re.M), flags=re.M).replace('--- was/', '--- a/').replace('\n+++ app/', '\n+++ b/app/').replace('\n+++ bot/', '\n+++ b/bot/'), encoding='utf-8')
    shutil.rmtree(SAVE)
done = subprocess.run(['patch', '-p1', '--fuzz=0', '--no-backup-if-mismatch', '-r', '-', '-i', str(PATCH)], cwd=HERE, capture_output=True, text=True)
if done.returncode:
    sys.exit(done.stdout[-3000:] + '\nimport: the source changed where hotels.patch makes a setting belong to one hotel. Look at the place, change it by hand, then --save')

done = subprocess.run(['node', '--test', str(HERE / 'test/bot/hotels.test.ts')], capture_output=True, text=True)
if done.returncode:
    sys.exit(done.stdout[-3000:] + '\nimport: the bot does not keep the hotels apart')

# ---- 6. nothing of the client may be left
bad = re.compile('|'.join(map(pattern, order)) + r'|swiss[ _-]?\??blue', re.I)
own = re.compile(r'swiss[ _-]?\??blue', re.I)
left = 0
for f in sorted([*APP.rglob('*'), *BOT.rglob('*'), *(HERE / 'setup').glob('*'), PATCH, HERE / 'Caddyfile', HERE / 'edits.py', *OVER.rglob('*')]):
    if not f.is_file():
        continue
    if bad.search(str(f.relative_to(HERE))):
        left += 1; print('name of file:', f.relative_to(HERE))
    if f.suffix.lower() not in TEXT:
        continue
    for n, line in enumerate(f.read_text(encoding='utf-8').splitlines(), 1):
        for m in (own if f.name in NAMES else bad).finditer(line):
            if f.name.startswith('midyaf_demo') and m[0].lower() in ASKED:
                continue
            left += 1
            if left < 40:
                print(f'{f.relative_to(HERE)}:{n}: …{line[max(0, m.start() - 40):m.end() + 40]}…')
# the client's logo drawn as shapes inside a page
shapes = set()
for f in (SRC / 'deploy/chatwoot-branding/public/brand-assets/swissblue').glob('*.svg'):
    if re.match('logo|wordmark', f.name):
        for d in re.findall(r' d="([^"]{120,})"', f.read_text(encoding='utf-8')):
            shapes |= {d[20:60], d[len(d) // 2:len(d) // 2 + 40]}
# pictures and films cannot be searched for a name: each one was looked at once and is listed by its fingerprint in pictures.txt
seen = {line.split()[0] for line in (HERE / 'pictures.txt').read_text().splitlines() if line[:1] not in ('', '#')}
for f in sorted(p for p in APP.rglob('*') if p.is_file()):
    if f.suffix.lower() in TEXT:
        if any(s in f.read_text(encoding='utf-8') for s in shapes):
            left += 1; print('the logo is drawn in', f.relative_to(HERE))
    elif f.suffix.lower() != '.woff2' and not (OVER / f.relative_to(HERE)).exists() and (h := hashlib.sha256(f.read_bytes()).hexdigest()) not in seen:
        left += 1; print(f'look at this picture, then add to suite/pictures.txt:\n{h}  {f.relative_to(HERE)}')
if left:
    sys.exit(f'import: {left} places need a look')
rev = subprocess.run(['git', '-C', str(SRC), 'rev-parse', '--short', 'HEAD'], capture_output=True, text=True).stdout.strip()
(HERE / 'SOURCE').write_text(f'{rev}\n')
print(f'imported {sum(1 for _ in APP.rglob("*") if _.is_file())} files and the bot from {rev}; no client name left')
