"""Automated 6-player WebSocket relay integration tests."""

from __future__ import annotations

import asyncio
import json
import sys
from typing import Any

import aiohttp
from aiohttp import web

from relay_server import ROOM_CODE_ALPHABET, create_app


async def recv_until(
    ws: aiohttp.ClientWebSocketResponse,
    target_type: str,
    timeout: float = 3.0,
) -> dict[str, Any]:
    deadline = asyncio.get_running_loop().time() + timeout
    while True:
        remaining = deadline - asyncio.get_running_loop().time()
        if remaining <= 0:
            raise TimeoutError(f"Timed out waiting for '{target_type}'")
        msg = await ws.receive(timeout=remaining)
        assert msg.type == aiohttp.WSMsgType.TEXT, f"Unexpected WS msg type: {msg.type}"
        data = json.loads(msg.data)
        if data.get("type") == target_type:
            return data


async def expect_no_message(
    ws: aiohttp.ClientWebSocketResponse,
    forbidden_type: str,
    window: float = 0.15,
) -> None:
    try:
        while True:
            msg = await ws.receive(timeout=window)
            if msg.type == aiohttp.WSMsgType.TEXT:
                data = json.loads(msg.data)
                assert data.get("type") != forbidden_type, (
                    f"Unexpected '{forbidden_type}' message received"
                )
    except asyncio.TimeoutError:
        return


async def run_tests() -> None:
    app = create_app()
    runner = web.AppRunner(app)
    await runner.setup()
    site = web.TCPSite(runner, "127.0.0.1", 0)
    await site.start()
    port = site._server.sockets[0].getsockname()[1]  # type: ignore[union-attr]
    base_http = f"http://127.0.0.1:{port}"
    base_ws = f"ws://127.0.0.1:{port}/ws"

    async with aiohttp.ClientSession() as session:
        # 1. Health check
        async with session.get(f"{base_http}/health") as resp:
            assert resp.status == 200
            h = await resp.json()
            assert h["status"] == "ok" and h["rooms"] == 0 and h["clients"] == 0

        # 2. Client 1 creates room
        c1 = await session.ws_connect(base_ws)
        await c1.send_json(
            {
                "type": "create_room",
                "player_name": "Yurio",
                "team_id": "barbatos_williams",
                "compound": "soft",
            }
        )
        created = await recv_until(c1, "room_created")
        code = created["code"]
        assert len(code) == 4 and all(ch in ROOM_CODE_ALPHABET for ch in code)
        assert created["peer_id"] == 1 and created["is_host"] is True
        lobby1 = await recv_until(c1, "lobby_state")
        assert len(lobby1["players"]) == 1

        # 3. Clients 2..6 join room
        guests: list[aiohttp.ClientWebSocketResponse] = []
        for idx in range(2, 7):
            g = await session.ws_connect(base_ws)
            await g.send_json(
                {
                    "type": "join_room",
                    "code": code.lower(),
                    "player_name": f"Friend{idx}",
                    "team_id": "liyue_jade",
                    "compound": "medium",
                }
            )
            joined = await recv_until(g, "room_joined")
            assert joined["peer_id"] == idx and joined["is_host"] is False
            for existing in [c1, *guests, g]:
                lstate = await recv_until(existing, "lobby_state")
                assert len(lstate["players"]) == idx
            guests.append(g)

        all_clients = [c1, *guests]

        # 4. 7th client rejected (room limit 6)
        c7 = await session.ws_connect(base_ws)
        await c7.send_json({"type": "join_room", "code": code, "player_name": "Extra"})
        err = await recv_until(c7, "error")
        assert "6" in err["message"]
        await c7.close()

        # 5. Host updates settings; guest attempt ignored
        await guests[0].send_json(
            {"type": "set_lobby_settings", "track_id": "snezhnaya", "laps": 12}
        )
        await expect_no_message(c1, "lobby_state", window=0.12)

        await c1.send_json(
            {
                "type": "set_lobby_settings",
                "track_id": "fontaine",
                "laps": 10,
                "weather_mode": "rain",
                "difficulty": "tutututu",
            }
        )
        for ws in all_clients:
            st = await recv_until(ws, "lobby_state")
            assert st["settings"]["track_id"] == "fontaine"
            assert st["settings"]["laps"] == 10
            assert st["settings"]["weather_mode"] == "rain"
            assert st["settings"]["difficulty"] == "tutututu"

        # 6. Ready toggle & ping/pong
        await guests[0].send_json(
            {"type": "set_player_ready", "ready": True, "compound": "hard"}
        )
        st_ready = await recv_until(c1, "lobby_state")
        p2 = [p for p in st_ready["players"] if p["peer_id"] == 2][0]
        assert p2["ready"] is True and p2["compound"] == "hard"

        await c1.send_json({"type": "ping", "t": 12345})
        pong = await recv_until(c1, "pong")
        assert pong["t"] == 12345

        # 7. Start race broadcast to all 6 clients
        await c1.send_json(
            {
                "type": "start_race",
                "roster": [{"slot": 0, "peer_id": 1, "is_bot": False}],
                "weather_plan": {"mode": "planned_rain", "rain_start_lap": 3},
            }
        )
        for ws in all_clients:
            rs = await recv_until(ws, "race_starting")
            assert rs["code"] == code and rs["settings"]["track_id"] == "fontaine"

        # 8. State relay (sender does not get echo)
        await guests[0].send_json(
            {"type": "state", "data": {"px": 10.5, "spd": 72.1}}
        )
        for ws in [c1, *guests[1:]]:
            s_msg = await recv_until(ws, "state")
            assert s_msg["peer_id"] == 2 and s_msg["data"]["px"] == 10.5
        await expect_no_message(guests[0], "state", window=0.10)

        # 9. Bots snapshot relay (host only)
        await guests[0].send_json({"type": "bots_state", "bots": [{"id": "hack"}]})
        await expect_no_message(c1, "bots_state", window=0.10)

        await c1.send_json(
            {"type": "bots_state", "bots": [{"id": "red_boar_lead", "spd": 80.0}]}
        )
        for g in guests:
            b_msg = await recv_until(g, "bots_state")
            assert b_msg["bots"][0]["id"] == "red_boar_lead"

        # 10. Race event relay
        await c1.send_json(
            {"type": "race_event", "kind": "start_go", "payload": {"ts": 99}}
        )
        for g in guests:
            ev = await recv_until(g, "race_event")
            assert ev["kind"] == "start_go" and ev["peer_id"] == 1

        # 11. Host disconnects -> migration to peer 2
        await c1.close()
        for g in guests:
            left_msg = await recv_until(g, "player_left")
            assert left_msg["peer_id"] == 1
            hc = await recv_until(g, "host_changed")
            assert hc["host_id"] == 2

        # 12. Close remaining guests -> room & clients cleaned up
        for g in guests:
            await g.close()
        await asyncio.sleep(0.15)
        async with session.get(f"{base_http}/health") as resp:
            h2 = await resp.json()
            assert h2["rooms"] == 0 and h2["clients"] == 0, f"Leak after close: {h2}"

    await runner.cleanup()
    print("RELAY SERVER TESTS PASSED (6 players + host migration + cleanup).")


if __name__ == "__main__":
    try:
        asyncio.run(run_tests())
    except AssertionError as exc:
        print(f"TEST FAILED: {exc}", file=sys.stderr)
        sys.exit(1)
