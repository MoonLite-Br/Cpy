#!/usr/bin/env python3
"""Differential conformance: run every probe in CPython and cpy, compare stdout."""
import os, subprocess, sys, tempfile, collections
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from probes import P

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
cpy = sys.argv[1] if len(sys.argv) > 1 else os.path.join(root, "bin", "cpy")
verbose = "-v" in sys.argv
only = [a for a in sys.argv[2:] if a in {"core","oop","exceptions","types","builtins","stdlib"}]

def run(cmd, f):
    try:
        r = subprocess.run(cmd + [f], capture_output=True, timeout=20, stdin=subprocess.DEVNULL, env={**os.environ, "PYTHONHASHSEED": "0", "NO_COLOR": "1"})
        return r.stdout.decode("utf-8", "replace")
    except subprocess.TimeoutExpired:
        return "<<TIMEOUT>>"

tot = collections.Counter(); ok = collections.Counter(); fails = []
d = tempfile.mkdtemp()
for i, (cat, src) in enumerate(P):
    if only and cat not in only: continue
    f = os.path.join(d, f"p{i}.py")
    open(f, "w").write(src + "\n")
    a = run(["python3"], f); b = run([cpy], f)
    tot[cat] += 1
    if a == b: ok[cat] += 1
    else: fails.append((i, cat, src, a, b))
T = sum(tot.values()); O = sum(ok.values())
for c in tot: print(f"{c:11s} {ok[c]:3d}/{tot[c]:3d}  {100*ok[c]/tot[c]:.0f}%")
print(f"TOTAL       {O}/{T}  {100*O/T:.1f}%")
if verbose:
    for i, cat, src, a, b in fails:
        print(f"--- [{i}] {cat}\n{src}\nPY : {a[:300]!r}\nCPY: {b[:300]!r}")
