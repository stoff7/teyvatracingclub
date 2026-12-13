"""Lightweight aiohttp WebSocket room relay for Teyvat Racing Club (up to 6 players)."""

from __future__ import annotations

import asyncio
import contextlib
import json
import os
import random
import time
from dataclasses import dataclass, field
from typing import Any

from aiohttp import WSMsgType, web

MAX_PLAYERS_PER_ROOM = 6
ROOM_CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
CLIENT_TIMEOUT_SEC = 45.0
REAPER_INTERVAL_SEC = 10.0
MAX_MSG_BYTES = 32768

VALID_TRACKS = {
    "mondstadt",
    "liyue",
    "inazuma",
    "sumeru_forest",
    "sumeru_desert",
    "fontaine",
    "natlan",
    "nodkrai",
    "snezhnaya",
}
VALID_WEATHER = {"dry", "rain", "random"}
VALID_DIFFICULTIES = {"rookie", "racer", "tutututu"}
VALID_COMPOUNDS = {"soft", "medium", "hard", "inter"}


@dataclass(eq=False)
class ClientSession:
    ws: web.WebSocketResponse
    room_code: str = ""
    peer_id: int = 0
    name: str = "Юрио"
    team_id: str = "barbatos_williams"
    compound: str = "medium"
    ready: bool = False
    ping_ms: int = 0
    last_seen: float = field(default_factory=time.monotonic)


@dataclass
class Room:
    code: str
    host_id: int = 1
    next_peer_id: int = 2
    in_race: bool = False
    settings: dict[str, Any] = field(
        default_factory=lambda: {
            "track_id": "mondstadt",
            "laps": 5,
            "weather_mode": "dry",
            "difficulty": "racer",
        }
    )
    clients: dict[int, ClientSession] = field(default_factory=dict)

    def sorted_clients(self) -> list[ClientSession]:
        return [self.clients[pid] for pid in sorted(self.clients.keys())]

    def to_lobby_state(self) -> dict[str, Any]:
        players_payload = []
        for idx, c in enumerate(self.sorted_clients()):
            players_payload.append(
                {
                    "peer_id": c.peer_id,
                    "slot": idx,
                    "name": c.name,
                    "team_id": c.team_id,
                    "compound": c.compound,
                    "ready": c.ready,
                    "ping_ms": c.ping_ms,
                    "is_host": c.peer_id == self.host_id,
                }
            )
        return {
            "type": "lobby_state",
            "code": self.code,
            "host_id": self.host_id,
            "in_race": self.in_race,
            "settings": dict(self.settings),
            "players": players_payload,
        }


