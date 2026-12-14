"""Move the supplied Bedrock data tree into Xyo's own resource namespace."""
from contextlib import contextmanager
import hashlib
from pathlib import Path
import shutil
import stat
from zipfile import ZipFile, ZIP_STORED

PREFIX="Payload/minecraftpe.app/"
REFERENCE="d5e6876ec201c0070dc866efe7ae8e5b6932bc984f8a996c03d5c1904985b402"
DEST="Payload/XyoLauncher.app/"
ROOT=PREFIX+"data/"

def resources(source):
    seen=set()
    for entry in source.infolist():
        if entry.is_dir() or not entry.filename.startswith(ROOT):
            continue
        relative=entry.filename[len(PREFIX):]
        if (entry.orig_filename!=entry.filename or
            any(part in ("",".","..") for part in relative.split("/")) or
            "\\" in relative or stat.S_ISLNK(entry.external_attr >> 16) or
            relative.lower().endswith((".dylib",".app",".so",".exe",".ipa",".a"))):
            raise ValueError("Unexpected game resource path: "+relative)
        key=relative.casefold()
        if key in seen:
            raise ValueError("Duplicate game asset: "+relative)
        seen.add(key)
        yield entry,DEST+relative

def index(source):
    checksum=hashlib.sha256()
    size=count=0
    for entry,name in resources(source):
        checksum.update(f"{name}\0{entry.file_size}\0{entry.CRC:08x}\n".encode())
        count+=1
        size+=entry.file_size
    if not count:
        raise ValueError("No Bedrock resources in source")
    return {"files":count,"bytes":size,"index_sha256":checksum.hexdigest()}

@contextmanager
def checked_source(path,expected):
    with Path(path).open("rb") as f:
        if hashlib.file_digest(f,"sha256").hexdigest()!=expected:
            raise ValueError("Bedrock source IPA changed")
        f.seek(0)
        with ZipFile(f) as source:
            yield source

def copy_assets(source,out):
    # Leave the original data/ paths relative to the one main application.
    # No nested .app, Info.plist, entitlements, main executable, or external code.
    for entry,name in resources(source):
        with source.open(entry) as src,out.open(name,"w") as dest:
            shutil.copyfileobj(src,dest,1024*1024)

def verify_assets(source,out):
    remaining=[e for e in out.infolist() if e.filename.startswith(DEST+"data/")]
    expected=dict((n,e) for e,n in resources(source))
    if len(remaining)!=len(expected):
        raise ValueError("Bedrock file count changed")
    for item in remaining:
        original=expected.pop(item.filename,None)
        if original is None or (original.file_size,original.CRC)!=(item.file_size,item.CRC):
            raise ValueError("Changed asset: "+item.filename)
    if expected:
        raise ValueError("Missing game assets")

if __name__=="__main__":
    import argparse
    import json
    import tempfile
    parser=argparse.ArgumentParser(description="Round-trip data only. Does not create a game or an installable IPA.")
    parser.add_argument("ipa",type=Path)
    args=parser.parse_args()
    with checked_source(args.ipa,REFERENCE) as source, tempfile.TemporaryDirectory() as tmp:
        data=Path(tmp)/"assets.zip"
        with ZipFile(data,"w",ZIP_STORED) as out:
            copy_assets(source,out)
        with ZipFile(data) as check:
            verify_assets(source,check)
            if check.testzip() or any(not n.startswith(DEST+"data/") for n in check.namelist()):
                raise ValueError("Failed integrity check")
        results={**index(source),"source_sha256":REFERENCE,"archive_crc_verified":True,
                 "game_executable_included":False,"installable":False}
        folder=Path("build/bedrock")
        folder.mkdir(parents=True,exist_ok=True)
        (folder/"asset-roundtrip.json").write_text(json.dumps(results,indent=2)+"\n")
        print("Verified",results["files"],"resources,",results["bytes"],"bytes.")
