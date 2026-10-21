"""Throwaway private-API evaluation ONLY. Never changes the production Swift package.

User-authorized 2026-10-20: evaluate drawsBackground KVC in isolation.
Run: .venv/bin/python tests/fixtures/build_native_transparency_probe.py
Start the separate native_shell_backend.py fixture before opening this app.
"""
from pathlib import Path
import plistlib
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[2]


def build_probe():
    work = ROOT / ".runtime/native-transparency-probe"
    package = work / "package"
    package.mkdir(parents=True, exist_ok=True)
    source = ROOT / "native/DesktopPet"
    shutil.copy2(source / "Package.swift", package / "Package.swift")
    for name in ("Sources", "Tests"):
        shutil.copytree(source / name, package / name, dirs_exist_ok=True)
    window = package / "Sources/DesktopPetCore/NativeWindowController.swift"
    code = window.read_text()
    marker = "        webView.underPageBackgroundColor = .clear"
    assert code.count(marker) == 1
    window.write_text(code.replace(marker, marker + '\n        webView.setValue(false, forKey: "drawsBackground") // PROTOTYPE ONLY'))
    test = package / "Tests/DesktopPetCoreTests/WebKitTransparencyTests.swift"
    test.write_text(test.read_text().replace("        web.underPageBackgroundColor = .clear",
        '        web.underPageBackgroundColor = .clear\n        web.setValue(false, forKey: "drawsBackground") // PROTOTYPE ONLY'))
    command = ["swift", "build", "--package-path", str(package), "--build-path", str(work / "build")]
    subprocess.run(command, check=True)
    binary = Path(subprocess.check_output(command + ["--show-bin-path"], text=True).strip()) / "DesktopPetApp"
    app = work / "Hiyori Transparency Probe.app"
    (app / "Contents/MacOS").mkdir(parents=True, exist_ok=True)
    shutil.copy2(binary, app / "Contents/MacOS/DesktopPetApp")
    with (app / "Contents/Info.plist").open("wb") as stream:
        plistlib.dump({
            "CFBundleExecutable": "DesktopPetApp",
            "CFBundleIdentifier": "local.hiyori.transparency-probe",
            "CFBundleName": "Hiyori Transparency Probe",
            "CFBundlePackageType": "APPL",
            "LSMinimumSystemVersion": "14.0",
            "NSPrincipalClass": "NSApplication",
            "HiyoriTestFixture": True,
            "NSAppTransportSecurity": {"NSAllowsLocalNetworking": True},
        }, stream)
    subprocess.run(["codesign", "--force", "--sign", "-", str(app)], check=True)
    subprocess.run(["codesign", "--verify", "--strict", str(app)], check=True)
    print(f"PROTOTYPE ONLY: {app}")
    print("Fixture origin: http://127.0.0.1:12495; production package unchanged")
    return app


if __name__ == "__main__":
    build_probe()
