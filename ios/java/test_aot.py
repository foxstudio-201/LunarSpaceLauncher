"""Host tests for the AOT bridge. Run after the Java IPA build on the Windows build host."""
from pathlib import Path
import os
import subprocess
import unittest
import zipfile
import aot_plan
import kernel_aot

HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[1]
WORK=ROOT/"build/java-work"

class TestAOT(unittest.TestCase):
    def test_rejects_unsupported_instructions(self):
        with self.assertRaisesRegex(ValueError,"Unsupported AOT instruction"):
            kernel_aot.translate("  static double fade(double);\n   0: newarray int")

    def test_class_plans(self):
        client=WORK/"check-client.jar"
        if not client.exists():
            self.skipTest("Local 1.21.1 client required for fingerprint check")
        self.assertEqual(aot_plan.generate(client),(HERE/"AOTPlan.inc").read_text(encoding="ascii"))
        with zipfile.ZipFile(client) as jar:
            for name,plan in aot_plan.PLANS.items():
                raw=jar.read(name+".class")
                a,b,extra,i,j,body=plan(raw) if callable(plan) else aot_plan.adapter(raw,*plan)
                updated=(raw[:8]+aot_plan.u2(b+(6 if extra else 0))+raw[10:a]+extra+raw[a:i]+body+raw[j:])
                old=aot_plan.inspect(raw)[2]
                new=aot_plan.inspect(updated)[2]
                self.assertEqual(old.keys(),new.keys())
                differences=[m for m in old if raw[slice(*old[m])]!=updated[slice(*new[m])]]
                self.assertEqual(len(differences),1,name)
                if not callable(plan):
                    self.assertEqual(differences,[plan[0]])

    @unittest.skipUnless(os.name=="nt","Uses the WSL build toolchain")
    def test_play_mode(self):
        subprocess.run(["wsl","-d","Ubuntu-24.04","--","bash","-lc",
                        'export TMPDIR="$PWD/build/temp"; '
                        'clang -std=c11 -Wall -Wextra -Werror ios/java/test_play_mode.c '
                        '-o build/java-work/test_play_mode && build/java-work/test_play_mode'],
                       cwd=ROOT,check=True)

    @unittest.skipUnless(os.name=="nt","Uses the build JDK and the packaged Java entry")
    def test_account_entry(self):
        work=WORK/"test-entry"
        work.mkdir(exist_ok=True)
        entry=work/"xyo-entry.jar"
        with zipfile.ZipFile(ROOT/"build/XyoLauncher-Java-unsigned.ipa") as ipa:
            entry.write_bytes(ipa.read("Payload/XyoLauncher.app/xyo-entry.jar"))
        jdk=Path("D:/dev-tools/jdk-17/bin")
        subprocess.run([jdk/"javac.exe","-J-Djava.io.tmpdir="+str(work),"--release","8","-cp",entry,
                        "-d",work,HERE/"TestAccountEntry.java"],check=True)
        subprocess.run([jdk/"java.exe","-Djava.io.tmpdir="+str(work),"-cp",str(entry)+os.pathsep+str(work),
                        "probe.TestAccountEntry",work],check=True)

    @unittest.skipUnless(os.name=="nt","Uses the build JDK")
    def test_sprite_batch(self):
        jdk=Path("D:/dev-tools/jdk-17/bin")
        work=WORK/"test-batch"
        work.mkdir(exist_ok=True)
        src=(HERE/"Arm64Math.java").read_text(encoding="utf8")
        src=src.replace("native void advance(Object sprite,int count);",
                        "void advance(Object sprite,int count){while(count-->0)((TestBatch)sprite).step();}")
        src=src.replace("native void emit(Object texture,int x,int y,int frame);",
                        "void emit(Object texture,int x,int y,int frame){((TestBatch)texture).submit(x,y,frame);}")
        (work/"Arm64Math.java").write_text(src,encoding="utf8")
        subprocess.run([jdk/"javac.exe","-J-Djava.io.tmpdir="+str(work),"--release","8","-d",work,
                        work/"Arm64Math.java",HERE/"TestBatch.java"],check=True)
        subprocess.run([jdk/"java.exe","-Djava.io.tmpdir="+str(work),"-cp",work,
                        "studio.xyo.launcher.TestBatch"],check=True)

    @unittest.skipUnless(os.name=="nt","Uses the iOS build host's JDK and WSL toolchain")
    def test_native_arithmetic(self):
        jdk=Path("D:/dev-tools/jdk-17/bin")
        work=WORK.resolve()
        tmp="-J-Djava.io.tmpdir="+str(work)
        kernel_aot.prepare(work,jdk/"javac.exe")
        subprocess.run([jdk/"javac.exe",tmp,"--release","8","-d",work,
                        HERE/"KernelMath.java",HERE/"TestKernels.java"],check=True)
        subprocess.run([jdk/"java.exe","-Djava.io.tmpdir="+str(work),"-cp",work,"TestKernels",
                        work/"fixtures.dat"],check=True)
        subprocess.run(["wsl","-d","Ubuntu-24.04","--","bash","-lc",
                        'export TMPDIR="$PWD/build/temp"; '
                        'clang -O2 -ffp-contract=off -std=c11 -Wall -Wextra -Werror -Ibuild/java-work '
                        'ios/java/test_kernels.c -o build/java-work/test_kernels && '
                        'build/java-work/test_kernels build/java-work/fixtures.dat'],cwd=ROOT,check=True)

if __name__=="__main__":
    unittest.main(verbosity=2)
