"""Run the game-side world transform and the real pack writer on synthetic PC data."""
import ctypes as c
import json
import math
from pathlib import Path
import runpy
import struct
import subprocess
import sys
import tempfile

OUT = Path("build/game-host")


def convert():
    with tempfile.TemporaryDirectory(prefix="xyo-frame-") as folder:
        exe = Path(folder) / "frame"
        subprocess.run(["clang++", "-std=c++17", "-Wall", "-Wextra", "-Werror",
                        "ios/game/test_world.cpp", "-o", exe], check=True)
        subprocess.run([exe], check=True)


def check(api, path, dimension, source, frames):
    lib = api["lib"]
    archive = str(path.resolve()).encode()
    allocation = lib.iri_shader_translate_scene_1_26_52(archive, dimension)
    assert allocation
    try:
        scene = json.loads(c.string_at(allocation))
    finally:
        lib.iri_shader_free(allocation)
    layouts = [p["raster"]["interface"] for p in scene["passes"]]
    data = json.dumps(layouts, separators=(",", ":")).encode()
    writer = lib.iri_world_create(archive, data, len(data))
    assert writer and layouts
    seen = set()
    checks = 0
    try:
        for index, frame in enumerate(frames):
            sky = 100 if index == 0 else -100
            state = dict(frame, sunPosition=[0,sky,0], moonPosition=[0,-sky,0],
                         upPosition=[0,100,0], shadowLightPosition=[0,100,0],
                         biome=1, temperature=.8, rainfall=.4, blindness=0, nightVision=0)
            params = json.dumps(state).encode()
            assert lib.iri_world_update(writer, source, len(source), params, len(params), index == 0)
            for i, layout in enumerate(layouts):
                length = c.c_size_t()
                addr = lib.iri_world_bytes(writer, i, c.byref(length))
                assert addr and length.value==layout["uniform_buffer_bytes"]
                buf = c.string_at(addr, length.value)
                for item in layout["uniforms"]:
                    key = item["name"]
                    if key not in frame:
                        continue
                    expected = frame[key] if isinstance(frame[key],list) else [frame[key]]
                    kind = "i" if item["type"].startswith("i") else "f"
                    actual = struct.unpack_from("<"+kind*len(expected),buf,item["offset"])
                    assert all(math.isclose(a,b,rel_tol=1e-5,abs_tol=1e-6) for a,b in zip(actual,expected)), (
                        path.name, dimension, index, key, actual, expected)
                    seen.add(key)
                    checks+=1
        assert checks>0 and {"eyeBrightnessSmooth", "isEyeInWater", "worldTime"}.issubset(seen), seen
        return dict(pack=path.name, dimension=dimension, passes=len(layouts),
                    frames=len(frames), fields=sorted(seen), comparisons=checks)
    finally:
        lib.iri_world_free(writer)


def main(core):
    api = runpy.run_path(str(core / "scripts/test-world-inputs.py"))
    raw = api["fixture"](6.25)
    simulated = subprocess.run(["wsl", "-d", "Ubuntu-24.04", "--", "bash", "-lc",
        "clang -std=c11 -O2 -Wall -Wextra -Werror ios/Tests/world_route_test.c "
        "-o build/ios/test-world-route && build/ios/test-world-route"],
        cwd=core, stdout=subprocess.PIPE, check=True)
    dimensions = [int(n) for n in simulated.stdout.splitlines()]
    assert dimensions == [0, -1, 1, 0]
    proc = subprocess.run(["wsl", "-d", "Ubuntu-24.04", "--", "bash", "-lc",
                           "python3 ios/test_game_world.py --convert"],
                          input=raw, stdout=subprocess.PIPE, check=True)
    frames = {d:[] for d in (0,-1,1)}
    for line in proc.stdout.splitlines():
        output = json.loads(line)
        frames[output["dimension"]].append(output["values"])
    for values in frames.values():
        assert len(values)==2
        assert [f["worldTime"] for f in values]==[6000,18000]
        assert [f["isEyeInWater"] for f in values]==[0,1]
        assert [f["rainStrength"] for f in values]==[0,.75]
        assert [f["eyeBrightnessSmooth"] for f in values]==[[16,240],[72,48]]
    runs = []
    for name in ["BSL_v10.1.9.zip","Nostalgia_v5.1.zip"]:
        for dimension in dimensions:
            runs.append(check(api, core/".tools/shader-samples"/name, dimension, raw, frames[dimension]))
    report = dict(input="synthetic camera, bright and underwater states", metal_executed=False,
                  from_minecraft=False, dimension_sequence=dimensions, frames=frames, runs=runs)
    OUT.mkdir(parents=True,exist_ok=True)
    (OUT / "world-check.json").write_text(json.dumps(report, indent=2)+"\n")
    print("Verified",sum(r["comparisons"] for r in runs),"uniform values across",len(runs),"pack loads.")


if __name__=="__main__":
    if sys.argv[1]=="--convert":
        convert()
    else:
        main(Path(sys.argv[1]))
