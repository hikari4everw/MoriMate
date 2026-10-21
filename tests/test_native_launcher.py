import json
import pytest
from test_candidate import load_script


def test_launcher_validates_saved_local_model_instead_of_missing_default(tmp_path, monkeypatch):
    module = load_script("run_local")
    (tmp_path / ".runtime").mkdir()
    (tmp_path / ".runtime/model-selection.json").write_text(json.dumps({"selection": "qwen38-rp"}))
    monkeypatch.setattr(module, "ROOT", tmp_path)
    monkeypatch.setattr(module.os, "chdir", lambda _: None)
    monkeypatch.setattr(module.sys, "argv", ["run_local.py", "--web"])
    chosen = []
    def record(root, key):
        chosen.append(key)
        raise RuntimeError("stop before launching any services")
    monkeypatch.setattr(module, "model_launch", record)
    with pytest.raises(SystemExit):
        module.main()
    assert chosen == ["qwen38-rp"]
