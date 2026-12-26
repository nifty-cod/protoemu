#!/usr/bin/env python3
"""Constrained-random program generator for protoemu-solo.
Generates valid programs from isa.json and outputs them as C arrays
for the lockstep harness, or as .pe files for the assembler.
"""
import json, os, random, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ISA_PATH = os.path.join(HERE, "..", "isa.json")
with open(ISA_PATH) as f:
    ISA = json.load(f)

OPCODES = {o["mn"]: o["op"] for o in ISA["opcodes"]}

def gen_program(seed, length=32):
    """Generate a random but structurally valid program."""
    random.seed(seed)
    prog = []
    labels = {}
    
    for i in range(length):
        op = random.randint(0, 15)
        w = op << 12
        
        if op == 0:  # SET p,v — valid output pin
            pin = 8 + random.randint(0, 7)
            w |= (pin << 7) | random.randint(0, 1)
        elif op == 1:  # OUTD p — valid output pin
            pin = 8 + random.randint(0, 7)
            w |= pin << 7
        elif op == 2:  # IND p — input pin
            pin = random.randint(0, 7)
            w |= pin << 7
        elif op == 3:  # WAIT p,mode
            pin = random.randint(0, 7)
            mode = random.randint(0, 3)
            w |= (pin << 7) | mode
        elif op == 4:  # DLY n (1-100)
            w |= 1 + random.randint(0, 99)
        elif op == 5:  # JMP addr
            w |= random.randint(0, min(i, 31))
        elif op == 6:  # DJNZ addr
            w |= random.randint(0, min(i, 31))
        elif op == 7:  # JP p,v,addr
            pin = random.randint(0, 7)
            v = random.randint(0, 1)
            addr = random.randint(0, min(i, 31))
            w |= (pin << 7) | (v << 6) | addr
        elif op == 8:  # LDX imm
            w |= random.randint(1, 255)
        elif op == 9:  # LOAD P|M,imm
            dst = random.randint(0, 1)
            w |= (dst << 8) | random.randint(0, 255)
        elif op == 10:  # PULL
            pass
        elif op == 11:  # PUSH
            pass
        elif op == 12:  # MATCH
            pass
        elif op == 13:  # GLITCH p,n
            pin = 8 + random.randint(0, 7)
            n = random.randint(0, 15)
            w |= (pin << 7) | n
        elif op == 14:  # HALT
            pass
        else:  # NOP
            pass
        
        prog.append(w)
    
    # Ensure program terminates: insert HALT near the end
    halt_pos = 20 + random.randint(0, min(10, length - 21))
    prog[halt_pos] = 0xE000
    
    return prog

def to_c_array(prog, name="rand_prog"):
    lines = [f"static const uint16_t {name}[] = {{"]
    for i, w in enumerate(prog):
        lines.append(f"  /*{i:2d}*/ 0x{w:04X},")
    lines.append("};")
    return "\n".join(lines)

def to_pe(prog, seed):
    lines = [f"; Auto-generated fuzz program (seed={seed})"]
    op_names = ["SET","OUTD","IND","WAIT","DLY","JMP","DJNZ","JP",
                "LDX","LOAD","PULL","PUSH","MATCH","GLITCH","HALT","NOP"]
    for i, w in enumerate(prog):
        op = w >> 12
        lines.append(f"  ; {i:02d}: 0x{w:04X}  {op_names[op]}")
    return "\n".join(lines)

if __name__ == "__main__":
    seeds = [int(a) for a in sys.argv[1:]] or list(range(5))
    for seed in seeds:
        prog = gen_program(seed)
        print(f"// Seed {seed}")
        print(to_c_array(prog, f"fuzz_prog_{seed}"))
        print()
    
    # Also write .pe files
    os.makedirs(os.path.join(HERE, "..", "firmware", "fuzz"), exist_ok=True)
    for seed in seeds:
        prog = gen_program(seed)
        path = os.path.join(HERE, "..", "firmware", "fuzz", f"seed_{seed}.pe")
        with open(path, "w") as f:
            f.write(to_pe(prog, seed))
        print(f"Wrote {path}")
