#!/usr/bin/env python3
"""LAN Audio Sync protocol, pairing, permission and streaming regression tests."""
from __future__ import annotations

import importlib.util
import json
import os
import tempfile
import threading
import time
import urllib.error
import urllib.request
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "scripts" / "a16een-audio-sync"

with tempfile.TemporaryDirectory() as temporary:
    temp = Path(temporary)
    os.environ["HOME"] = str(temp / "home")
    os.environ["XDG_CONFIG_HOME"] = str(temp / "config")
    os.environ["XDG_STATE_HOME"] = str(temp / "state")
    os.environ["XDG_RUNTIME_DIR"] = str(temp / "runtime")
    import importlib.machinery
    import sys
    loader = importlib.machinery.SourceFileLoader("a16een_audio_sync", str(SCRIPT))
    spec = importlib.util.spec_from_loader(loader.name, loader)
    assert spec is not None
    audio = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = audio
    loader.exec_module(audio)

    audio.STATE_DIR = temp / "state" / "a16een" / "audio-sync"
    audio.STATE_FILE = audio.STATE_DIR / "state.json"
    audio.RUNTIME_HOME = temp / "runtime"
    audio.SYNC_PLAYER_SOCKET = audio.RUNTIME_HOME / "sync-player.sock"
    audio.SYNC_PLAYER_PID = audio.STATE_DIR / "player.pid"
    audio.EXTERNAL_MPV_SOCKET = temp / "config" / "a16een" / "mpv.sock"
    audio.MUSIC_PLAYER_SOCKET = audio.RUNTIME_HOME / "music.sock"

    assert audio.safe_peer_ip("192.168.1.22")
    assert audio.safe_peer_ip("10.0.0.4")
    assert audio.safe_peer_ip("127.0.0.1")
    assert not audio.safe_peer_ip("8.8.8.8")
    assert not audio.safe_peer_ip("example.com")

    music = temp / "song.mp3"
    music.write_bytes(b"ID3" + b"A" * 2048)
    assert audio.normalize_media(str(music)) == ("file", str(music.resolve()))
    assert audio.normalize_media("https://media.example/test.mp3") == ("url", "https://media.example/test.mp3")
    try:
        audio.normalize_media("file:///etc/passwd")
        raise AssertionError("file URLs must not be accepted as share URLs")
    except (OSError, ValueError):
        pass
    try:
        audio.normalize_media(str(temp / "not-a-file.exe"))
        raise AssertionError("unknown media extensions must be rejected")
    except (OSError, ValueError):
        pass

    # Pair approval sends a one-time shared token back to the requesting device.
    state = audio.new_state()
    state["incoming"] = [{
        "id": "a" * 32,
        "sender_id": "b" * 32,
        "sender_name": "Laptop B",
        "ip": "127.0.0.1",
        "port": 43817,
        "request_key": "request-key-" + ("x" * 32),
        "created_at": time.time(),
    }]
    audio.save_state(state)
    with mock.patch.object(audio, "post_json", return_value={"ok": True}) as callback:
        accepted = audio.accept_pairing("a" * 32)
    assert accepted["ok"]
    callback_payload = callback.call_args.args[1]
    assert len(callback_payload["token"]) >= 40
    state = audio.read_state()
    assert state["peers"][0]["id"] == "b" * 32
    assert state["peers"][0]["role"] == "receiver"
    assert state["incoming"] == []

    # The requester accepts only the matching, live one-time pairing response.
    outgoing = [{
        "id": "c" * 32,
        "peer_id": "d" * 32,
        "ip": "127.0.0.1",
        "port": 43817,
        "request_key": "one-time-key-" + ("z" * 32),
        "status": "pending",
        "created_at": time.time(),
    }]
    state["outgoing"] = outgoing
    audio.save_state(state)
    completed = audio.handle_pair_complete({
        "request_id": "c" * 32,
        "request_key": outgoing[0]["request_key"],
        "token": callback_payload["token"],
        "peer_id": "d" * 32,
        "peer_name": "Laptop D",
        "peer_port": 43817,
    }, "127.0.0.1")
    assert completed["ok"]
    state = audio.read_state()
    peer = next(item for item in state["peers"] if item["id"] == "d" * 32)
    assert peer["role"] == "controller" and peer["token"] == callback_payload["token"]

    # Pair rejections are reported only to the device that sent the matching request.
    state = audio.read_state()
    state["outgoing"] = [{
        "id": "9" * 32, "peer_id": "8" * 32, "ip": "127.0.0.1", "port": 43817,
        "request_key": "reject-key-" + ("r" * 32), "status": "pending", "created_at": time.time(),
    }]
    audio.save_state(state)
    rejected = audio.handle_pair_rejected({
        "request_id": "9" * 32,
        "request_key": "reject-key-" + ("r" * 32),
        "peer_id": "8" * 32,
    }, "127.0.0.1")
    assert rejected["ok"] and audio.read_state()["outgoing"][0]["status"] == "rejected"
    try:
        audio.handle_pair_rejected({
            "request_id": "9" * 32, "request_key": "wrong",
            "peer_id": "8" * 32,
        }, "127.0.0.1")
        raise AssertionError("a mismatched pairing rejection must not be trusted")
    except ValueError:
        pass

    try:
        audio.handle_pair_complete({
            "request_id": "c" * 32, "request_key": "wrong",
            "token": callback_payload["token"], "peer_id": "d" * 32,
            "peer_port": 43817,
        }, "127.0.0.1")
        raise AssertionError("a mismatched pairing key must be rejected")
    except ValueError:
        pass

    # The HTTP service streams only the currently shared file and honours byte ranges.
    state = audio.read_state()
    state["peers"] = [{
        "id": "b" * 32, "name": "Laptop B", "ip": "127.0.0.1",
        "port": 43817, "token": "t" * 48, "role": "controller",
    }]
    state["session"] = {
        "id": "e" * 32, "revision": 1, "active": True,
        "mode": "external", "player_socket": str(audio.EXTERNAL_MPV_SOCKET),
        "source_type": "file", "source": str(music), "title": "song.mp3",
    }
    audio.save_state(state)
    server = audio.AudioSyncHTTPServer(("127.0.0.1", 0), audio.AudioSyncHandler)
    audio._HTTP_SERVER = server
    audio.mpv_status = lambda _path: {
        "path": str(music), "title": "song.mp3", "duration": 15.0,
        "position": 3.25, "paused": False, "eof": False,
    }
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    base = "http://127.0.0.1:" + str(server.server_port)

    request = urllib.request.Request(base + "/v1/state", headers={"Authorization": "Bearer " + "t" * 48})
    with urllib.request.urlopen(request, timeout=2) as response:
        data = json.loads(response.read())
    assert data["ok"] and data["session"]["active"]
    assert data["session"]["title"] == "song.mp3"
    assert data["session"]["position"] == 3.25
    assert "token=" in data["session"]["media_url"]

    range_request = urllib.request.Request(
        base + "/v1/media/" + "e" * 32 + "?token=" + "t" * 48,
        headers={"Range": "bytes=4-10"},
    )
    with urllib.request.urlopen(range_request, timeout=2) as response:
        chunk = response.read()
        assert response.status == 206
        assert response.headers.get("Content-Range") == "bytes 4-10/2051"
        assert len(chunk) == 7

    unauthenticated = urllib.request.Request(base + "/v1/state")
    try:
        urllib.request.urlopen(unauthenticated, timeout=2)
        raise AssertionError("unpaired devices must not read shared session state")
    except urllib.error.HTTPError as error:
        assert error.code == 403

    server.shutdown()
    server.server_close()
    thread.join(timeout=2)
    audio._HTTP_SERVER = None

    # Only the paired controller may change the receiver's system output volume.
    receiver_state = audio.read_state()
    receiver_state["peers"] = [{
        "id": "f" * 32, "name": "Controller", "ip": "127.0.0.1",
        "port": 43817, "token": "v" * 48, "role": "receiver",
        "controller_id": "f" * 32,
    }]
    audio.save_state(receiver_state)
    server = audio.AudioSyncHTTPServer(("127.0.0.1", 0), audio.AudioSyncHandler)
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    volume_request = urllib.request.Request(
        "http://127.0.0.1:" + str(server.server_port) + "/v1/volume",
        data=json.dumps({"volume": 40, "controller_id": "f" * 32}).encode(),
        headers={"Authorization": "Bearer " + "v" * 48, "Content-Type": "application/json"},
        method="POST",
    )
    with mock.patch.object(audio, "set_system_volume", return_value={"ok": True, "volume": 40}) as change:
        with urllib.request.urlopen(volume_request, timeout=2) as response:
            assert json.loads(response.read())["ok"]
    change.assert_called_once_with(40)

    wrong_controller = urllib.request.Request(
        "http://127.0.0.1:" + str(server.server_port) + "/v1/volume",
        data=json.dumps({"volume": 100, "controller_id": "9" * 32}).encode(),
        headers={"Authorization": "Bearer " + "v" * 48, "Content-Type": "application/json"},
        method="POST",
    )
    try:
        urllib.request.urlopen(wrong_controller, timeout=2)
        raise AssertionError("a different controller must not be able to change volume")
    except urllib.error.HTTPError as error:
        assert error.code == 403
    server.shutdown()
    server.server_close()
    thread.join(timeout=2)

    # Clock-offset compensation is explicit: a 300 ms request delay adds 300 ms to playback.
    remote = {"position": 12.0, "paused": False, "server_time": 100.0}
    assert abs(audio.target_playback_position(remote, 7.0, client_time=107.3) - 12.3) < 0.001
    assert audio.target_playback_position({"position": 9, "paused": True, "server_time": 50}, 0, 99) == 9

print("A16EEN Audio Sync protocol and security tests passed.")
