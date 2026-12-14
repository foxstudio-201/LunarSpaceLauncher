"""Summarize stack samples captured with -XyoProfile. Run locally next to client_mappings.txt."""
import collections
import datetime
import re
import sys
from pathlib import Path

def names(path):
    classes, methods = {}, collections.defaultdict(list)
    for line in Path(path).read_text(encoding="utf-8").splitlines():
        if not line or line.startswith("#"):
            continue
        if not line.startswith(" "):
            original, cls = line[:-1].split(" -> ")
            classes[cls] = original.split(".")[-1]
        elif "(" in line:
            match = re.match(r" +(?:(\d+):(\d+):)?\S+ (\S+)\(.* -> (\S+)$", line)
            if match:
                start, end, method, obf = match.groups()
                methods[cls,obf].append((int(start or -1),int(end or -1),method))
    def lookup(key):
        sym, _, number = key.rpartition(":")
        c, _, m = sym.rpartition(".")
        if c not in classes:
            return sym
        options = methods.get((c,m), [])
        for a,b,name in options:
            if number.isdigit() and a <= int(number) <= b:
                return classes[c] + "." + name
        return classes[c] + "." + (options[0][2] if len(options)==1 else m)
    return lookup

def report(file, start="00:00:00", end="23:59:59", limit="12"):
    lookup = names("client_mappings.txt")
    rows = collections.defaultdict(list)
    zone = datetime.timezone(datetime.timedelta(hours=7))
    for line in Path(file).read_text(encoding="utf8", errors="ignore").splitlines():
        parts = line.split()
        if len(parts) < 3 or not parts[0].isdigit():
            continue
        stamp = datetime.datetime.fromtimestamp(int(parts[0])/1000,zone).strftime("%H:%M:%S")
        if start <= stamp <= end:
            rows[parts[1]].append((stamp,[lookup(k) for k in parts[2:] if ":" in k]))
    for name,series in rows.items():
        print(name,len(series),series[0][0],series[-1][0])
        leaves = collections.Counter()
        all_frames = collections.Counter()
        for stamp,stack in series:
            leaves.update(stack[:1])
            all_frames.update(set(stack))
        for group in (leaves,all_frames):
            print(" | ".join(f"{count*100/len(series):.1f}% {key}" for key,count in group.most_common(int(limit))))
if __name__=="__main__":
    report(*sys.argv[1:])
