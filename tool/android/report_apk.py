"""Check the preview APK and publish the facts as run annotations."""
import hashlib
import os
import pathlib
import struct
import subprocess
import sys
import zipfile

apk = pathlib.Path(sys.argv[1])
tools = sorted(
    (pathlib.Path(os.environ["ANDROID_HOME"]) / "build-tools").iterdir(),
    key=lambda p: [int(x) if x.isdigit() else 0 for x in p.name.replace("-", ".").split(".")],
)[-1]


def run(*args):
    result = subprocess.run([str(a) for a in args], capture_output=True, text=True)
    return result.returncode, result.stdout + result.stderr


def note(title, text, level="notice"):
    for old, new in (("%", "%25"), ("\r", "%0D"), ("\n", "%0A")):
        text = text.replace(old, new)
    print(f"::{level} title={title}::{text}")


_, badging = run(tools / "aapt2", "dump", "badging", apk)
keep = ("package:", "minSdkVersion", "sdkVersion", "targetSdkVersion", "uses-permission", "native-code", "application-label:")
note("APK manifest", "\n".join(l for l in badging.splitlines() if l.startswith(keep)))
_, tree = run(tools / "aapt2", "dump", "xmltree", apk, "--file", "AndroidManifest.xml")
services = [l.strip() for l in tree.splitlines() if "MediaSession" in l or "foregroundServiceType" in l or "Service" in l]
note("APK services", "\n".join(services[:20]) or "none found")

code, certs = run(tools / "apksigner", "verify", "--print-certs", apk)
note("APK signature", certs[:1500], "notice" if code == 0 else "error")
failed = code != 0

code, output = run(tools / "zipalign", "-c", "-P", "16", "4", apk)
note("APK zip alignment 16 KB", "ok" if code == 0 else output[-1500:], "notice" if code == 0 else "warning")

rows = []
with zipfile.ZipFile(apk) as archive:
    for name in sorted(archive.namelist()):
        if not (name.startswith("lib/arm64-v8a/") and name.endswith(".so")):
            continue
        data = archive.read(name)
        offset, = struct.unpack_from("<Q", data, 0x20)
        size, count = struct.unpack_from("<HH", data, 0x36)
        aligns = [
            struct.unpack_from("<Q", data, offset + i * size + 48)[0]
            for i in range(count)
            if struct.unpack_from("<I", data, offset + i * size)[0] == 1
        ]
        rows.append(f"{name.split('/')[-1]} {min(aligns)}")
note("APK arm64 library alignment", "\n".join(rows))
if not any(r.startswith("libmpv") for r in rows):
    note("APK libraries", "libmpv is missing", "error")
    failed = True

digest = hashlib.sha256(apk.read_bytes()).hexdigest()
note("APK file", f"{apk.name} {apk.stat().st_size} bytes sha256 {digest}")
sys.exit(1 if failed else 0)
