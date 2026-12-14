"""Run on the Windows build host. Uses only local verified client artifacts and the WSL JRE 21."""
import hashlib
import json
from pathlib import Path
import subprocess

from aot_plan import generate

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
WORK = ROOT / "build/java-work"
HOST = WORK / "host21"
META = "c777c905e70200bf7320364d9478b6c069c5599c348cbb22498b9d79e7f2faab"
JAVA = "usr/lib/jvm/java-21-openjdk-amd64/bin/java"

def main():
    if generate(WORK / "check-client.jar") != (HERE / "AOTPlan.inc").read_text(encoding="ascii"):
        raise ValueError("Stale adapter plan")
    metadata = (WORK / "1.21.1.json").read_bytes()
    if hashlib.sha256(metadata).hexdigest() != META:
        raise ValueError("Unsupported metadata")
    hashes = {Path(a["path"]).name: a["sha1"] for item in json.loads(metadata)["libraries"]
              if (a := item["downloads"].get("artifact"))}
    for path in (HOST / "math-libs").iterdir():
        if path.suffix.lower() == ".jar" and hashlib.sha1(path.read_bytes()).hexdigest() != hashes.get(path.name):
            raise ValueError("Unexpected dependency " + path.name)
    if not (HOST / JAVA).is_file():
        raise FileNotFoundError("Extract local WSL OpenJDK 21 JRE under " + str(HOST))
    subprocess.run(["D:/dev-tools/jdk-17/bin/javac.exe", "-J-Djava.io.tmpdir=" + str(ROOT / "build/temp"),
                    "--release", "8", "-d", HOST / "classes", HERE / "Arm64Math.java", HERE / "TestPerlin.java"],
                   cwd=ROOT, check=True)
    script = """
set -eu
export TMPDIR="$PWD/build/temp"
clang -O2 -Wall -Wextra -Werror -ffp-contract=off -std=c11 -fPIC -shared \
  -Ibuild/java-work/zero/OpenJDK.xcframework/ios-arm64/Headers \
  -Ibuild/java-work/config27/include -Ibuild/java-work \
  ios/java/test_bridge.c -l:libcrypto.so.3 -o build/java-work/host21/libxyo-test.so
cd build/java-work/host21
mkdir -p logs
for mode in vanilla single batch; do
    : > logs/java-console.log
    """ + JAVA + """ -Xint -Xcheck:jni -XX:-UsePerfData -Djava.io.tmpdir="$TMPDIR" -Duser.home="$PWD" \
      -cp 'classes:../check-client.jar:math-libs/*' probe.TestPerlin "$mode" 128 > "$mode.log" 2>&1 \
      || { head -25 "$mode.log";exit 1; }
    cat logs/java-console.log >> "$mode.log"
    grep 'samples=' "$mode.log"
    if grep -qi 'warning' "$mode.log"; then exit 1; fi
done
grep -q 'AOT noise=1' single.log
if grep -q 'AOT eoi' single.log; then exit 1; fi
grep -q 'AOT eoi' batch.log
grep -q 'AOT Perlin batch active' batch.log
cmp vanilla.bin single.bin
cmp vanilla.bin batch.bin
sha256sum vanilla.bin single.bin batch.bin
"""
    subprocess.run(["wsl", "-d", "Ubuntu-24.04", "--", "bash", "-lc", "bash -s"],
                   input=script.encode("utf8"), cwd=ROOT, check=True)
    if (HOST / "vanilla.bin").stat().st_size != 133 * 128 * 8:
        raise ValueError("Incomplete comparison")

if __name__ == "__main__":
    main()
