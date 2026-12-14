"""Test independent arm64 linking of each verified source group without launching a program."""
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile

from game_recovery_progress import OUTPUT, read, replace


def main():
    a=OUTPUT.parent
    results=read(a/"recovered-sources.json")
    inputs={}
    for group,item in results["groups"].items():
        category,name=group.split("/")
        folder=a/("recovered-libraries/"+name if category=="libraries" else
                  "recovered-main" if name=="first" else "recovered-"+name)
        lib=folder/"libRecoveredLeaves.a"
        if hashlib.sha256(lib.read_bytes()).hexdigest()!=read(folder/"rebuilt.json")["sha256"]:
            raise ValueError("Library hash changed")
        ids=set()
        for index in sorted(folder.glob("group-*.json")):
            ids.update("_xyo_leaf_"+n for n in read(index)["sha256"])
        if len(ids)!=item["matched"]:
            raise ValueError("Invalid source group")
        name=item["image"]
        files,decls=inputs.setdefault(name,([],set()))
        if decls.intersection(ids):
            raise ValueError("Repeated name")
        files.append(lib)
        decls.update(ids)
    report={}
    with tempfile.TemporaryDirectory(prefix="xyo-link-test-") as tmp:
        for image,(files,expected) in inputs.items():
            # Temporary link checks, no original executable or imported program.
            output=Path(tmp)/"object-check"
            subprocess.run(["/usr/lib/llvm-19/bin/ld64.lld","-arch","arm64","-platform_version",
                            "ios","16.0","27.1","-dylib","-undefined","error","-no_adhoc_codesign",
                            "-all_load",*files,"-o",output],check=True)
            def nm(flag):
                return set(subprocess.check_output(["llvm-nm-19","-g","-j",flag,output],text=True).splitlines())
            defined=nm("-U")
            unresolved=nm("-u")
            if defined!=expected or unresolved:
                raise ValueError(f"Unresolved names for {image} or a different set of exports")
            report[image]=dict(archives=len(files),defined=len(defined),undefined=len(unresolved))
    count=sum(item["defined"] for item in report.values())
    if count!=results["total"]:
        raise ValueError("Missing code in the link test")
    data=dict(groups=report,defined=count,original_executable_linked=False,executed=False,
              scope="Link test only for independently recovered fragments, with synthetic names and no entry point.")
    replace(a/"recovered-link.json",json.dumps(data,indent=2)+"\n")
    print(count,"names linked with no unresolved imports in the isolated groups.")


if __name__=="__main__":
    main()
