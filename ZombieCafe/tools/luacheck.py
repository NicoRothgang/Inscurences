import re, sys, pathlib

def tokenize(src):
    toks = []
    i = 0; n = len(src); line = 1
    while i < n:
        c = src[i]
        if c == '\n':
            line += 1; i += 1; continue
        if c in ' \t\r':
            i += 1; continue
        if src.startswith('--', i):
            m = re.match(r'--\[(=*)\[', src[i:])
            if m:
                close = ']' + m.group(1) + ']'
                j = src.find(close, i)
                if j < 0: return toks, f"unclosed long comment line {line}"
                line += src[i:j].count('\n'); i = j + len(close); continue
            j = src.find('\n', i); i = n if j < 0 else j; continue
        m = re.match(r'\[(=*)\[', src[i:])
        if m:
            close = ']' + m.group(1) + ']'
            j = src.find(close, i)
            if j < 0: return toks, f"unclosed long string line {line}"
            line += src[i:j].count('\n'); toks.append(('str', 'S', line)); i = j + len(close); continue
        if c in '"\'`':
            j = i + 1
            while j < n and src[j] != c:
                if src[j] == '\\': j += 1
                if j < n and src[j] == '\n':
                    return toks, f"newline in string line {line}"
                j += 1
            toks.append(('str', 'S', line)); i = j + 1; continue
        m = re.match(r'[A-Za-z_][A-Za-z0-9_]*', src[i:])
        if m:
            toks.append(('id', m.group(0), line)); i += len(m.group(0)); continue
        m = re.match(r'0x[0-9a-fA-F_]+|\d[\d_]*(\.\d+)?([eE][+-]?\d+)?', src[i:])
        if m:
            toks.append(('num', m.group(0), line)); i += len(m.group(0)); continue
        for op in ('...', '..=', '==', '~=', '<=', '>=', '..', '::', '->', '+=', '-=', '*=', '/=', '//'):
            if src.startswith(op, i):
                toks.append(('op', op, line)); i += len(op); break
        else:
            toks.append(('op', c, line)); i += 1
    return toks, None

EXPR_PREV = {'=', '(', ',', 'return', '{', '..', 'and', 'or', 'not', '==', '~=', '<', '>', '<=', '>=', '+', '-', '*', '/', '[', 'then', 'else', '..=', '+=', '-=', 'in', '%', '^', '//'}

def check(path):
    src = pathlib.Path(path).read_text()
    toks, err = tokenize(src)
    if err: return [err]
    errors = []
    stack = []
    paren = []
    pairs = {')': '(', ']': '[', '}': '{'}
    ifexpr_depth = []  # track expression-ifs awaiting else
    for k, (t, v, line) in enumerate(toks):
        prev = toks[k-1][1] if k > 0 else None
        prevtype = toks[k-1][0] if k > 0 else None
        if t == 'op' and v in '([{':
            paren.append((v, line))
        elif t == 'op' and v in ')]}':
            if not paren or paren[-1][0] != pairs[v]:
                errors.append(f"bracket mismatch {v} line {line}")
            else:
                paren.pop()
        if t != 'id': continue
        if v == 'function':
            stack.append(('function', line))
        elif v == 'if':
            # expression if?
            isexpr = prev in EXPR_PREV and not (prev in ('then', 'else') and False)
            # statement-if after 'then'/'else' keyword is statement context
            if prev in ('then', 'else', 'do'):
                isexpr = False
            if isexpr:
                pass
            else:
                stack.append(('if', line))
        elif v in ('do',):
            stack.append(('do', line))
        elif v == 'repeat':
            stack.append(('repeat', line))
        elif v == 'until':
            if not stack or stack[-1][0] != 'repeat':
                errors.append(f"until without repeat line {line}")
            else: stack.pop()
        elif v == 'end':
            if not stack:
                errors.append(f"extra end line {line}")
            else:
                stack.pop()
    for kind, line in stack:
        errors.append(f"unclosed {kind} from line {line}")
    for b, line in paren:
        errors.append(f"unclosed {b} line {line}")
    return errors

bad = 0
for p in sys.argv[1:]:
    e = check(p)
    if e:
        bad += 1
        print(p); [print("   ", x) for x in e[:6]]
print("files with problems:", bad, "of", len(sys.argv) - 1)
