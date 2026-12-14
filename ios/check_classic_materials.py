"""Check the host's classic terrain transform against every color variant in graphics.zip."""
from collections import Counter
from hashlib import sha256
import json
from pathlib import Path
import re
from zipfile import ZipFile

from bedrock_resources import REFERENCE
from game_recovery_progress import OUTPUT, read, replace


def require(condition, detail):
    if not condition:
        raise ValueError("Unexpected classic vertex program: " + detail)


def verify_shader(src, instanced):
    attrs = re.findall(r"(\w+) (\w+) \[\[attribute\((\d+)\)\]\]", src)
    inputs = [("float4","a_color0","0"), ("float3","a_position","1"),
              ("float2","a_texcoord0","2"), ("float2","a_texcoord1","3")]
    if instanced:
        inputs += [("float4",f"i_data{i+1}",str(4+i)) for i in range(3)]
    require(attrs == inputs, "vertex attributes")
    require("constant _Global& _mtl_u [[buffer(0)]]" in src, "vertex binding")
    block = re.search(r"struct _Global\s*\{([^}]+)\};", src)
    require(block, "missing constants")
    offsets = {}
    size = 0
    for line in block[1].strip().splitlines():
        member = re.fullmatch(r"(float4x4|float4) (\w+)(?:\[(\d+)\])?;",line.strip())
        require(member, "unsupported member")
        offsets[member[2]] = size
        size += int(member[3] or "1") * (64 if member[1]=="float4x4" else 16)
    expected = {"ViewPositionAndTime":0, "u_view":48, "FogColor":128,
                "FogAndDistanceControl":144, "u_viewRect":304, "u_model":320, "u_proj":784}
    require(size==992 and all(offsets.get(k)==n for k,n in expected.items()), "constants")
    if not instanced:
        require("_mtl_u.u_model[0] * float4(in.a_position, 1.0)" in src,"model")
        return
    transform = re.search(r"(\w+) \* float4\(in\.a_position, 1\.0\)",src)
    rows = {int(n):name for name,n in re.findall(r"float4 (\w+) = in\.i_data([123]);",src)}
    require(transform and len(rows)==3, "instance transform")
    for col,field in enumerate("xyzw"):
        values = ", ".join(rows[r]+"."+field for r in [1,2,3])
        tail = "1.0" if col==3 else "0.0"
        require(f"{transform[1]}[{col}] = float4({values}, {tail});" in src,"instance matrix")


def main():
    require(read(OUTPUT/"graphics.json")["source_sha256"]==REFERENCE,"unrecognized archive")
    checked = Counter()
    programs = set()
    with ZipFile(OUTPUT/"graphics.zip") as archive:
        materials = json.loads(archive.read("materials.json"))
        chunk, = [m for m in materials if m["asset"]=="data/renderer/materials/RenderChunk.material.bin"]
        for group in chunk["passes"]:
            if group["pass"] not in {"Opaque","Transparent","AlphaTest"}:
                continue
            for variant in group["variants"]:
                mode = variant["flags"]["Instancing"]
                require(mode in {"On","Off"}, "unknown flag")
                name, = [s["path"] for s in variant["stages"] if s["type"]=="Vertex" and s["platform"]=="Metal"]
                blob = archive.read(name)
                require(sha256(blob).hexdigest()==Path(name).stem,"source checksum")
                verify_shader(blob.decode(),mode=="On")
                programs.add(name)
                checked[group["pass"]+"/"+mode] += 1
    require(len(checked)==6 and set(checked.values())=={6},"incomplete set of variants")
    report = dict(input_sha256=REFERENCE,material="RenderChunk",variants=checked,
                  checked=sum(checked.values()),unique_vertex_programs=len(programs),
                  scope="Static input, matrix and constant layouts. No observation of live device buffers or draws.")
    replace(OUTPUT/"classic-layouts.json",json.dumps(report,indent=2)+"\n")
    print(report)


if __name__=="__main__":
    main()
