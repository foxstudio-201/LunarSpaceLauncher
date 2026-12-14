"""Recover the single camera record using component declarations and verify a byte round trip.

The enclosing JSON shape is provisional. See brarchive-extractor/docs/mcb-format.md and
the CameraDefinitions.json file from the pinned local bds-docs snapshot.
"""
from hashlib import sha256
from io import BytesIO
import json
import math
from pathlib import Path
import struct
from zipfile import ZipFile

from bedrock_resources import REFERENCE
from game_recovery_progress import OUTPUT, read, replace

ASSET="data/resource_packs/vanilla/cameras/death.json.mcb"
KEY="minecraft:camera_entity"
MAGIC=b"\x7fMCB"


def fnv1a(name):
    value=0x811c9dc5
    for c in name.encode("utf8"):
        value=((value^c)*0x01000193)&0xffffffff
    return value


class Camera:
    def __init__(self,root):
        self.root=root.resolve()
        schema,=self.root.rglob("CameraDefinitions.json")
        self.definitions=read(schema)
        self.components={}
        self.names={}
        for name,item in self.definitions["properties"].items():
            code=fnv1a(name)
            if code in self.names:
                raise ValueError("Ambiguous component ID")
            self.names[code]=name
            definition=self.resolve(schema.parent,item)
            if definition["title"]!=name or definition["type"]!="object":
                raise ValueError("Unexpected component kind")
            props=definition.get("properties",{})
            ordered=sorted(props.items(),key=lambda row:row[1]["x-ordinal-index"])
            if [spec["x-ordinal-index"] for _,spec in ordered]!=list(range(len(ordered))):
                raise ValueError("Non-consecutive property order")
            self.components[name]=[(k,self.resolve(schema.parent,s)) for k,s in ordered]

    def resolve(self,parent,spec):
        if "$ref" not in spec:
            return spec
        file=(parent/spec["$ref"]).resolve()
        if not file.is_relative_to(self.root):
            raise ValueError("Unexpected component reference")
        return {**read(file),**spec}

    @staticmethod
    def number(spec,value):
        if (not math.isfinite(value) or spec.get("x-underlying-type")!="float" or
                value<spec.get("minimum",-math.inf) or value>spec.get("maximum",math.inf)):
            raise ValueError("Incompatible camera number")
        return value

    def decode(self,raw):
        buf=BytesIO(raw)
        def take(n):
            data=buf.read(n)
            if len(data)!=n:
                raise ValueError("Short camera record")
            return data
        def integer():
            return int.from_bytes(take(4),"little")
        def string():
            size=take(1)[0]
            if size>127:
                raise ValueError("Unexpected long string")
            return take(size).decode("utf8")
        def field(spec):
            kind=spec["type"]
            if kind=="number":
                return self.number(spec,struct.unpack("<f",take(4))[0])
            if kind=="array":
                n=spec.get("minItems")
                if n is None:
                    if take(1)!=b"\0":
                        raise ValueError("Expected empty ray list")
                    return []
                if n!=spec["maxItems"]:
                    raise ValueError("Variable size vector")
                return [field(spec["items"]) for _ in range(n)]
            if kind=="string":
                value=string()
                if "enum" in spec and value not in spec["enum"]:
                    raise ValueError("Unknown camera mode")
                return value
            if kind=="boolean":
                value=take(1)[0]
                if value>1:
                    raise ValueError("Invalid boolean")
                return bool(value)
            raise ValueError("Unexpected camera type")
        if take(4)!=MAGIC:
            raise ValueError("Invalid camera signature")
        version=struct.unpack("<HHH",take(6))
        if string() or string() or string()!=KEY:
            raise ValueError("Unknown camera document")
        identifier=string()
        n=integer()
        if identifier!="minecraft:death_camera" or n!=13:
            raise ValueError("Expected the reference camera record")
        components={}
        for _ in range(n):
            name=self.names[integer()]
            if name in components:
                raise ValueError("Repeated component")
            components[name]={k:field(v) for k,v in self.components[name]}
        if buf.tell()!=len(raw):
            raise ValueError("Unconsumed camera bytes")
        return {"format_version":".".join(map(str,version)),KEY:{"description":{"identifier":identifier},
                "components":components}}

    def encode(self,document):
        def string(s):
            data=s.encode("utf8")
            if len(data)>127:
                raise ValueError("Unexpected string width")
            return bytes([len(data)])+data
        def field(spec,value):
            if spec["type"]=="number":
                return struct.pack("<f",self.number(spec,value))
            if spec["type"]=="boolean" and type(value) is bool:
                return bytes([value])
            if spec["type"]=="string" and value in spec.get("enum",[value]):
                return string(value)
            if spec["type"]=="array":
                if "maxItems" not in spec and value==[]:
                    return b"\0"
                if len(value)==spec.get("maxItems")==spec.get("minItems"):
                    return b"".join(field(spec["items"],v) for v in value)
            raise ValueError("Unsupported value")
        value=document[KEY]
        parts=[MAGIC,struct.pack("<HHH",*map(int,document["format_version"].split("."))),
               string(""),string(""),string(KEY),string(value["description"]["identifier"]),
               struct.pack("<I",len(value["components"]))]
        for name,data in value["components"].items():
            parts.append(struct.pack("<I",fnv1a(name)))
            for key,spec in self.components[name]:
                parts.append(field(spec,data[key]))
        return b"".join(parts)


def main():
    previous=read(OUTPUT/"mcb-summary.json")
    if previous["source_sha256"]!=REFERENCE or [v["asset"] for v in previous["remaining"]]!=[ASSET]:
        raise ValueError("Unexpected remaining records")
    with ZipFile(OUTPUT/"resources.zip") as z:
        raw=z.read(ASSET)
    model=Camera(OUTPUT/"mcb/docs")
    data=model.decode(raw)
    text=json.dumps(data,indent=2,allow_nan=False)+"\n"
    rebuilt=model.encode(json.loads(text))
    if rebuilt!=raw:
        raise ValueError("Camera failed the round trip")
    malformed=[raw[:-1],raw+b"\0",b"\0"+raw[1:],raw.replace(b"along_camera",b"alien_camera")]
    for item in malformed:
        try:
            model.decode(item)
        except (ValueError,KeyError):
            continue
        raise ValueError("Malformed record accepted")
    path=OUTPUT/"camera-entity.candidate.json"
    replace(path,text)
    if model.encode(read(path))!=raw:
        raise ValueError("Serialized candidate mismatch")
    report=dict(source_sha256=REFERENCE,asset=ASSET,asset_sha256=sha256(raw).hexdigest(),
                bytes=len(raw),components=len(data[KEY]["components"]),component_schema=model.definitions["$id"],
                mcb_version=data["format_version"],binary_round_trip=True,negative_tests=len(malformed),
                root_schema_available=False,game_validated=False,
                scope="Header, component names and values verified by re-encoding. Outer description and components wrapper inferred. No in-game test.")
    replace(OUTPUT/"camera-entity-check.json",json.dumps(report,indent=2)+"\n")
    print(report["bytes"],report["components"],report["binary_round_trip"])


if __name__=="__main__":
    main()
