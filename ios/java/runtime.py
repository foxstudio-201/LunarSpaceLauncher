"""Bundle signed interpreter code and the matching java.base image. No game files in the IPA."""
from pathlib import Path
import hashlib
import json
import tarfile
import shutil
import subprocess
import sys
import zipfile

WORK=Path(__file__).resolve().parents[2]/"build/java-work"
ORIGIN="https://github.com/openjdk-mobile/ios-tools/releases/download/snapshot/"
ARCHIVES={
    "OpenJDK.xcframework.zip":"ae8e22142e45e5c1e9e8e3541829f3cc00584658eb21eeeb0d3612e3fbaf7c9f",
    "java_bundle-device.zip":"37387a48bdd7f1ce1d3a38e88356e61288673c91b42ef27cf1b71d27e05cc54a",
}

CONFIG_URL = ("https://download.java.net/java/GA/jdk27.0.1.1/"
              "c3a705caf5044be8aa0b09e62be69b20/4/GPL/openjdk-27.0.1.1_macos-aarch64_bin.tar.gz")
CONFIG_HASH = "ba98a8271a715587b25048096380d6d8ccfb38fb2edcd005cd40feb7e60189cc"


def prepare_config():
    # Bring the missing standard properties and platform-independent Java classes
    # in line with the signed Java 27 VM. Do not use any desktop executables.
    import io
    archive = WORK / "jdk27.tar.gz"
    if not archive.exists():
        subprocess.run(["curl", "-fsSL", "--proto", "=https", "--retry", "2",
                        CONFIG_URL, "-o", str(archive)], check=True)
    with archive.open("rb") as f:
        if hashlib.file_digest(f,"sha256").hexdigest() != CONFIG_HASH:
            raise ValueError("Unexpected JDK archive")
    target = WORK / "config27"
    prefix = "./jdk-27.0.1.1.jdk/Contents/Home/"
    with tarfile.open(archive,mode="r|gz") as tar:
        for member in tar:
            name = member.name.removeprefix(prefix)
            if not member.isfile() or ".." in name.split("/"):
                continue
            if name in ("jmods/java.logging.jmod", "jmods/jdk.unsupported.jmod", "jmods/java.management.jmod", "jmods/jdk.zipfs.jmod"):
                with zipfile.ZipFile(io.BytesIO(tar.extractfile(member).read())) as classes:
                    for entry in classes.namelist():
                        if (not entry.startswith("classes/") or not entry.endswith(".class")
                                or entry=="classes/module-info.class" or ".." in entry.split("/")):
                            continue
                        out = target / "boot" / entry.removeprefix("classes/")
                        out.parent.mkdir(parents=True, exist_ok=True)
                        out.write_bytes(classes.read(entry))
                continue
            if not (name.startswith(("conf/security/", "lib/security/")) or name in (
                "include/jvmti.h","lib/tzdb.dat","conf/net.properties","conf/logging.properties",
                "conf/jaxp.properties","conf/sound.properties")):
                continue
            output = target / name
            output.parent.mkdir(parents=True,exist_ok=True)
            output.write_bytes(tar.extractfile(member).read())
    for required in ["include/jvmti.h","conf/security/java.security","lib/security/cacerts","lib/tzdb.dat",
                     "boot/java/util/logging/LogManager.class"]:
        if not (target/required).is_file():
            raise ValueError("Required JDK file absent: "+required)


def prepare_verifier():
    inputs = json.loads(Path(__file__).with_name("openjdk-verify.json").read_text())
    base = "https://raw.githubusercontent.com/openjdk/jdk/" + inputs["revision"] + "/src/"
    for source, expected in inputs["files"].items():
        folder = WORK / ("management" if "libmanagement/" in source or source.endswith("/jmm.h") else "verifier")
        folder.mkdir(exist_ok=True)
        output = folder / Path(source).name
        if not output.exists():
            subprocess.run(["curl", "-fsSL", "--proto", "=https", "--retry", "2",
                            base + source, "-o", str(output)], check=True)
        if hashlib.sha256(output.read_bytes()).hexdigest() != expected:
            raise ValueError("Unexpected OpenJDK source: " + source)
        # The generated JNI headers in these units only declare the methods
        # being defined. C definitions and prototypes use the same JNI types.
        if "libmanagement/" in source and source.endswith(".c") and output.stem!="management":
            (folder / ("sun_management_" + output.stem + ".h")).write_text('#include "jni.h"\n')


