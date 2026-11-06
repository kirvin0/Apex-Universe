/** Transport for party play.

    One WebSocket to the local relay (server.py), which knows rooms and nothing about racing.
    Everything in here is about keeping that pipe honest: a hello that re-sends itself after a
    reconnect, a ping that measures the real round trip instead of assuming 60 Hz, and a bounded
    retry so a phone walking out of Wi-Fi range comes back when it walks in.

    Game envelopes go out through send(), arrive from onMessage. The relay's own frames
    (welcome, roomlist, peer, pong, hostgone) are handled here. */

const ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const BACKOFF = [0.4, 0.9, 1.8, 3.2, 5, 6, 6];

export function roomCode(len = 8) {
  let out = '';
  const bytes = new Uint8Array(len);
  if (window.crypto?.getRandomValues) window.crypto.getRandomValues(bytes);
  else for (let i = 0; i < len; i++) bytes[i] = Math.floor(Math.random() * 256);
  for (let i = 0; i < len; i++) out += ALPHABET[bytes[i] % ALPHABET.length];
  return out;
}

/** `?room=CODE` from the relay's /r/CODE link, so a QR or a typed address lands in the room. */
export function roomFromUrl() {
  try {
    const v = new URLSearchParams(location.search).get('room');
    return v ? v.toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 8) : '';
  } catch {
    return '';
  }
}

/** Whether the address is the one the QR carried (`/r/CODE`, which the relay marks with `qr=1`). */
export function invitedByQr() {
  try {
    return new URLSearchParams(location.search).get('qr') === '1';
  } catch {
    return false;
  }
}

export function wsUrl(path = '/ws') {
  if (!location.host) return '';
  return `${location.protocol === 'https:' ? 'wss' : 'ws'}://${location.host}${path}`;
}

export class NetLink {
  constructor(opts = {}) {
    this.url = opts.url || wsUrl();
    this.role = opts.role || 'client';
    this.room = (opts.room || '').toUpperCase();
    this.name = opts.name || 'игрок';
    this.title = opts.title || 'APEX';
    this.autoReconnect = opts.autoReconnect !== false;
    this.browse = opts.browse === true;
    this.pingEvery = opts.pingEvery || 1000;
    /** How long the relay may stay quiet before we hang up on it: four missed round trips. */
    this.pongTimeout = opts.pongTimeout || 4000;

    this.onOpen = opts.onOpen || (() => {});
    this.onMessage = opts.onMessage || (() => {});
    this.onWelcome = opts.onWelcome || (() => {});
    this.onPeer = opts.onPeer || (() => {});
    this.onRooms = opts.onRooms || (() => {});
    this.onClose = opts.onClose || (() => {});
    this.onHostGone = opts.onHostGone || (() => {});

    this.sock = null;
    this.state = 'off';
    this.attempt = 0;
    this.rtt = 0;
    this.rttMax = 0;
    this.loss = 0;
    this.pings = [];
    this._probeAt = new Map();
    this._starved = false;
    this.lastIn = 0;
    this._seq = 0;
    this._retry = null;
    this._timer = null;
    this._sentPings = 0;
    this._gotPongs = 0;
    this.closedByUs = false;
    this.refusal = null;
    this.refusalWhy = '';
    this.upSince = 0;
  }

  get online() {
    return this.state === 'up';
  }

  connect() {
    if (!this.url) {
      this.state = 'dead';
      this.onClose({ reason: 'no-server', why: 'Страница открыта без локального сервера' });
      return false;
    }
    let sock;
    try {
      sock = new WebSocket(this.url, ['apex-v1']);
    } catch (err) {
      this.state = 'dead';
      this.onClose({ reason: 'bad-url', why: String(err?.message || err) });
      return false;
    }
    this.sock = sock;
    this.state = 'opening';
    this.closedByUs = false;
    sock.onopen = () => {
      this.state = 'up';
      // the backoff is only reset once a connection has actually *lasted*; an open that is
      // followed straight away by a close is a refusal, not a fluke
      this.upSince = performance.now();
      this.lastIn = performance.now();
      this._hello();
      this._startPings();
      this.onOpen();
    };
    sock.onmessage = (e) => this._incoming(e.data);
    sock.onerror = () => {
      /* every error is followed by a close, which is where the retry lives */
    };
    // A close that arrives late belongs to a socket we already threw away; letting it through would
    // tear down the fresh connection that replaced it.
    sock.onclose = (e) => {
      if (this.sock === sock) this._down(e);
    };
    return true;
  }

  _hello() {
    // A browse link asks for the room list and takes no seat, so it stays anonymous on purpose:
    // saying hello would either claim a place in somebody's room or be turned away.
    if (this.browse) return;
    this.raw({ t: 'hello', role: this.role, room: this.room, name: this.name, title: this.title });
  }

