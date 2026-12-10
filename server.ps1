param(
    [int]$Port = 8080
)

$ErrorActionPreference = "Stop"
$HtmlPath = Join-Path $PSScriptRoot "index.html"
if (-not (Test-Path $HtmlPath)) {
    throw "Missing index.html at $HtmlPath"
}

$CSharpSource = @"
using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using System.Web.Script.Serialization;

public class RoboRelayServer
{
    private class PlayerConn
    {
        public string Id;
        public string Uid = "";
        public TcpClient Client;
        public NetworkStream Stream;
        public SemaphoreSlim SendLock = new SemaphoreSlim(1, 1);
        public string RoomCode = "";
        public string Name = "RACER";
        public int CarIndex = 0;
        public bool Ready = false;
        public int Slot = 0;
    }

    private class RoomInfo
    {
        public string Code;
        public string HostId;
        public int Laps = 3;
        public int Level = 1;
        public int Theme = 0;
        public int MaxPlayers = 4;
        public bool AiFill = false;
        public bool Started = false;
        public List<string> MemberIds = new List<string>();
        public object LockObj = new object();
    }

    private static TcpListener _listener;
    private static string _indexHtml = "";
    private static string _manifestJson = "";
    private static string _iconSvg = "";
    private static ConcurrentDictionary<string, PlayerConn> _clients = new ConcurrentDictionary<string, PlayerConn>();
    private static ConcurrentDictionary<string, RoomInfo> _rooms = new ConcurrentDictionary<string, RoomInfo>();
    private static Random _rng = new Random();

    public static void Run(int port, string htmlPath)
    {
        _indexHtml = File.ReadAllText(htmlPath, Encoding.UTF8);
        string dir = Path.GetDirectoryName(htmlPath);
        string mf = Path.Combine(dir, "manifest.webmanifest");
        string ic = Path.Combine(dir, "icon.svg");
        if (File.Exists(mf)) _manifestJson = File.ReadAllText(mf, Encoding.UTF8);
        if (File.Exists(ic)) _iconSvg = File.ReadAllText(ic, Encoding.UTF8);
        _listener = new TcpListener(IPAddress.Loopback, port);
        _listener.Start();
        Console.WriteLine("[RoboServer] Listening on http://127.0.0.1:" + port);

        while (true)
        {
            var tcp = _listener.AcceptTcpClient();
            Task.Run(() => HandleClient(tcp));
        }
    }

