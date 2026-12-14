"""Local build experiment for self-contained, scalar functions. No app modification or execution."""
import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
import re
import shutil
import struct
import subprocess
import tempfile
from bisect import bisect_right


def sections(data):
    magic,cpu,_,kind,ncmds,_,_,_=struct.unpack_from("<8I",data)
    if magic!=0xfeedfacf or cpu!=0x100000c or kind not in {1,2,6}:
        raise ValueError("Expected an arm64 object or main image")
    offset=32
    symtab=None
    text=None
    n=0
    for _ in range(ncmds):
        cmd,size=struct.unpack_from("<II",data,offset)
        if size<8 or offset+size>len(data):
            raise ValueError("Malformed command")
        if cmd==0x19:
            for i in range(struct.unpack_from("<I",data,offset+64)[0]):
                n+=1
                name,segment,start,length,loc,_,rel_start,relocs=struct.unpack_from("<16s16sQQIIII",data,offset+72+80*i)
                if name.rstrip(b"\0")==b"__text" and segment.rstrip(b"\0")==b"__TEXT":
                    if loc+length>len(data) or text is not None:
                        raise ValueError("Invalid text")
                    fixups=[struct.unpack_from("<I",data,rel_start+8*j)[0] for j in range(relocs)]
                    text=n,start,memoryview(data)[loc:loc+length],fixups
        if cmd==2:
            symtab=struct.unpack_from("<4I",data,offset+8)
        offset+=size
    if text is None:
        raise ValueError("No text")
    return kind,text,symtab


def object_parts(data,filter_dependent=False):
    kind,(section,base,blob,relocs),symbols=sections(data)
    if kind!=1 or symbols is None or (relocs and not filter_dependent):
        raise ValueError("Expected a self-contained object without text relocations")
    pos,number,strings,strlen=symbols
    names={}
    for sym in range(number):
        idx,typ,sect,_,value=struct.unpack_from("<IBBHQ",data,pos+16*sym)
        if not typ&1:
            continue
        if filter_dependent and (typ&0xe)==0:
            continue
        if (typ&0xe)!=0xe or sect!=section or idx>=strlen:
            raise ValueError("External symbol or data in candidate object")
        name=data[strings+idx:data.index(b"\0",strings+idx,strings+strlen)]
        if not re.fullmatch(rb"_xyo_leaf_\d+",name):
            raise ValueError("Unexpected external name")
        names[int(name.split(b"_")[-1])]=value-base
    result={}
    limit=len(blob)
    for key,offset in sorted(names.items(), key=lambda row:-row[1]):
        if not 0<=offset<limit:
            raise ValueError("Overlapping object definitions")
        if not any(offset<=r<limit for r in relocs):
            result[key]=bytes(blob[offset:limit])
        limit=offset
    return result


TYPES=r"void|short|int|long|char|bool|float|double|uint|ulong|ushort|uchar|byte|undefined(?:1|2|4|8)?|signed|unsigned|const"
WORD=re.compile(r"(?:"+TYPES+r"|return|if|else|break|continue|while|do|for|true|false|param_\d+|[a-zA-Z]{1,6}(?:Var|Stack|StackY|StackZ)_?\d+)")
FUNCTION=re.compile(r"\s*([a-zA-Z0-9_ *\r\n]+?)\b(?:FUN|UndefinedFunction)_[0-9a-fA-F]+\s*\(([^()]*)\)\s*\{(.*)\}\s*",re.S)
TOKEN=re.compile(r"\b[A-Za-z_]\w*")
HEADER=re.compile(rb"^/\* #(\d+)  (ok|partial) \*/\r?$",re.M)
PREAMBLE="""// Independently recompiled snippets. Type widths inferred from decompiler output.
// Names are table ordinals. These are not declarations for the original game.
using byte=unsigned char;
using uchar=unsigned char;
using ushort=unsigned short;
using uint=unsigned int;
using ulong=unsigned long;
using undefined=unsigned char;
using undefined1=unsigned char;
using undefined2=unsigned short;
using undefined4=unsigned int;
using undefined8=unsigned long;
static_assert(sizeof(long)==8 && sizeof(int)==4);
"""


def convert(ordinal,fragment):
    if len(fragment)>16384 or b"WARNING:" in fragment or b"/*" in fragment or b"//" in fragment:
        return None
    if not re.fullmatch(rb"[A-Za-z0-9_ \t\n\r.<>%&|;,*(){}\[\]~!=?:+^/-]+",fragment):
        return None
    source=fragment.decode("ascii").replace("\r","")
    match=FUNCTION.fullmatch(source)
    if not match:
        return None
    if not all(WORD.fullmatch(word) for word in TOKEN.findall(" ".join(match.groups()))):
        return None
    return f'extern "C" {match[1].strip()} xyo_leaf_{ordinal}({match[2]})\n{{{match[3]}}}\n'


