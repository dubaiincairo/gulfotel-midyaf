"""Puts the site blocks of one file in the place of the blocks with the same name in the Caddyfile; every other line stays as it is.
caddy-blocks.py <Caddyfile> <file with the new blocks>          prints the new Caddyfile
caddy-blocks.py <Caddyfile> --only <name> <name> …              prints only these blocks (kept for the way back)"""
import re, sys

def blocks(text):   # name -> (start, end) of every block that opens and closes at the start of a line
    out = {}
    for m in re.finditer(r"^([^\s#(){}][^\n{]*?) \{\n(?:.*\n)*?\}\n", text, re.M):
        if m[1] in out: sys.exit(f"stopped: {m[1]} is there twice")
        out[m[1]] = m.span()
    return out

old = open(sys.argv[1]).read()
have = blocks(old)
if sys.argv[2] == "--only":
    names = sys.argv[3:]
    missing = [n for n in names if n not in have]
    if missing: sys.exit(f"stopped: not in the Caddyfile: {missing}")
    sys.stdout.write("".join(old[slice(*have[n])] for n in names))
else:
    new = open(sys.argv[2]).read()
    want = blocks(new)
    missing = [n for n in want if n not in have]
    if missing or not want: sys.exit(f"stopped: not in the Caddyfile: {missing}")
    for n in sorted(want, key=lambda n: -have[n][0]):
        a, b = have[n]
        old = old[:a] + new[slice(*want[n])] + old[b:]
    sys.stdout.write(old)
