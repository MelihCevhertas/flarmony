#!/usr/bin/env python3
"""tools/coverage.py <trace dir> [--min N] [--list FILE]: line coverage of bin/flarmony and lib/*.sh from bash xtrace.

tools/coverage.sh runs the test suite with FLARMONY_COVERAGE_DIR set: bin/flarmony then traces itself (bash 4.1+,
BASH_XTRACEFD) into <dir>/trace.<pid>, one "+<file>:<line>: command" line per command run. bash reports a command
that spans lines (an awk program, a quoted text, a pipeline) at one of its lines, so this script splits each source
file into statements (quotes, heredocs and $( ) followed) and counts a statement's lines as covered when bash
reported any line inside it. Lines that only close or open a block (fi, done, esac, }, ;;, then, else, do, a case
pattern, a function's header) and comments are not counted. Development only: Flarmony itself never needs Python.
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CLOSERS = re.compile(r'^\s*(fi|done|esac|\}|;;|then|else|do|\{|in)\s*(;;)?\s*(#.*)?$')
FUNC = re.compile(r'^\s*[A-Za-z_][A-Za-z0-9_-]*\(\)\s*\{\s*(#.*)?$')
PATTERN = re.compile(r'^\s*\(?[^()\s][^()]*\)\s*(#.*)?$')


def statements(path):
    """[(first line, last line)] of each statement; 1-based."""
    lines = open(path, encoding='utf-8', errors='replace').read().split('\n')
    out = []
    stack = []            # 'sq', 'dq', 'cs' ($( … )), 'bt' (backticks)
    heredoc = []          # terminators waiting for their body
    in_body = None        # (terminator, strip tabs)
    start = None
    for n, line in enumerate(lines, 1):
        if in_body:
            term, strip = in_body
            if (line.lstrip('\t') if strip else line) == term:
                in_body = heredoc.pop(0) if heredoc else None
            continue
        i, cont = 0, False
        if not stack and start is None:
            s = line.strip()
            if s and not s.startswith('#'):
                start = n
        while i < len(line):
            c = line[i]
            top = stack[-1] if stack else None
            if top == 'sq':
                if c == "'":
                    stack.pop()
                i += 1
                continue
            if c == '\\':
                i += 2
                continue
            if top == 'dq':
                if c == '"':
                    stack.pop()
                elif line.startswith('$(', i) and not line.startswith('$((', i):
                    stack.append('cs'); i += 2; continue
                elif c == '`':
                    stack.append('bt')
                i += 1
                continue
            # normal context (top level, inside $( ) or backticks)
            if c == '#' and (i == 0 or line[i - 1] in ' \t;(|&'):
                break
            if c == "'":
                stack.append('sq')
            elif c == '"':
                stack.append('dq')
            elif c == '`':
                if top == 'bt':
                    stack.pop()
                else:
                    stack.append('bt')
            elif line.startswith('$((', i):
                stack.append('ar'); i += 3; continue
            elif line.startswith('$(', i):
                stack.append('cs'); i += 2; continue
            elif c == '(' and top in ('cs', 'ar'):
                stack.append('pa')
            elif c == ')' and top in ('cs', 'pa'):
                stack.pop()
            elif line.startswith('))', i) and top == 'ar':
                stack.pop(); i += 2; continue
            elif line.startswith('<<', i) and not line.startswith('<<<', i):
                m = re.match(r'<<(-?)\s*([\'"]?)([A-Za-z_][A-Za-z0-9_]*)\2', line[i:])
                if m:
                    heredoc.append((m.group(3), m.group(1) == '-'))
                    i += m.end()
                    continue
            i += 1
        code = line.split(' #')[0].rstrip()
        if line.rstrip().endswith('\\') or code.endswith(('|', '&&', '||')):
            cont = True
        if heredoc and not stack:
            in_body = heredoc.pop(0)
        if start is not None and not stack and not cont and not in_body:
            out.append((start, n))
            start = None
        elif start is not None and not stack and not cont and in_body:
            out.append((start, n))
            start = None
    return lines, out


def counted(lines, first, last):
    """The statement's lines that count: a lone closer, a function header or a case pattern is no work."""
    if first == last:
        s = lines[first - 1]
        if CLOSERS.match(s) or FUNC.match(s) or PATTERN.match(s):
            return 0
    return last - first + 1


def main():
    args = sys.argv[1:]
    if not args:
        sys.exit(__doc__)
    tdir, minimum, listing = args[0], None, None
    if '--min' in args:
        minimum = float(args[args.index('--min') + 1])
    if '--list' in args:
        listing = args[args.index('--list') + 1]
    hits = {}
    rx = re.compile(r'^\++([^:]+):(\d+): ')
    # a test's copy of the repo (migrate, releases) counts for the file it copied
    own = re.compile(r'(?:^|/)(bin/flarmony|lib/[0-9][0-9]-[^/]+\.sh)$')
    for name in os.listdir(tdir):
        if not name.startswith('trace.'):
            continue
        with open(os.path.join(tdir, name), encoding='utf-8', errors='replace') as f:
            for l in f:
                m = rx.match(l)
                if m:
                    o = own.search(m.group(1))
                    hits.setdefault(o.group(1) if o else m.group(1), set()).add(int(m.group(2)))
    files = [os.path.join(ROOT, 'bin', 'flarmony')] + sorted(
        os.path.join(ROOT, 'lib', f) for f in os.listdir(os.path.join(ROOT, 'lib')) if f.endswith('.sh'))
    tot_all = tot_hit = 0
    rows, missed = [], []
    for path in files:
        lines, sts = statements(path)
        h = hits.get(os.path.relpath(path, ROOT), set())
        a = c = 0
        for first, last in sts:
            k = counted(lines, first, last)
            if not k:
                continue
            a += k
            if any(first <= x <= last for x in h):
                c += k
            else:
                missed.append('%s:%d-%d' % (os.path.relpath(path, ROOT), first, last))
        tot_all += a; tot_hit += c
        rows.append((os.path.relpath(path, ROOT), c, a))
    for name, c, a in rows:
        print('C|%s|%d|%d|%.1f' % (name, c, a, 100.0 * c / a if a else 100.0))
    pct = 100.0 * tot_hit / tot_all if tot_all else 100.0
    print('C|total|%d|%d|%.1f' % (tot_hit, tot_all, pct))
    if listing:
        with open(listing, 'w') as f:
            f.write('\n'.join(missed) + '\n')
    if minimum is not None and pct < minimum:
        print('coverage %.1f%% is under %.1f%%' % (pct, minimum), file=sys.stderr)
        sys.exit(1)


if __name__ == '__main__':
    main()
