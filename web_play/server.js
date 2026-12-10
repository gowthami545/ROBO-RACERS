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
      uid: pc.uid,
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
    level: room.level,
    theme: room.theme,
    maxPlayers: room.maxPlayers,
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

const ALLOWED_ORIGINS = String(process.env.ALLOWED_ORIGIN || "")
  .split(",")
  .map((s) => s.trim().replace(/\/+$/, ""))
  .filter(Boolean);

function isOriginAllowed(origin) {
  if (!origin || ALLOWED_ORIGINS.length === 0) return true;
  const norm = String(origin).trim().replace(/\/+$/, "");
  if (ALLOWED_ORIGINS.includes("*") || ALLOWED_ORIGINS.includes(norm)) return true;
  const renderUrl = String(process.env.RENDER_EXTERNAL_URL || "").trim().replace(/\/+$/, "");
  if (renderUrl && norm === renderUrl) return true;
  if (/^https?:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/i.test(norm)) return true;
  return false;
}

function applyCorsHeaders(req, res) {
  const origin = req.headers.origin;
  if (origin && isOriginAllowed(origin)) {
    res.setHeader("Access-Control-Allow-Origin", origin);
    res.setHeader("Vary", "Origin");
  } else if (ALLOWED_ORIGINS.length === 0) {
    res.setHeader("Access-Control-Allow-Origin", "*");
  }
  res.setHeader("Access-Control-Allow-Methods", "GET, OPTIONS");
  res.setHeader("Access-Control-Allow-Headers", "Content-Type");
}

const server = http.createServer((req, res) => {
  applyCorsHeaders(req, res);
  if (req.method === "OPTIONS") {
    res.writeHead(204);
    res.end();
    return;
  }
  const reqPath = (req.url || "/").split("?")[0];
  if (reqPath === "/healthz") {
    res.writeHead(200, { "Content-Type": "text/plain", "Cache-Control": "no-store" });
    res.end("ok");
    return;
  }
  if (reqPath === "/manifest.webmanifest" && MANIFEST_JSON) {
    res.writeHead(200, { "Content-Type": "application/manifest+json; charset=utf-8" });
    res.end(MANIFEST_JSON);
    return;
  }
  if (reqPath === "/icon.svg" && ICON_SVG) {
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

const wss = new WebSocketServer({
  server,
  path: "/ws",
  maxPayload: 8192,
  verifyClient: (info, cb) => {
    if (isOriginAllowed(info.origin)) return cb(true);
    return cb(false, 403, "Origin not allowed");
  }
});
const cleanName = (v, fb) => String(v || fb).replace(/[<>&"'`\x00-\x1f]/g, "").trim().slice(0, 14) || fb;

wss.on("connection", (ws) => {
  const conn = {
    id: crypto.randomBytes(4).toString("hex"),
    uid: "",
    ws,
    roomCode: "",
    name: "RACER",
    car: 0,
    ready: false,
    slot: 0,
    rateWin: Date.now(),
    rateCount: 0
  };
  clients.set(conn.id, conn);
  sendJson(conn, { type: "welcome", id: conn.id });

  ws.on("message", (raw) => {
    const now = Date.now();
    if (now - conn.rateWin > 1000) { conn.rateWin = now; conn.rateCount = 0; }
    if (++conn.rateCount > 55) return;
    let msg;
    try { msg = JSON.parse(raw.toString()); } catch { return; }
    if (!msg || typeof msg.type !== "string") return;

    if (msg.type === "create_room") {
      if (rooms.size >= 200) { sendJson(conn, { type: "error", message: "Server room capacity reached." }); return; }
      leaveCurrentRoom(conn);
      conn.uid = String(msg.uid || conn.id);
      conn.name = cleanName(msg.name, "HOST");
      conn.car = Math.max(0, Math.min(3, Number(msg.car) || 0));
      conn.ready = true;

      let code = makeCode();
      while (rooms.has(code)) code = makeCode();

      const room = {
        code,
        hostId: conn.id,
        laps: Number(msg.laps) || 3,
        level: msg.level !== undefined ? Number(msg.level) : 1,
        theme: Number(msg.theme) || 0,
        maxPlayers: Math.max(2, Math.min(8, Number(msg.maxPlayers) || 4)),
        aiFill: msg.aiFill !== undefined ? Boolean(msg.aiFill) : false,
        started: false,
        memberIds: [conn.id]
      };
      rooms.set(code, room);
      conn.roomCode = code;
      broadcastRoom(room);
    } else if (msg.type === "join_room") {
      leaveCurrentRoom(conn);
      conn.uid = String(msg.uid || conn.id);
      const code = String(msg.code || "").replace(/[^A-Za-z0-9]/g, "").trim().toUpperCase().slice(0, 8);
      conn.name = cleanName(msg.name, "RACER");
      conn.car = Math.max(0, Math.min(3, Number(msg.car) || 0));
      conn.ready = false;

      const room = rooms.get(code);
      if (!room) {
        sendJson(conn, { type: "error", message: `Room code '${code}' not found.` });
        return;
      }
      for (let i = room.memberIds.length - 1; i >= 0; i--) {
        const prev = clients.get(room.memberIds[i]);
        if (prev && conn.uid && prev.uid === conn.uid && prev.id !== conn.id) {
          if (room.hostId === prev.id) room.hostId = conn.id;
          room.memberIds.splice(i, 1);
        }
      }
      if (room.memberIds.length >= room.maxPlayers) {
        sendJson(conn, { type: "error", message: `Room is full (${room.maxPlayers}/${room.maxPlayers} players).` });
        return;
      }
      if (!room.memberIds.includes(conn.id)) room.memberIds.push(conn.id);
      conn.roomCode = code;
      broadcastRoom(room);
    } else if (msg.type === "update_profile") {
      if (msg.name !== undefined) conn.name = cleanName(msg.name, conn.name);
      if (msg.car !== undefined) conn.car = Math.max(0, Math.min(3, Number(msg.car) || 0));
      if (msg.ready !== undefined) conn.ready = Boolean(msg.ready);
      const room = rooms.get(conn.roomCode);
      if (room) broadcastRoom(room);
    } else if (msg.type === "update_room_cfg") {
      const room = rooms.get(conn.roomCode);
      if (room && room.hostId === conn.id) {
        if (msg.laps !== undefined) room.laps = Number(msg.laps) || room.laps;
        if (msg.level !== undefined) room.level = Number(msg.level);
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
          level: room.level,
          theme: room.theme,
          maxPlayers: room.maxPlayers,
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
