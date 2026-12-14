"""Reconcile the entire supplied IPA, resource payloads and Metal sources without extraction."""
import argparse
import csv
import hashlib
import io
import json
from pathlib import PurePosixPath
from zipfile import ZipFile
from bedrock_resources import PREFIX, REFERENCE, checked_source
from game_recovery_progress import OUTPUT, read, replace


def entries(archive):
    names=[item.filename for item in archive.infolist() if not item.is_dir()]
    if len(names)!=len(set(names)):
        raise ValueError("Duplicate archive member")
    return set(names)


def check_file(archive,name,row):
    if archive.getinfo(name).file_size!=int(row["bytes"]):
        raise ValueError("Size mismatch for "+name)
    with archive.open(name) as src:
        if hashlib.file_digest(src,"sha256").hexdigest()!=row["sha256"]:
            raise ValueError("Hash mismatch for "+name)


def verify(ipa):
    info=read(OUTPUT/"inventory.json")
    resources=read(OUTPUT/"resources.json")
    graphics=read(OUTPUT/"graphics.json")
    if any(record["source_sha256"]!=REFERENCE for record in (info,resources,graphics)):
        raise ValueError("Input archive mismatch")
    with (OUTPUT/"files.tsv").open(encoding="utf8",newline="") as src:
        table=list(csv.DictReader(src,delimiter="\t"))
    names={row["path"]:row for row in table}
    with checked_source(ipa,REFERENCE) as archive:
        if set(names)!=entries(archive) or len(table)!=len(names) or len(names)!=info["files"]:
            raise ValueError("IPA inventory is inconsistent")
        for name,row in names.items():
            check_file(archive,name,row)
    with ZipFile(OUTPUT/"resources.zip") as archive,ZipFile(OUTPUT/"mcb-json.zip") as docs:
        listing=io.StringIO(archive.read("resource-index.tsv").decode("utf8"))
        rows=list(csv.DictReader(listing,delimiter="\t"))
        output={row["output"] for row in rows}
        if len(rows)!=resources["verified_payloads"] or output|{"resource-index.tsv"}!=entries(archive):
            raise ValueError("Resources differ from catalog")
        for row in rows:
            if row["archive"] not in names or names[row["archive"]]["category"]!="bedrock_archive":
                raise ValueError("Unknown source container")
            check_file(archive,row["output"],row)
        originals={name.removesuffix(".mcb") for name in output if name.endswith(".mcb")}
        pending={r["asset"].removesuffix(".mcb") for r in read(OUTPUT/"mcb-summary.json")["remaining"]}
        if originals-pending!=entries(docs) or len(originals)!=resources["binary_mcb"]:
            raise ValueError("Unaccounted MCB outputs")
        for name in entries(docs):
            if not isinstance(json.loads(docs.read(name)),dict):
                raise ValueError("Unexpected JSON root")
    with ZipFile(OUTPUT/"graphics.zip") as archive:
        files=entries(archive)-{"materials.json"}
        materials=json.loads(archive.read("materials.json"))
        expected={n.removeprefix(PREFIX) for n,row in names.items() if row["category"]=="render_material"}
        if {m["asset"] for m in materials}!=expected or len(materials)!=graphics["parsed_materials"]:
            raise ValueError("Material coverage mismatch")
        shaders={}
        uses=0
        for material in materials:
            for group in material["passes"]:
                for variant in group["variants"]:
                    for stage in variant["stages"]:
                        if stage["platform"]!="Metal":
                            raise ValueError("Unexpected stage platform")
                        uses+=1
                        path=stage["path"]
                        if shaders.setdefault(path,stage["bytes"])!=stage["bytes"]:
                            raise ValueError("Duplicate stage length mismatch")
        if len(shaders)!=graphics["unique_metal"] or uses!=graphics["metal_stages"] or not set(shaders)<=files:
            raise ValueError("Metal source inventory mismatch")
        for name,size in shaders.items():
            check_file(archive,name,dict(bytes=size,sha256=PurePosixPath(name).stem))
        for name in files-set(shaders):
            check_file(archive,name,names[PREFIX+name])
    report=dict(input_sha256=REFERENCE,files=len(names),resources=len(rows),resource_paths=len(output),
                mcb=len(originals),mcb_reference_json=len(originals-pending),mcb_provisional=len(pending),
                materials=len(materials),metal_sources=len(shaders),metal_uses=uses,
                other_graphics_and_ui=len(files-set(shaders)),validation="SHA-256, size, ZIP CRC and manifest cross-checks. No game execution.")
    replace(OUTPUT/"asset-check.json",json.dumps(report,indent=2)+"\n")
    print(report)


if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("ipa")
    verify(parser.parse_args().ipa)
