"""Generate offsets for the narrow, in-memory math adapters. Emits no game code.
Run with a local copy of the verified vanilla 1.21.1 client. Not needed by the app build.
"""
from pathlib import Path
import hashlib
import struct
import sys
import zipfile

def u2(n):
    return struct.pack(">H", n)

def utf8(value):
    raw = value.encode("ascii")
    return b"\1"+u2(len(raw))+raw

def inspect(data):
    assert data[:4] == b"\xca\xfe\xba\xbe"
    pos = 8

    def take():
        nonlocal pos
        pos += 2
        return struct.unpack_from(">H",data,pos-2)[0]

    pool = {}
    refs = {}
    size = take()
    i = 1
    while i < size:
        kind = data[pos]
        pos += 1
        if kind == 1:
            count = take()
            pool[i] = data[pos:pos+count].decode("utf-8","replace")
            pos += count
        elif kind in (9,10,11,12):
            refs[i] = kind, take(), take()
        else:
            pos += {3:4,4:4,5:8,6:8,7:2,8:2,15:3,16:2,17:4,18:4,19:2,20:2}[kind]
            i += int(kind in (5,6))
        i += 1
    boundary = pos
    take()
    this = take()
    take()
    count = take()
    pos += 2*count
    methods = {}
    for table in ("field","method"):
        for _ in range(take()):
            take()
            key = pool[take()], pool[take()]
            for _ in range(take()):
                attr = pool[take()]
                length = struct.unpack_from(">I",data,pos)[0]
                if table=="method" and attr=="Code":
                    methods[key] = (pos,pos+4+length)
                pos += 4+length
    fields = {}
    for idx,(kind,cls,info) in refs.items():
        if kind==9 and cls==this:
            _,n,t = refs[info]
            fields[pool[n],pool[t]] = idx
    return boundary,size,methods,fields

def method_ref(base,dest):
    return (utf8("studio/xyo/launcher/Arm64Math")+b"\7"+u2(base)+
             utf8(dest[0])+utf8(dest[1])+b"\x0c"+u2(base+2)+u2(base+3)+
             b"\x0a"+u2(base+1)+u2(base+4))


def adapter(data,method,dest,arguments,ret,stack):
    cp_end,base,methods,fields = inspect(data)
    head,tail = methods[method]
    extra = method_ref(base,dest)
    # Load primitive arguments from the original method. No jumps or new locals.
    code = arguments(fields)+b"\xb8"+u2(base+5)+ret
    slots = struct.unpack_from(">H",data,head+6)[0]
    body = u2(stack)+u2(slots)+struct.pack(">I",len(code))+code+bytes(4)
    return cp_end,base,extra,head,tail,struct.pack(">I",len(body))+body

def noise(fields):
    # permutation, x+originX, y+originY, z+originZ, scale and y limit
    values = b"\x2a\xb4"+u2(fields["e","[B"])
    for arg,field in [(1,"a"),(3,"b"),(5,"c")]:
        values += bytes([0x18,arg,0x2a,0xb4])+u2(fields[field,"D"])+b"\x63"
    return values+bytes([0x18,7,0x18,9])

def perlin(fields):
    # Vanilla octave array, amplitude list, initial frequency and multiplier.
    keys=(("b","[Leof;"),("d","Lit/unimi/dsi/fastutil/doubles/DoubleList;"),("f","D"),("e","D"))
    values=b"".join(b"\x2a\xb4"+u2(fields[key]) for key in keys)
    return values+b"".join(bytes([0x18,i]) for i in (1,3,5,7,9))+bytes([0x15,11])

def distance(_):
    return bytes([0x1e,0x1c,0x1d,0x15,4,0x18,5,0x18,7,0x18,9])

def boxes(fields):
    values=b"".join(b"\x2a\xb4"+u2(fields[key,"D"]) for key in "abcdef")
    return values+b"".join(bytes([0x18,i]) for i in (1,3,5,7,9,11))

