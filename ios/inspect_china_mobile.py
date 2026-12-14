"""Compare the official NetEase mobile distribution with local iOS evidence, without running either game."""
import hashlib
import json
from pathlib import Path
import re
from zipfile import ZipFile
import struct
import xml.etree.ElementTree as ET

def parse_manifest(blob):
    """Read the string pool and element attributes of an Android binary manifest."""
    def u32(p):
        return struct.unpack_from("<I",blob,p)[0]
    def u16(p):
        return struct.unpack_from("<H",blob,p)[0]
    if u16(0)!=3 or u32(4)!=len(blob):
        raise ValueError("Not a binary Android manifest")
    names=[]
    def word(i):
        return "" if i==0xffffffff else names[i]
    stack=[]
    root=None
    pos=u16(2)
    while pos<len(blob):
        code,header,size=struct.unpack_from("<HHI",blob,pos)
        if size<header or header<8 or pos+size>len(blob):
            raise ValueError("Invalid AXML chunk")
        if code==1:
            count=u32(pos+8)
            wide=not(u32(pos+16)&0x100)
            if count*4>size-header:
                raise ValueError("Invalid string count")
            for i in range(count):
                ptr=pos+u32(pos+20)+u32(pos+header+4*i)
                if wide:
                    n=u16(ptr)
                    ptr+=2
                    if n&0x8000:
                        n=((n&0x7fff)<<16)|u16(ptr)
                        ptr+=2
                    names.append(blob[ptr:ptr+2*n].decode("utf-16le"))
                else:
                    ptr+=2 if blob[ptr]&128 else 1
                    n=blob[ptr]
                    ptr+=1
                    if n&128:
                        n=((n&127)<<8)|blob[ptr]
                        ptr+=1
                    names.append(blob[ptr:ptr+n].decode("utf8"))
        elif code==0x102:
            ext=pos+header
            el=ET.Element(word(u32(ext+4)))
            first,stride,total=struct.unpack_from("<HHH",blob,ext+8)
            if stride<20 or header+first+stride*total>size:
                raise ValueError("Invalid element")
            for idx in range(total):
                off=ext+first+stride*idx
                key=word(u32(off+4))
                raw=u32(off+8)
                kind=blob[off+15]
                data=u32(off+16)
                val=word(raw) if raw!=0xffffffff else word(data) if kind==3 else str(data)
                el.set(key,val)
            if stack:
                stack[-1].append(el)
            elif root is None:
                root=el
            else:
                raise ValueError("More than one root")
            stack.append(el)
        elif code==0x103:
            if stack.pop().tag!=word(u32(pos+header+4)):
                raise ValueError("Mismatched closing element")
        pos+=size
    if stack or root is None or root.tag!="manifest":
        raise ValueError("Incomplete manifest")
    return root

BASE=Path(__file__).resolve().parents[1]/"build"
LAB=BASE/"china-edition"
IPA=Path("D:/irioptic ios/original/Minecraft_1.26.52_pbixa2nn.ipa")
APK=LAB/"Minecraft-China-3.10.35.303118-arm64.apk"
ASSETS="assets/assets/"
VANILLA="resource_packs/vanilla/ui/start_screen.json"
NET="resource_packs/vanilla_netease/ui/"
FLAG=b"$is_cocos_enabled_netease"
MARKERS=("is_cocos_enabled_netease","NeteaseCocosUIBaseImage","NeteaseCocosUIBaseText",
         "ccui_packs","btn_goto_game","lobby_setting_screen","vanilla_netease","vanilla_login",
         "CocosUI","CocosUIManager","NeteaseCocos","SetOnlyDrawCocosUI","currentFrameCocosUI",
         "lastFrameCocosUI","CocosUI render node","onResumeCocosUI","XyoLauncherKit","IriOpticShaders")


def digest(path):
    with path.open("rb") as src:
        return hashlib.file_digest(src,"sha256").hexdigest()


def strings_found(blob):
    return [key for key in MARKERS if key.encode("ascii") in blob]


def metadata(element):
    return {m.get("name"):m.get("value") for m in element.findall("meta-data")}


def entry(manifest):
    app=manifest.find("application")
    activities={a.get("name"):a for a in app if a.tag in ("activity","activity-alias")}
    launchers=[]
    for name,act in activities.items():
        for intent in act.findall("intent-filter"):
            actions={a.get("name") for a in intent.findall("action")}
            categories={c.get("name") for c in intent.findall("category")}
            if "android.intent.action.MAIN" in actions and "android.intent.category.LAUNCHER" in categories:
                launchers.append(name)
    launcher,=launchers
    game=metadata(activities[launcher])["gameLauncherActivity"]
    lib=metadata(activities[game])["android.app.lib_name"]
    return dict(package=manifest.get("package"),version=manifest.get("versionName"),
                application=app.get("name"),launcher=launcher,game_activity=game,game_library=lib,
                processes=[activities[x].get("process",app.get("process",manifest.get("package")))
                           for x in [launcher,game]])