  _startPings() {
    clearInterval(this._timer);
    this._starved = false;
    this._timer = setInterval(() => {
      if (this.state !== 'up') return;
      // The ping doubles as a watchdog. Wi-Fi that dies mid-race -- or a relay restarted behind us --
      // leaves the socket nominally open with nothing ever arriving, and the browser will not report
      // that as an error for tens of seconds. Hanging up is the only way to reach the retry path, and
      // the retry is the only thing that can bring the game back.
      if (performance.now() - (this.lastIn || 0) > this.pongTimeout) {
        this._starved = true;
        // The close frame may never be answered, and waiting for one that is not coming would put the
        // phone back where it started. So the link is declared down on the spot, and the socket's own
        // close event -- whenever the browser finally gets round to it -- is ignored as stale.
        try {
          this.sock?.close();
        } catch {
          /* already gone */
        }
        this._down({ code: 1006, wasClean: false });
        return;
      }
      const k = ++this._seq;
      this._probeAt.set(k, performance.now());
      this._sentPings++;
      this.raw({ t: 'ping', k });
      if (this._probeAt.size > 6) {
        for (const old of [...this._probeAt.keys()].slice(0, this._probeAt.size - 6)) {
          this._probeAt.delete(old);
        }
      }
    }, this.pingEvery);
  }

  _incoming(text) {
    let msg = null;
    try {
      msg = JSON.parse(text);
    } catch {
      return;
    }
    if (!msg || typeof msg !== 'object') return;
    this.lastIn = performance.now();
    switch (msg.t) {
      case 'welcome':
        this.id = msg.id;
        this.welcome = msg;
        this.state = 'up';
        this.onWelcome(msg);
        break;
      case 'roomlist':
        this.onRooms(msg.rooms || [], msg);
        break;
      case 'peer':
        this.onPeer(msg);
        break;
      case 'hostgone':
        this.onHostGone(msg);
        break;
      case 'pong': {
        const sent = this._probeAt.get(msg.k);
        this._probeAt.delete(msg.k);
        this._gotPongs++;
        if (sent != null) {
          const rtt = performance.now() - sent;
          this.pings.push(rtt);
          if (this.pings.length > 12) this.pings.shift();
          this.rtt = this.pings.reduce((a, b) => a + b, 0) / this.pings.length;
          this.rttMax = Math.max(...this.pings);
          this.loss = Math.max(0, Math.min(1, 1 - this._gotPongs / Math.max(1, this._sentPings)));
        }
        break;
      }
      case 'recv':
        this.onMessage(msg.d || {}, msg.from);
        break;
      case 'error': {
        // The relay explains itself and then hangs up, so the decision about what to do next is
        // made once, in _down, where the close actually arrives.
        this.refusal = msg.why || 'error';
        this.refusalWhy = msg.why === 'room busy' ? 'Комната уже занята'
          : msg.why === 'no host' ? 'В этой комнате пока нет хоста'
          : msg.why === 'room full' ? 'В комнате максимум игроков' : 'Сервер отклонил подключение';
        this.onError?.(msg);
        break;
      }
      case 'status':
        this.status = msg;
        break;
      default:
        break;
    }
  }

  _down(info) {
    clearInterval(this._timer);
    this._timer = null;
    this.state = 'down';
    this.sock = null;
    this._probeAt.clear();
    // the backoff only starts over once a connection has actually been made and lasted; a knock that
    // was answered and turned away is not a fluke, and a relay that never answers at all should not
    // be knocked on once a second for an hour
    if (this.upSince && performance.now() - this.upSince > 3000) this.attempt = 0;
    const refused = this.refusal;
    const why = this.refusalWhy;
    const starved = this._starved;
    const waitingForHost = refused === 'no host' && this.role === 'client';
    this.refusal = null;
    this.refusalWhy = '';
    this._starved = false;
    // A host may still be bringing up the public tunnel. Keep a client in the lobby until the host
    // appears instead of stopping after a short burst of retries.
    if (this.closedByUs || (refused && !waitingForHost) || !this.autoReconnect) {
      this.onClose({ ...info, reason: refused ? 'refused' : 'closed', why });
      return;
    }
    const wait = BACKOFF[Math.min(this.attempt, BACKOFF.length - 1)];
    this.attempt = Math.min(this.attempt + 1, BACKOFF.length - 1);
    this.onClose({
      ...info,
      reason: waitingForHost ? 'waiting' : 'retry',
      waitingForHost,
      retryIn: wait,
      attempt: this.attempt,
      why: refused ? why : starved ? 'Сервер перестал отвечать' : undefined,
    });
    clearTimeout(this._retry);
    this._retry = setTimeout(() => this.connect(), wait * 1000);
  }

  raw(obj) {
    if (!this.sock || this.sock.readyState !== 1) return false;
    try {
      this.sock.send(JSON.stringify(obj));
      return true;
    } catch {
      return false;
    }
  }

  /** A game envelope. `to` is a connection id for a private message, or 'all' (default). */
  send(d, to = 'all') {
    return this.raw({ t: 'send', to, d });
  }

  /** Same, for a payload already turned into JSON text.
      Snapshots go out 20 times a second; stringifying once and reusing that text for every
      seat in the room is measurably cheaper than asking JSON.stringify to do it per player. */
  sendText(text, to = 'all') {
    if (!this.sock || this.sock.readyState !== 1) return false;
    try {
      this.sock.send(`{"t":"send","to":${JSON.stringify(to)},"d":${text}}`);
      return true;
    } catch {
      return false;
    }
  }

  sendOne(d, to) {
    return this.raw({ t: 'send', to, d });
  }

  listRooms() {
    this.raw({ t: 'rooms' });
  }

  close() {
    this.closedByUs = true;
    clearTimeout(this._retry);
    clearInterval(this._timer);
    try {
      this.sock?.close();
    } catch {
      /* already gone */
    }
    this.state = 'off';
  }
}