IOS_RELEASE = "f98c4133c72d39e06ceac42b57cc4477c52105fc"
IOS_LIBS = {
    "libOSMesa.8.dylib": "4f0d130c8a175b327f10e0eb64b69ea4e3a8da2d403074b0ff284888b5bcf131",
    "libMoltenVK.dylib": "3f7c86723de929d276a136f8dbc43158b061b81cdcd2da48e7fa40aabe7c3543",
    "libglapi.0.dylib": "091b6216406cbe3f6e5569691b8c117eff9ab40a98ebff6ee8cfab22e4d30f6f",
    "liblwjgl.dylib": "e75a256e691a0da3837c271ed6a5fd29115ff3339c46c2856196b5e4313439e5",
    "liblwjgl_opengl.dylib": "0fd536a2d84cbcf9784cc678e9c8fc03c75726625e7ae86c88359f1380655a01",
    "liblwjgl_stb.dylib": "7b23e0aa6ff3a1d8091a0b40aa77b5b50c3955d479c9d6566881d2cb7f34f59c",
    "liblwjgl_tinyfd.dylib": "c1efe5739e6ef17b85bf75f63dfb3c0ff44a1eebedd6ca8a4f523b500b0747ff",
    "libopenal.dylib": "bbb2ae66e1e8bb05d6ba7e5253abbeafd8b65d195b066ebba8ea28db0530416a",
}


def prepare_lwjgl():
    folder=WORK/"ios-libraries"
    folder.mkdir(exist_ok=True)
    for entry,digest in IOS_LIBS.items():
        path="Natives/resources/Frameworks/"+entry
        source=WORK/"Amethyst"/path
        dest=folder/entry
        if source.exists() and hashlib.sha256(source.read_bytes()).hexdigest()==digest:
            shutil.copyfile(source,dest)
        if not dest.exists():
            url=f"https://raw.githubusercontent.com/AngelAuraMC/Amethyst-iOS/{IOS_RELEASE}/{path}"
            subprocess.run(["curl","-fsSL","--proto","=https","--retry","2",url,"-o",str(dest)],check=True)
        if hashlib.sha256(dest.read_bytes()).hexdigest()!=digest:
            raise ValueError("Unexpected iOS runtime library: "+entry)


def prepare():
    WORK.mkdir(parents=True,exist_ok=True)
    prepare_config()
    prepare_verifier()
    prepare_lwjgl()
    from bindings import prepare as make_bindings
    make_bindings(WORK,IOS_RELEASE)
    import ios_glfw
    ios_glfw.prepare(WORK)
    javac=Path("D:/dev-tools/jdk-17/bin/javac.exe")
    from kernel_aot import prepare as compile_kernels
    compile_kernels(WORK,javac)
    out=WORK/"bootstrap"
    out.mkdir(exist_ok=True)
    subprocess.run([str(javac),"-J-Djava.io.tmpdir="+str(WORK),"-encoding","UTF-8","--release","8","-d",str(out),
                    str(Path(__file__).with_name("XyoEntry.java")),
                    str(Path(__file__).with_name("HotSampler.java")),
                    str(Path(__file__).with_name("Arm64Math.java"))],check=True)
    # Keep the small headless Java desktop subset on the bootstrap class
    # path, before the downloaded optional desktop modules. No game code.
    icon_support=sorted(Path(__file__).with_name("imageio").glob("*.java"))
    assert len(icon_support)==3
    subprocess.run([str(javac),"-J-Djava.io.tmpdir="+str(WORK),"-encoding","UTF-8","--release","8",
                    "-d",str(WORK/"config27"/"boot"),*map(str,icon_support)],check=True)
    with zipfile.ZipFile(WORK/"xyo-entry.jar","w",zipfile.ZIP_DEFLATED) as jar:
        entry="studio/xyo/launcher/XyoEntry.class"
        jar.write(out/entry,entry)
        entry="studio/xyo/launcher/Arm64Math.class"
        jar.write(out/entry,entry)
        entry="studio/xyo/launcher/HotSampler.class"
        jar.write(out/entry,entry)
        jar.writestr("META-INF/services/java.nio.file.spi.FileSystemProvider",
                     b"jdk.nio.zipfs.ZipFileSystemProvider\n")
    for file,digest in ARCHIVES.items():
        archive=WORK/file
        if not archive.exists():
            subprocess.run(["curl","-fsSL","--proto","=https","--retry","2",ORIGIN+file,"-o",str(archive)],check=True)
        if hashlib.sha256(archive.read_bytes()).hexdigest()!=digest:
            raise ValueError("Unexpected OpenJDK release. Check the new build and pin its hash before use.")
        with zipfile.ZipFile(archive) as z:
            for entry in z.infolist():
                if entry.filename.startswith(("OpenJDK.xcframework/ios-arm64/","java_bundle-device/")):
                    z.extract(entry,WORK/"zero")


