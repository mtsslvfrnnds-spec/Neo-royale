export class NetworkClient {
  constructor(state) {
    this.state = state;
    this.ws = null;
    this.connected = false;
    this.onlinePlayers = 1;
    this.listeners = new Map();
    this.reconnectTimer = null;
    this.currentRoom = null;
  }

  on(type, fn) {
    if (!this.listeners.has(type)) this.listeners.set(type, new Set());
    this.listeners.get(type).add(fn);
  }

  emit(type, data) {
    const set = this.listeners.get(type);
    if (!set) return;
    for (const fn of set) {
      try {
        fn(data);
      } catch (e) {
        console.warn("[Net listener]", e);
      }
    }
  }

  getHttpBase() {
    const raw = (this.state.settings?.serverUrl || "").trim();
    if (!raw) {
      return window.location.protocol.startsWith("http") ? window.location.origin : "http://localhost:3080";
    }
    return raw.replace(/\/+$/, "");
  }

  getWsUrl() {
    const base = this.getHttpBase();
    const wsBase = base.replace(/^http:/i, "ws:").replace(/^https:/i, "wss:");
    return wsBase + "/ws";
  }

  connect() {
    if (this.reconnectTimer) {
      clearTimeout(this.reconnectTimer);
      this.reconnectTimer = null;
    }
    if (this.ws) {
      try {
        this.ws.onclose = null;
        this.ws.close();
      } catch {}
      this.ws = null;
    }

    let url;
    try {
      url = this.getWsUrl();
      this.ws = new WebSocket(url);
    } catch {
      this.connected = false;
      this.emit("status", { connected: false });
      return;
    }

    this.ws.onopen = () => {
      this.connected = true;
      this.emit("status", { connected: true });
      this.send({
        type: "hello",
        playerId: this.state.playerId,
        name: this.state.name,
        skin: this.state.skin,
      });
    };

    this.ws.onmessage = (ev) => {
      let msg;
      try {
        msg = JSON.parse(ev.data);
      } catch {
        return;
      }
      if (msg.type === "online_count") {
        this.onlinePlayers = msg.onlinePlayers || 1;
      } else if (msg.type === "welcome") {
        this.onlinePlayers = msg.onlinePlayers || 1;
      } else if (msg.type === "room_joined" || msg.type === "room_update") {
        this.currentRoom = msg.room;
      } else if (msg.type === "room_left") {
        this.currentRoom = null;
      }
      this.emit(msg.type, msg);
    };

    this.ws.onerror = () => {
      // handled in onclose
    };

    this.ws.onclose = () => {
      this.connected = false;
      this.emit("status", { connected: false });
      this.reconnectTimer = setTimeout(() => this.connect(), 5000);
    };
  }

  send(payload) {
    if (this.ws && this.ws.readyState === WebSocket.OPEN) {
      this.ws.send(JSON.stringify(payload));
      return true;
    }
    return false;
  }

  async apiGet(path) {
    const res = await fetch(this.getHttpBase() + path, { cache: "no-store" });
    if (!res.ok) throw new Error("HTTP " + res.status);
    return res.json();
  }

  async apiPost(path, body) {
    const res = await fetch(this.getHttpBase() + path, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(body),
    });
    const data = await res.json().catch(() => ({}));
    if (!res.ok) throw new Error(data.error || "HTTP " + res.status);
    return data;
  }
}
