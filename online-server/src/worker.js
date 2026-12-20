import { DurableObject } from "cloudflare:workers";

const ROOM_RE = /^[a-z0-9_-]{3,16}$/;
const MAX_MESSAGE_BYTES = 64 * 1024;

export default {

  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname === "/health") {
      return Response.json({ ok: true, service: "grill-boxing-rooms" });
    }
    const match = url.pathname.match(/^\/room\/([a-z0-9_-]{3,16})\/(create|join)$/i);
    if (!match) return new Response("Not found", { status: 404 });
    if (request.headers.get("Upgrade")?.toLowerCase() !== "websocket") {
      return new Response("WebSocket upgrade required", { status: 426 });
    }
    const room = match[1].toLowerCase();
    if (!ROOM_RE.test(room)) return new Response("Invalid room name", { status: 400 });
    const id = env.ROOMS.idFromName(room);
    const stub = env.ROOMS.get(id);
    const forwarded = new Request(request);
    forwarded.headers.set("X-Room-Action", match[2].toLowerCase());
    return stub.fetch(forwarded);
  }
};

export class BoxingRoom extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.ctx = ctx;
  }

  async fetch(request) {
    if (request.headers.get("Upgrade")?.toLowerCase() !== "websocket") {
      return new Response("WebSocket upgrade required", { status: 426 });
    }
    const action = request.headers.get("X-Room-Action");
    if (action !== "create" && action !== "join") return new Response("Invalid action", { status: 400 });
    const peers = this.ctx.getWebSockets();
    if (action === "create" && peers.length > 0) return new Response("Room already exists", { status: 409 });
    if (action === "join" && peers.length === 0) return new Response("Room not found", { status: 404 });
    if (action === "join" && peers.length >= 2) return new Response("Room is full", { status: 409 });

    const pair = new WebSocketPair();
    const [client, server] = Object.values(pair);
    const role = action === "create" ? "host" : "guest";
    if (role === "host") {
      await this.ctx.storage.delete("match_started");
      await this.ctx.storage.delete("pause_deadline");
      await this.ctx.storage.delete("lobby_deadline");
    }
    this.ctx.acceptWebSocket(server);
    server.serializeAttachment({ role, verified: false, last_seen: Date.now(), pause_used: false });
    server.send(JSON.stringify({ type: "connected", role, protocol: 1 }));
    if (role === "guest") {
      for (const peer of peers) peer.send(JSON.stringify({ type: "peer_connected" }));
      server.send(JSON.stringify({ type: "peer_connected" }));
    }
    return new Response(null, { status: 101, webSocket: client });
  }

  async webSocketMessage(socket, raw) {
    if (typeof raw !== "string" || raw.length > MAX_MESSAGE_BYTES) {
      socket.close(1009, "Message too large");
      return;
    }
    let message;
    try { message = JSON.parse(raw); } catch { socket.close(1007, "Invalid JSON"); return; }
    if (!message || typeof message.type !== "string") return;
    const own = socket.deserializeAttachment() ?? {};
    own.last_seen = Date.now();
    socket.serializeAttachment(own);
    const peers = this.ctx.getWebSockets().filter(peer => peer !== socket);
    if (message.type === "ready") {
      own.verified = true;
      socket.serializeAttachment(own);
      const otherReady = peers.some(peer => (peer.deserializeAttachment() ?? {}).verified);
      if (otherReady) {
        await this.ctx.storage.put("lobby_deadline", Date.now() + 30_000);
        await this.ctx.storage.setAlarm(Date.now() + 10_000);
        this.broadcast({ type: "room_ready" });
      }
      return;
    }
    if (message.type === "heartbeat") return;
    if (message.type === "ping") {
      socket.send(JSON.stringify({ type: "pong", id: Number(message.id) || 0 }));
      return;
    }
    if (message.type === "start") {
      if (own.role !== "host" || peers.length !== 1 || !own.verified || !(peers[0].deserializeAttachment() ?? {}).verified) {
        socket.send(JSON.stringify({ type: "error", code: "not_ready" }));
        return;
      }
      this.broadcast({ type: "start" });
      await this.ctx.storage.delete("lobby_deadline");
      await this.ctx.storage.put("match_started", true);
      return;
    }
    if (message.type === "pause_request") {
      const currentPause = await this.ctx.storage.get("pause_deadline");
      if (!own.verified || own.pause_used || !(await this.ctx.storage.get("match_started")) || currentPause > Date.now()) return;
      own.pause_used = true;
      socket.serializeAttachment(own);
      await this.ctx.storage.put("pause_deadline", Date.now() + 30_000);
      await this.ctx.storage.setAlarm(Date.now() + 30_000);
      this.broadcast({ type: "pause_state", active: true, seconds: 30 });
      return;
    }
    if (message.type === "pause_state" && own.role === "host" && message.active === false) {
      await this.ctx.storage.delete("pause_deadline");
      this.broadcast({ type: "pause_state", active: false, seconds: 0 });
      return;
    }
    if (message.type === "resume_request" && own.role === "guest") {
      await this.ctx.storage.delete("pause_deadline");
      this.broadcast({ type: "pause_state", active: false, seconds: 0 });
      return;
    }
    // The host simulates the match; relay only guest input to host and host snapshots to guest.
    const allowed = message.type === "selection" || (own.role === "guest" ? message.type === "input" : message.type === "state" || message.type === "event");
    if (!allowed) return;
    const encoded = JSON.stringify(message);
    if (encoded.length > MAX_MESSAGE_BYTES) return;
    for (const peer of peers) {
      const peerRole = (peer.deserializeAttachment() ?? {}).role;
      if ((own.role === "guest" && peerRole === "host") || (own.role === "host" && peerRole === "guest")) peer.send(encoded);
    }
    if (message.type === "selection") {
      await this.ctx.storage.put("lobby_deadline", Date.now() + 30_000);
      await this.ctx.storage.setAlarm(Date.now() + 10_000);
    }
  }

  async alarm() {
    const now = Date.now();
    const peers = this.ctx.getWebSockets();
    for (const peer of peers) {
      const state = peer.deserializeAttachment() ?? {};
      if (now - Number(state.last_seen || 0) > 30_000) {
        peer.send(JSON.stringify({ type: "peer_disconnected", reason: "timeout" }));
        peer.close(1000, "Inactive for 30 seconds");
      }
    }
    const lobbyDeadline = await this.ctx.storage.get("lobby_deadline");
    if (lobbyDeadline && now >= lobbyDeadline) {
      this.broadcast({ type: "room_timeout" });
      for (const peer of this.ctx.getWebSockets()) peer.close(1000, "Lobby timeout");
      await this.ctx.storage.delete("lobby_deadline");
      return;
    }
    const pauseDeadline = await this.ctx.storage.get("pause_deadline");
    if (pauseDeadline && now >= pauseDeadline) {
      this.broadcast({ type: "pause_state", active: false, seconds: 0 });
      await this.ctx.storage.delete("pause_deadline");
    }
    if (this.ctx.getWebSockets().length) await this.ctx.storage.setAlarm(now + 10_000);
  }

  webSocketClose(socket, code, reason) {
    socket.close(code, reason);
    const role = (socket.deserializeAttachment() ?? {}).role;
    for (const peer of this.ctx.getWebSockets()) {
      if (peer !== socket) peer.send(JSON.stringify({ type: "peer_disconnected", role }));
    }
  }

  webSocketError(socket) {
    socket.close(1011, "Connection error");
  }

  broadcast(message) {
    const encoded = JSON.stringify(message);
    for (const peer of this.ctx.getWebSockets()) peer.send(encoded);
  }
}
