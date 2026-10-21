import asyncio
import time
from concurrent.futures import ThreadPoolExecutor

import pytest
from fastapi.testclient import TestClient
from starlette.websockets import WebSocketDisconnect
from test_app import make_client, until, Capture
from open_llm_vtuber.companion.app import create_app

ORIGIN = {"origin": "http://127.0.0.1:12393"}


def closed(ws):
    with pytest.raises(WebSocketDisconnect) as result:
        for _ in range(64):
            ws.receive_json()
    assert result.value.code == 4409


def test_health_identity_and_takeover_without_owner(tmp_path):
    with make_client(tmp_path) as client:
        health = client.get("/health").json()
        assert health["service"] == "hiyori-companion" and health["api_version"] == 1
        assert client.post("/api/owner-takeover", headers=ORIGIN).json() == {"status": "released"}
        assert "/api/owner-takeover" not in [r.path for r in client.app.state.sharing.app.routes]


@pytest.mark.parametrize("origin", [None, "null", "https://evil.test", "http://127.0.0.1:12394", "http://127.0.0.1:12393/path"])
def test_takeover_rejects_non_owner_origin(tmp_path, origin):
    with make_client(tmp_path) as client:
        headers = {} if origin is None else {"origin": origin}
        assert client.post("/api/owner-takeover", headers=headers).status_code == 403


def test_takeover_releases_owner_and_preserves_history(tmp_path):
    with make_client(tmp_path) as client:
        with client.websocket_connect("/client-ws") as old:
            until(old, "memories")
            old.send_json({"type": "settings", "muted": True})
            until(old, "status")
            old.send_json({"type": "text-input", "text": "接管前的记录"})
            until(old, "audio")
            assert client.post("/api/owner-takeover", headers=ORIGIN).status_code == 200
            closed(old)
            with client.websocket_connect("/client-ws") as new:
                assert until(new, "history")["items"][0]["text"] == "接管前的记录"
                with client.websocket_connect("/client-ws") as duplicate:
                    closed(duplicate)
                new.send_json({"type": "status"})
                assert until(new, "status")["role"] == "owner"


def test_concurrent_takeovers_still_admit_only_one_owner(tmp_path):
    with make_client(tmp_path) as client:
        with client.websocket_connect("/client-ws") as old:
            until(old, "memories")
            with ThreadPoolExecutor(2) as pool:
                results = list(pool.map(lambda _: client.post("/api/owner-takeover", headers=ORIGIN).status_code, range(2)))
            assert results == [200, 200]
            closed(old)
            with client.websocket_connect("/client-ws") as new:
                until(new, "memories")
                with client.websocket_connect("/client-ws") as duplicate:
                    closed(duplicate)


def test_takeover_during_generation_waits_for_cleanup_and_timeout_is_503(tmp_path, monkeypatch):
    import open_llm_vtuber.companion.app as module

    class SlowModel:
        async def stream(self, *args, **kwargs):
            try:
                yield '{"zh":"正在生成。","ja":"生成中です。"}'
                await asyncio.sleep(60)
            finally:
                await asyncio.sleep(0.2)

    make_client(tmp_path)
    monkeypatch.setattr(module, "OWNER_TAKEOVER_TIMEOUT", 0.02, raising=False)
    with TestClient(create_app(tmp_path, model=SlowModel(), voice=object(), capture=Capture())) as client:
        with client.websocket_connect("/client-ws") as old:
            until(old, "memories")
            old.send_json({"type": "text-input", "text": "开始生成"})
            until(old, "sentence")
            assert client.post("/api/owner-takeover", headers=ORIGIN).status_code == 503
            # Retrying does not start or kill services; cleanup eventually releases the same owner.
            monkeypatch.setattr(module, "OWNER_TAKEOVER_TIMEOUT", 1)
            assert client.post("/api/owner-takeover", headers=ORIGIN).status_code == 200
            closed(old)


def test_owner_takeover_leaves_guest_connection_and_database_untouched(tmp_path):
    from starlette.routing import Mount

    with make_client(tmp_path) as client:
        sharing = client.app.state.sharing
        client.portal.call(sharing.registry.set_password, "test-only")
        sharing.address, sharing.enabled = "127.0.0.1", True
        # Serve both test apps on the same ASGI loop, as the real guest listener does.
        client.app.router.routes.insert(0, Mount("/fixture-guest", app=sharing.app))
        base = sharing.origin + "/fixture-guest"
        login = client.post(base + "/api/login", json={"password": "test-only"}, headers={"origin": sharing.origin})
        assert login.status_code == 200
        assert client.post(base + "/api/owner-takeover", headers={"origin": sharing.origin}).status_code in (404, 405)
        with client.websocket_connect(base.replace("http", "ws") + "/client-ws", headers={"origin": sharing.origin}) as guest:
            until(guest, "memories")
            with client.websocket_connect("/client-ws") as owner:
                until(owner, "memories")
                assert client.post("/api/owner-takeover", headers=ORIGIN).status_code == 200
                closed(owner)
                guest.send_json({"type": "status"})
                assert until(guest, "status")["role"] == "guest"


def test_health_reports_owned_launcher_instance_without_reading_credentials(tmp_path, monkeypatch):
    monkeypatch.setenv("HIYORI_LAUNCH_ID", "controlled-instance")
    with make_client(tmp_path) as client:
        assert client.get("/health").json()["launch_id"] == "controlled-instance"


def test_concurrent_takeover_deadline_includes_admission_wait(tmp_path, monkeypatch):
    import open_llm_vtuber.companion.app as module

    class SlowCleanupModel:
        async def stream(self, *args, **kwargs):
            try:
                yield '{"zh":"生成中。","ja":"生成中です。"}'
                await asyncio.sleep(60)
            finally:
                await asyncio.sleep(0.6)

    make_client(tmp_path)
    monkeypatch.setattr(module, "OWNER_TAKEOVER_TIMEOUT", 0.1)
    with TestClient(create_app(tmp_path, model=SlowCleanupModel(), voice=object(), capture=Capture())) as client:
        with client.websocket_connect("/client-ws") as old:
            until(old, "memories")
            old.send_json({"type": "text-input", "text": "固定测试"})
            until(old, "sentence")
            def takeover(_):
                started = time.monotonic()
                response = client.post("/api/owner-takeover", headers=ORIGIN)
                return response.status_code, time.monotonic() - started
            with ThreadPoolExecutor(4) as pool:
                results = list(pool.map(takeover, range(4)))
            assert [status for status, _ in results] == [503] * 4
            assert max(elapsed for _, elapsed in results) < 0.25