def compile_unit(code,path,level):
    cmd=["clang++","-std=c++17","-target","arm64-apple-ios16.0",level,"-fno-spell-checking",
         "-ffreestanding","-fno-exceptions","-fno-rtti","-fno-stack-protector","-nostdinc","-ferror-limit=0",
         "-Wno-everything","-Werror=return-type","-Werror=uninitialized","-fno-caret-diagnostics",
         "-x","c++","-c","-","-o",str(path)]
    return subprocess.run(cmd,input=code.encode("ascii"),stdout=subprocess.DEVNULL,stderr=subprocess.PIPE,timeout=120)


def batch(pieces,level,path,original,counts):
    if not pieces:
        return {}
    code=[PREAMBLE]
    line=PREAMBLE.count("\n")+1
    lines=[]
    for k,t in pieces.items():
        lines.append((line,k))
        code.append(t)
        line+=t.count("\n")
    result=compile_unit("".join(code),path,level)
    if result.returncode:
        bad=set()
        for number in re.findall(rb"^<stdin>:(\d+):\d+: error:",result.stderr,re.M):
            i=bisect_right(lines,(int(number),10**10))-1
            if i>=0:
                bad.add(lines[i][1])
        if not bad:
            raise ValueError("Compiler failure unrelated to a source line")
        counts["invalid"]+=len(bad)
        return batch({k:t for k,t in pieces.items() if k not in bad},level,path,original,counts)
    try:
        out=object_parts(path.read_bytes(),filter_dependent=True)
        if not set(out).issubset(pieces):
            raise ValueError("Objects missing inputs")
    except ValueError:
        if len(pieces)==1:
            counts["dependent"]+=1
            return {}
        split=len(pieces)//2
        left,right=list(pieces.items())[:split],list(pieces.items())[split:]
        return {**batch(dict(left),level,path,original,counts),**batch(dict(right),level,path,original,counts)}
    counts["dependent"]+=len(pieces)-len(out)
    counts["compiled"]+=len(out)
    return {k:pieces[k] for k,s in out.items() if original(k)==s}


def keep(exact,path,folder,original,counts,level):
    # Removing neighboring declarations may change codegen. Require the final
    # translation unit to pass a second byte comparison before storing it.
    if not exact:
        return
    final=PREAMBLE+"".join(exact.values())
    if compile_unit(final,path,level).returncode:
        raise ValueError("Rebuilding verified subset failed")
    actual=object_parts(path.read_bytes())
    if set(actual)!=set(exact) or any(original(k)!=data for k,data in actual.items()):
        if len(exact)==1:
            counts["unstable"]+=1
            return
        split=len(exact)//2
        keep(dict(list(exact.items())[:split]),path,folder,original,counts,level)
        keep(dict(list(exact.items())[split:]),path,folder,original,counts,level)
        return
    name="group-%06d"%min(exact)
    cpp=folder/(name+".cpp")
    cpp.write_text(final,encoding="ascii")
    evidence={k:hashlib.sha256(data).hexdigest() for k,data in actual.items()}
    sizes=Counter(len(s) for s in actual.values())
    counts["matched"]+=len(exact)
    counts["matched_"+level.lstrip("-")]+=len(exact)
    counts["one_instruction"]+=sizes[4]
    counts["matched_bytes"]+=sum(len(s) for s in actual.values())
    (folder/(name+".json")).write_text(json.dumps(dict(level=level,sha256=evidence))+"\n")


def verified_group(pieces,path,folder,original,counts,levels):
    remaining=pieces
    for i,level in enumerate(levels):
        if not remaining:
            break
        exact=batch(remaining,level,path,original,counts if i==0 else Counter())
        keep(exact,path,folder,original,counts,level)
        remaining={k:v for k,v in remaining.items() if k not in exact}


def rebuild(folder):
    if not (folder/"report.json").is_file():
        raise ValueError("No completed export")
    expected=json.loads((folder/"report.json").read_bytes())["matched"]
    count=0
    seen=set()
    with tempfile.TemporaryDirectory() as temp:
        objects=[]
        for file in sorted(folder.glob("group-*.cpp")):
            spec=json.loads(file.with_suffix(".json").read_bytes())
            obj=Path(temp)/(file.stem+".o")
            result=compile_unit(file.read_text(),obj,spec["level"])
            if result.returncode:
                raise ValueError("Cannot rebuild "+file.name)
            parts=object_parts(obj.read_bytes())
            if seen.intersection(parts):
                raise ValueError("Duplicate snippet")
            seen.update(parts)
            if {str(k):hashlib.sha256(data).hexdigest() for k,data in parts.items()}!=spec["sha256"]:
                raise ValueError("Recompile mismatch in "+file.name)
            count+=len(parts)
            objects.append(obj)
        if not count or count!=expected:
            raise ValueError("Unexpected count")
        archive=Path(temp)/"libRecoveredLeaves.a"
        subprocess.run(["llvm-ar-19","--format=darwin","rcs",archive,*objects],check=True)
        members=subprocess.check_output(["llvm-ar-19","t",archive]).splitlines()
        if len(members)!=len(objects):
            raise ValueError("Object count mismatch")
        shutil.copyfile(archive,folder/archive.name)
        info=dict(objects=len(objects),fragments=count,sha256=hashlib.sha256(archive.read_bytes()).hexdigest(),
                  compiler=subprocess.check_output(["clang++","--version"],text=True).splitlines()[0],
                  executed=False,linked_with_minecraft=False)
        (folder/"rebuilt.json").write_text(json.dumps(info,indent=2)+"\n")
        print(info)


