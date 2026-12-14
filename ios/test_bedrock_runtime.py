"""Packaging tests with small, inert file fixtures. No game, Metal or phone involved."""
import io
from pathlib import Path
import plistlib
import struct
import tempfile
import unittest
from zipfile import ZipFile

from bedrock_build import stage_runtime
from bedrock_resources import copy_assets,verify_assets,index,DEST,PREFIX

def files(items):
    fp=io.BytesIO()
    with ZipFile(fp,"w") as z:
        for name,content in items.items():
            z.writestr(name,content)
    return ZipFile(fp)

class DataTests(unittest.TestCase):
    def test_assets_keep_their_relative_game_paths(self):
        with files({PREFIX+"data/gui/start.json":b"ui",PREFIX+"data/renderer/mat.bin":b"msl",
                    PREFIX+"minecraftpe":b"app",PREFIX+"libswiftIU.dylib":b"not a resource"}) as src:
            out=io.BytesIO()
            with ZipFile(out,"w") as temp:
                copy_assets(src,temp)
            with ZipFile(out) as dest:
                verify_assets(src,dest)
                self.assertEqual(dest.namelist(),[DEST+"data/gui/start.json",DEST+"data/renderer/mat.bin"])
                self.assertEqual(index(src)["files"],2)

    def test_unsafe_and_conflicting_names(self):
        for invalid in ("../a","bad.so","bad.exe","bad.ipa"):
            with files({PREFIX+"data/"+invalid:b"a"}) as z, self.assertRaises(ValueError):
                index(z)
        # Windows normalizes the name at write time. Simulate the name as
        # read from a foreign ZIP, before ZipInfo replaces backslashes.
        with files({PREFIX+"data/a/b":b"a"}) as z, self.assertRaises(ValueError):
            z.infolist()[0].orig_filename=PREFIX+"data/a\\b"
            index(z)
        with files({PREFIX+"data/A":b"x",PREFIX+"data/a":b"y"}) as z, self.assertRaises(ValueError):
            index(z)

    def test_modified_assets_detected(self):
        with files({PREFIX+"data/a":b"x"}) as src:
            for bad in ({},{DEST+"data/a":b"y"},{DEST+"data/b":b"x"}):
                with files(bad) as dest, self.assertRaises(ValueError):
                    verify_assets(src,dest)

class ProviderTests(unittest.TestCase):
    def setUp(self):
        temp=tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.dest=Path(temp.name)/"stage"
        self.src=Path(temp.name)/"TestComponent.framework"
        self.src.mkdir()
        self.meta={"CFBundleExecutable":"TestComponent","CFBundlePackageType":"FMWK",
                   "NSPrincipalClass":"TestComponent"}
        (self.src/"Info.plist").write_bytes(plistlib.dumps(self.meta))
        self.file=self.src/"TestComponent"
        self.header=struct.pack("<4I",0xfeedfacf,0x0100000c,0,6)
        self.markers=b"XyoBedrockRuntime\x00startFrom:client:completion:\x00"

    def test_no_component_is_not_a_game(self):
        self.assertEqual(stage_runtime(None,self.dest),{})
        with self.assertRaises(ValueError):
            stage_runtime(self.file,self.dest)

    def test_ordinary_library_and_main_executable_are_rejected(self):
        for data in (self.header,struct.pack("<4I",0xfeedfacf,0x0100000c,0,2)+self.markers):
            self.file.write_bytes(data)
            with self.assertRaises(ValueError):
                stage_runtime(self.src,self.dest)

    def test_stage_only_requests_linking_does_not_report_success(self):
        self.file.write_bytes(self.header+self.markers)
        (self.src/"Headers").mkdir()
        (self.src/"Headers"/"test.h").write_text("test")
        manifest=stage_runtime(self.src,self.dest)
        self.assertNotIn("RuntimeLinked",manifest)
        self.assertEqual(manifest["RuntimeFiles"],["Info.plist","TestComponent"])
        self.assertEqual((self.dest/self.src.name/self.file.name).read_bytes(),self.file.read_bytes())

if __name__=="__main__":
    unittest.main()
