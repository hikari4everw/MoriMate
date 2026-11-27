"""Build and locally sign the macOS host. No credentials or model files are bundled."""
import argparse
import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def build_native_app(root: Path, configuration: str = "release") -> Path:
    root = root.resolve()
    desktop = root / "desktop"
    if not (desktop / "node_modules/.bin/electron-vite").is_file():
        subprocess.run(["npm", "ci", "--include=dev"], cwd=desktop, check=True)
    subprocess.run(["npm", "--prefix", str(desktop), "run", "build"], check=True)
    command = ["swift", "build", "--package-path", str(root / "native/DesktopPet"),
               "--build-path", str(root / ".runtime/native-build"), "-c", configuration]
    subprocess.run(command, check=True)
    products = subprocess.run(command + ["--show-bin-path"], check=True, capture_output=True, text=True).stdout.strip()
    parent = root / ".runtime/macos"
    parent.mkdir(parents=True, exist_ok=True)
    output = parent / "Hiyori.app"
    with tempfile.TemporaryDirectory(prefix=".native-build-", dir=parent) as temporary:
        app = Path(temporary) / "Hiyori.app"
        (app / "Contents/MacOS").mkdir(parents=True)
        (app / "Contents/Resources").mkdir()
        shutil.copy2(Path(products) / "DesktopPetApp", app / "Contents/MacOS/DesktopPetApp")
        shutil.copy2(root / "native/DesktopPet/Resources/Info.plist", app / "Contents/Info.plist")
        (app / "Contents/Resources/host.json").write_text(json.dumps({"project_root": str(root)}, ensure_ascii=False))
        subprocess.run(["codesign", "--force", "--sign", "-", str(app)], check=True)
        subprocess.run(["codesign", "--verify", "--strict", str(app)], check=True)
        previous = parent / "Hiyori.previous.app"
        if previous.exists():
            shutil.rmtree(previous)
        if output.exists():
            output.rename(previous)
        try:
            app.rename(output)
        except OSError:
            if previous.exists():
                previous.rename(output)
            raise
    return output


def main(argv=None):
    parser = argparse.ArgumentParser(description="构建并启动本地签名 Hiyori 原生桌宠")
    parser.add_argument("--configuration", choices=["debug", "release"], default="release")
    args = parser.parse_args(argv)
    try:
        app = build_native_app(ROOT, args.configuration)
        print(f"本地 App：{app}", flush=True)
        subprocess.run(["open", str(app)], check=True)
        return 0
    except (OSError, subprocess.CalledProcessError) as exc:
        print(f"构建或启动失败，未绕过系统安全检查：{exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
