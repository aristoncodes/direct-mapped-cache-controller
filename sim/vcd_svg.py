import sys, html
VCD, OUT = sys.argv[1], sys.argv[2]
WANT = ["clk", "rst", "req", "ready", "cm_mem_req", "cm_mem_ready", "state_reg", "hit"]
ids, scope, names = {}, [], {}
t0 = 0
lines = open(VCD).read().split("\n")
i = 0
# header
while i < len(lines):
    ln = lines[i].split(); i += 1
    if not ln: continue
    if ln[0] == "$scope": scope.append(ln[2])
    elif ln[0] == "$upscope": scope.pop()
    elif ln[0] == "$var":
        width, code, name = int(ln[2]), ln[3], ln[4]
        path = ".".join(scope)
        if name in WANT and (name != "hit" or "u_array" in path or "dut" in path):
            key = f"{path}.{name}"
            if key not in names:
                names[key] = (code, width)
    elif ln[0] == "$enddefinitions": break
# pick preferred paths
want = {}
for key, (code, width) in names.items():
    base = key.split(".")[-1]
    if base in ("clk", "rst", "req", "ready") and "tb_cache_directed" in key and key.count(".") == 1:
        want.setdefault(base, (code, width, key))
    if base in ("cm_mem_req", "cm_mem_ready") and key.count(".") == 2:
        want.setdefault(base, (code, width, key))
    if base == "state_reg" and "u_controller" in key:
        want.setdefault(base, (code, width, key))
    if base == "hit" and "u_array" in key:
        want.setdefault(base, (code, width, key))
order = [k for k in ["clk","rst","req","ready","cm_mem_req","cm_mem_ready","state_reg","hit"] if k in want]
code2sig = {}
for k in order:
    code2sig.setdefault(want[k][0], []).append(k)
changes = {k: [] for k in order}
time = 0
state = {}
LIMIT = int(sys.argv[3]) if len(sys.argv) > 3 else 400000  # ps window end
for ln in lines[i:]:
    if not ln: continue
    c = ln[0]
    if c == "#":
        time = int(ln[1:])
        if time > LIMIT: break
    elif c in "01xzXZ" and len(ln) >= 2 and ln[1:] in code2sig:
        for k in code2sig[ln[1:]]: changes[k].append((time, ln[0]))
    elif c == "b":
        parts = ln[1:].split()
        if len(parts) == 2 and parts[1] in code2sig:
            for k in code2sig[parts[1]]: changes[k].append((time, int(parts[0], 2) if set(parts[0]) <= set("01") else -1))
# draw
W, ROW, LEFT, TOP = 1100, 34, 150, 30
T_END = LIMIT
def x(t): return LEFT + (W - LEFT - 20) * t / T_END
rows = []
svg = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{TOP+ROW*len(order)+40}" font-family="monospace" font-size="12">',
       '<rect width="100%" height="100%" fill="white"/>']
for r, k in enumerate(order):
    y = TOP + r * ROW
    svg.append(f'<text x="5" y="{y+18}">{html.escape(k)}</text>')
    ch = changes[k]
    if not ch: continue
    last_t, last_v = 0, ch[0][1] if ch[0][0] == 0 else 0
    pts = []
    prev = None
    for t, v in ch:
        if prev is not None:
            pts.append((prev[0], prev[1], t))
        prev = (t, v)
    pts.append((prev[0], prev[1], T_END))
    for t0_, v, t1 in pts:
        if k in ("state_reg", "hit"):
            label = str(v) if v != -1 else "?"
            svg.append(f'<rect x="{x(t0_):.1f}" y="{y+4}" width="{max(1,x(t1)-x(t0_)):.1f}" height="18" fill="#eef" stroke="#557"/>')
            svg.append(f'<text x="{x(t0_)+3:.1f}" y="{y+17}">{label}</text>')
        else:
            yy = y + 22 if v == "0" or v == 0 else y + 6
            svg.append(f'<line x1="{x(t0_):.1f}" y1="{yy}" x2="{x(t1):.1f}" y2="{yy}" stroke="#222" stroke-width="2"/>')
    for t, v in ch:
        if k not in ("state_reg","hit"):
            yy = y+22 if v in ("0",0) else y+6
            svg.append(f'<line x1="{x(t):.1f}" y1="{y+6}" x2="{x(t):.1f}" y2="{y+22}" stroke="#222"/>')
svg.append(f'<text x="{LEFT}" y="{TOP+ROW*len(order)+20}">time 0 .. {T_END} ps (timescale 1ps)</text>')
svg.append('</svg>')
open(OUT, "w").write("\n".join(svg))
print("signals:", {k: want[k][2] for k in order})
print("changes per signal:", {k: len(changes[k]) for k in order})
