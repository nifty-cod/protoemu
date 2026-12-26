#!/usr/bin/env python3
"""protoemu-solo assembler v0.2 — all 16 opcodes, timing proof, coverage report."""
import json, os, re, struct, sys

HERE = os.path.dirname(os.path.abspath(__file__))
for p in ("isa.json", os.path.join(HERE, "..", "isa.json")):
    if os.path.exists(p):
        ISA = json.load(open(p)); break
else:
    sys.exit("isa.json not found")
OP = {o["mn"]: o["op"] for o in ISA["opcodes"]}
OP_REV = {v: k for k, v in OP.items()}

WAIT_MODES = {"low": 0, "high": 1, "rise": 2, "fall": 3, "0": 0, "1": 1, "2": 2, "3": 3}

def parse_int(tok: str) -> int:
    t = tok.strip().rstrip(',').replace('_', '')
    try:
        return int(t, 0)
    except ValueError:
        return int(t, 10)

def parse(src):
    prog, labels = [], {}
    for raw in src.splitlines():
        line = raw.split(";")[0].strip()
        if not line:
            continue
        m = re.match(r"([A-Za-z_]\w*):\s*(.*)", line)
        label = None
        if m:
            label, line = m.group(1), m.group(2).strip()
        if label:
            labels[label] = len(prog)
        if line:
            parts = [t.strip() for t in re.split(r"[\s,]+", line) if t.strip()]
            prog.append({"mn": parts[0].upper(), "a": parts[1:], "src": line})
    return prog, labels

def encode(prog, labels):
    out = []
    for l in prog:
        mn, a = l["mn"], l["a"]
        if mn == "SET":
            w = OP["SET"] << 12 | parse_int(a[0]) << 7 | (parse_int(a[1]) & 1)
        elif mn in ("OUTD", "IND"):
            w = OP[mn] << 12 | parse_int(a[0]) << 7
        elif mn == "WAIT":
            mode = WAIT_MODES.get(a[1].lower(), parse_int(a[1]))
            w = OP["WAIT"] << 12 | parse_int(a[0]) << 7 | (mode & 3)
        elif mn == "DLY":
            w = OP["DLY"] << 12 | (parse_int(a[0]) & 0xFFF)
        elif mn == "JMP":
            w = OP["JMP"] << 12 | (labels[a[0]] & 63)
        elif mn == "DJNZ":
            w = OP["DJNZ"] << 12 | (labels[a[0]] & 63)
        elif mn == "JP":
            w = OP["JP"] << 12 | parse_int(a[0]) << 7 | (parse_int(a[1]) & 1) << 6 | (labels[a[2]] & 63)
        elif mn == "LDX":
            w = OP["LDX"] << 12 | (parse_int(a[0]) & 0xFF)
        elif mn == "LOAD":
            dst = 1 if a[0].upper() == "M" else 0
            w = OP["LOAD"] << 12 | dst << 8 | (parse_int(a[1]) & 0xFF)
        elif mn in ("PULL", "PUSH", "MATCH", "HALT", "NOP"):
            w = OP[mn] << 12
        elif mn == "GLITCH":
            w = OP["GLITCH"] << 12 | parse_int(a[0]) << 7 | ((parse_int(a[1]) - 1) & 0xF)
        else:
            sys.exit(f"unknown mnemonic: {mn}")
        out.append(w)
    return out

def cost(w):
    op = w >> 12
    return (w & 0xFFF) if op == OP["DLY"] else 1

def check_timing(prog, hz=60e6):
    """Static walk: unroll DJNZ loops via last LDX, report pin-write gaps."""
    t, pc, x, guard = 0, 0, None, 0
    writes = []  # (tick, pin, opcode)
    while pc < len(prog) and guard < 200000:
        guard += 1
        w, op = prog[pc], prog[pc] >> 12
        if op == OP["LDX"]:
            x = w & 0xFF
        elif op == OP["DJNZ"]:
            if x is None or x == 0:
                pc += 1
            else:
                x -= 1; pc = w & 63
            t += 1; continue
        elif op == OP["JMP"]:
            t += 1; pc = w & 63; continue
        if op in (OP["SET"], OP["OUTD"]):
            writes.append((t, (w >> 7) & 0x1F, op))
        t += cost(w); pc += 1
    print(f"  static walk: {t} ticks, {len(writes)} pin writes")
    by_pin = {}
    for tt, p, op in writes:
        by_pin.setdefault(p, []).append((tt, op))
    for p, ts in sorted(by_pin.items()):
        outs = [tt for tt, op in ts if op == OP["OUTD"]]
        sets = [tt for tt, op in ts if op == OP["SET"]]
        gaps_out = [b - a for a, b in zip(outs, outs[1:])]
        if gaps_out:
            bit = max(set(gaps_out), key=gaps_out.count)
            print(f"  pin {p}: OUTD gap {bit} ticks -> {hz/bit:.0f} bps "
                  f"({(hz/bit - 115200)/115200*100:+.3f}% vs 115200)")
        if sets:
            gaps_set = [b - a for a, b in zip(sets, sets[1:])]
            if gaps_set:
                print(f"  pin {p}: SET gap {min(gaps_set)}-{max(gaps_set)} ticks")

def coverage_report(prog):
    """Report which opcodes are used in the program."""
    used = set()
    for w in prog:
        used.add(w >> 12)
    print(f"  opcodes used: {sorted(OP_REV[op] for op in used)}")
    print(f"  coverage: {len(used)}/16 opcodes")

if __name__ == "__main__":
    args = sys.argv[1:]
    if not args:
        sys.exit("usage: assembler.py <file.pe> [-o out.bin] [--check-timing] [--emit-c]")
    src_path = args[0]
    prog, labels = parse(open(src_path).read())
    words = encode(prog, labels)
    for i, (w, l) in enumerate(zip(words, prog)):
        print(f"  {i:02d}: {w:04X}  {l['src']}")
    if "-o" in args:
        out = args[args.index("-o") + 1]
        open(out, "wb").write(b"".join(struct.pack("<H", w) for w in words))
        print(f"  -> {out} ({len(words)} instructions)")
    if "--emit-c" in args:
        print("const uint16_t prog[] = {")
        print(",\n".join(f"    0x{w:04X}" for w in words))
        print("};")
    if "--check-timing" in args:
        check_timing(words)
    coverage_report(words)
