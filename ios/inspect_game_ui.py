"""Read the UIKit launch graph from the supplied Bedrock IPA without running it."""
from io import BytesIO
import struct
from pathlib import Path
import argparse
import hashlib
import json
import plistlib

from bedrock_resources import PREFIX, REFERENCE, checked_source


def decode_nib(data):
    # Layout reference: https://github.com/matsmattsson/nibsqueeze/blob/master/NibArchive.md
    stream = BytesIO(data)

    def take(size):
        if size > len(data) - stream.tell():
            raise ValueError("Truncated nib")
        return stream.read(size)

    def number():
        result = 0
        for shift in range(0, 35, 7):
            byte = take(1)[0]
            result |= (byte & 127) << shift
            if byte & 128:
                return result
        raise ValueError("Invalid nib integer")

    if take(10) != b"NIBArchive":
        raise ValueError("Expected NIBArchive")
    major, minor, no, oo, nk, ok, nv, ov, nc, oc = struct.unpack("<10I", take(40))
    if (major, minor) != (1, 10) or not 50 <= oo <= ok <= ov <= oc <= len(data):
        raise ValueError("Unrecognized nib layout")
    stream.seek(oo)
    objects = [(number(), number(), number()) for _ in range(no)]
    stream.seek(ok)
    keys = [take(number()).decode("utf-8") for _ in range(nk)]
    stream.seek(oc)
    classes = []
    for _ in range(nc):
        length = number()
        take(number() * 4)
        classes.append(take(length).rstrip(b"\0").decode("utf-8"))
    stream.seek(ov)
    values = []
    for _ in range(nv):
        key, kind = keys[number()], take(1)[0]
        if kind == 10:
            ref = int.from_bytes(take(4), "little")
            if ref >= no:
                raise ValueError("Invalid nib object")
            value = ("ref", ref)
        elif kind == 8:
            value = take(number())
        elif kind <= 7 or kind == 9:
            take([1, 2, 4, 8, 0, 0, 4, 8, 0, 0][kind])
            value = None
        else:
            raise ValueError("Unexpected nib field")
        values.append((key, value))
    if stream.tell() != oc:
        raise ValueError("Nib value table length mismatch")
    result = []
    for cls, first, count in objects:
        if first + count > len(values):
            raise ValueError("Invalid nib value range")
        result.append((classes[cls], values[first:first+count]))
    return result


def describe_nib(payload):
    objects = decode_nib(payload)
    def value(index, name):
        return dict(objects[index][1])[name]

    def ref(index, name):
        kind, target = value(index, name)
        if kind != "ref":
            raise ValueError("Expected an object reference")
        return target

    def string(index):
        if objects[index][0] != "NSString":
            raise ValueError("Expected an archived string")
        return value(index, "NS.bytes").decode("utf-8")

    def label(index):
        cls = objects[index][0]
        if cls == "UIClassSwapper":
            return string(ref(index, "UIClassName"))
        if cls == "UIProxyObject":
            return string(ref(index, "UIProxiedObjectIdentifier"))
        return cls

    connections = []
    for index, (kind, _) in enumerate(objects):
        if kind == "UIRuntimeOutletConnection":
            connections.append(dict(source=label(ref(index, "UISource")),
                                    outlet=string(ref(index, "UILabel")),
                                    target=label(ref(index, "UIDestination"))))
    return {"sha256": hashlib.sha256(payload).hexdigest(), "objects": len(objects),
            "outlets": connections}


def inspect(ipa):
    with checked_source(ipa, REFERENCE) as source:
        info = plistlib.loads(source.read(PREFIX + "Info.plist"))
        names = source.namelist()
        paths = [info["NSMainNibFile"] + ".nib", "minecraftpeViewController.nib"]
        graphs = {name: describe_nib(source.read(PREFIX + "en.lproj/" + name)) for name in paths}
        source_extensions = (".xcodeproj/project.pbxproj", ".xcworkspace/contents.xcworkspacedata",
                             ".cpp", ".mm", ".swift", ".swiftmodule", ".swiftinterface", ".bc", ".a", ".o")
        artifacts = [path for path in names if path.endswith(source_extensions) or
                     ".dSYM/" in path or ".xcframework/" in path]
        binary = PREFIX + info["CFBundleExecutable"]
        with source.open(binary) as stream:
            header = take_header(stream)
    return {"version": info["CFBundleVersion"], "source_sha256": REFERENCE,
            "main_executable": info["CFBundleExecutable"], "nibs": graphs,
            "project_and_relink_files": artifacts, **header,
            "scope": "Static launch metadata and build inputs. The GPU path cannot be inferred from the nib alone."}


def take_header(stream):
    # Only inspect whether the pinned arm64 executable includes embedded LLVM IR.
    header = stream.read(32)
    magic, cpu, _, file_type, count, size = struct.unpack_from("<6I", header)
    if (magic, cpu, file_type) != (0xfeedfacf, 0x0100000c, 2) or size > 32*1024*1024:
        raise ValueError("Unexpected Bedrock executable")
    commands = stream.read(size)
    position = 0
    has_llvm = False
    for _ in range(count):
        command, width = struct.unpack_from("<II", commands, position)
        if width < 8 or position + width > len(commands):
            raise ValueError("Invalid load command size")
        if command == 0x19:
            name = commands[position+8:position+24].rstrip(b"\0")
            if name == b"__LLVM":
                has_llvm = True
        position += width
    if position != size:
        raise ValueError("Truncated command list")
    return {"embedded_llvm_segment": has_llvm}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("ipa", type=Path)
    result = inspect(parser.parse_args().ipa)
    output = Path("build/game-host/analysis/launch.json")
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(result, indent=2)+"\n", encoding="utf-8")
    print(output)
