"""Reconcile the local reference artifacts with the original Bedrock archive and the batch index."""
import argparse
import hashlib
import re
import time
from zipfile import ZipFile
from bedrock_resources import checked_source, REFERENCE
from game_recovery_progress import read, OUTPUT, replace
import json


def verify_fragments(path,stem,rows):
    text=(path/(stem+".c.txt")).read_bytes()
    labels=[(int(i),s.decode()) for i,s in re.findall(rb"^/\* #(\d+)  (ok|partial) \*/\r?$",text,re.M)]
    if labels!=[(int(i),s) for i,s in rows if s in {"ok","partial"}]:
        raise ValueError("Fragment mismatch "+str(path/stem))
    return text.count(b"WARNING:")


def verify(ipa, require_finished):
    info=read(OUTPUT/"inventory.json")
    report=read(OUTPUT/"progress.json")
    jobs=read(OUTPUT/"work/jobs.json")
    assembly=read(OUTPUT/"assembly/status.json")
    if info["source_sha256"]!=REFERENCE or report["source_sha256"]!=REFERENCE:
        raise ValueError("Wrong source archive")
    if require_finished and (report["pending"] or report["ir_pending"]):
        raise ValueError("Unfinished batches. Use --snapshot to validate completed batches only.")
    with checked_source(ipa, REFERENCE) as original:
        if len([i for i in original.infolist() if not i.is_dir()])!=info["files"]:
            raise ValueError("Archive inventory mismatch")
    if not set(assembly)==set(jobs)==set(report["images"]):
        raise ValueError("A native architecture is missing")
    for name,entry in info["images"].items():
        with (OUTPUT/"images"/name).open("rb") as stream:
            if hashlib.file_digest(stream,"sha256").hexdigest()!=entry["sha256"]:
                raise ValueError("Staged image was modified")
    for name,entry in assembly.items():
        with ZipFile(OUTPUT/"assembly"/(name+".zip")) as archive:
            with archive.open(name+".s.txt") as stream:
                if hashlib.file_digest(stream,"sha256").hexdigest()!=entry["sha256"]:
                    raise ValueError("Assembly output checksum mismatch")
    for name in ["resources.zip","graphics.zip","mcb-json.zip"]:
        with ZipFile(OUTPUT/name) as archive:
            if archive.testzip():
                raise ValueError("Invalid resource output")
    seen=0
    ir_count=0
    warned=0
    retried=additional=retry_warned=0
    retry_pending=0
    for key,row in report["images"].items():
        root=OUTPUT/row["folder"]
        ir=OUTPUT/"intermediate"/key
        covered=report["ir"].get(key,{}).get("through",0)
        retry=OUTPUT/"retry"/key
        retry_file=retry/"progress.json"
        retry_through=read(retry_file)["through"] if retry_file.exists() else 0
        if row["entries"]!=jobs[key]["entries"]:
            raise ValueError("Function count mismatch")
        for first in range(1,row["processed"]+1,500):
            stem=f"batch-{first:06d}"
            rows=[line.split("\t") for line in (root/(stem+".tsv")).read_text().splitlines()]
            if [int(i) for i,_ in rows]!=list(range(first,min(first+500,row["processed"]+1))):
                raise ValueError("Non-consecutive batch")
            warned+=verify_fragments(root,stem,rows)
            fallback=[int(i) for i,s in rows if s!="ok"]
            if first<=retry_through and fallback:
                second=[line.split("\t") for line in (retry/(stem+".tsv")).read_text().splitlines()]
                if [int(i) for i,_ in second]!=fallback:
                    raise ValueError("Retry index mismatch "+str(retry/stem))
                retry_warned+=verify_fragments(retry,stem,second)
                retried+=len(second)
                additional+=sum(s=="ok" for _,s in second)
            else:
                retry_pending+=len(fallback)
            if first<=covered and fallback:
                index=[int(line.split("\t",1)[0]) for line in (ir/(stem+".tsv")).read_text().splitlines()]
                body=(ir/(stem+".pcode.txt")).read_bytes()
                if index!=fallback or [int(i) for i in re.findall(rb"^#(\d+)$",body,re.M)]!=fallback:
                    raise ValueError("Missing intermediate representation")
                ir_count+=len(index)
            seen+=len(rows)
    if seen!=report["totals"]["processed"] or ir_count!=sum(report[k] for k in ("ir_decoded","ir_partial","ir_missing")):
        raise ValueError("Coverage totals do not match")
    if retried+retry_pending!=report["totals"]["unresolved"]+report["totals"]["partial"]:
        raise ValueError("Mismatched retry totals")
    result={"snapshot":report["snapshot"],"input_sha256":REFERENCE,
            "native_slices_checked":len(jobs),"verified_table_entries":seen,
            "primary_pseudocode":report["totals"]["pseudocode"],
            "retry_checked":retried,"retry_additional_pseudocode":additional,
            "retry_warning_markers":retry_warned,"not_retried":retry_pending,
            "pseudocode_after_retry":report["totals"]["pseudocode"]+additional,
            "ir_entries_checked":ir_count,"decompiler_warning_markers":warned,
            "pending":report["pending"],"ir_pending":report["ir_pending"],
            "scope":"Archive hashes, CRCs, ordinals and fragment presence only. No runtime or source equivalence check."}
    replace(OUTPUT/"verification.json",json.dumps(result,indent=2)+"\n")
    print(result)


