"""Disposable native UI fixture. No production database, selection or cloud credentials.

Run with .venv/bin/python tests/fixtures/native_shell_backend.py
The only shared assets are read-only renderer and Live2D files.
"""
import asyncio
import argparse
import shlex
import json
import sys
import tempfile
import wave
import math
import struct
import time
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


def prepare_service_project(root):
    root = Path(root)
    root.mkdir(parents=True, exist_ok=True)
    root = prepare_root(root).resolve()
    (root / ".venv/bin").mkdir(parents=True)
    python = root / ".venv/bin/python"
    python.write_text("#!/bin/sh\nexec " + shlex.quote(str(ROOT / ".venv/bin/python")) + ' "$@"\n')
    python.chmod(0o755)
    (root / "scripts").mkdir()
    launcher = f"""import sys
from pathlib import Path
sys.path.insert(0, {str(ROOT / 'tests/fixtures')!r})
from native_shell_backend import FixedModel, FixtureVoice, NoCapture
from open_llm_vtuber.companion.app import create_app
import uvicorn
root = Path({str(root)!r})
uvicorn.run(create_app(root, model=FixedModel(), voice=FixtureVoice(root), capture=NoCapture(),
    database_path=root / '.runtime/fixture.sqlite3'), host='127.0.0.1', port=12495)
"""
    (root / "scripts/run_local.py").write_text(launcher)
    return root


class FixedModel:
    def __init__(self, delay=3, record=None):
        self.delay = delay
        self.record = record or (lambda *args, **kwargs: None)

    async def stream(self, *args, **kwargs):
        try:
            self.record("model-first")
            yield '{"zh":"你好，这是独立窗口测试。","ja":"こんにちは、これは独立したデスクトップの音声テストです。","emotion":"joy"}'
            await asyncio.sleep(self.delay)
            self.record("model-second")
            yield '{"zh":"第二句稍后到达。","ja":"次の文です。"}'
            self.record("model-complete")
        except asyncio.CancelledError:
            self.record("model-cancelled")
            raise


class PlaybackRecorder:
    def __init__(self, app, record):
        self.app, self.record = app, record

    async def __call__(self, scope, receive, send):
        async def recorded_receive():
            message = await receive()
            if message["type"] == "websocket.receive" and "text" in message:
                data = json.loads(message["text"])
                if data.get("type") in {"audio-play-start", "stop-speech", "interrupt-signal", "frontend-playback-complete"}:
                    self.record(data["type"], turn_id=data.get("turn_id"))
            return message

        async def recorded_send(message):
            if message["type"] == "websocket.send" and "text" in message:
                data = json.loads(message["text"])
                if data.get("type") in {"audio", "sentence", "turn-timing", "speech-stopped"}:
                    fields = {k: data[k] for k in ("turn_id", "sentence_id", "first_audio_seconds", "model_wait_seconds", "synthesis_seconds") if k in data}
                    self.record(data["type"], **fields)
            await send(message)

        await self.app(scope, recorded_receive, recorded_send)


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
    parser = argparse.ArgumentParser()
    parser.add_argument("--service-project", type=Path)
    parser.add_argument("--roxy", action="store_true", help="固定输出使用已运行的本地 Roxy；不启动引擎")
    parser.add_argument("--owner-fixture", action="store_true", help="临时主人服务12393，独立数据库并托管本地Roxy，仅用于原生App验收")
    parser.add_argument("--record", type=Path, help="仅记录事件标识与耗时，不记录正文")
    args = parser.parse_args()
    if args.service_project:
        print(prepare_service_project(args.service_project))
        raise SystemExit(0)
    with tempfile.TemporaryDirectory(prefix="hiyori-native-") as temporary:
        root = prepare_root(temporary)
        voice = FixtureVoice(root)
        managed = None
        if args.owner_fixture:
            from open_llm_vtuber.companion.voices import VoiceCatalog
            from open_llm_vtuber.companion.voice_service import VoiceService
            class FixtureCatalog(VoiceCatalog):
                def __init__(self):
                    super().__init__(ROOT)
                    self.root = root
                def path(self, value):
                    return (ROOT / value).resolve()
            managed = VoiceService(root, catalog=FixtureCatalog())
            config = json.loads((root / "config/companion.json").read_text())
            config.update(model="固定测试输出", supports_vision=False)
            (root / "config/companion.json").write_text(json.dumps(config))
        elif args.roxy:
            from open_llm_vtuber.companion.voices import VoiceCatalog, VoiceSynthesizer
            voice = VoiceSynthesizer(VoiceCatalog(ROOT), "roxy")
            voice.cache_dir = root / "audio"
            config = json.loads((root / "config/companion.json").read_text())
            config["voice_label"] = "独立固定文本测试 · Roxy3.0"
            (root / "config/companion.json").write_text(json.dumps(config))
        def record(event, **fields):
            if args.record:
                args.record.parent.mkdir(parents=True, exist_ok=True)
                with args.record.open("a") as output:
                    output.write(json.dumps({"event": event, "time": time.monotonic(), **fields}) + "\n")
        app = create_app(root, model=FixedModel(delay=12 if args.roxy or args.owner_fixture else 3, record=record),
                         voice=None if managed else voice, voice_service=managed, capture=NoCapture())
        uvicorn.run(PlaybackRecorder(app, record), host="127.0.0.1", port=12393 if args.owner_fixture else PORT)