def scan_android(z):
    names=z.namelist()
    if len(names)!=len(set(names)):
        raise ValueError("Non-unique ZIP entry names")
    start=entry(parse_manifest(z.read("AndroidManifest.xml")))
    lib="lib/arm64-v8a/lib"+start["game_library"]+".so"
    dex_files=[n for n in names if re.fullmatch(r"classes\d*\.dex",n)]
    activity_strings={"launcher":[],"game_activity":[]}
    for dex in dex_files:
        payload=z.read(dex)
        for key,paths in activity_strings.items():
            token=("L"+start[key].replace(".","/")+";").encode()
            if token in payload:
                paths.append(dex)
    cocos=[n for n in names if n.startswith(ASSETS+"ccui_packs/")]
    scenes=[n for n in cocos if n.endswith(".3")]
    buttons=[]
    for n in scenes:
        d=z.read(n)
        if b"btn_goto_game\x00" in d:
            buttons.append(dict(entry=n,sha256=hashlib.sha256(d).hexdigest(),
                               start_image=b"mainscreen_btn_startgame_new_v3.png\x00" in d,
                               main_menu=b"UIScript/auto_system_mainscreen_0_ui.plist" in d))
    net_start=z.read(ASSETS+NET+"start_screen.json")
    definitions=z.read(ASSETS+NET+"_ui_defs.json")
    ui_files=["start_screen.json","netease/login_game/login_bg.json","lobby_setting_screen.json",
              "netease/lobbyUniversalPopupUI.json"]
    hits=[name for name in ui_files if ("ui/"+name).encode() in definitions and ASSETS+NET+name in names]
    pack_headers={}
    for key in ("vanilla_login","vanilla_netease"):
        doc=json.loads(z.read(ASSETS+"resource_packs/"+key+"/manifest.json"))
        pack_headers[key]={"name":doc["header"]["name"],"types":[m["type"] for m in doc["modules"]]}
    materials=[n for n in names if n.startswith(ASSETS+"renderer/materials/NeteaseCocosUI")]
    return dict(entries=len(names),manifest=start,library=lib,library_bytes=z.getinfo(lib).file_size,
                resources=pack_headers,primary_dex_sha256=hashlib.sha256(z.read("classes.dex")).hexdigest(),
                dex_count=len(dex_files),dex_descriptor_occurrences=activity_strings,
                ccui_files=len(cocos),ccui_type3_files=len(scenes),main_game_buttons=buttons,
                cocos_materials=[Path(n).name for n in materials],
                cocos_materials_with_essl_marker=sum(b"ESSL" in z.read(n) for n in materials),
                referenced_ui_files=hits,net_flag_lines=[k for k,line in enumerate(net_start.splitlines(),1) if FLAG in line],
                vanilla_flag_count=z.read(ASSETS+VANILLA).count(FLAG),
                hides_main_buttons=any(b"main_buttons_and_title_panel@" in line and b"not "+FLAG in line
                                       and b'"visible"' in line for line in net_start.splitlines()),
                native_ascii_markers=strings_found(z.read(lib)))


def scan_international():
    reports=BASE/"game-host"/"analysis"
    launch=json.loads((reports/"launch.json").read_bytes())
    resources=json.loads((reports/"full/asset-check.json").read_bytes())
    sha=digest(IPA)
    if sha!=launch["source_sha256"] or sha!=resources["input_sha256"]:
        raise ValueError("The local IPA differs from the source used for resource extraction")
    with ZipFile(IPA) as original:
        executable=original.read("Payload/minecraftpe.app/minecraftpe")
        tokens=strings_found(executable)
    with ZipFile(reports/"full/resources.zip") as files, ZipFile(reports/"full/graphics.zip") as graphics:
        ui=files.read("data/"+VANILLA)
        extras=[n for n in files.namelist()+graphics.namelist() if re.search(r"vanilla_netease/|ccui_packs/|NeteaseCocosUI",n,re.I)]
        materials=graphics.read("materials.json")
    return dict(sha256=sha,version=launch["version"],entry=launch["main_executable"],
                main_window=launch["nibs"]["MainWindow.nib"]["outlets"],native_ascii_markers=tokens,
                vanilla_flag_count=ui.count(FLAG),extra_resource_name_matches=len(extras),
                cocos_material_mentions=materials.count(b"NeteaseCocosUI"))


def main():
    apple,=json.loads((LAB/"apple.json").read_bytes())["results"]
    if apple["trackId"]!=1243986797 or apple["bundleId"]!="com.netease.mc":
        raise ValueError("Wrong App Store result")
    with ZipFile(APK) as z:
        bad=z.testzip()
        if bad is not None:
            raise ValueError("APK CRC failed for "+bad)
        android=scan_android(z)
    android.update(sha256=digest(APK),bytes=APK.stat().st_size,zip_crc_ok=True)
    if android["sha256"]!="6917d1c564b5d89150f1a37c8fe17862b6722092056ceec6d8aaaf64fb369a7c":
        raise ValueError("This report concerns a different NetEase APK")
    result={"china_android":android,"china_ios_listing":{k:apple[k] for k in
            ["trackId","trackName","version","bundleId","sellerName","fileSizeBytes","minimumOsVersion"]},
            "international_ios":scan_international(),
            "scope":"Static files only. NetEase iOS listing only. No execution, world loading or Metal test."}
    (LAB/"comparison.json").write_text(json.dumps(result,indent=2,ensure_ascii=False)+"\n",encoding="utf8")
    print(json.dumps(result,indent=2,ensure_ascii=False))


if __name__=="__main__":
    main()
