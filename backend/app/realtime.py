"""Live floor status over WebSocket.

A client subscribes to one floor. When a booking on that floor is created or
cancelled (AIT-26), the API calls hub.publish() AFTER the transaction is
committed, so clients never see a booking that was rolled back. The event is
only a hint: the client reloads the floor or the slot by REST, the database
stays the source of truth.
"""
from __future__ import annotations

import asyncio
import json

from fastapi import WebSocket


class FloorHub:
    def __init__(self, send_timeout: float = 2.0) -> None:
        self._floors: dict[int, set[WebSocket]] = {}
        self._send_timeout = send_timeout

    def subscribe(self, floor_id: int, socket: WebSocket) -> None:
        self._floors.setdefault(floor_id, set()).add(socket)

    def unsubscribe(self, floor_id: int, socket: WebSocket) -> None:
        sockets = self._floors.get(floor_id)
        if sockets is None:
            return
        sockets.discard(socket)
        if not sockets:
            del self._floors[floor_id]

    def count(self, floor_id: int) -> int:
        return len(self._floors.get(floor_id, ()))

    async def publish(self, floor_id: int, event: dict) -> int:
        """Send the event to everyone on the floor. Returns how many got it."""
        sockets = list(self._floors.get(floor_id, ()))
        if not sockets:
            return 0
        text = json.dumps(event, ensure_ascii=False, default=str)

        async def send(socket: WebSocket) -> bool:
            try:
                await asyncio.wait_for(socket.send_text(text), self._send_timeout)
                return True
            except Exception:
                # Closed or too slow: forget it, the client reconnects and reloads by REST.
                self.unsubscribe(floor_id, socket)
                return False

        results = await asyncio.gather(*(send(socket) for socket in sockets))
        return sum(results)


hub = FloorHub()
