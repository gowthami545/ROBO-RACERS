const http = require("http");
const fs = require("fs");
const path = require("path");
const crypto = require("crypto");
const { WebSocketServer } = require("ws");

const PORT = Number(process.env.PORT) || 8080;
const INDEX_HTML = fs.readFileSync(path.join(__dirname, "index.html"), "utf8");
const MANIFEST_PATH = path.join(__dirname, "manifest.webmanifest");
const ICON_PATH = path.join(__dirname, "icon.svg");
const MANIFEST_JSON = fs.existsSync(MANIFEST_PATH) ? fs.readFileSync(MANIFEST_PATH, "utf8") : "";
const ICON_SVG = fs.existsSync(ICON_PATH) ? fs.readFileSync(ICON_PATH, "utf8") : "";
const CODE_CHARS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";

const clients = new Map(); // id -> conn
const rooms = new Map();   // code -> room

function makeCode() {
  let code = "";
  for (let i = 0; i < 6; i++) {
    code += CODE_CHARS[Math.floor(Math.random() * CODE_CHARS.length)];
  }
  return code;
}

function sendJson(conn, obj) {
  if (conn.ws.readyState === 1) {
    conn.ws.send(JSON.stringify(obj));
  }
}

function buildRoster(room) {
  const list = [];
  room.memberIds.forEach((id, idx) => {
    const pc = clients.get(id);
    if (!pc) return;
    pc.slot = idx;
    list.push({
      id: pc.id,
      name: pc.name,
      car: pc.car,
      ready: pc.ready,
      slot: idx,
      isHost: pc.id === room.hostId
    });
  });
  return list;
}

function broadcastRoom(room) {
  const payload = {
    type: "room_state",
    code: room.code,
    hostId: room.hostId,
    laps: room.laps,
    theme: room.theme,
    aiFill: room.aiFill,
    players: buildRoster(room)
  };
  for (const id of room.memberIds) {
    const pc = clients.get(id);
    if (pc) sendJson(pc, payload);
  }
}

function leaveCurrentRoom(conn) {
  if (!conn.roomCode) return;
  const code = conn.roomCode;
  conn.roomCode = "";
  const room = rooms.get(code);
  if (!room) return;

  room.memberIds = room.memberIds.filter((id) => id !== conn.id);
  if (room.memberIds.length === 0) {
    rooms.delete(code);
  } else {
    if (room.hostId === conn.id) room.hostId = room.memberIds[0];
    broadcastRoom(room);
  }
}

const server = http.createServer((req, res) => {
  if (req.url === "/healthz") {
    res.writeHead(200, { "Content-Type": "text/plain" });
    res.end("ok");
    return;
  }
  if (req.url === "/manifest.webmanifest" && MANIFEST_JSON) {
    res.writeHead(200, { "Content-Type": "application/manifest+json; charset=utf-8" });
    res.end(MANIFEST_JSON);
    return;
  }
  if (req.url === "/icon.svg" && ICON_SVG) {
    res.writeHead(200, { "Content-Type": "image/svg+xml; charset=utf-8" });
    res.end(ICON_SVG);
    return;
  }
  res.writeHead(200, {
    "Content-Type": "text/html; charset=utf-8",
    "Cache-Control": "no-store, no-cache, must-revalidate, max-age=0",
    "Pragma": "no-cache"
  });
  res.end(INDEX_HTML);
});

const wss = new WebSocketServer({ server, path: "/ws" });

wss.on("connection", (ws) => {
  const conn = {
    id: crypto.randomBytes(4).toString("hex"),
    ws,
    roomCode: "",
    name: "RACER",
    car: 0,
    ready: false,
    slot: 0
  };
  clients.set(conn.id, conn);
  sendJson(conn, { type: "welcome", id: conn.id });

  ws.on("message", (raw) => {
    let msg;
    try { msg = JSON.parse(raw.toString()); } catch { return; }
    if (!msg || typeof msg.type !== "string") return;

    if (msg.type === "create_room") {
      leaveCurrentRoom(conn);
      conn.name = String(msg.name || "HOST").trim() || "HOST";
      conn.car = Number(msg.car) || 0;
      conn.ready = true;

      let code = makeCode();
      while (rooms.has(code)) code = makeCode();

      const room = {
        code,
        hostId: conn.id,
        laps: Number(msg.laps) || 3,
        theme: Number(msg.theme) || 0,
        aiFill: msg.aiFill !== undefined ? Boolean(msg.aiFill) : true,
        started: false,
        memberIds: [conn.id]
      };
      rooms.set(code, room);
      conn.roomCode = code;
      broadcastRoom(room);
    } else if (msg.type === "join_room") {
      leaveCurrentRoom(conn);
      const code = String(msg.code || "").trim().toUpperCase();
      conn.name = String(msg.name || "RACER").trim() || "RACER";
      conn.car = Number(msg.car) || 0;
      conn.ready = false;

      const room = rooms.get(code);
      if (!room) {
        sendJson(conn, { type: "error", message: `Room code '${code}' not found.` });
        return;
      }
      if (room.memberIds.length >= 8) {
        sendJson(conn, { type: "error", message: "Room is full." });
        return;
      }
      if (!room.memberIds.includes(conn.id)) room.memberIds.push(conn.id);
      conn.roomCode = code;
      broadcastRoom(room);
    } else if (msg.type === "update_profile") {
      if (msg.name !== undefined) conn.name = String(msg.name).trim() || conn.name;
      if (msg.car !== undefined) conn.car = Number(msg.car) || 0;
      if (msg.ready !== undefined) conn.ready = Boolean(msg.ready);
      const room = rooms.get(conn.roomCode);
      if (room) broadcastRoom(room);
    } else if (msg.type === "update_room_cfg") {
      const room = rooms.get(conn.roomCode);
      if (room && room.hostId === conn.id) {
        if (msg.laps !== undefined) room.laps = Number(msg.laps) || room.laps;
        if (msg.theme !== undefined) room.theme = Number(msg.theme) || 0;
        if (msg.aiFill !== undefined) room.aiFill = Boolean(msg.aiFill);
        broadcastRoom(room);
      }
    } else if (msg.type === "start_race") {
      const room = rooms.get(conn.roomCode);
      if (room && room.hostId === conn.id) {
        room.started = true;
        const payload = {
          type: "race_start",
          code: room.code,
          hostId: room.hostId,
          laps: room.laps,
          theme: room.theme,
          aiFill: room.aiFill,
          players: buildRoster(room)
        };
        for (const id of room.memberIds) {
          const pc = clients.get(id);
          if (pc) sendJson(pc, payload);
        }
      }
    } else if (msg.type === "state" || msg.type === "emp" || msg.type === "finish_event") {
      const room = rooms.get(conn.roomCode);
      if (!room) return;
      msg.sender = conn.id;
      const out = JSON.stringify(msg);
      for (const id of room.memberIds) {
        if (id === conn.id) continue;
        const pc = clients.get(id);
        if (pc && pc.ws.readyState === 1) pc.ws.send(out);
      }
    } else if (msg.type === "leave_room") {
      leaveCurrentRoom(conn);
    } else if (msg.type === "ping") {
      sendJson(conn, { type: "pong" });
    }
  });

  ws.on("close", () => {
    leaveCurrentRoom(conn);
    clients.delete(conn.id);
  });
});

server.listen(PORT, "0.0.0.0", () => {
  console.log(`[RoboServer] Listening on 0.0.0.0:${PORT}`);
});