def climate(fields):
    return b"\x2a\xb4"+u2(fields["a","[Ldef$b;"])+b"\x2b"

def particles(data):
    # Visual-only client random display ticks. No changes to server ticks or chunk data.
    boundary,base,methods,_ = inspect(data)
    first,end = methods["b","(III)V"]
    start = first+12+29
    assert data[start:start+3]==b"\x11"+u2(667) and start+3<end
    return boundary,base,b"",start+1,start+3,u2(32)

def keyframes(data):
    # Leave the original ticker, frame lengths and keyframe uploads intact.
    boundary,base,methods,_ = inspect(data)
    first,end = methods["a","(IILgqf$d;)V"]
    code = struct.pack(">IHHIBHH",13,0,4,1,0xb1,0,0)
    return boundary,base,b"",first,end,code

def callsite(method,offset,expected,dest,before=b"",after=b""):
    def plan(data):
        cp_end,base,methods,_ = inspect(data)
        code,end = methods[method]
        start = code+12+offset
        length = len(expected)
        assert start+length<=end and data[start:start+length]==expected
        body = before+b"\xb8"+u2(base+5)+after
        assert len(body)==length
        return cp_end,base,method_ref(base,dest),start,start+length,body
    return plan

PLANS = {
    # Track the tick index passed to the existing catch-up loop. Its bound stays min(10, delta).
    "fgo": callsite(("c","(Z)V"),149,bytes.fromhex("10 0a 1d b8 08 b2"),
                    ("tickWindow","(II)I"),before=bytes.fromhex("59 00 1d")),
    "gqk": callsite(("d","()V"),34,bytes.fromhex("b9 01 69 01 00"),
                    ("tickSprite","(Ljava/lang/Object;)V"),after=bytes(2)),
    "gqf$d": callsite(("a","(II)V"),114,bytes.fromhex("b6 00 40"),
                      ("upload","(Ljava/lang/Object;III)V")),
    "ewx": (("a","(DDDDDD)Z"),("overlap","(DDDDDDDDDDDD)Z"),boxes,b"\xac",24),
    "def$e$b": (("a","([J)J"),("climate","([Ljava/lang/Object;[J)J"),climate,b"\xad",2),
    "ddy": (("a","(JIIIDDD)D"),("distance","(JIIIDDD)D"),distance,b"\xaf",11),
    "fzf": particles,
    "gqf$c": keyframes,
    "eoi": (("a","(DDDDDZ)D"),("perlin","([Ljava/lang/Object;Ljava/lang/Object;DDDDDDDZ)D"),perlin,b"\xaf",17),
    "eof": (("a","(DDDDD)D"),("noise","([BDDDDD)D"),noise,b"\xaf",11),
}

def generate(client):
    assert hashlib.sha1(Path(client).read_bytes()).hexdigest()=="30c73b1c5da787909b2f73340419fdf13b9def88"
    def array(buf):
        return "{"+(",".join(str(n) for n in buf) or "0")+"}"
    lines = ["// Generated by aot_plan.py. Class fingerprints and original Xyo adapter code only."]
    with zipfile.ZipFile(client) as jar:
        for name,rule in PLANS.items():
            raw = jar.read(name+".class")
            cp,base,extra,start,end,body = rule(raw) if callable(rule) else adapter(raw,*rule)
            assert len(extra)<=160 and len(body)<=112 and cp<=start<end<=len(raw)
            lines.extend([f'{{"{name}",{len(raw)},{cp},{base},{start},{end},{len(extra)},{len(body)},',
                          array(hashlib.sha256(raw).digest())+",",array(extra)+",",array(body)+"},"])
    return "\n".join(lines)+"\n"

if __name__ == "__main__":
    output = Path(__file__).with_name("AOTPlan.inc")
    generated = generate(sys.argv[1])
    if "--check" in sys.argv:
        assert output.read_text(encoding="ascii")==generated
    else:
        output.write_text(generated,encoding="ascii",newline="\n")