class RelayHub:
    def __init__(self) -> None:
        self.rooms: dict[str, Room] = {}
        self.all_clients: set[ClientSession] = set()

    def generate_room_code(self) -> str:
        for _ in range(256):
            code = "".join(random.choice(ROOM_CODE_ALPHABET) for _ in range(4))
            if code not in self.rooms:
                return code
        return "".join(random.choice(ROOM_CODE_ALPHABET) for _ in range(6))

    async def send_json(self, ws: web.WebSocketResponse, payload: dict[str, Any]) -> None:
        if ws.closed:
            return
        try:
            await ws.send_str(json.dumps(payload, ensure_ascii=False, separators=(",", ":")))
        except Exception:
            pass

    async def broadcast_room(
        self, room: Room, payload: dict[str, Any], exclude_peer_id: int = 0
    ) -> None:
        text = json.dumps(payload, ensure_ascii=False, separators=(",", ":"))
        tasks = []
        for pid, c in list(room.clients.items()):
            if pid != exclude_peer_id and not c.ws.closed:
                tasks.append(self._safe_send_str(c.ws, text))
        if tasks:
            await asyncio.gather(*tasks, return_exceptions=True)

    @staticmethod
    async def _safe_send_str(ws: web.WebSocketResponse, text: str) -> None:
        try:
            await ws.send_str(text)
        except Exception:
            pass

    @staticmethod
    def clean_name(raw: Any) -> str:
        name = str(raw or "").strip()
        if not name:
            return "Пилот"
        return name[:16]

    @staticmethod
    def clean_compound(raw: Any) -> str:
        comp = str(raw or "medium").strip().lower()
        return comp if comp in VALID_COMPOUNDS else "medium"

    @staticmethod
    def clean_team(raw: Any) -> str:
        tid = str(raw or "barbatos_williams").strip()
        return tid[:32] if tid else "barbatos_williams"

    async def remove_client_from_room(self, client: ClientSession) -> None:
        code = client.room_code
        pid = client.peer_id
        if not code:
            return
        client.room_code = ""
        client.peer_id = 0
        client.ready = False

        room = self.rooms.get(code)
        if room is None:
            return
        room.clients.pop(pid, None)
        if not room.clients:
            self.rooms.pop(code, None)
            return

        await self.broadcast_room(
            room, {"type": "player_left", "peer_id": pid, "name": client.name}
        )
        if room.host_id == pid:
            room.host_id = min(room.clients.keys())
            await self.broadcast_room(
                room, {"type": "host_changed", "host_id": room.host_id}
            )
        await self.broadcast_room(room, room.to_lobby_state())

    async def handle_message(self, client: ClientSession, msg: dict[str, Any]) -> None:
        mtype = str(msg.get("type", ""))
        if mtype == "ping":
            if "ping_ms" in msg:
                new_ping = max(0, min(9999, int(msg.get("ping_ms", 0) or 0)))
                prev_ping = client.ping_ms
                client.ping_ms = new_ping
                room = self.rooms.get(client.room_code)
                if room is not None and not room.in_race and abs(new_ping - prev_ping) >= 15:
                    await self.broadcast_room(room, room.to_lobby_state())
            await self.send_json(client.ws, {"type": "pong", "t": msg.get("t", 0)})
            return

        if mtype == "create_room":
            await self.remove_client_from_room(client)
            code = self.generate_room_code()
            client.name = self.clean_name(msg.get("player_name", "Юрио"))
            client.team_id = self.clean_team(msg.get("team_id", "barbatos_williams"))
            client.compound = self.clean_compound(msg.get("compound", "medium"))
            client.ready = False
            client.room_code = code
            client.peer_id = 1

            room = Room(code=code, host_id=1, next_peer_id=2)
            room.clients[1] = client
            self.rooms[code] = room

            await self.send_json(
                client.ws,
                {
                    "type": "room_created",
                    "code": code,
                    "peer_id": 1,
                    "is_host": True,
                },
            )
            await self.broadcast_room(room, room.to_lobby_state())
            return

        if mtype == "join_room":
            code = str(msg.get("code", "")).strip().upper()
            room = self.rooms.get(code)
            if room is None:
                await self.send_json(
                    client.ws,
                    {"type": "error", "message": f"Комната {code or '----'} не найдена."},
                )
                return
            if len(room.clients) >= MAX_PLAYERS_PER_ROOM:
                await self.send_json(
                    client.ws,
                    {"type": "error", "message": "Комната заполнена (максимум 6 игроков)."},
                )
                return
            if room.in_race:
                await self.send_json(
                    client.ws,
                    {"type": "error", "message": "Гонка в этой комнате уже идёт."},
                )
                return

            await self.remove_client_from_room(client)
            pid = room.next_peer_id
            room.next_peer_id += 1
            client.name = self.clean_name(msg.get("player_name", f"Пилот {pid}"))
            client.team_id = self.clean_team(msg.get("team_id", "barbatos_williams"))
            client.compound = self.clean_compound(msg.get("compound", "medium"))
            client.ready = False
            client.room_code = code
            client.peer_id = pid
            room.clients[pid] = client

            await self.send_json(
                client.ws,
                {
                    "type": "room_joined",
                    "code": code,
                    "peer_id": pid,
                    "is_host": False,
                },
            )
            await self.broadcast_room(room, room.to_lobby_state())
            return

        if mtype == "leave_room":
            await self.remove_client_from_room(client)
            return

        room = self.rooms.get(client.room_code)
        if room is None:
            await self.send_json(
                client.ws, {"type": "error", "message": "Вы не в комнате."}
            )
            return

        if mtype == "set_lobby_settings":
            if client.peer_id != room.host_id:
                return
            track_id = str(msg.get("track_id", room.settings["track_id"])).strip()
            if track_id in VALID_TRACKS:
                room.settings["track_id"] = track_id
            if "laps" in msg:
                try:
                    room.settings["laps"] = max(3, min(12, int(msg["laps"])))
                except (TypeError, ValueError):
                    pass
            weather_mode = str(msg.get("weather_mode", room.settings["weather_mode"])).strip()
            if weather_mode in VALID_WEATHER:
                room.settings["weather_mode"] = weather_mode
            diff = str(msg.get("difficulty", room.settings["difficulty"])).strip()
            if diff in VALID_DIFFICULTIES:
                room.settings["difficulty"] = diff
            await self.broadcast_room(room, room.to_lobby_state())
            return

        if mtype == "set_player_ready":
            if "team_id" in msg:
                client.team_id = self.clean_team(msg["team_id"])
            if "compound" in msg:
                client.compound = self.clean_compound(msg["compound"])
            if "ready" in msg:
                client.ready = bool(msg["ready"])
            if "player_name" in msg:
                client.name = self.clean_name(msg["player_name"])
            await self.broadcast_room(room, room.to_lobby_state())
            return

        if mtype == "start_race":
            if client.peer_id != room.host_id:
                return
            room.in_race = True
            roster = msg.get("roster", [])
            if not isinstance(roster, list):
                roster = []
            weather_plan = msg.get("weather_plan", {})
            if not isinstance(weather_plan, dict):
                weather_plan = {}
            await self.broadcast_room(
                room,
                {
                    "type": "race_starting",
                    "code": room.code,
                    "host_id": room.host_id,
                    "settings": dict(room.settings),
                    "roster": roster,
                    "weather_plan": weather_plan,
                },
            )
            return

        if mtype == "return_to_lobby":
            if client.peer_id != room.host_id and len(room.clients) > 1:
                return
            room.in_race = False
            for c in room.clients.values():
                c.ready = False
            await self.broadcast_room(room, room.to_lobby_state())
            return

        if mtype == "state":
            data = msg.get("data", {})
            if isinstance(data, dict):
                await self.broadcast_room(
                    room,
                    {"type": "state", "peer_id": client.peer_id, "data": data},
                    exclude_peer_id=client.peer_id,
                )
            return

        if mtype == "bots_state":
            if client.peer_id != room.host_id:
                return
            bots = msg.get("bots", [])
            if isinstance(bots, list):
                await self.broadcast_room(
                    room,
                    {"type": "bots_state", "bots": bots},
                    exclude_peer_id=client.peer_id,
                )
            return

        if mtype == "race_event":
            kind = str(msg.get("kind", "")).strip()
            payload = msg.get("payload", {})
            if not isinstance(payload, dict):
                payload = {}
            if kind == "return_to_lobby" and client.peer_id == room.host_id:
                room.in_race = False
                for c in room.clients.values():
                    c.ready = False
            await self.broadcast_room(
                room,
                {
                    "type": "race_event",
                    "peer_id": client.peer_id,
                    "kind": kind,
                    "payload": payload,
                },
                exclude_peer_id=client.peer_id,
            )


