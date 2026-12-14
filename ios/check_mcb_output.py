"""Validate restored JSON against the catalog from the original resource containers."""
import csv
import hashlib
import io
import json
import os
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
from index_game_archive import OUTPUT
from bedrock_resources import PREFIX, REFERENCE


def run():
    folder = OUTPUT/"mcb"
    restored = folder/"restored"
    schema = json.loads((folder/"docs/exist.json").read_bytes())
    tool = json.loads((folder/"node_modules/brarchive-extractor/package.json").read_bytes())
    summary = dict(source_sha256=REFERENCE,tool=tool["name"],version=tool["version"],
                   schema=schema,restored_json=0,remaining=[])
    temp = OUTPUT/"mcb-json.tmp.zip"
    expected = {}
    with ZipFile(OUTPUT/"resources.zip") as resources, ZipFile(temp,"w",ZIP_DEFLATED) as out:
        entries = csv.DictReader(io.StringIO(resources.read("resource-index.tsv").decode()),delimiter="\t")
        for row in entries:
            if not row["output"].endswith(".mcb"):
                continue
            source = row["archive"].removeprefix(PREFIX+"data/").removesuffix(".brarchive")
            path = restored / source / row["member"]
            report = json.loads((restored / source / ".brarchive-report.json").read_bytes())
            body = path.read_bytes()
            failure = next((item for item in report["failures"] if item["entry"]==row["member"]),None)
            if failure is not None:
                if hashlib.sha256(body).hexdigest()!=row["sha256"]:
                    raise ValueError("The failed input changed")
                summary["remaining"].append(dict(asset=row["output"],reason=failure["reason"]))
                continue
            doc = json.loads(body)
            if not isinstance(doc,dict) or not doc:
                raise ValueError("Empty or invalid object at "+row["output"])
            name = row["output"].removesuffix(".mcb")
            expected[name] = hashlib.sha256(body).hexdigest()
            out.writestr(name,body)
            summary["restored_json"] += 1
    with ZipFile(temp) as result:
        if len(result.namelist()) != len(expected):
            raise ValueError("Duplicate asset")
        for name,digest in expected.items():
            if hashlib.sha256(result.read(name)).hexdigest()!=digest:
                raise ValueError("JSON checksum mismatch")
    summary["scope"] = "JSON structure and output integrity. The schema build differs from the game and no in-game semantics were verified."
    os.replace(temp,OUTPUT/"mcb-json.zip")
    (OUTPUT/"mcb-summary.json").write_text(json.dumps(summary, indent=2)+"\n")
    print(summary["restored_json"],"valid JSON files,",len(summary["remaining"]),"retained in binary form")


if __name__=="__main__":
    run()
