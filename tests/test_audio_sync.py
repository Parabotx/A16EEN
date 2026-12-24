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
from types import SimpleNamespace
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
    with urllib.request.urlopen(base + "/v1/health", timeout=2) as response:
        health = json.loads(response.read())
    assert health["ok"] and health["service"] == "a16een-audio-sync"
    assert health["port"] == server.server_port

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


    # Device discovery metadata must not block on MPV IPC.
    metadata_state = audio.new_state()
    metadata_state["session"] = {
        "active": True, "title": "Studio Mix", "id": "a" * 32,
    }
    audio.save_state(metadata_state)
    with mock.patch.object(audio, "local_session_state", side_effect=AssertionError("device info must not poll MPV")):
        metadata = audio.device_info()
    assert metadata["sharing"] is True and metadata["session_title"] == "Studio Mix"
    assert metadata["port"] == audio.HTTP_PORT
    audio.save_state(audio.new_state())

    # Discovery targets include the directed broadcast for each active LAN interface.
    interface_data = [
        {
            "ifname": "wlan0", "flags": ["BROADCAST", "UP"],
            "addr_info": [{
                "family": "inet", "scope": "global", "local": "192.168.42.15",
                "prefixlen": 24, "broadcast": "192.168.42.255",
            }],
        },
        {
            "ifname": "eth0", "flags": ["BROADCAST", "UP"],
            "addr_info": [{
                "family": "inet", "scope": "global", "local": "10.20.0.5",
                "prefixlen": 24, "broadcast": "10.20.0.255",
            }],
        },
        {
            "ifname": "lo", "flags": ["LOOPBACK", "UP"],
            "addr_info": [{
                "family": "inet", "scope": "host", "local": "127.0.0.1",
                "prefixlen": 8, "broadcast": "127.255.255.255",
            }],
        },
    ]
    ip_result = SimpleNamespace(returncode=0, stdout=json.dumps(interface_data))
    with mock.patch.object(audio.subprocess, "run", return_value=ip_result):
        targets = audio.discovery_broadcast_targets()
    assert "255.255.255.255" in targets and "239.255.83.16" in targets
    assert "192.168.42.255" in targets and "10.20.0.255" in targets
    assert "127.255.255.255" not in targets
    with mock.patch.object(audio.subprocess, "run", return_value=ip_result):
        interfaces = audio.local_ipv4_interfaces()
    assert [item["ip"] for item in interfaces] == ["192.168.42.15", "10.20.0.5"]
    assert interfaces[0]["name"] == "wlan0" and interfaces[0]["broadcast"] == "192.168.42.255"

    # Share addresses shown in the UI may be entered with or without the port.
    assert audio.parse_join_target("192.168.42.21") == ("192.168.42.21", 43817)
    assert audio.parse_join_target("192.168.42.21:43817") == ("192.168.42.21", 43817)
    assert audio.parse_join_target("http://192.168.42.21:45000") == ("192.168.42.21", 45000)
    for invalid_target in ("example.com", "8.8.8.8", "192.168.42.21:80", ""):
        try:
            audio.parse_join_target(invalid_target)
            raise AssertionError("invalid LAN join targets must be rejected")
        except ValueError:
            pass

    # Sharing and joining recover the per-user LAN listener when it is stopped.
    healthy = {"ok": True, "service": "a16een-audio-sync", "port": 43817}
    with mock.patch.object(audio, "wait_for_local_service", side_effect=[None, healthy]), \
         mock.patch.object(audio.shutil, "which", return_value="/usr/bin/systemctl"), \
         mock.patch.object(audio.subprocess, "run") as start_unit:
        assert audio.ensure_network_service() == healthy
    start_unit.assert_called_once_with(
        ["/usr/bin/systemctl", "--user", "start", "a16een-audio-sync.service"],
        capture_output=True, text=True, timeout=4.0, check=False,
    )

    # Discovery verifies the local service and receives remote active-share beacons.
    discovery_state = audio.new_state()
    audio.save_state(discovery_state)
    remote_beacon = {
        "id": "7" * 32, "name": "Living Room", "port": 43817,
        "kind": "a16een-audio-sync", "sharing": True, "session_title": "Now playing",
    }

    class FakeDiscoverySocket:
        def __init__(self):
            self.sent = []
            self.delivered = False

        def setsockopt(self, *args):
            pass

        def bind(self, address):
            self.bound = address

        def settimeout(self, value):
            self.timeout = value

        def sendto(self, packet, address):
            self.sent.append((packet, address))

        def recvfrom(self, size):
            if not self.delivered:
                self.delivered = True
                return json.dumps(remote_beacon).encode(), ("192.168.42.21", audio.DISCOVERY_PORT)
            raise audio.socket.timeout()

        def close(self):
            pass

    fake_udp = FakeDiscoverySocket()
    fake_socket_api = SimpleNamespace(
        AF_INET=audio.socket.AF_INET,
        SOCK_DGRAM=audio.socket.SOCK_DGRAM,
        SOL_SOCKET=audio.socket.SOL_SOCKET,
        SO_BROADCAST=audio.socket.SO_BROADCAST,
        timeout=audio.socket.timeout,
        gethostname=audio.socket.gethostname,
        socket=lambda *args: fake_udp,
    )
    with mock.patch.object(audio, "get_json", return_value={"ok": True}), \
         mock.patch.object(audio, "discovery_broadcast_targets", return_value=["192.168.42.255"]), \
         mock.patch.object(audio, "socket", fake_socket_api):
        discovered = audio.discover_devices(timeout=0.2)
    assert len(discovered) == 1
    assert discovered[0]["id"] == remote_beacon["id"]
    assert discovered[0]["ip"] == "192.168.42.21"
    assert discovered[0]["sharing"] is True and discovered[0]["session_title"] == "Now playing"
    assert fake_udp.sent[0][1] == ("192.168.42.255", audio.DISCOVERY_PORT)

    with mock.patch.object(audio, "get_json", side_effect=RuntimeError("offline")):
        try:
            audio.discover_devices(timeout=0.2)
            raise AssertionError("discovery must report when the local daemon is not running")
        except RuntimeError as error:
            assert "systemctl --user restart a16een-audio-sync.service" in str(error)

    # Join requests are accepted only while this host has an active share.
    join_state = audio.new_state()
    audio.save_state(join_state)
    join_payload = {
        "request_id": "6" * 32, "request_key": "j" * 40, "sender_id": "5" * 32,
        "sender_name": "Bedroom Screen", "sender_port": 43817, "mode": "join",
    }
    with mock.patch.object(audio, "local_session_state", return_value={"active": True, "title": "Now playing"}):
        assert audio.handle_pair_request(join_payload, "192.168.42.21")["pending"]
    assert audio.read_state()["incoming"][0]["mode"] == "join"

    # When the host approves Join, the host remains controller and the joiner is a receiver.
    with mock.patch.object(audio, "local_session_state", return_value={"active": True, "title": "Now playing"}), \
         mock.patch.object(audio, "post_json", return_value={"ok": True}) as join_callback:
        join_accepted = audio.accept_pairing("6" * 32)
    assert join_accepted["ok"]
    join_callback_payload = join_callback.call_args.args[1]
    assert join_callback_payload["peer_role"] == "receiver"
    host_peer = next(peer for peer in audio.read_state()["peers"] if peer["id"] == "5" * 32)
    assert host_peer["role"] == "controller" and host_peer["receiver_id"] == "5" * 32

    # The joining device stores the host as a follower source, not as a controller.
    join_request_id = "4" * 32
    join_key = "k" * 40
    state = audio.new_state()
    state["outgoing"] = [{
        "id": join_request_id, "peer_id": "3" * 32, "ip": "192.168.42.21",
        "port": 43817, "request_key": join_key, "status": "pending",
        "mode": "join", "created_at": time.time(),
    }]
    audio.save_state(state)
    audio.handle_pair_complete({
        "request_id": join_request_id, "request_key": join_key, "token": "z" * 48,
        "peer_id": "3" * 32, "peer_name": "Media Host", "peer_port": 43817,
        "peer_role": "receiver",
    }, "192.168.42.21")
    joining_peer = next(peer for peer in audio.read_state()["peers"] if peer["id"] == "3" * 32)
    assert joining_peer["role"] == "receiver"
    assert joining_peer["controller_id"] == "3" * 32


    # Joining by IP bypasses discovery broadcasts while still requiring an active, valid share.
    manual_device = {
        "id": "2" * 32, "name": "Office Display", "port": 43817,
        "kind": "a16een-audio-sync", "sharing": True,
    }
    with mock.patch.object(audio, "ensure_network_service", return_value={"ok": True}), \
         mock.patch.object(audio, "get_json", return_value={"ok": True, "device": manual_device}), \
         mock.patch.object(audio, "request_pair", return_value={"ok": True, "message": "Join request sent."}) as pair, \
         mock.patch.object(audio, "emit", side_effect=SystemExit):
        try:
            audio.main(["join-ip", "192.168.42.40"])
        except SystemExit:
            pass
    pair.assert_called_once_with(
        "2" * 32, "192.168.42.40", 43817, "Office Display", "join"
    )

    with mock.patch.object(audio, "ensure_network_service", return_value={"ok": True}), \
         mock.patch.object(audio, "get_json", return_value={
             "ok": True, "device": dict(manual_device, sharing=False)
         }):
        try:
            audio.main(["join-ip", "192.168.42.40"])
            raise AssertionError("joining by IP must require an active share")
        except ValueError as error:
            assert "not sharing" in str(error)

print("A16EEN Audio Sync protocol and security tests passed.")
