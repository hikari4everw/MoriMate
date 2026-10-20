"""Disposable native UI fixture. No production database, selection or cloud credentials.

Run with .venv/bin/python tests/fixtures/native_shell_backend.py
The only shared assets are read-only renderer and Live2D files.
"""
import asyncio
import json
import sys
import tempfile
import wave
import math
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "backend/src"))
PORT = 12495


def prepare_root(root):
    root = Path(root)
    (root / "config").mkdir(exist_ok=True)
    config = json.loads((ROOT / "config/companion.json").read_text())
    config["voice_label"] = "独立测试 WAV（非真实音色）"
    (root / "config/companion.json").write_text(json.dumps(config))
    (root / "config/persona.md").write_text("独立原生宿主测试。")
    (root / "backend").mkdir(exist_ok=True)
    (root / "backend/live2d-models").symlink_to(ROOT / "backend/live2d-models", target_is_directory=True)
    (root / "desktop/out").mkdir(parents=True, exist_ok=True)
    (root / "desktop/out/renderer").symlink_to(ROOT / "desktop/out/renderer", target_is_directory=True)
    return root


class FixedModel:
    async def stream(self, *args, **kwargs):
        yield '{"zh":"你好，这是独立窗口测试。","ja":"こんにちは、テストです。","emotion":"joy"}'
        await asyncio.sleep(3)
        yield '{"zh":"第二句稍后到达。","ja":"次の文です。"}'


class FixtureVoice:
    def __init__(self, root):
        self.root = root

    async def async_generate_audio(self, text):
        # Audible deterministic WAV for transport/playback; not a substitute for real voice acceptance.
        path = self.root / "fixture.wav"
        with wave.open(str(path), "wb") as audio:
            audio.setparams((1, 2, 24000, 0, "NONE", "not compressed"))
            audio.writeframes(b"".join(struct.pack("<h", int(3000 * math.sin(2 * math.pi * 440 * i / 24000))) for i in range(24000)))
        return str(path)


class NoCapture:
    async def windows(self):
        return []


if __name__ == "__main__":
    import uvicorn
    from open_llm_vtuber.companion.app import create_app
    with tempfile.TemporaryDirectory(prefix="hiyori-native-") as temporary:
        root = prepare_root(temporary)
        uvicorn.run(create_app(root, model=FixedModel(), voice=FixtureVoice(root), capture=NoCapture()),
                    host="127.0.0.1", port=PORT)
