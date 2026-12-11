#!/usr/bin/env python3
"""Find, count, ratchet and strip code comments in round-log's Swift and SQL sources.

Usage:
  scripts/comments.py list [PATH...]        every comment as path:line: text
  scripts/comments.py count [PATH...]       comment lines per file, then the total
  scripts/comments.py check                 fail if any file has more comment lines than the baseline
  scripts/comments.py ratchet               lower the baseline to today's counts (never raises it)
  scripts/comments.py strip PATH:LINE...    delete the comments that start on those lines

"""
import json
import pathlib
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
BASELINE = ROOT / ".comment-baseline.json"
SOURCES = (".swift", ".sql")


def scan_swift(src):
    out, i, n, line = [], 0, len(src), 1
    stack = []  # "s" single-line string, "m" multiline string, int = paren depth inside \( )
    while i < n:
        c = src[i]
        top = stack[-1] if stack else None
        if c == "\n":
            line += 1
            i += 1
            continue
        if top in ("s", "m"):
            if c == "\\" and i + 1 < n and src[i + 1] == "(":
                stack.append(0)
                i += 2
                continue
            if c == "\\":
                i += 2
                continue
            if top == "m" and src.startswith('"""', i):
                stack.pop()
                i += 3
                continue
            if top == "s" and c == '"':
                stack.pop()
            i += 1
            continue
        if isinstance(top, int):
            if c == "(":
                stack[-1] += 1
            elif c == ")":
                if top == 0:
                    stack.pop()
                    i += 1
                    continue
                stack[-1] -= 1
        if src.startswith('"""', i):
            stack.append("m")
            i += 3
            continue
        if c == '"':
            stack.append("s")
            i += 1
            continue
        if src.startswith("//", i):
            j = src.find("\n", i)
            j = n if j == -1 else j
            out.append((line, i, j))
            i = j
            continue
        if src.startswith("/*", i):
            depth, j = 1, i + 2
            while j < n and depth:
                if src.startswith("/*", j):
                    depth, j = depth + 1, j + 2
                elif src.startswith("*/", j):
                    depth, j = depth - 1, j + 2
                else:
                    j += 1
            out.append((line, i, j))
            line += src.count("\n", i, j)
            i = j
            continue
        i += 1
    return out


def scan_sql(src):
    out, i, n, line = [], 0, len(src), 1
    while i < n:
        c = src[i]
        if c == "\n":
            line += 1
            i += 1
            continue
        if c == "'":
            j = i + 1
            while j < n:
                if src[j] == "'" and src.startswith("''", j):
                    j += 2
                elif src[j] == "'":
                    break
                else:
                    j += 1
            line += src.count("\n", i, j)
            i = j + 1
            continue
        if src.startswith("--", i):
            j = src.find("\n", i)
            j = n if j == -1 else j
            out.append((line, i, j))
            i = j
            continue
        if src.startswith("/*", i):
            j = src.find("*/", i + 2)
            j = n if j == -1 else j + 2
            out.append((line, i, j))
            line += src.count("\n", i, j)
            i = j
            continue
        i += 1
    return out


def comments(path):
    src = path.read_text()
    found = scan_sql(src) if path.suffix == ".sql" else scan_swift(src)
    return src, found


def tracked_sources():
    files = subprocess.run(
        ["git", "ls-files", "--cached", "--others", "--exclude-standard"],
        cwd=ROOT, capture_output=True, text=True, check=True,
    ).stdout.split("\n")
    return sorted(ROOT / f for f in files if f.endswith(SOURCES) and (ROOT / f).is_file())


def resolve(args):
    if not args:
        return tracked_sources()
    paths = []
    for a in args:
        p = (ROOT / a) if not pathlib.Path(a).is_absolute() else pathlib.Path(a)
        paths += sorted(q for q in p.rglob("*") if q.suffix in SOURCES) if p.is_dir() else [p]
    return paths


def rel(p):
    return str(p.resolve().relative_to(ROOT))


def line_count(src, found):
    return sum(src.count("\n", a, b) + 1 for _, a, b in found)


def counts(paths):
    result = {}
    for p in paths:
        src, found = comments(p)
        if found:
            result[rel(p)] = line_count(src, found)
    return result


def cmd_list(args):
    for p in resolve(args):
        src, found = comments(p)
        for line, a, b in found:
            text = src[a:b].replace("\n", "\n    ")
            print(f"{rel(p)}:{line}: {text}")


def cmd_count(args):
    c = counts(resolve(args))
    for f, k in sorted(c.items(), key=lambda kv: -kv[1]):
        print(f"{k:5d}  {f}")
    print(f"{sum(c.values()):5d}  total")


def load_baseline():
    return json.loads(BASELINE.read_text()) if BASELINE.exists() else {}


def cmd_check(_):
    base, now = load_baseline(), counts(tracked_sources())
    over = {f: (k, base.get(f, 0)) for f, k in now.items() if k > base.get(f, 0)}
    if not over:
        lower = {f for f, k in base.items() if now.get(f, 0) < k}
        if lower:
            print(f"Comment count fell in {len(lower)} file(s); run scripts/comments.py ratchet to lock it in.")
        return 0
    print("Comments are not allowed. Make the code say it instead.\n")
    for f, (k, b) in sorted(over.items()):
        print(f"  {f}: {k} comment lines, baseline allows {b}")
    print("\nList them with: scripts/comments.py list " + " ".join(sorted(over)))
    return 1


def cmd_ratchet(_):
    base, now = load_baseline(), counts(tracked_sources())
    if any(k > base.get(f, 0) for f, k in now.items()) and base:
        print("Refusing to ratchet: some files have more comments than the baseline. Run check.")
        return 1
    BASELINE.write_text(json.dumps(dict(sorted(now.items())), indent=2) + "\n")
    print(f"Baseline: {sum(now.values())} comment lines in {len(now)} files.")
    return 0


def strip(path, lines):
    src, found = comments(path)
    targets = [(a, b) for line, a, b in found if line in lines]
    for a, b in sorted(targets, reverse=True):
        start = src.rfind("\n", 0, a) + 1
        end = src.find("\n", b)
        end = len(src) if end == -1 else end
        before, after = src[start:a], src[b:end]
        if before.strip() or after.strip():
            src = src[:start] + before.rstrip() + (after if after.strip() else "") + src[end:]
            continue
        src = src[:start] + src[end + 1:]
        prev_blank = start >= 2 and src[src.rfind("\n", 0, start - 1) + 1:start - 1].strip() == ""
        nxt = src.find("\n", start)
        next_blank = nxt != -1 and src[start:nxt].strip() == ""
        if (prev_blank or start == 0) and next_blank:
            src = src[:start] + src[nxt + 1:]
    path.write_text(src)
    return len(targets)


def cmd_strip(args):
    by_file = {}
    for a in args:
        f, _, l = a.rpartition(":")
        by_file.setdefault(f, set()).add(int(l))
    total = 0
    for f, lines in by_file.items():
        p = ROOT / f
        n = strip(p, lines)
        if n != len(lines):
            print(f"{f}: asked for {len(lines)} comments, found {n}", file=sys.stderr)
        total += n
    print(f"Stripped {total} comments from {len(by_file)} files.")
    return 0


COMMANDS = {"list": cmd_list, "count": cmd_count, "check": cmd_check, "ratchet": cmd_ratchet, "strip": cmd_strip}

if __name__ == "__main__":
    if len(sys.argv) < 2 or sys.argv[1] not in COMMANDS:
        print(__doc__)
        sys.exit(2)
    sys.exit(COMMANDS[sys.argv[1]](sys.argv[2:]) or 0)
