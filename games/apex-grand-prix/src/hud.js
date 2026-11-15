import { clamp, formatLapTime, formatTotal } from './utils.js';
import { ThermalAlerts } from './thermal-alerts.js';

const $ = (id) => document.getElementById(id);
const escapeHtml = text => String(text ?? '').replace(/[&<>"']/g, c => `&#${c.charCodeAt(0)};`);
const AI_DIFFICULTY_LABELS = { easy: 'НОВИЧОК', normal: 'СРЕДНИЙ', hard: 'БЫСТРЫЙ', insane: 'БЕЗУМИЕ' };

const ONLINE_NOTICES = {
  connecting: {
    title: 'Подключаемся к комнате',
    detail: 'Связываемся с хостом. Оставайтесь на этой странице.',
    footer: 'ПОДКЛЮЧАЕМСЯ К ИГРЕ',
  },
  waitingHost: {
    title: 'Ждём подключения хоста',
    detail: 'Хост ещё не открыл эту комнату. Откройте актуальную ссылку или QR от хоста; поиск продолжится автоматически.',
    footer: 'ПОИСК ХОСТА · ПОВТОРЯЕМ ПОДКЛЮЧЕНИЕ',
  },
  waitingHostLong: {
    title: 'Хост пока не найден',
    detail: 'Проверьте, что хост нажал «Открыть комнату» и что вы открыли именно его новую ссылку. После закрытия комнаты старые приглашения больше не работают.',
    footer: 'ПОИСК ПРОДОЛЖАЕТСЯ · ПРОВЕРЬТЕ ПРИГЛАШЕНИЕ',
  },
  waiting: {
    title: 'Ожидание хоста',
    detail: 'Вы уже в комнате. Хост запустит общий заезд, когда будет готов.',
    footer: 'СТАРТОМ УПРАВЛЯЕТ ХОСТ',
  },
  starting: {
    title: 'Хост готовит старт',
    detail: 'Скоро общий заезд — следите за стартовыми огнями.',
    footer: 'ПРИГОТОВЬТЕСЬ К СТАРТУ',
  },
  paused: {
    title: 'Заезд на паузе',
    detail: 'Хост приостановил гонку. Ждём, когда он продолжит.',
    footer: 'СТАРТ ВЕРНЁТ ХОСТ',
  },
  reconnecting: {
    title: 'Восстанавливаем связь',
    detail: 'Пытаемся снова подключиться к комнате. Не закрывайте игру.',
    footer: 'ПЕРЕПОДКЛЮЧЕНИЕ',
  },
  hostGone: {
    title: 'Хост отключился',
    detail: 'Переподключаемся к комнате. Если хост закрыл её и создал новую, откройте новое приглашение.',
    footer: 'ПОВТОРНОЕ ПОДКЛЮЧЕНИЕ',
  },
};

export class Hud {
  constructor(track, cars, { onAction = () => {} } = {}) {
    this.track = track;
    this.cars = cars;
    this.el = {
      root: $('hud'),
      speed: $('speed-num'),
      gear: $('gear'),
      pos: $('pos'),
      lap: $('lap'),
      aiClass: $('ai-class'),
      total: $('race-total'),
      cur: $('lap-current'),
      last: $('lap-last'),
      best: $('lap-best'),
      lapLabel: $('race-lap-label'),
      currentLabel: $('race-current-label'),
      lastLabel: $('race-last-label'),
      totalLabel: $('race-total-label'),
      bestLabel: $('race-best-label'),
      standingLapHead: $('standing-lap-head'),
      standingBestHead: $('standing-best-head'),
      map: $('minimap'),
      toasts: $('toasts'),
      lights: $('lights'),
      msg: $('center-msg'),
      netWait: $('net-wait'),
      netWaitTitle: $('net-wait-title'),
      netWaitDetail: $('net-wait-detail'),
      netWaitFooter: $('net-wait-footer'),
      standings: $('standings'),
      standingsBody: $('standings-body'),
      gap: $('gap'),
      net: $('net-chip'),
      cameraName: $('camera-name'),
      offtrack: $('offtrack-warn'),
      veil: $('speedveil'),
      rpm: $('rpm-strip'),
      menu: $('hud-menu'),
      menuToggle: $('hud-menu-toggle'),
      auxLights: $('hud-aux-lights'),
    };
    this.mapCtx = this.el.map?.getContext('2d');
    this.touch = null;
    this.mapPath = this.buildMapPath();
    this.mapBase = this.buildMapBase();
    this.lastToast = 0;
    this.toastQueue = [];
    this.standingRows = 0;
    this.prevSpeed = 0;
    this.thermalAlerts = new ThermalAlerts();
    this.el.menuToggle?.addEventListener('click', () => {
      this.setMenuOpen(this.el.menu.hidden);
      if(!this.el.menu.hidden)this.el.menu.querySelector('button:not([hidden])')?.focus({preventScroll:true});
    });
    this.el.menu?.addEventListener('keydown',event=>{
      const items=[...this.el.menu.querySelectorAll('button:not([hidden]):not(:disabled)')];
      const index=items.indexOf(event.target);
      if(index<0 || !['ArrowDown','ArrowUp','Home','End'].includes(event.key))return;
      event.preventDefault();
      const next=event.key==='Home'?0:event.key==='End'?items.length-1:(index+(event.key==='ArrowDown'?1:-1)+items.length)%items.length;
      items[next].focus({preventScroll:true});
    });
    this.el.root?.addEventListener('click', event => {
      const button = event.target.closest('[data-race-action]');
      if (!button) return;
      const fromMenu=this.el.menu?.contains(button);
      this.setMenuOpen(false);
      onAction(button.dataset.raceAction);
      if(fromMenu && !this.el.root.classList.contains('hidden')){
        const target=button.dataset.raceAction==='standings'?this.el.standings?.querySelector('button'):this.el.menuToggle;
        target?.focus({preventScroll:true});
      }else if(this.el.standings?.contains(button))this.el.menuToggle?.focus({preventScroll:true});
    });
    document.addEventListener('pointerdown', event => {
      if (!event.target.closest('.race-actions')) this.setMenuOpen(false);
    });
    window.addEventListener('keydown', event => {
      if (event.key === 'Escape' && this.el.menu && !this.el.menu.hidden) {
        event.preventDefault();
        event.stopImmediatePropagation();
        this.setMenuOpen(false);
        this.el.menuToggle?.focus({ preventScroll: true });
      }
    }, true);
  }

  setMenuOpen(open) {
    if (this.el.menu) this.el.menu.hidden = !open;
    this.el.menuToggle?.setAttribute('aria-expanded', String(open));
    if (open) this.touch?.releaseAll();
  }

  /** The field is rebuilt when a roster arrives, so the minimap has to be shown the new array. */
  attach(cars) {
    if (Array.isArray(cars)) this.cars = cars;
  }

  setTrack(track) {
    if (!track || track === this.track) return;
    this.track = track;
    this.mapPath = this.buildMapPath();
    this.mapBase = this.buildMapBase();
  }

  buildMapPath() {
    const t = this.track;
    if (t.mode === 'drag') {
      const start = t.at(t.dragStartS);
      const pxPerMeter = 150 / 418;
      // The minimap is a schematic: exaggerate the lane spacing enough that the two cars remain
      // distinct at the HUD's 120 px mobile size while preserving the unmistakable straight.
      const lateralScale = pxPerMeter * 4.2;
      return {
        drag: true,
        point: (wx, wz) => {
          const dx = wx - start.x;
          const dz = wz - start.z;
          const along = dx * start.tx + dz * start.tz;
          const across = dx * start.rx + dz * start.rz;
          return { x: 13 + (along + 8) * pxPerMeter, y: 88 - across * lateralScale };
        },
        x: () => 0,
        z: () => 0,
        size: 176,
      };
    }
    const b = t.bounds;
    const size = 176;
    const pad = 12;
    const spanX = b.maxX - b.minX;
    const spanZ = b.maxZ - b.minZ;
    const k = (size - pad * 2) / Math.max(spanX, spanZ);
    const ox = pad + (size - pad * 2 - spanX * k) / 2;
    const oz = pad + (size - pad * 2 - spanZ * k) / 2;
    return {
      k,
      x: (v) => ox + (v - b.minX) * k,
      z: (v) => oz + (v - b.minZ) * k,
      size,
    };
  }

  show(on) {
    if (this.el.root) this.el.root.classList.toggle('hidden', !on);
    // the thumb pad lives inside the HUD but is owned by the game, which hands it over here
    this.touch?.show(!!on);
    if (!on) {this.setMenuOpen(false);this.thermalAlerts.reset();}
  }

  setOnlineNotice(state = '') {
    const box = this.el.netWait;
    const notice = ONLINE_NOTICES[state];
    if (!box) return;
    box.classList.toggle('on', !!notice);
    box.dataset.state = notice ? state : '';
    this.el.root?.classList.toggle('waiting-online', !!notice);
    box.setAttribute('aria-hidden', notice ? 'false' : 'true');
    if (!notice) return;
    this.setMenuOpen(false);
    this.touch?.releaseAll();
    if (this.el.netWaitTitle) this.el.netWaitTitle.textContent = notice.title;
    if (this.el.netWaitDetail) this.el.netWaitDetail.textContent = notice.detail;
    if (this.el.netWaitFooter) this.el.netWaitFooter.textContent = notice.footer;
  }

  toast(text, kind = 'info', ms = 2200) {
    const box = this.el.toasts;
    if (!box || (kind === 'info' && this.el.root?.dataset.notices === 'important')) return;
    if ([...box.children].some(notice => notice.textContent === text)) return;
    while (box.childElementCount >= 3) box.firstElementChild.remove();
    const d = document.createElement('div');
    d.className = `toast toast-${kind}`;
    d.textContent = text;
    box.appendChild(d);
    requestAnimationFrame(() => d.classList.add('show'));
    setTimeout(() => {
      d.classList.remove('show');
      setTimeout(() => d.remove(), 420);
    }, ms);
  }

  update(state) {
    const car = state.car;
    if (!car) return;
    // The display clock arrives in milliseconds; alert hysteresis uses simulation seconds.
    const thermalNotice=this.thermalAlerts.update(car,state.raceClock/1000,state.raceState);
    if(thermalNotice)this.toast(thermalNotice.text,thermalNotice.kind,thermalNotice.ms);
    this.el.root?.classList.toggle('manual-drive', !!car.manual);
    if (this.el.auxLights) {
      const lamps = car.mesh?.userData.auxLights;
      this.el.auxLights.hidden = !lamps;
      this.el.auxLights.setAttribute('aria-pressed', String((lamps?.emissiveIntensity ?? 0) >= 1));
    }
    this.drawRpm(car);
    if (this.el.root) this.el.root.dataset.camera = state.cameraMode || '';
    if (this.el.root?.dataset.map !== 'false' && this.el.root?.dataset.density !== 'minimal') this.drawMap(state);
    const kmh = Math.round(car.speedKmh);
    if (this.el.speed) this.el.speed.textContent = String(kmh);
    if (this.el.gear) {
      const g = this.el.gear;
      const manual = !!car.manual;
      g.textContent = car.forwardSpeed < -0.5 ? 'R' : car.powertrain?.electric ? 'D' : kmh < 3 ? 'N' : String(car.gear);
      g.setAttribute('aria-label', car.powertrain?.electric ? 'Режим движения' : 'Передача');
      g.classList.toggle('manual', manual);
      g.classList.toggle('flash', car.shiftFlash > 0);
      g.classList.toggle('limiter', manual && car.overRev);
    }
    if (this.el.pos) this.el.pos.textContent = `${car.position} / ${state.fieldSize}`;
    const drag = state.mode === 'drag';
    const setLabel = (node, text) => {
      if (!node) return;
      if (node.firstChild?.nodeType === Node.TEXT_NODE) node.firstChild.textContent = text;
      else node.textContent = text;
    };
    if (this.el.root) this.el.root.classList.toggle('drag-mode', drag);
    setLabel(this.el.lapLabel, drag ? 'До финиша' : 'Круг');
    setLabel(this.el.currentLabel, drag ? 'Время заезда' : 'Текущий круг');
    setLabel(this.el.lastLabel, drag ? 'Старт' : 'Последний круг');
    setLabel(this.el.totalLabel, drag ? 'Время заезда' : 'Время гонки');
    setLabel(this.el.bestLabel, drag ? 'Скорость финиша' : 'Лучший');
    if (this.el.standingLapHead) this.el.standingLapHead.textContent = drag ? 'До финиша' : 'Круг';
    if (this.el.standingBestHead) this.el.standingBestHead.textContent = drag ? 'Скорость' : 'Лучший';
    if (this.el.lap) this.el.lap.textContent = drag
      ? `${Math.max(0, Math.ceil((state.dragDistanceM || 402.336) - (car.dragDistanceM || 0)))} м`
      : `${Math.min(car.lap, state.laps)} / ${state.laps}`;
    if (this.el.aiClass) {
      this.el.aiClass.textContent = state.aiCount ? `ИИ · ${AI_DIFFICULTY_LABELS[state.aiDifficulty] || AI_DIFFICULTY_LABELS.normal}` : '';
      this.el.aiClass.classList.toggle('on', state.aiCount > 0);
    }
    if (this.el.total) this.el.total.textContent = formatTotal(state.raceClock);
    if (this.el.cur) this.el.cur.textContent = formatLapTime(state.lapClock);
    if (this.el.last) this.el.last.textContent = drag
      ? (car.falseStart ? 'ШТРАФ +1 с' : car.started ? 'Чистый' : 'ОЖИДАНИЕ')
      : (car.lapTimes.length ? formatLapTime(car.lapTimes[car.lapTimes.length - 1]) : '—');
    if (this.el.best) this.el.best.textContent = drag
      ? (car.finished ? `${Math.round(car.dragTrapSpeedKmh || 0)} км/ч` : '—')
      : (car.bestLap ? formatLapTime(car.bestLap) : '—');
    if (this.el.gap) this.el.gap.textContent = state.gapText || '';
    if (this.el.net) {
      this.el.net.textContent = state.netChip || '';
      this.el.net.classList.toggle('on', !!state.netChip);
    }
    if (this.el.cameraName) this.el.cameraName.textContent = state.cameraLabel || '';
    if (this.el.offtrack) {
      // Hide the warning on the grid and while stationary, where a stale surface sample can flash
      // over the scene. A stopped car well onto the runoff still gets a warning once racing.
      const offTrack = state.raceState === 'racing' && car.offTrack > 0.08
        && (car.speed > 2.5 || car.offTrack > 0.35);
      this.el.offtrack.classList.toggle('on', offTrack);
    }
    if (this.el.veil) {
      // The tunnel only earns its keep past the speed where the eye stops reading the edges of the
      // screen, and a slide closes it in further than straight-line speed does on its own.
      const v = clamp((car.speedKmh - 115) / 170, 0, 1) * 0.16 + car.drifting * 0.06;
      this.el.veil.style.opacity = v.toFixed(3);
    }
  }

  drawRpm(car) {
    if (!this.el.rpm) return;
    const rpm = car.electric ? clamp((car.electric.driveKw-.62)/Math.max(1,car.electric.limitKw),0,1) : clamp(car.rpm, 0, 1);
    this.el.rpm.style.setProperty('--rpm', rpm.toFixed(3));
    this.el.rpm.classList.toggle('high', !car.electric && rpm > 0.92);
  }

  buildMapBase() {
    const canvas = document.createElement('canvas');
    canvas.width = canvas.height = 176;
    const ctx = canvas.getContext('2d');
    const { x, z } = this.mapPath;
    const t = this.track;
    ctx.lineJoin = 'round';
    ctx.lineCap = 'round';
    if (this.mapPath.drag) {
      const path = this.mapPath.point;
      const road = [];
      const raceEnd = t.dragStartS + 402.336;
      for (let s = t.dragStartS; s <= raceEnd; s += 4) {
        const f = t.at(Math.min(s, raceEnd));
        road.push(path(f.x + f.rx * 6.5, f.z + f.rz * 6.5));
      }
      for (let s = raceEnd; s >= t.dragStartS; s -= 4) {
        const f = t.at(Math.max(s, t.dragStartS));
        road.push(path(f.x - f.rx * 6.5, f.z - f.rz * 6.5));
      }
      ctx.beginPath();
      road.forEach((p, i) => i ? ctx.lineTo(p.x, p.y) : ctx.moveTo(p.x, p.y));
      ctx.closePath();
      ctx.fillStyle = 'rgba(173,190,194,.23)';
      ctx.fill();
      ctx.strokeStyle = 'rgba(4,10,13,.78)';
      ctx.lineWidth = 3;
      ctx.stroke();
      ctx.strokeStyle = 'rgba(237,245,242,.62)';
      ctx.lineWidth = 1;
      ctx.stroke();
      ctx.setLineDash([3, 3]);
      ctx.beginPath();
      for (let s = t.dragStartS; s <= raceEnd; s += 4) {
        const f = t.at(Math.min(s, raceEnd));
        const p = path(f.x, f.z);
        if (s === 0) ctx.moveTo(p.x, p.y);
        else ctx.lineTo(p.x, p.y);
      }
      ctx.strokeStyle = 'rgba(237,245,242,.74)';
      ctx.lineWidth = 0.8;
      ctx.stroke();
      ctx.setLineDash([]);
      for (const [s, color] of [[t.dragStartS, '#d5f38c'], [raceEnd, '#f1d367']]) {
        const f = t.at(s);
        const a = path(f.x + f.rx * 6.5, f.z + f.rz * 6.5);
        const b = path(f.x - f.rx * 6.5, f.z - f.rz * 6.5);
        ctx.beginPath();
        ctx.moveTo(a.x, a.y);
        ctx.lineTo(b.x, b.y);
        ctx.strokeStyle = color;
        ctx.lineWidth = 1.6;
        ctx.stroke();
      }
      return canvas;
    }
    ctx.beginPath();
    for (let i = 0; i < t.n; i += 8) {
      const px = x(t.px[i] + t.rx[i] * t.lineOffset[i]);
      const pz = z(t.pz[i] + t.rz[i] * t.lineOffset[i]);
      if (i === 0) ctx.moveTo(px, pz);
      else ctx.lineTo(px, pz);
    }
    ctx.closePath();
    ctx.strokeStyle = 'rgba(4,10,13,.65)';
    ctx.lineWidth = 7;
    ctx.stroke();
    ctx.strokeStyle = 'rgba(237,245,242,.72)';
    ctx.lineWidth = 2.5;
    ctx.stroke();
    ctx.fillStyle = '#d5f38c';
    ctx.fillRect(x(t.px[0]) - 4, z(t.pz[0]) - 1.5, 8, 3);
    return canvas;
  }

  drawMap(state) {
    const ctx = this.mapCtx;
    if (!ctx) return;
    const { x, z } = this.mapPath;
    const t = this.track;
    ctx.clearRect(0, 0, 176, 176);
    ctx.drawImage(this.mapBase, 0, 0);

    for (const car of this.cars) {
      const s = car.surface;
      const worldX = t.px[s.index] + t.rx[s.index] * s.lateral;
      const worldZ = t.pz[s.index] + t.rz[s.index] * s.lateral;
      const p = this.mapPath.point ? this.mapPath.point(worldX, worldZ) : null;
      const px = p ? p.x : x(worldX);
      const pz = p ? p.y : z(worldZ);
      const isPlayer = car.local;
      ctx.beginPath();
      ctx.arc(px, pz, isPlayer ? 5 : 3.6, 0, Math.PI * 2);
      ctx.fillStyle = isPlayer ? '#ffffff' : `#${(car.color || 0x888888).toString(16).padStart(6, '0')}`;
      ctx.fill();
      if (isPlayer) {
        ctx.strokeStyle = '#b9d17a';
        ctx.lineWidth = 2;
        ctx.stroke();
      }
    }
  }

  setLights(index, mode = 'circuit', falseStart = false) {
    const box = this.el.lights;
    if (!box) return;
    const drag = mode === 'drag';
    box.classList.toggle('drag-tree', drag);
    box.classList.add('on');
    box.querySelectorAll('.lights-circuit > i').forEach((lamp, i) => lamp.classList.toggle('lit', !drag && i < index));
    box.querySelectorAll('.lights-drag [data-light]').forEach((lamp) => {
      const stage = ['pre', 'stage'].includes(lamp.dataset.light);
      const amber = lamp.dataset.light.startsWith('amber-');
      const amberIndex = amber ? Number(lamp.dataset.light.slice(-1)) : 0;
      lamp.classList.toggle('stage-lit', drag && stage && index >= 0);
      lamp.classList.toggle('amber-lit', drag && amber && index >= amberIndex);
      lamp.classList.toggle('green-lit', drag && lamp.dataset.light === 'green' && index >= 4);
      lamp.classList.toggle('red-lit', drag && lamp.dataset.light === 'red' && (index === -2 || falseStart));
    });
  }

  hideLights() {
    this.el.lights?.classList.remove('on');
    this.el.lights?.classList.remove('drag-tree');
  }

  centerMessage(text, sub = '', ms = 1400) {
    const el = this.el.msg;
    if (!el) return;
    el.innerHTML = text ? `<h2>${text}</h2>${sub ? `<p>${sub}</p>` : ''}` : '';
    el.classList.toggle('on', !!text);
    if (text && ms) setTimeout(() => el.classList.remove('on'), ms);
  }

  renderStandings(rows) {
    const box = this.el.standings;
    const body = this.el.standingsBody;
    if (!box || !body) return;
    body.innerHTML = rows
      .map(
        (r, i) => `<tr class="${r.isPlayer ? 'me' : ''}">
        <td class="c-pos">${i + 1}</td>
        <td class="c-name"><span style="background:${r.colorCss}"></span>${escapeHtml(r.name)}<small class="mobile-result-detail">Лучший ${escapeHtml(r.bestTxt)}</small></td>
        <td class="c-lap">${escapeHtml(r.lapTxt)}</td>
        <td class="c-gap">${escapeHtml(r.gapTxt)}</td>
        <td class="c-best">${escapeHtml(r.bestTxt)}</td>
      </tr>`
      )
      .join('');
  }
  toggleStandings(on) {
    this.el.standings?.classList.toggle('hidden', !on);
  }
}
