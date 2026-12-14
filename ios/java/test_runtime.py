"""Offline checks for the Apple class-library converter. Run with WSL Python."""
import ctypes
import hashlib
import io
import re
import struct
import subprocess
import tarfile
import unittest
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
WORK = HERE.parents[1] / "build/java-work"


def digest(data):
    return hashlib.sha256(data).hexdigest()


class RuntimeTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        WORK.mkdir(exist_ok=True, parents=True)
        obj = WORK / "test-classimage.so"
        subprocess.run(["cc", "-Wall", "-Werror", "-O2", "-shared", "-fPIC",
                        HERE / "ClassImage.c", "-lz", "-o", obj], check=True, cwd=WORK)
        cls.library = ctypes.CDLL(str(obj))
        convert = cls.library.XyoClassZip
        convert.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p, ctypes.c_size_t]
        convert.restype = ctypes.c_size_t
        cls.convert = convert

    def test_rejects_bad_image_offsets(self):
        output = ctypes.create_string_buffer(512)
        for raw in [b"", bytes(40), struct.pack("<7I", 0xcafedada, 65536, 0, 1, 1, 128, 256)]:
            self.assertEqual(self.convert(raw, len(raw), output, len(output)), 0)

    def test_lwjgl_linkage(self):
        rows=WORK/"bindings.inc"
        if not rows.exists():
            self.skipTest("Build first to collect LWJGL")
        table=[re.findall('"([^"]+)"',entry) for entry in rows.read_text().splitlines()]
        count=0
        for lib in sorted({row[0] for row in table}):
            file=WORK/"ios-libraries"/lib
            exports=subprocess.check_output(["llvm-objdump-19","--macho","--exports-trie",file],text=True)
            symbols=set(re.findall(r" _(Java_\w+)",exports))
            found={key for name,_,_,_,short,long in table if name==lib for key in (short,long) if key in symbols}
            self.assertEqual(found,symbols)
            count+=len(found)
        self.assertEqual(count,4247)

    def test_archives(self):
        pins = (HERE / "JavaRuntime.m").read_text()
        for major in (8, 17, 21, 25):
            with self.subTest(java=major):
                archive = WORK / f"jre{major}.zip"
                if not archive.exists():
                    self.skipTest(f"Missing local input {archive}")
                row = re.search(rf"@{major}:@\[(.*?)\]", pins, re.S)[1]
                values = [a or int(b) for a, b in re.findall(r'@(?:"([0-9a-f]+)"|(\d+))', row)]
                raw = archive.read_bytes()
                self.assertEqual([len(raw), hashlib.sha1(raw).hexdigest(), digest(raw)], values[:3])
                with zipfile.ZipFile(archive) as z:
                    entry, = z.infolist()
                    self.assertEqual([30+sum(struct.unpack_from("<HH",raw,26)),
                                      entry.compress_size, entry.file_size], values[3:6])
                    with tarfile.open(fileobj=io.BytesIO(z.read(entry))) as tar:
                        member = tar.getmember("./lib/rt.jar" if major == 8 else "./lib/modules")
                        self.assertEqual([member.offset_data,member.size], values[7:9])
                        image = tar.extractfile(member).read()
                result = image
                if major > 8:
                    out = ctypes.create_string_buffer(len(image))
                    count = self.convert(image, len(image), out, len(out))
                    self.assertGreater(count, 0)
                    result = out[:count]
                self.assertEqual(digest(result), values[-1])
                with zipfile.ZipFile(io.BytesIO(result)) as classes:
                    self.assertIsNone(classes.testzip())
                    names = classes.namelist()
                    self.assertEqual(len(names), len(set(names)))
                    self.assertIn("java/util/logging/Logger.class", names)
                    self.assertIn("java/lang/management/ManagementFactory.class", names)
                    self.assertIn("sun/misc/Unsafe.class", names)
                    if major > 8:
                        self.assertNotIn("java/lang/Object.class", names)
                        for entry in classes.infolist():
                            self.assertEqual(entry.compress_type, zipfile.ZIP_STORED)
                            self.assertFalse(entry.extra)
                            self.assertFalse(entry.filename.startswith("/") or ".." in entry.filename.split("/"))


if __name__ == "__main__":
    unittest.main(verbosity=2)