def verify_extended():
    """Independently reconcile the optional extra game-only Ghidra pass."""
    prior=read(OUTPUT/"verification.json")
    if prior["pending"] or prior["ir_pending"] or prior["not_retried"] or prior["input_sha256"]!=REFERENCE:
        raise ValueError("Verify the first two passes first")
    second=OUTPUT/"retry/minecraftpe"
    third=OUTPUT/"extended/minecraftpe"
    failed=[int(line.split("\t")[0]) for path in sorted(second.glob("batch-*.tsv"))
            for line in path.read_text().splitlines() if not line.endswith("\tok")]
    if failed!=sorted(set(failed)):
        raise ValueError("Non-unique retry list")
    warnings=ok=partial=entries=0
    for file in sorted(third.glob("group-*.tsv")):
        rows=[s.split("\t") for s in file.read_text().splitlines()]
        if [int(k) for k,_ in rows]!=failed[entries:entries+len(rows)]:
            raise ValueError("Unexpected extra-pass index")
        warnings+=verify_fragments(third,file.stem,rows)
        ok+=sum(s=="ok" for _,s in rows)
        partial+=sum(s=="partial" for _,s in rows)
        entries+=len(rows)
    final=third/"summary.json"
    if final.exists():
        status=read(final)
        if (status["additional"],status["checked"],status["partial"])!=(ok,entries,partial) or entries!=len(failed):
            raise ValueError("Wrong final extended pass counts")
    total=prior["pseudocode_after_retry"]+ok
    report=dict(sha256=REFERENCE,game_candidates=len(failed),checked=entries,additional=ok,
                partial=partial,warnings=warnings,remaining=len(failed)-entries,
                all_slices_pseudocode=total,all_slices_outstanding=prior["verified_table_entries"]-total,
                scope="Only ordinal coverage and presence of Ghidra fragments. Not code equivalence.")
    replace(OUTPUT/"extended-check.json",json.dumps(report,indent=2)+"\n")
    print(report)


def verify_flow():
    """Check the normalized blocks separately. Never add them to pseudocode totals."""
    source=OUTPUT/"extended/minecraftpe"
    folder=OUTPUT/"flow/minecraftpe"
    expected=[int(line.split("\t")[0]) for path in sorted(source.glob("group-*.tsv"))
              for line in path.read_text().splitlines() if not line.endswith("\tok")]
    checked=graphs=partial=blocks=0
    for table in sorted(folder.glob("group-*.tsv")):
        rows=[line.split("\t") for line in table.read_text().splitlines()]
        if [int(k) for k,_ in rows]!=expected[checked:checked+len(rows)]:
            raise ValueError("Unexpected flow order")
        checked+=len(rows)
        labels=[(int(n),s) for n,s in rows if s in ("flow","partial")]
        body=table.with_suffix(".flow.txt").read_bytes()
        items=re.split(rb"^/\* #(\d+)  (flow|partial) \*/\r?$",body,flags=re.M)
        if labels!=[(int(items[j]),items[j+1].decode()) for j in range(1,len(items),3)]:
            raise ValueError("Lost flow fragment")
        for j in range(1,len(items),3):
            text=items[j+2]
            ids=re.findall(rb"^B(\d+) ->",text,re.M)
            targets=re.findall(rb" B(\d+)\b",text)
            if not ids or len(ids)!=len(set(ids)) or not set(targets).issubset(ids):
                raise ValueError("Unresolved block references")
            blocks+=len(ids)
            graphs+=items[j+1]==b"flow"
            partial+=items[j+1]==b"partial"
    if (folder/"summary.json").exists():
        status=read(folder/"summary.json")
        if (status["checked"],status["graphs"],status["partial"])!=(checked,graphs,partial) or checked!=len(expected):
            raise ValueError("Wrong number of graph records")
    info=dict(expected=len(expected),checked=checked,graphs=graphs,partial=partial,blocks=blocks,
              unavailable=checked-graphs-partial,
              scope="Indexed normalized P-code blocks and local references. Excluded from C and C++ recovery statistics.")
    replace(OUTPUT/"flow-check.json",json.dumps(info,indent=2)+"\n")
    print(info)


def wait_for_batches(ipa):
    """Verify after the first pass, then again when any outstanding retries finish."""
    verified_primary=False
    while True:
        report=read(OUTPUT/"progress.json")
        primary_done=not (report["pending"] or report["ir_pending"])
        retry_done=all((OUTPUT/"retry"/key/"summary.json").is_file()
                       for key,item in report["images"].items() if item["partial"] or item["unresolved"])
        if primary_done and (not verified_primary or retry_done):
            verify(ipa,True)
            if retry_done:
                return
            verified_primary=True
        stamps=[p.stat().st_mtime for p in OUTPUT.glob("*/*/progress.json")]
        if time.time()-max(stamps)>2400:
            raise TimeoutError("No new batches for 40 minutes.")
        time.sleep(45)


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("ipa")
    mode=parser.add_mutually_exclusive_group()
    mode.add_argument("--snapshot",action="store_true")
    mode.add_argument("--wait",action="store_true")
    mode.add_argument("--extended",action="store_true")
    mode.add_argument("--flow",action="store_true")
    args=parser.parse_args()
    if args.flow:
        with checked_source(args.ipa,REFERENCE):
            verify_flow()
        raise SystemExit(0)
    if args.extended:
        with checked_source(args.ipa,REFERENCE):
            verify_extended()
        raise SystemExit(0)
    if args.wait:
        wait_for_batches(args.ipa)
        raise SystemExit(0)
    verify(args.ipa,not args.snapshot)
