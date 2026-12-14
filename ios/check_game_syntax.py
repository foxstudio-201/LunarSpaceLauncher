"""Syntax-check the recovered C-like text against arm64 iOS in WSL. Never link or run it."""
from collections import Counter
from hashlib import sha256
import json
from pathlib import Path
import re
import shutil
import subprocess

from game_recovery_progress import OUTPUT, read, replace
from bedrock_resources import REFERENCE

SDK=Path.home()/".config/xcross/swift-sdks/xcross-darwin.artifactbundle/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS.sdk"
RESULTS=OUTPUT/"syntax"
RULES=1
PROLOGUE=b"#include <stddef.h>\n#include <stdint.h>\n"
HEADER=re.compile(rb"^/\* #(\d+)  (ok|partial) \*/\r?$",re.M)
DIAGNOSTIC=re.compile(rb"^<stdin>:(\d+):\d+: (?:fatal )?error: (.*)$",re.M)


def scan(compiler,folder,source,stamp):
    raw=source.read_bytes()
    digest=sha256(raw).hexdigest()
    target=RESULTS/folder/(source.name+".json")
    if target.exists():
        saved=read(target)
        if (saved["hash"],saved["stamp"])==(digest,stamp):
            return saved["counts"]
    found=list(HEADER.finditer(raw))
    counts=Counter(batches=1,fragments=len(found))
    if not found:
        counts["empty"]=1
    elif re.search(rb"^[ \t]*(?:#|%:)",raw,re.M) or b"__has_include" in raw or b"_Pragma(" in raw:
        counts["excluded_directives"]=1
    else:
        result=subprocess.run(compiler,input=PROLOGUE+raw,stdout=subprocess.DEVNULL,
                              stderr=subprocess.PIPE,timeout=180)
        errors=list(DIAGNOSTIC.finditer(result.stderr))
        if result.returncode not in (0,1) or (result.returncode and not errors):
            raise RuntimeError("Compiler failed without a source diagnostic for "+source.name)
        counts["checked"]=1
        counts["checked_fragments"]=len(found)
        counts["failed_batches" if result.returncode else "passed_batches"]=1
        counts["errors"]=len(errors)
        # Diagnostics can cascade. These categories count messages, not independent defects.
        for match in errors:
            message=match[2]
            if b"unknown type name" in message:
                counts["unknown_type"]+=1
            elif b"undeclared identifier" in message:
                counts["undeclared_name"]+=1
            elif b"expected" in message:
                counts["syntax_expected"]+=1
            else:
                counts["other"]+=1
    target.parent.mkdir(exist_ok=True,parents=True)
    replace(target,json.dumps(dict(hash=digest,stamp=stamp,counts=counts))+"\n")
    return counts


def run():
    clang=shutil.which("clang")
    if not clang or not SDK.is_dir():
        raise RuntimeError("Use the WSL build shell with the iPhoneOS SDK")
    state=read(OUTPUT/"progress.json")
    if state["source_sha256"]!=REFERENCE or state["pending"]:
        raise ValueError("Wait until every primary batch has been exported")
    version=subprocess.check_output([clang,"--version"],text=True).splitlines()[0]
    stamp=sha256((version+str(RULES)).encode() + (SDK/"SDKSettings.plist").read_bytes()).hexdigest()
    compiler=[clang,"-x","objective-c++","-std=c++17","-fsyntax-only","-fno-spell-checking",
              "-fno-caret-diagnostics","-Wno-everything","-ferror-limit=0","-target",
              "arm64-apple-ios16.0","-isysroot",str(SDK),"-"]
    subprocess.run(compiler,input=PROLOGUE+b"static_assert(sizeof(uintptr_t)==8);\n",check=True)
    bad=subprocess.run(compiler,input=b"missing_type check;\n",stderr=subprocess.PIPE)
    if bad.returncode!=1 or not DIAGNOSTIC.search(bad.stderr):
        raise ValueError("Expected an unknown type diagnostic")
    report=dict(compiler=version,input_sha256=REFERENCE,primary={},retry={},
                scope="Independent Ghidra batch files with stdint.h and stddef.h. No missing declarations supplied. One bad fragment can invalidate a batch. No linking or execution.")
    RESULTS.mkdir(exist_ok=True)
    stages=["primary","retry"]
    if state.get("extended_complete"):
        stages.append("extended")
        report["extended"]={}
    for stage in stages:
        total=Counter()
        for image,info in state["images"].items():
            root=OUTPUT/(info["folder"] if stage=="primary" else stage+"/"+image)
            entry=Counter()
            todo=sorted(root.glob("group-*.tsv" if stage=="extended" else "batch-*.tsv"))
            if stage=="primary" and len(todo)!=(info["entries"]+499)//500:
                raise ValueError("Missing file list for "+image)
            for table in todo:
                row=scan(compiler,Path(stage)/image,table.with_suffix(".c.txt"),stamp)
                entry.update(row)
                total.update(row)
                if total["batches"]%25==0:
                    replace(RESULTS/"progress.json",json.dumps(dict(stage=stage,counts=total))+"\n")
            report[stage][image]=entry
        report[stage]["total"]=total
        print(stage,dict(total),flush=True)
    if report["primary"]["total"]["fragments"]!=sum(state["totals"][f] for f in ("pseudocode","partial")):
        raise ValueError("Primary batch count mismatch")
    report["all_retries_available_at_start"]=state["retry"]["finished"]
    report["included_extended"]="extended" in stages
    replace(OUTPUT/"syntax.json",json.dumps(report,indent=2)+"\n")
    replace(RESULTS/"progress.json",json.dumps(dict(stage="done",all_retries=state["retry"]["finished"]))+"\n")


if __name__=="__main__":
    run()
