from pathlib import Path
import importlib.util


def test_native_fixture_uses_disposable_state_and_fixed_output(tmp_path):
    spec = importlib.util.spec_from_file_location("native_fixture", "tests/fixtures/native_shell_backend.py")
    fixture = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(fixture)
    root = fixture.prepare_root(tmp_path)
    assert root.resolve() == tmp_path.resolve()
    assert not (root / ".runtime/companion.sqlite3").exists()
    assert not (root / ".runtime/model-selection.json").exists()
    assert (root / "config/persona.md").read_text() == "独立原生宿主测试。"
    assert (root / "backend/live2d-models").resolve() == (Path("backend/live2d-models").resolve())
    assert fixture.PORT == 12495