def embed_hotspot(app):
    # This is the same signed-build input used for the Java 21 class image.
    # Only files from the pinned archive are bundled. Nothing is loaded from Documents.
    import io
    archive=WORK/"jre21.zip"
    if not archive.exists():
        subprocess.run(["curl","-fsSL","--proto","=https","--retry","2",
                        "https://assets.angelauramc.dev/openjdk/ios-arm64/jre21-ios-aarch64.zip",
                        "-o",str(archive)],check=True)
    if hashlib.sha256(archive.read_bytes()).hexdigest()!="64043966e5e67e47bd244bb1e27f52367895674699f46693703ebd9a120b73fa":
        raise ValueError("Unrecognized HotSpot input")
    result=[]
    with zipfile.ZipFile(archive) as z:
        if len(z.namelist())!=1: raise ValueError("Unexpected runtime archive")
        with tarfile.open(fileobj=io.BytesIO(z.read(z.namelist()[0])),mode="r|xz") as t:
            for member in t:
                path=member.name.removeprefix("./")
                if not member.isfile() or not (path=="release" or path.startswith(("lib/","conf/","legal/"))):
                    continue
                if ".." in path.split("/") or "\\" in path or ":" in path: raise ValueError(path)
                name="HotSpot21/"+path
                target=app/name
                target.parent.mkdir(parents=True,exist_ok=True)
                with target.open("wb") as f:
                    shutil.copyfileobj(t.extractfile(member),f)
                if name.endswith(".dylib"):target.chmod(0o755)
                result.append(name)
    for required in ["lib/server/libjvm.dylib","lib/libjava.dylib","lib/modules","conf/security/java.security"]:
        if "HotSpot21/"+required not in result: raise ValueError(required)
    return result


def embed(app):
    files=["xyo-entry.jar"]+embed_hotspot(app)
    from ios.java.bindings import MODULES
    (app/"ios-java").mkdir(exist_ok=True)
    for module,digest in MODULES.items():
        name=module+".jar"
        source=WORK/"ios-libraries"/name
        if hashlib.sha256(source.read_bytes()).hexdigest()!=digest:
            raise ValueError("Unexpected LWJGL Java archive")
        shutil.copyfile(source,app/"ios-java"/name)
        files.append("ios-java/"+name)
    (app/"Frameworks").mkdir(exist_ok=True)
    files.append("Frameworks/libglfw.dylib")
    shutil.copyfile(WORK/"glfw-ios/glfw-license.txt",app/"glfw-license.txt")
    files.append("glfw-license.txt")
    for name,digest in IOS_LIBS.items():
        src=WORK/"ios-libraries"/name
        if hashlib.sha256(src.read_bytes()).hexdigest()!=digest:
            raise ValueError("Invalid native library at package time")
        file=app/"Frameworks"/name
        shutil.copyfile(src,file)
        file.chmod(0o755)
        files.append("Frameworks/"+name)
    shutil.copyfile(WORK/"xyo-entry.jar",app/"xyo-entry.jar")
    for name in ["lib/modules","release"]:
        dest=app/"lib"/name
        dest.parent.mkdir(parents=True,exist_ok=True)
        shutil.copyfile(WORK/"zero/java_bundle-device"/name,dest)
        files.append("lib/"+name)
    config=WORK/"config27"
    jar=app/"lib/java-compat.jar"
    with zipfile.ZipFile(jar,"w",compression=zipfile.ZIP_STORED) as boot:
        for source in sorted((config/"boot").rglob("*.class")):
            entry=zipfile.ZipInfo(source.relative_to(config/"boot").as_posix())
            boot.writestr(entry,source.read_bytes())
    (app/"lib/compat.sha256").write_text(hashlib.sha256(jar.read_bytes()).hexdigest(),encoding="ascii")
    files.extend(["lib/java-compat.jar","lib/compat.sha256"])
    for source in sorted(config.rglob("*")):
        if source.is_relative_to(config/"boot") or source.is_relative_to(config/"include"):
            continue
        if not source.is_file():
            continue
        name=source.relative_to(config).as_posix()
        dest=app/"lib"/name
        dest.parent.mkdir(parents=True,exist_ok=True)
        shutil.copyfile(source,dest)
        files.append("lib/"+name)
    return files


if __name__=="__main__" and sys.argv[1:]==["--prepare"]:
    prepare()
