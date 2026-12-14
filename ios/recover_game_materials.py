"""Read the supplied game materials with the local Lazurite environment, offline."""
import argparse
from collections import Counter
from hashlib import sha256
import io
import json
import os
from pathlib import Path, PurePosixPath
from zipfile import ZipFile, ZIP_DEFLATED

from lazurite.material import Material
from bedrock_resources import checked_source, REFERENCE, PREFIX
from index_game_archive import OUTPUT


def unpack(ipa):
    counts = Counter()
    index = []
    unresolved = []
    seen = set()
    temp = OUTPUT / "graphics.tmp.zip"
    OUTPUT.mkdir(parents=True, exist_ok=True)
    with checked_source(ipa, REFERENCE) as game, ZipFile(temp, "w", ZIP_DEFLATED, compresslevel=2) as result:
        for path in sorted(game.namelist()):
            if not path.startswith(PREFIX) or path.endswith("/"):
                continue
            relative = path[len(PREFIX):]
            if relative.startswith(("data/shaders/", "data/gui/dist/hbui/")) and (
                    relative.startswith("data/shaders/") or relative.endswith((".html", ".js", ".css", ".map"))):
                if ".." in PurePosixPath(relative).parts or "\\" in relative:
                    raise ValueError("Unsafe resource name")
                result.writestr(relative, game.read(path))
                counts["source_files" if relative.startswith("data/shaders/") else "web_ui_files"] += 1
            if not relative.endswith(".material.bin"):
                continue
            counts["material_files"] += 1
            definition = {"asset": relative, "passes": []}
            try:
                mat = Material()
                with game.open(path) as stream:
                    mat.read(io.BytesIO(stream.read()))
                for draw in mat.passes:
                    pipeline = {"pass": draw.name, "variants": []}
                    for variant in draw.variants:
                        entry = {"flags": variant.flags, "stages": []}
                        for shader in variant.shaders:
                            body = bytes(shader.bgfx_shader.shader_bytes)
                            metal = shader.platform.name == "Metal"
                            source = False
                            if metal:
                                try:
                                    text = body.rstrip(b"\0").decode("utf-8")
                                    source = "#include" in text or "using namespace metal" in text
                                except UnicodeDecodeError:
                                    pass
                            key = sha256(body).hexdigest()
                            extension = "metal" if source else "bin"
                            filename = f"stages/{key}.{extension}"
                            if filename not in seen:
                                result.writestr(filename,body)
                                seen.add(filename)
                                counts["unique_"+extension] += 1
                            counts["metal_stages" if source else "other_stages"] += 1
                            entry["stages"].append({"platform": shader.platform.name,
                                "type": shader.stage.name, "path": filename, "bytes": len(body)})
                        counts["variants"] += 1
                        pipeline["variants"].append(entry)
                    counts["passes"] += 1
                    definition["passes"].append(pipeline)
                index.append(definition)
                counts["parsed_materials"] += 1
            except Exception as exc:
                unresolved.append({"asset":relative, "error":str(exc)[:200]})
        result.writestr("materials.json", json.dumps(index,indent=2))
    with ZipFile(temp) as verify:
        bad = verify.testzip()
        if bad:
            raise ValueError("Corrupt extracted file: "+bad)
        for asset in seen:
            if sha256(verify.read(asset)).hexdigest() != PurePosixPath(asset).stem:
                raise ValueError("Shader content mismatch")
    os.replace(temp, OUTPUT/"graphics.zip")
    report = {"source_sha256":REFERENCE, **counts, "unresolved":unresolved,
              "scope":"Bundled graphics and web UI source. No GPU execution or compilation."}
    (OUTPUT/"graphics.json").write_text(json.dumps(report,indent=2)+"\n")
    print(dict(counts), "unresolved:",len(unresolved))


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("ipa",type=Path)
    unpack(parser.parse_args().ipa)
