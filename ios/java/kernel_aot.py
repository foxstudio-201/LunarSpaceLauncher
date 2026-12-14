"""Translate ONLY Xyo's five straight-line Java kernels to inline C at build time.
Reject unknown instructions. Clang then compiles them for the target ISA.
"""
import re
import subprocess
from pathlib import Path

TYPES = {"int":"int32_t","long":"uint64_t","double":"double"}
OPS = {"dmul":"*","dadd":"+","dsub":"-","ddiv":"/","lmul":"*","ladd":"+","land":"&"}
METHODS = {"fade","mix","next","offset","distance"}

def translate(assembly):
    result = ["// Generated from Xyo KernelMath.class. Do not edit."]
    seen = {}
    active = False
    for line in assembly.splitlines():
        header = re.fullmatch(r"  static (\w+) (\w+)\((.*)\);",line)
        if header:
            ret, name, params = header.groups()
            if active or name not in METHODS or name in seen:
                raise ValueError(line)
            params = params.split(", ")
            i, args, local, stack = 0, [], {}, []
            active = True
            for param in params:
                local[i] = "v"+str(i)
                args.append(TYPES[param]+" "+local[i])
                i += 1 if param=="int" else 2
            result.append(f"static inline {TYPES[ret]} Xyo{name.title()}("+",".join(args)+"){")
            continue
        if not active or not line.strip() or line.strip()=="Code:":
            continue
        instruction = re.fullmatch(r"\s+\d+:\s+(\w+)\s*(.*)",line)
        if not instruction:
            raise ValueError(line)
        op, operand = instruction.groups()
        if re.fullmatch(r"[ild]load(_[0-3])?",op):
            stack.append(local[int(operand or op[-1])])
        elif op in ("lstore","dstore"):
            slot = int(operand)
            if slot in local:
                raise ValueError(line)
            local[slot] = "v"+str(slot)
            result.append("    "+("double" if op=="dstore" else "uint64_t")+" "+local[slot]+"="+stack.pop()+";")
        elif op=="ldc2_w":
            kind,value = operand.split("// ")[1].split()
            if not re.fullmatch(r"[0-9]+(\.[0-9]+)?[dl]",value):
                raise ValueError(line)
            stack.append(value[:-1] if kind=="double" else "UINT64_C("+value[:-1]+")")
        elif op=="bipush":
            stack.append(str(int(operand)))
        elif op=="i2l":
            stack.append("((uint64_t)(int64_t)"+stack.pop()+")")
        elif op=="l2d" and stack[-1].endswith("&UINT64_C(1023))"):
            # Proven non-negative by a mask. Never cast arbitrary Java longs as unsigned doubles.
            stack.append("((double)"+stack.pop()+")")
        elif op=="lushr":
            shift = int(stack.pop()) & 63
            stack.append("("+stack.pop()+">>"+str(shift)+")")
        elif op in OPS:
            b,a = stack.pop(),stack.pop()
            stack.append("("+a+OPS[op]+b+")")
        elif op=="invokestatic":
            target = operand.split("// Method ")[1].split(":")[0]
            n = seen[target]
            args = stack[-n:]
            del stack[-n:]
            stack.append("Xyo"+target.title()+"("+",".join(args)+")")
        elif op in ("dreturn","lreturn") and len(stack)==1:
            result.append("    return "+stack.pop()+";\n}")
            active = False
            seen[name] = len(params)
        else:
            raise ValueError("Unsupported AOT instruction "+line)
    if active or set(seen)!=METHODS:
        raise ValueError("Incomplete Xyo math kernels")
    return "\n".join(result)+"\n"

def prepare(work,javac):
    src=Path(__file__).with_name("KernelMath.java")
    tmp="-J-Djava.io.tmpdir="+str(work)
    subprocess.run([str(javac),tmp,"--release","8","-d",str(work),str(src)],check=True)
    assembly=subprocess.check_output([str(javac.with_name("javap.exe")),tmp,"-J-Duser.language=en",
                                      "-c",str(work/"KernelMath.class")],text=True)
    (work/"KernelMath.inc").write_text(translate(assembly),encoding="ascii",newline="\n")
