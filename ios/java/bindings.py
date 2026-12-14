"""Build an immutable JNI registration table for the pinned LWJGL iOS libraries."""
import hashlib
from pathlib import Path
import struct
import subprocess
import zipfile
import re

MODULES = {
    "lwjgl": "9cce29844cb81adaee40a0e4b590d366f9014a88e6605c9cc503c881add636c9",
    "lwjgl-opengl": "cc7659d18fff6cda2a635454e5f9549a9bdac2070d84f7a3d80473e3f1db6b7d",
    "lwjgl-openal": "3e8a3727f011470906e953f1f1857d8c07243cdb92fb57fdde01a6d3dfe51c1d",
    "lwjgl-stb": "59287bc2c6b398819c410b436c754ac342c6ca86f86d3cd9171528ce39ef68b2",
    "lwjgl-tinyfd": "2a1ddbc5725950741a3bcc20561ce0ee15b0a0291aace3a334cb08c4942dad19",
}


def methods(data):
    # JVM ClassFile structure, constant pool and native ACC flags.
    pos = 8
    def u2():
        nonlocal pos
        value = struct.unpack_from(">H",data,pos)[0]
        pos += 2
        return value
    cp = {}
    n = u2()
    i = 1
    widths = {3:4,4:4,5:8,6:8,7:2,8:2,9:4,10:4,11:4,12:4,15:3,16:2,17:4,18:4,19:2,20:2}
    while i < n:
        kind = data[pos]
        pos += 1
        if kind == 1:
            size = u2()
            cp[i] = data[pos:pos+size].decode("utf8","replace")
            pos += size
        else:
            pos += widths[kind]
            if kind in (5,6):
                i += 1
        i += 1
    pos += 6
    interfaces = u2()
    pos += interfaces*2
    for table in ("field","method"):
        for _ in range(u2()):
            flags,name,sig = u2(),u2(),u2()
            if table=="method" and flags & 256:
                yield cp[name], cp[sig]
            for _ in range(u2()):
                pos += 2
                size = struct.unpack_from(">I",data,pos)[0]
                pos += 4+size


def mangle(text):
    return re.sub(r"[^0-9a-zA-Z]",lambda m: {
        "/":"_","_":"_1",";":"_2","[":"_3"}.get(m[0],f"_0{ord(m[0]):04x}"), text)


def prepare(work,revision):
    out=work/"ios-libraries"
    lines=[]
    for module,digest in MODULES.items():
        path="JavaApp/libs/lwjgl/"+module+".jar"
        file=work/"Amethyst"/path
        if not file.exists():
            file=out/(module+".jar")
            if not file.exists():
                url=f"https://raw.githubusercontent.com/AngelAuraMC/Amethyst-iOS/{revision}/{path}"
                subprocess.run(["curl","-fsSL","--proto","=https","--retry","2",url,"-o",str(file)],check=True)
        if hashlib.sha256(file.read_bytes()).hexdigest()!=digest:
            raise ValueError("Unexpected LWJGL classes: "+module)
        if file.parent!=out:
            (out/file.name).write_bytes(file.read_bytes())
        if module=="lwjgl-openal":
            continue
        lib="lib"+module.replace("-","_")+".dylib"
        with zipfile.ZipFile(file) as z:
            for name in sorted(z.namelist()):
                if not name.startswith("org/lwjgl/") or not name.endswith(".class"):
                    continue
                if any(x in name for x in ["/linux/","/windows/","/freebsd/"]):
                    continue
                cls=name[:-6]
                for method,sig in methods(z.read(name)):
                    args=sig[1:sig.index(")")]
                    symbol="Java_"+mangle(cls)+"_"+mangle(method)
                    long=symbol+"__"+mangle(args)
                    lines.append('{"%s","%s","%s","%s","%s","%s"},' %
                                 (lib,cls.replace("/","."),method,sig,symbol,long))
    if len(lines)<1800:
        raise ValueError("Incomplete LWJGL binding table")
    (work/"bindings.inc").write_text("\n".join(lines)+"\n",encoding="ascii")
