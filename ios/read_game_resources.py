"""Read Bedrock 1.26.52.03 resource containers in the original IPA, never execute content."""
import argparse
from collections import Counter
from hashlib import sha256
from pathlib import Path, PurePosixPath
import json
import os
import struct
from zipfile import ZipFile, ZIP_DEFLATED

from bedrock_resources import checked_source, PREFIX, REFERENCE
from index_game_archive import OUTPUT


def members(data):
    if len(data) < 16 or data[:8] != bytes.fromhex("7d2725b1a0527026"):
        raise ValueError("Unexpected BRArchive signature")
    count,version = struct.unpack_from("<II", data, 8)
    start = 16 + 256*count
    if version != 1 or start > len(data):
        raise ValueError("Invalid archive directory")
    for i in range(count):
        pos = 16+256*i
        n = data[pos]
        if n == 0 or n > 247:
            raise ValueError("Invalid resource name length")
        name = data[pos+1:pos+1+n].decode("utf-8")
        if (any(p in {"", ".", ".."} for p in name.split("/")) or
                any(ch in name for ch in ("\\", ":", "\0", "\t", "\n"))):
            raise ValueError("Unsafe resource path")
        offset,size = struct.unpack_from("<II",data,pos+248)
        if start+offset+size > len(data):
            raise ValueError("Invalid resource extent")
        yield name, data[start+offset:start+offset+size]


def run(ipa):
    OUTPUT.mkdir(parents=True,exist_ok=True)
    temp = OUTPUT/"resources.tmp.zip"
    stats,types = Counter(),Counter()
    index = ["archive\tmember\tstorage\tbytes\tsha256\toutput\n"]
    digests = {}
    with checked_source(ipa,REFERENCE) as source, ZipFile(temp,"w",ZIP_DEFLATED,compresslevel=2) as dest:
        paths=set(source.namelist())
        for item in sorted(paths):
            if not item.endswith(".brarchive"):
                continue
            if not item.startswith(PREFIX+"data/") or "/__brarchive/" not in item:
                raise ValueError("Unsupported container root")
            prefix,folder = item.removesuffix(".brarchive").split("/__brarchive/",1)
            stats["archives"] += 1
            for name,body in members(source.read(item)):
                stats["entries"] += 1
                resource = prefix+"/"+folder+"/"+name
                relative = resource.removeprefix(PREFIX)
                storage = "inline"
                if not body:
                    if resource in paths:
                        storage = "separate"
                        body = source.read(resource)
                    else:
                        storage = "empty"
                stats[storage] += 1
                if body.startswith(b"\x7fMCB"):
                    stats["binary_mcb"] += 1
                    relative += ".mcb"
                types[PurePosixPath(relative).suffix] += 1
                digest = sha256(body).hexdigest()
                if relative in digests and digests[relative] != digest:
                    raise ValueError("Two distinct entries for one path")
                if relative not in digests and body:
                    dest.writestr(relative,body)
                    digests[relative] = digest
                index.append(f"{item}\t{name}\t{storage}\t{len(body)}\t{digest}\t{relative}\n")
        dest.writestr("resource-index.tsv","".join(index))
    with ZipFile(temp) as check:
        for name,digest in digests.items():
            if sha256(check.read(name)).hexdigest()!=digest:
                raise ValueError("Recovery mismatch")
    os.replace(temp,OUTPUT/"resources.zip")
    summary={"source_sha256":REFERENCE,**stats,"verified_payloads":len(digests),"types":dict(types)}
    (OUTPUT/"resources.json").write_text(json.dumps(summary,indent=2)+"\n")
    print(dict(stats),len(digests),"verified payloads")


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("ipa",type=Path)
    run(parser.parse_args().ipa)
