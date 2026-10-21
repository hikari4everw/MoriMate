import json
import plistlib
import subprocess
from pathlib import Path
from test_candidate import load_script


def project(tmp_path):
    root = tmp_path / "中文 项目"
    (root / "native/DesktopPet/Resources").mkdir(parents=True)
    (root / "native/DesktopPet/Resources/Info.plist").write_bytes(plistlib.dumps({"CFBundleIdentifier": "local.hiyori.companion", "CFBundleExecutable": "DesktopPetApp"}))
    (root / ".runtime/models").mkdir(parents=True)
    (root / ".runtime/models/private-model.bin").write_bytes(b"not bundled")
    return root


def fake_tools(root, monkeypatch, module, fail=None):
    calls = []
    binary = root / ".runtime/test-products/DesktopPetApp"
    binary.parent.mkdir(parents=True)
    binary.write_bytes(b"test executable")
    def run(command, **kwargs):
        calls.append(command)
        if fail and fail in command:
            raise subprocess.CalledProcessError(1, command)
        return subprocess.CompletedProcess(command, 0, str(binary.parent) if "--show-bin-path" in command else "", "")
    monkeypatch.setattr(module.subprocess, "run", run)
    return calls


def test_bundle_contains_only_executable_plist_and_project_path(tmp_path, monkeypatch):
    module = load_script("build_native_app")
    root = project(tmp_path)
    calls = fake_tools(root, monkeypatch, module)
    monkeypatch.setenv("PRIVATE_API_KEY", "do-not-copy-this-secret")
    app = module.build_native_app(root)
    assert app == root / ".runtime/macos/Hiyori.app"
    assert (app / "Contents/MacOS/DesktopPetApp").read_bytes() == b"test executable"
    config = json.loads((app / "Contents/Resources/host.json").read_text())
    assert config == {"project_root": str(root.resolve())}
    info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
    assert info["CFBundleIdentifier"] == "local.hiyori.companion"
    assert "do-not-copy-this-secret" not in str(config)
    assert not list(app.rglob("*.bin"))
    assert any("--verify" in command and "--strict" in command for command in calls)
    assert not any(command[0] == "open" for command in calls)
    assert "--model" not in str(calls)


def test_build_failure_does_not_open_app_or_replace_previous_bundle(tmp_path, monkeypatch):
    module = load_script("build_native_app")
    root = project(tmp_path)
    old = root / ".runtime/macos/Hiyori.app/Contents/old"
    old.parent.mkdir(parents=True)
    old.write_text("previous working application")
    calls = fake_tools(root, monkeypatch, module, fail="build")
    monkeypatch.setattr(module, "ROOT", root)
    assert module.main([]) == 1
    assert old.read_text() == "previous working application"
    assert not any(command[0] == "open" for command in calls)


def test_failed_signature_verification_preserves_existing_app(tmp_path, monkeypatch):
    import pytest
    module = load_script("build_native_app")
    root = project(tmp_path)
    old = root / ".runtime/macos/Hiyori.app/old"
    old.parent.mkdir(parents=True)
    old.write_text("valid previous build")
    fake_tools(root, monkeypatch, module, fail="--verify")
    with pytest.raises(subprocess.CalledProcessError):
        module.build_native_app(root)
    assert old.read_text() == "valid previous build"