def extract(folder,limit,only,image,optimize_remaining=False):
    from game_recovery_progress import OUTPUT,read,replace
    from bedrock_resources import REFERENCE
    state=read(OUTPUT/"progress.json")
    info=read(OUTPUT/"inventory.json")
    if state["pending"] or state["source_sha256"]!=REFERENCE or info["source_sha256"]!=REFERENCE:
        raise ValueError("Verify the original input first")
    if image not in info["images"] or image not in state["images"]:
        raise ValueError("Use only a thin arm64 image from the checked IPA")
    meta=state["images"][image]
    if only=="extended" and not (OUTPUT/"extended"/image/"summary.json").exists():
        raise ValueError("Extended output is still changing")
    if not limit and only!="game" and (meta["partial"] or meta["unresolved"]) and not (OUTPUT/"retry"/image/"summary.json").exists():
        raise ValueError("Wait for the second pass")
    main=(OUTPUT/"images"/image).read_bytes()
    if hashlib.sha256(main).hexdigest()!=info["images"][image]["sha256"]:
        raise ValueError("Unexpected executable")
    kind,(_,base,code,_),_=sections(main)
    table=[int(s,16)-base for s in (OUTPUT/"work"/(image+".lst")).read_text().splitlines()]
    if kind!=(2 if image=="minecraftpe" else 6) or len(table)!=meta["entries"] or min(table)<0 or max(table)>=len(code):
        raise ValueError("Invalid range")
    def original(k):
        return code[table[k-1]:table[k]]
    skip=set()
    levels=["-O2","-Oz"]
    if optimize_remaining:
        if image!="minecraftpe" or only!="game" or limit:
            raise ValueError("Require full primary program")
        prior=OUTPUT.parent/"recovered-main"
        for group in prior.glob("group-*.json"):
            skip.update(map(int,read(group)["sha256"]))
        if len(skip)!=read(prior/"rebuilt.json")["fragments"]:
            raise ValueError("Missing primary results")
        levels=["-Os","-O1","-O3","-O2","-Oz"]
    folder.mkdir(parents=True,exist_ok=False)
    counts=Counter()
    pieces={}
    with tempfile.TemporaryDirectory() as temp:
        path=Path(temp)/"unit.o"
        for stage in ([only] if only else ["game","retry"]):
            root=OUTPUT/meta["folder"] if stage=="game" else OUTPUT/stage/image
            for n,src in enumerate(sorted(root.glob("group-*.c.txt" if stage=="extended" else "batch-*.c.txt"))):
                if limit and n>=limit:
                    break
                parts=HEADER.split(src.read_bytes())
                for j in range(1,len(parts),3):
                    k=int(parts[j])
                    if parts[j+1]!=b"ok" or k>=len(table):
                        continue
                    counts["seen"]+=1
                    if k in skip or len(original(k))>4096:
                        continue
                    data=parts[j+2]
                    if optimize_remaining:
                        # Strip only ordinary compiler comments. Literal and
                        # directive syntax is still excluded by convert().
                        data=re.sub(rb"/\*[^*]*\*/",b" ",data)
                    unit=convert(k,data)
                    if unit is None:
                        continue
                    counts["candidate"]+=1
                    pieces[k]=unit
                    if len(pieces)>=500:
                        verified_group(pieces,path,folder,original,counts,levels)
                        pieces={}
                        replace(folder/"progress.json",json.dumps(counts)+"\n")
        verified_group(pieces,path,folder,original,counts,levels)
    if counts["candidate"]!=counts["compiled"]+counts["invalid"]+counts["dependent"]:
        raise ValueError("Mismatch in candidate counts")
    report=dict(counts,source_sha256=REFERENCE,limited=bool(limit),stage=only or "both",
                image=image,text_bytes=len(code),matched=counts["matched"],levels=levels,excluded_prior=len(skip),
                scope="Self-contained arm64 snippets matching the original instruction bytes between adjacent function starts. No proof of source signatures, high-level semantics or game integration.")
    replace(folder/"report.json",json.dumps(report,indent=2)+"\n")
    shutil.copyfile(__file__,folder/"recover_independent.py")
    print(report,flush=True)
    if counts["matched"]:
        rebuild(folder)


if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("folder",type=Path)
    parser.add_argument("--extract",action="store_true")
    parser.add_argument("--limit",type=int)
    parser.add_argument("--only",choices=("game","retry","extended"))
    parser.add_argument("--image",default="minecraftpe")
    parser.add_argument("--optimize-remaining",action="store_true")
    args=parser.parse_args()
    if args.extract:
        extract(args.folder,args.limit,args.only,args.image,args.optimize_remaining)
    else:
        rebuild(args.folder)