def create_app() -> web.Application:
    hub = RelayHub()
    app = web.Application()
    app["hub"] = hub

    async def handle_root(_request: web.Request) -> web.Response:
        return web.Response(
            text="Teyvat Racing Club Relay OK",
            headers={"Access-Control-Allow-Origin": "*"},
        )

    async def handle_health(_request: web.Request) -> web.Response:
        return web.json_response(
            {
                "status": "ok",
                "rooms": len(hub.rooms),
                "clients": len(hub.all_clients),
            },
            headers={"Access-Control-Allow-Origin": "*"},
        )

    async def handle_ws(request: web.Request) -> web.WebSocketResponse:
        ws = web.WebSocketResponse(max_msg_size=MAX_MSG_BYTES, heartbeat=25.0)
        await ws.prepare(request)
        client = ClientSession(ws=ws)
        hub.all_clients.add(client)

        try:
            async for ws_msg in ws:
                client.last_seen = time.monotonic()
                if ws_msg.type == WSMsgType.TEXT:
                    try:
                        parsed = json.loads(ws_msg.data)
                    except json.JSONDecodeError:
                        continue
                    if isinstance(parsed, dict):
                        await hub.handle_message(client, parsed)
                elif ws_msg.type == WSMsgType.ERROR:
                    break
        finally:
            hub.all_clients.discard(client)
            await hub.remove_client_from_room(client)

        return ws

    async def reaper_loop() -> None:
        while True:
            await asyncio.sleep(REAPER_INTERVAL_SEC)
            now = time.monotonic()
            for c in list(hub.all_clients):
                if now - c.last_seen > CLIENT_TIMEOUT_SEC:
                    with contextlib.suppress(Exception):
                        await c.ws.close(code=1001, message=b"Timeout")

    async def on_startup(application: web.Application) -> None:
        application["reaper_task"] = asyncio.create_task(reaper_loop())

    async def on_cleanup(application: web.Application) -> None:
        task = application.get("reaper_task")
        if task is not None:
            task.cancel()
            with contextlib.suppress(asyncio.CancelledError):
                await task
        for c in list(hub.all_clients):
            with contextlib.suppress(Exception):
                await c.ws.close()

    app.router.add_get("/", handle_root)
    app.router.add_get("/health", handle_health)
    app.router.add_get("/ws", handle_ws)
    app.on_startup.append(on_startup)
    app.on_cleanup.append(on_cleanup)
    return app


def main() -> None:
    host = os.environ.get("HOST", "0.0.0.0")
    port = int(os.environ.get("PORT", "8765"))
    web.run_app(create_app(), host=host, port=port)


if __name__ == "__main__":
    main()