    private static async Task HandleClient(TcpClient tcp)
    {
        PlayerConn conn = null;
        try
        {
            var stream = tcp.GetStream();
            var headerBytes = new List<byte>();
            var buf = new byte[1];
            while (headerBytes.Count < 16384)
            {
                int r = await stream.ReadAsync(buf, 0, 1);
                if (r <= 0) { tcp.Close(); return; }
                headerBytes.Add(buf[0]);
                int n = headerBytes.Count;
                if (n >= 4 && headerBytes[n - 4] == 13 && headerBytes[n - 3] == 10 && headerBytes[n - 2] == 13 && headerBytes[n - 1] == 10)
                    break;
            }

            string reqText = Encoding.UTF8.GetString(headerBytes.ToArray());
            bool isWs = Regex.IsMatch(reqText, @"Upgrade:\s*websocket", RegexOptions.IgnoreCase);
            if (!isWs)
            {
                string ctype = "text/html; charset=utf-8";
                string payloadStr = _indexHtml;
                if (reqText.StartsWith("GET /manifest.webmanifest") && _manifestJson.Length > 0)
                {
                    ctype = "application/manifest+json; charset=utf-8";
                    payloadStr = _manifestJson;
                }
                else if (reqText.StartsWith("GET /icon.svg") && _iconSvg.Length > 0)
                {
                    ctype = "image/svg+xml; charset=utf-8";
                    payloadStr = _iconSvg;
                }
                byte[] body = Encoding.UTF8.GetBytes(payloadStr);
                string resp = "HTTP/1.1 200 OK\r\n" +
                              "Content-Type: " + ctype + "\r\n" +
                              "Cache-Control: no-store, no-cache, must-revalidate, max-age=0\r\n" +
                              "Pragma: no-cache\r\n" +
                              "Content-Length: " + body.Length + "\r\n" +
                              "Connection: close\r\n\r\n";
                byte[] hdr = Encoding.UTF8.GetBytes(resp);
                await stream.WriteAsync(hdr, 0, hdr.Length);
                await stream.WriteAsync(body, 0, body.Length);
                await stream.FlushAsync();
                tcp.Close();
                return;
            }

            var match = Regex.Match(reqText, @"Sec-WebSocket-Key:\s*(.+)\r\n", RegexOptions.IgnoreCase);
            if (!match.Success) { tcp.Close(); return; }
            string key = match.Groups[1].Value.Trim();
            string accept;
            using (var sha1 = SHA1.Create())
            {
                accept = Convert.ToBase64String(sha1.ComputeHash(Encoding.UTF8.GetBytes(key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11")));
            }
            string wsResp = "HTTP/1.1 101 Switching Protocols\r\n" +
                            "Connection: Upgrade\r\n" +
                            "Upgrade: websocket\r\n" +
                            "Sec-WebSocket-Accept: " + accept + "\r\n\r\n";
            byte[] wsHdr = Encoding.UTF8.GetBytes(wsResp);
            await stream.WriteAsync(wsHdr, 0, wsHdr.Length);

            conn = new PlayerConn
            {
                Id = Guid.NewGuid().ToString("N").Substring(0, 8),
                Client = tcp,
                Stream = stream
            };
            _clients[conn.Id] = conn;
            await SendJson(conn, new Dictionary<string, object> { { "type", "welcome" }, { "id", conn.Id } });

            while (tcp.Connected)
            {
                string msg = await ReadWsText(stream, conn);
                if (msg == null) break;
                await ProcessMessage(conn, msg);
            }
        }
        catch { }
        if (conn != null)
        {
            try { await LeaveCurrentRoom(conn); } catch { }
            PlayerConn removed;
            _clients.TryRemove(conn.Id, out removed);
        }
        try { tcp.Close(); } catch { }
    }

    private static async Task<bool> ReadExact(NetworkStream s, byte[] dst, int len)
    {
        int off = 0;
        while (off < len)
        {
            int n = await s.ReadAsync(dst, off, len - off);
            if (n <= 0) return false;
            off += n;
        }
        return true;
    }

    private static async Task<string> ReadWsText(NetworkStream s, PlayerConn conn)
    {
        while (true)
        {
            byte[] hdr = new byte[2];
            if (!await ReadExact(s, hdr, 2)) return null;
            int opcode = hdr[0] & 0x0F;
            bool masked = (hdr[1] & 0x80) != 0;
            long len = hdr[1] & 0x7F;
            if (len == 126)
            {
                byte[] ext = new byte[2];
                if (!await ReadExact(s, ext, 2)) return null;
                len = (ext[0] << 8) | ext[1];
            }
            else if (len == 127)
            {
                byte[] ext = new byte[8];
                if (!await ReadExact(s, ext, 8)) return null;
                Array.Reverse(ext);
                len = BitConverter.ToInt64(ext, 0);
            }
            if (len < 0 || len > 8192) return null;

            byte[] mask = new byte[4];
            if (masked && !await ReadExact(s, mask, 4)) return null;

            byte[] payload = new byte[len];
            if (len > 0 && !await ReadExact(s, payload, (int)len)) return null;
            if (masked)
            {
                for (int i = 0; i < payload.Length; i++)
                    payload[i] = (byte)(payload[i] ^ mask[i % 4]);
            }

            if (opcode == 0x8) return null;
            if (opcode == 0x9) { await SendFrame(conn, 0xA, payload); continue; }
            if (opcode == 0xA) continue;
            if (opcode == 0x1 || opcode == 0x0) return Encoding.UTF8.GetString(payload);
        }
    }

    private static async Task SendFrame(PlayerConn conn, byte opcode, byte[] data)
    {
        if (conn == null || !conn.Client.Connected) return;
        await conn.SendLock.WaitAsync();
        try
        {
            using (var ms = new MemoryStream())
            {
                ms.WriteByte((byte)(0x80 | opcode));
                if (data.Length < 126)
                {
                    ms.WriteByte((byte)data.Length);
                }
                else if (data.Length < 65536)
                {
                    ms.WriteByte(126);
                    ms.WriteByte((byte)((data.Length >> 8) & 0xFF));
                    ms.WriteByte((byte)(data.Length & 0xFF));
                }
                else
                {
                    ms.WriteByte(127);
                    byte[] lenBytes = BitConverter.GetBytes((long)data.Length);
                    Array.Reverse(lenBytes);
                    ms.Write(lenBytes, 0, 8);
                }
                if (data.Length > 0) ms.Write(data, 0, data.Length);
                byte[] frame = ms.ToArray();
                await conn.Stream.WriteAsync(frame, 0, frame.Length);
            }
        }
        catch { }
        finally { conn.SendLock.Release(); }
    }

    private static Task SendJson(PlayerConn conn, Dictionary<string, object> obj)
    {
        var js = new JavaScriptSerializer();
        string json = js.Serialize(obj);
        return SendFrame(conn, 0x1, Encoding.UTF8.GetBytes(json));
    }

    private static string MakeCode()
    {
        const string chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
        lock (_rng)
        {
            var sb = new StringBuilder(6);
            for (int i = 0; i < 6; i++) sb.Append(chars[_rng.Next(chars.Length)]);
            return sb.ToString();
        }
    }

    private static string GetStr(Dictionary<string, object> d, string k, string def)
    {
        object v;
        return d.TryGetValue(k, out v) && v != null ? v.ToString() : def;
    }

    private static int GetInt(Dictionary<string, object> d, string k, int def)
    {
        object v;
        if (d.TryGetValue(k, out v) && v != null)
        {
            int res;
            if (int.TryParse(v.ToString(), out res)) return res;
        }
        return def;
    }

    private static bool GetBool(Dictionary<string, object> d, string k, bool def)
    {
        object v;
        if (d.TryGetValue(k, out v) && v != null)
        {
            bool res;
            if (bool.TryParse(v.ToString(), out res)) return res;
        }
        return def;
    }

    private static string SanitizeName(string raw, string fallback)
    {
        if (string.IsNullOrEmpty(raw)) return fallback;
        string cleaned = Regex.Replace(raw, "[<>&\"'`\\x00-\\x1F]", "").Trim();
        if (cleaned.Length > 14) cleaned = cleaned.Substring(0, 14);
        return cleaned.Length == 0 ? fallback : cleaned;
    }

    private static async Task ProcessMessage(PlayerConn conn, string raw)
    {
        var js = new JavaScriptSerializer();
        Dictionary<string, object> msg;
        try { msg = js.Deserialize<Dictionary<string, object>>(raw); }
        catch { return; }
        if (msg == null) return;

        string type = GetStr(msg, "type", "");
        if (type == "create_room")
        {
            if (_rooms.Count >= 200)
            {
                await SendJson(conn, new Dictionary<string, object> { { "type", "error" }, { "message", "Room capacity reached." } });
                return;
            }
            await LeaveCurrentRoom(conn);
            conn.Uid = GetStr(msg, "uid", conn.Id);
            conn.Name = SanitizeName(GetStr(msg, "name", "HOST"), "HOST");
            conn.CarIndex = Math.Max(0, Math.Min(3, GetInt(msg, "car", 0)));
            conn.Ready = true;

            string code = MakeCode();
            while (_rooms.ContainsKey(code)) code = MakeCode();

            var room = new RoomInfo
            {
                Code = code,
                HostId = conn.Id,
                Laps = GetInt(msg, "laps", 3),
                Level = GetInt(msg, "level", 1),
                Theme = GetInt(msg, "theme", 0),
                MaxPlayers = Math.Max(2, Math.Min(8, GetInt(msg, "maxPlayers", 4))),
                AiFill = GetBool(msg, "aiFill", false)
            };
            room.MemberIds.Add(conn.Id);
            _rooms[code] = room;
            conn.RoomCode = code;
            await BroadcastRoom(room);
        }
        else if (type == "join_room")
        {
            await LeaveCurrentRoom(conn);
            conn.Uid = GetStr(msg, "uid", conn.Id);
            string code = Regex.Replace(GetStr(msg, "code", ""), "[^A-Za-z0-9]", "").Trim().ToUpperInvariant();
            conn.Name = SanitizeName(GetStr(msg, "name", "RACER"), "RACER");
            conn.CarIndex = Math.Max(0, Math.Min(3, GetInt(msg, "car", 0)));
            conn.Ready = false;

            RoomInfo room;
            if (!_rooms.TryGetValue(code, out room))
            {
                await SendJson(conn, new Dictionary<string, object> { { "type", "error" }, { "message", "Room code '" + code + "' not found." } });
                return;
            }
            lock (room.LockObj)
            {
                for (int i = room.MemberIds.Count - 1; i >= 0; i--)
                {
                    PlayerConn prev;
                    if (_clients.TryGetValue(room.MemberIds[i], out prev) && !string.IsNullOrEmpty(conn.Uid) && prev.Uid == conn.Uid && prev.Id != conn.Id)
                    {
                        if (room.HostId == prev.Id) room.HostId = conn.Id;
                        room.MemberIds.RemoveAt(i);
                    }
                }
                if (room.MemberIds.Count >= room.MaxPlayers)
                {
                    SendJson(conn, new Dictionary<string, object> { { "type", "error" }, { "message", "Room is full (" + room.MaxPlayers + "/" + room.MaxPlayers + " players)." } }).Wait();
                    return;
                }
                if (!room.MemberIds.Contains(conn.Id)) room.MemberIds.Add(conn.Id);
            }
            conn.RoomCode = code;
            await BroadcastRoom(room);
        }
        else if (type == "update_profile")
        {
            conn.Name = SanitizeName(GetStr(msg, "name", conn.Name), conn.Name);
            conn.CarIndex = Math.Max(0, Math.Min(3, GetInt(msg, "car", conn.CarIndex)));
            conn.Ready = GetBool(msg, "ready", conn.Ready);
            RoomInfo room;
            if (!string.IsNullOrEmpty(conn.RoomCode) && _rooms.TryGetValue(conn.RoomCode, out room))
                await BroadcastRoom(room);
        }
        else if (type == "update_room_cfg")
        {
            RoomInfo room;
            if (!string.IsNullOrEmpty(conn.RoomCode) && _rooms.TryGetValue(conn.RoomCode, out room) && room.HostId == conn.Id)
            {
                room.Laps = GetInt(msg, "laps", room.Laps);
                room.Level = GetInt(msg, "level", room.Level);
                room.Theme = GetInt(msg, "theme", room.Theme);
                room.AiFill = GetBool(msg, "aiFill", room.AiFill);
                await BroadcastRoom(room);
            }
        }
        else if (type == "start_race")
        {
            RoomInfo room;
            if (!string.IsNullOrEmpty(conn.RoomCode) && _rooms.TryGetValue(conn.RoomCode, out room) && room.HostId == conn.Id)
            {
                room.Started = true;
                var roster = BuildRosterList(room);
                await BroadcastToRoom(room, new Dictionary<string, object>
                {
                    { "type", "race_start" },
                    { "code", room.Code },
                    { "hostId", room.HostId },
                    { "laps", room.Laps },
                    { "level", room.Level },
                    { "theme", room.Theme },
                    { "maxPlayers", room.MaxPlayers },
                    { "aiFill", room.AiFill },
                    { "players", roster }
                });
            }
        }
        else if (type == "state" || type == "emp" || type == "finish_event")
        {
            RoomInfo room;
            if (string.IsNullOrEmpty(conn.RoomCode) || !_rooms.TryGetValue(conn.RoomCode, out room)) return;
            msg["sender"] = conn.Id;
            string rawOut = js.Serialize(msg);
            byte[] bytes = Encoding.UTF8.GetBytes(rawOut);
            List<string> targets;
            lock (room.LockObj) { targets = new List<string>(room.MemberIds); }
            foreach (var tid in targets)
            {
                if (tid == conn.Id) continue;
                PlayerConn target;
                if (_clients.TryGetValue(tid, out target))
                    await SendFrame(target, 0x1, bytes);
            }
        }
        else if (type == "leave_room")
        {
            await LeaveCurrentRoom(conn);
        }
        else if (type == "ping")
        {
            await SendJson(conn, new Dictionary<string, object> { { "type", "pong" } });
        }
    }

    private static List<Dictionary<string, object>> BuildRosterList(RoomInfo room)
    {
        var list = new List<Dictionary<string, object>>();
        lock (room.LockObj)
        {
            for (int i = 0; i < room.MemberIds.Count; i++)
            {
                PlayerConn pc;
                if (_clients.TryGetValue(room.MemberIds[i], out pc))
                {
                    pc.Slot = i;
                    list.Add(new Dictionary<string, object>
                    {
                        { "id", pc.Id },
                        { "uid", pc.Uid },
                        { "name", pc.Name },
                        { "car", pc.CarIndex },
                        { "ready", pc.Ready },
                        { "slot", i },
                        { "isHost", pc.Id == room.HostId }
                    });
                }
            }
        }
        return list;
    }

    private static Task BroadcastRoom(RoomInfo room)
    {
        return BroadcastToRoom(room, new Dictionary<string, object>
        {
            { "type", "room_state" },
            { "code", room.Code },
            { "hostId", room.HostId },
            { "laps", room.Laps },
            { "level", room.Level },
            { "theme", room.Theme },
            { "maxPlayers", room.MaxPlayers },
            { "aiFill", room.AiFill },
            { "players", BuildRosterList(room) }
        });
    }

    private static async Task BroadcastToRoom(RoomInfo room, Dictionary<string, object> payload)
    {
        List<string> ids;
        lock (room.LockObj) { ids = new List<string>(room.MemberIds); }
        foreach (var id in ids)
        {
            PlayerConn pc;
            if (_clients.TryGetValue(id, out pc))
                await SendJson(pc, payload);
        }
    }

    private static async Task LeaveCurrentRoom(PlayerConn conn)
    {
        if (string.IsNullOrEmpty(conn.RoomCode)) return;
        string code = conn.RoomCode;
        conn.RoomCode = "";
        RoomInfo room;
        if (!_rooms.TryGetValue(code, out room)) return;

        bool empty = false;
        lock (room.LockObj)
        {
            room.MemberIds.Remove(conn.Id);
            if (room.MemberIds.Count == 0) empty = true;
            else if (room.HostId == conn.Id) room.HostId = room.MemberIds[0];
        }
        if (empty)
        {
            RoomInfo removed;
            _rooms.TryRemove(code, out removed);
        }
        else
        {
            await BroadcastRoom(room);
        }
    }
}
"@

Add-Type -TypeDefinition $CSharpSource -ReferencedAssemblies "System.Web.Extensions"
[RoboRelayServer]::Run($Port, $HtmlPath)
