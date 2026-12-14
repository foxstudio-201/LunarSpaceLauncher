"""Inventory the supplied 1.26.52.03 IPA for local, read-only interoperability work."""
from collections import Counter
import csv
import hashlib
import json
from pathlib import Path, PurePosixPath
import argparse
import stat

from bedrock_resources import checked_source, REFERENCE, PREFIX

OUTPUT = Path("build/game-host/analysis/full")
NATIVE = {b"\xcf\xfa\xed\xfe", b"\xce\xfa\xed\xfe", b"\xca\xfe\xba\xbe", b"\xca\xfe\xba\xbf"}
def group(name, first):
    if first in NATIVE:
        return "native"
    suffix = PurePosixPath(name).suffix.lower()
    if name.endswith(".material.bin"):
        return "render_material"
    if name.startswith(PREFIX + "data/shaders/"):
        return "shader_source"
    if suffix in {".js",".html",".css",".map"}:
        return "web_ui"
    if suffix == ".brarchive":
        return "bedrock_archive"
    if suffix in {".plist",".nib",".strings",".json",".lang",".txt",".xml"}:
        return "configuration_or_text"
    if suffix in {".fsb",".ogg",".wav",".mp3"}:
        return "audio"
    if suffix in {".jpg",".jpeg",".png",".gif",".tga"}:
        return "image"
    return "other"


def index(ipa):
    OUTPUT.mkdir(exist_ok=True, parents=True)
    images = OUTPUT/"images"
    images.mkdir(exist_ok=True)
    records, seen, binaries = [], set(), {}
    with checked_source(ipa, REFERENCE) as z:
        for item in z.infolist():
            if item.is_dir():
                continue
            path = item.filename
            if path.casefold() in seen or stat.S_ISLNK(item.external_attr >> 16):
                raise ValueError("Ambiguous archive entry")
            seen.add(path.casefold())
            with z.open(item) as src:
                first = src.read(4)
                kind = group(path,first)
                digest = hashlib.sha256(first)
                size = len(first)
                stream = None
                if kind == "native":
                    name = PurePosixPath(path).name
                    if name in binaries or not name.replace("_","").replace("-","").replace(".","").isalnum():
                        raise ValueError("Unexpected image name")
                    dest = images/name
                    stream = (images/(name+".part")).open("wb")
                    stream.write(first)
                try:
                    while data := src.read(1024*1024):
                        size += len(data)
                        digest.update(data)
                        if stream:
                            stream.write(data)
                finally:
                    if stream:
                        stream.close()
                if size != item.file_size:
                    raise ValueError("Uncompressed size mismatch")
                if stream:
                    Path(stream.name).replace(dest)
                    binaries[name] = dict(path=path,bytes=size,sha256=digest.hexdigest())
                records.append((path,kind,size,digest.hexdigest()))
    with (OUTPUT/"files.tsv").open("w",encoding="utf-8",newline="") as out:
        table=csv.writer(out,delimiter="\t",lineterminator="\n")
        table.writerow(["path","category","bytes","sha256"])
        table.writerows(records)
    report=dict(source_sha256=REFERENCE,files=len(records),bytes=sum(item[2] for item in records),
                categories=dict(Counter(item[1] for item in records)),images=binaries,
                zip_crc_verified=True,executed_game_code=False)
    (OUTPUT/"inventory.json").write_text(json.dumps(report,indent=2)+"\n")
    print(report["files"],report["categories"])
    print("Native images:",sorted(binaries))

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("ipa",type=Path)
    index(parser.parse_args().ipa)
