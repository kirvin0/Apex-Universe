import { confirmAction, notify, setSelection, showBlockingNotice } from './ui.js';
import { AUDIO_BUSES, audioSettings } from './audio-state.js';
import {forecast} from './tuning.js';
import {Workshop,activeSetup,parcSignature} from './workshop.js';
import {practiceFocus} from './practice-engineering.js';
import {inspect,eventRegulation,setupFingerprint} from './motorsport.js';
import * as THREE from '../vendor/three.module.js';
import { disposePreparedDepth } from './renderprep.js';
import { Race } from './game.js';
import { CAR_SPECS, specById, buildCarModel, topSpeedKmh } from './cars.js';
import { getArtQuality, getArtDetailBoost, getArtMobile, setArtQuality } from './carart.js';
import { CAMERA_MODES } from './camera.js';
import { clamp, formatLapTime } from './utils.js';
import { NetLink, roomCode, wsUrl } from './net.js';
import { HostRace, ClientRace } from './netrace.js';
import { TRACKS, TrackData, trackById } from './track.js';
import { isTouchLayout } from './touch.js';
import {
  CAR_CATALOG, CAR_MASTERY_REWARDS, CAREER_EVENTS, LEAGUES, UPGRADE_PARTS,
  careerLevel, carMasteryLevel, carMasteryProgress, dailyContracts, ensureDailyContracts,
  loadCareer, recordCareerRace, recordEventStart, saveCareer, calculateRaceReward,
  carPurchaseStatus, purchaseCareerCar,
  tuneCarSpec, upgradeCost, upgradeLevel, xpIntoLevel, leaguePromotionProgress, leaguePointsForPosition,
} from './career.js';
import { entryReasons, inspectLeagueEntry, vehicleClassification } from './leagues.js';
import { captureProgress, raceProgression } from './progression.js';
import { MenuMotion } from './ui-motion.js';
import { renderRaceRecap, presentRaceRecap } from './race-recap.js';
import { selectSponsor, renewSponsor, setTargetCar } from './career-programs.js';
import { carGoal, renderNextGoal, renderSponsors, renderVenues, renderMilestones, renderTrackRecords } from './career-programs-view.js';

const $ = (id) => document.getElementById(id);
const STORE_KEY = 'apex-gp-settings';

export const PAINTS = [
  null, 0xd8202f, 0xeab300, 0x14b8a6, 0x2f7ce8, 0x8b5cf6, 0xf1efe8, 0x15171c, 0x22c55e, 0xff6b35,
];
const PAINT_NAMES = ['завод', 'красный', 'жёлтый', 'бирюза', 'синий', 'фиолет', 'белый', 'чёрный', 'зелёный', 'оранжевый'];

export const DEFAULT_SETTINGS = {
  car: 'aurora',
  paints: {},
  mode: 'circuit',
  trackId: 'apex-park',
  laps: 3,
  opponents: 5,
  difficulty: 'hard',
  camera: 'chase',
  transmission: 'auto',
  quality: 'high',
  frameRate: 'auto',
  adaptiveQuality: true,
  hudMode: 'full',
  hudScale: 'normal',
  hudMap: true,
  hudNotices: 'all',
  playerLast: true,
  volume: 0.6,
  muted: false,
  touchStyle: 'arc',
  hostPlays: true,
  netLag: 'auto',
  nick: '',
  lastRoom: '',
};

const DIFF_LABELS = { easy: 'новичок', normal: 'средний', hard: 'быстрый', insane: 'безумие' };
const CAMERA_SHORT = { chase: '3-й вид', cockpit: 'Кокпит', hood: 'Капот', tv: 'ТВ' };
const TRACK_PREVIEWS = new Map();
const venueData = (id) => {
  if (!TRACK_PREVIEWS.has(id)) TRACK_PREVIEWS.set(id, new TrackData(trackById(id)));
  return TRACK_PREVIEWS.get(id);
};
const VENUE_COPY = {
  'apex-park': ['КЛУБНЫЙ АВТОДРОМ', 'Ритм поворотов', 'Широкий спортивный автодром, быстрые связки и трибуны. Держи темп и ищи место для обгона.', '#c7dc91'],
  'sierra-alta': ['ГОРНЫЙ ПЕРЕВАЛ', 'Точность и торможение', 'Узкая дорога поднимается к вершине через шпильки, затем уходит в длинный спуск. Ошибка в выборе скорости стоит времени.', '#dfa46e'],
  'port-aurora': ['ПРОМЫШЛЕННАЯ НАБЕРЕЖНАЯ', 'Скорость и поздний тормоз', 'Две длинные прямые у моря, прямоугольные портовые кварталы и тесный грузовой шикан. Разгоняйся и тормози точно.', '#7ec8df'],
  'drag-strip': ['ДРАГ · 1 НА 1', 'Реакция и передачи', 'Прямая четверти мили. Выиграй старт и переключай передачи вовремя — только ручная коробка.', '#dfb96c'],
};

const SETTING_ROWS = [
  { key: 'mode', label: 'Формат гонки', hint: 'Драг — прямая дуэль двух машин с обязательной ручной коробкой.', options: [{ v: 'circuit', label: 'Круговая' }, { v: 'drag', label: 'Драг-дуэль · 402 м' }] },
  { key: 'trackId', label: 'Трасса', hint: 'Выбери маршрут перед стартом гонки.', options: TRACKS.filter((track) => track.mode !== 'drag').map((track) => ({ v: track.id, label: track.name })) },
  { key: 'laps', label: 'Кругов', hint: 'Дистанция гонки', options: [2, 3, 5, 8].map((v) => ({ v, label: String(v) })) },
  { key: 'opponents', label: 'Соперники ИИ', hint: 'Число соперников на стартовой решётке', options: [0, 1, 3, 5, 7].map((v) => ({ v, label: String(v) })) },
  {
    key: 'difficulty', label: 'Класс соперников', hint: 'Скорость, точность и готовность бороться',
    options: Object.keys(DIFF_LABELS).map((v) => ({ v, label: DIFF_LABELS[v] })),
  },
  {
    key: 'camera', label: 'Камера', hint: 'Меняется на ходу клавишей C',
    options: CAMERA_MODES.map((m) => ({ v: m.id, label: CAMERA_SHORT[m.id] })),
  },
  {
    key: 'transmission', label: 'Коробка', hint: 'Механика: Shift / Ctrl на ПК, + / − на телефоне. В драг-дуэли обязательна.',
    options: [{ v: 'auto', label: 'Автомат' }, { v: 'manual', label: 'Механика' }],
  },
  {
    key: 'quality', label: 'Графика', hint: 'На ПК «Максимум» включает HDR-отражения; «Кино» добавляет детали и свечение.',
    options: [
      { v: 'low', label: 'Плавно' },
      { v: 'medium', label: 'Баланс' },
      { v: 'high', label: 'Максимум' },
      { v: 'cinematic', label: 'Кино' },
    ],
  },
  {
    key: 'frameRate', label: 'Частота кадров', hint: '60 — плавнее; 30 — меньше нагрев. Авто: 60 на ПК, 30 на телефоне.',
    options: [{ v: 'auto', label: 'Авто' }, { v: '60', label: '60 FPS' }, { v: '30', label: '30 FPS' }],
  },
  {
    key: 'adaptiveQuality', label: 'Чёткость в гонке', hint: 'На ПК «Авто» временно отключает динамические тени при длительной просадке FPS. Разрешение в ходе заезда остаётся постоянным.',
    options: [{ v: false, label: 'Сохранять качество' }, { v: true, label: 'Авто' }],
  },
  {
    key: 'playerLast', label: 'Стартовая позиция', hint: 'Пробка или чистый воздух',
    options: [{ v: true, label: 'С конца' }, { v: false, label: 'С поул-позиции' }],
  },
  {
    key: 'muted', label: 'Звук', hint: 'Клавиша M в гонке',
    options: [{ v: false, label: 'Вкл' }, { v: true, label: 'Выкл' }],
  },
  { key: 'volume', label: 'Общая громкость', type: 'range' },
  ...Object.entries(AUDIO_BUSES).map(([key, label]) => ({ key, label, type: 'range' })),
  { key: 'audioQuality', label: 'Качество звука', hint: 'Определяет число слышимых соперников и детализацию окружения.',
    options: [{ v: 'auto', label: 'Авто' }, { v: 'low', label: 'Низкое' }, { v: 'medium', label: 'Среднее' }, { v: 'high', label: 'Высокое' }] },
  { key: 'audioOutput', label: 'Вывод',
    options: [{ v: 'speakers', label: 'Динамики' }, { v: 'headphones', label: 'Наушники · 3D' }, { v: 'mono', label: 'Моно' }] },
  { key: 'audioRange', label: 'Динамический диапазон',
    options: [{ v: 'full', label: 'Обычный' }, { v: 'night', label: 'Тихие пики' }] },
  { key: 'audioPreset', label: 'Микс',
    options: [{ v: 'standard', label: 'Стандарт' }, { v: 'competitive', label: 'Гонка' }, { v: 'cinema', label: 'Кино' }] },
  { key: 'hudMode', label: 'Состав HUD', hint: 'Минимальный режим сохраняет предупреждения, а в кокпите использует приборы машины.', options: [{v:'full',label:'Полный'},{v:'compact',label:'Компактный'},{v:'minimal',label:'Минимальный'}] },
  { key: 'hudScale', label: 'Размер HUD', options: [{v:'normal',label:'Обычный'},{v:'large',label:'Крупный'}] },
  { key: 'hudMap', label: 'Мини-карта', options: [{v:true,label:'Показывать'},{v:false,label:'Скрыть'}] },
  { key: 'hudNotices', label: 'Сообщения в заезде', options: [{v:'all',label:'Все'},{v:'important',label:'Только важные'}] },
  { key: 'touchStyle', label: 'Сенсорное руление', options: [{v:'arc',label:'Дуга'},{v:'wheel',label:'Руль'}] },
  { key: 'audioDiagnostics', label: 'Диагностика звука', hint: 'Параметры двигателя и активные слои во время гонки.',
    options: [{ v: false, label: 'Выкл' }, { v: true, label: 'Вкл' }] },
];

const AUDIO_KEYS = Object.keys(audioSettings());
const AUDIO_FADERS = ['volume', ...Object.keys(AUDIO_BUSES)];
const SETTING_GROUPS = [
  {
    id: 'controls', title: 'Управление',
    hint: 'Выберите удобный обзор и способ переключать передачи.',
    keys: ['camera', 'transmission', 'touchStyle'],
  },
  {
    id: 'graphics', title: 'Графика',
    hint: 'Настройте качество изображения.',
    keys: ['quality', 'frameRate', 'adaptiveQuality'],
  },
  {
    id: 'audio', title: 'Звук',
    hint: 'Выберите акустику и настройте баланс слоёв.',
    keys: ['muted', 'volume', ...AUDIO_KEYS],
  },
  { id: 'interface', title: 'Интерфейс', hint: 'Выберите, сколько информации видно на трассе.', keys: ['hudMode', 'hudScale', 'hudMap', 'hudNotices'] },
];

export function loadSettings() {
  let raw = null;
  try {
    raw = JSON.parse(localStorage.getItem(STORE_KEY) || 'null');
  } catch {
    raw = null;
  }
  const s = raw && typeof raw === 'object' ? { ...DEFAULT_SETTINGS, ...raw } : { ...DEFAULT_SETTINGS };
  // The old default felt too forgiving for this game's requested racing focus. Move an untouched
  // legacy default up one tier once, while preserving any explicit Easy/Hard/Insane choice.
  if (raw && raw.difficultyProfileVersion !== 1 && raw.difficulty === 'normal') s.difficulty = 'hard';
  s.difficultyProfileVersion = 1;
  // The old desktop default rendered the procedural track at a noticeably softer medium tier.
  // Raise only that legacy default once; a player's later quality choice is kept. Touch devices
  // retain their saved economical preset, and a new phone is set to low a few lines below.
  if (raw && raw.qualityProfileVersion !== 2 && raw.quality === 'medium' && !isTouchLayout()) {
    s.quality = 'high';
  }
  s.qualityProfileVersion = 2;
  if (!CAR_SPECS.some((c) => c.id === s.car)) s.car = DEFAULT_SETTINGS.car;
  if (s.mode !== 'drag') s.mode = 'circuit';
  if (!TRACKS.some((track) => track.id === s.trackId && track.mode !== 'drag')) s.trackId = DEFAULT_SETTINGS.trackId;
  if (!s.paints || typeof s.paints !== 'object') s.paints = {};
  s.laps = clamp(Math.round(+s.laps) || 3, 2, 8);
  s.opponents = clamp(Math.round(+s.opponents ?? 5), 0, 7);
  if (!DIFF_LABELS[s.difficulty]) s.difficulty = 'normal';
  if (!CAMERA_MODES.some((m) => m.id === s.camera)) s.camera = 'chase';
  if (s.transmission !== 'manual') s.transmission = 'auto';
  if (!['low', 'medium', 'high', 'cinematic'].includes(s.quality)) s.quality = 'medium';
  if (!['auto', '30', '60'].includes(String(s.frameRate))) s.frameRate = 'auto';
  else s.frameRate = String(s.frameRate);
  s.adaptiveQuality = s.adaptiveQuality === true;
  // Older profiles saved the opt-out default even if the player never opened this control.
  // Move those profiles to measured auto quality once; any later explicit choice is preserved.
  if (raw && raw.adaptiveProfileVersion !== 1 && raw.adaptiveQuality === false) s.adaptiveQuality = true;
  s.adaptiveProfileVersion = 1;
  s.hudMode = ['full', 'compact', 'minimal'].includes(s.hudMode) ? s.hudMode : 'full';
  s.hudScale = s.hudScale === 'large' ? 'large' : 'normal';
  s.hudMap = s.hudMap !== false;
  s.hudNotices = s.hudNotices === 'important' ? 'important' : 'all';
  // The extra HDR pass and larger render target are reserved for desktop GPUs.
  if (isTouchLayout() && s.quality === 'cinematic') s.quality = 'high';
  s.volume = Number.isFinite(+s.volume) ? clamp(+s.volume, 0, 1) : 0.6;
  Object.assign(s, audioSettings(s));
  s.playerLast = s.playerLast !== false;
  delete s.rubberBand;
  s.muted = !!s.muted;
  s.touchStyle = s.touchStyle === 'wheel' ? 'wheel' : 'arc';
  s.hostPlays = s.hostPlays !== false;
  s.netLag = ['auto', '60', '140'].includes(String(s.netLag)) ? String(s.netLag) : 'auto';
  s.nick = String(s.nick || '').slice(0, 12);
  // A phone that has never been here before should not open on the heaviest preset.
  if (raw === null && isTouchLayout()) {
    s.quality = 'low';
  }
  if (raw && (raw.qualityProfileVersion !== 2 || raw.difficultyProfileVersion !== 1
    || raw.adaptiveProfileVersion !== 1 || 'rubberBand' in raw)) saveSettings(s);
  return s;
}

function saveSettings(s) {
  try {
    localStorage.setItem(STORE_KEY, JSON.stringify(s));
  } catch {
    /* private mode: settings simply do not persist */
  }
}

export function playerColor(settings, spec) {
  return PAINTS[settings.paints[spec.id] | 0] ?? spec.color;
}

function pluralRu(n, forms) {
  const mod10 = n % 10;
  const mod100 = n % 100;
  if (mod10 === 1 && mod100 !== 11) return forms[0];
  if (mod10 >= 2 && mod10 <= 4 && (mod100 < 10 || mod100 >= 20)) return forms[1];
  return forms[2];
}

function formatCredits(value) {
  return `${Math.max(0, Math.floor(value)).toLocaleString('ru-RU')} CR`;
}

/** Room codes and player names come off the wire; the seat list puts them into innerHTML. */
function escapeHtml(text) {
  return String(text ?? '').replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);
}

function disposeObject(root) {
  disposePreparedDepth(root);
  root.traverse((o) => {
    if (!o.isMesh && !o.isInstancedMesh) return;
    o.geometry?.dispose?.();
    if (o.isInstancedMesh) o.dispose();
    const mats = Array.isArray(o.material) ? o.material : [o.material];
    mats.forEach((m) => {
      if (!m || m.userData?.apexShared) return;
      for (const value of Object.values(m)) {
        if (value?.isTexture && !value.userData?.apexShared) value.dispose();
      }
      m.dispose();
    });
  });
  root.parent?.remove(root);
}

/** A compact studio HDRI: broad softboxes put readable bands into paint and glass. */
function buildStudioEnvironment(renderer) {
  const env = new THREE.Scene();
  env.background = new THREE.Color(0x111a20);
  const room = new THREE.Mesh(
    new THREE.BoxGeometry(80, 36, 80),
    new THREE.MeshBasicMaterial({ color: 0x18232a, side: THREE.BackSide, toneMapped: false })
  );
  env.add(room);
  const panels = [
    { position: [0, 13, 0], size: [18, 7], rotation: [-Math.PI / 2, 0, 0], color: 0xe5f3ff },
    { position: [11, 5, 2], size: [5, 13], rotation: [0, -Math.PI / 2, 0], color: 0xc9e9ff },
    { position: [-11, 4, -1], size: [4, 11], rotation: [0, Math.PI / 2, 0], color: 0xffd9ad },
    { position: [1, 5, -13], size: [12, 8], rotation: [0, 0, 0], color: 0x9dc2d8 },
  ];
  for (const panel of panels) {
    const mesh = new THREE.Mesh(
      new THREE.PlaneGeometry(...panel.size),
      new THREE.MeshBasicMaterial({ color: panel.color, toneMapped: false, side: THREE.DoubleSide })
    );
    mesh.position.set(...panel.position);
    mesh.rotation.set(...panel.rotation);
    env.add(mesh);
  }
  const pmrem = new THREE.PMREMGenerator(renderer);
  const target = pmrem.fromScene(env, 0.035, 0.1, 60);
  pmrem.dispose();
  env.traverse((node) => {
    if (!node.isMesh) return;
    node.geometry.dispose();
    node.material.dispose();
  });
  return target.texture;
}

function showroomFloorTexture() {
  const size = 512;
  const canvas = document.createElement('canvas');
  canvas.width = canvas.height = size;
  const ctx = canvas.getContext('2d');
  const glow = ctx.createRadialGradient(size * 0.5, size * 0.48, 22, size * 0.5, size * 0.5, size * 0.72);
  glow.addColorStop(0, '#cccfc7');
  glow.addColorStop(0.35, '#a6ada7');
  glow.addColorStop(1, '#909c96');
  ctx.fillStyle = glow;
  ctx.fillRect(0, 0, size, size);
  // Fine, deterministic concrete grain prevents the turntable floor from reading as a flat card.
  let seed = 713;
  const random = () => { seed = (seed * 1664525 + 1013904223) >>> 0; return seed / 4294967296; };
  for (let i = 0; i < 12000; i++) {
    const light = random() > 0.5;
    ctx.fillStyle = light ? 'rgba(220,235,238,0.035)' : 'rgba(0,0,0,0.065)';
    ctx.fillRect(random() * size, random() * size, 1 + random() * 2, 1 + random());
  }
  const texture = new THREE.CanvasTexture(canvas);
  texture.colorSpace = THREE.SRGBColorSpace;
  texture.anisotropy = 4;
  return texture;
}

function showroomWallTexture() {
  const canvas = document.createElement('canvas');
  canvas.width = 2048;
  canvas.height = 512;
  const ctx = canvas.getContext('2d');
  const light = ctx.createLinearGradient(0, 0, 0, 512);
  light.addColorStop(0, '#f0f0e9');
  light.addColorStop(.63, '#e4e5df');
  light.addColorStop(1, '#b4bab2');
  ctx.fillStyle = light;
  ctx.fillRect(0, 0, canvas.width, canvas.height);
  // Tall translucent windows and real mullions give the car a quiet scale reference.
  for (let x = 0; x < canvas.width; x += 256) {
    ctx.fillStyle = '#edf1ed';
    ctx.fillRect(x+8, 110, 238, 255);
    ctx.fillStyle = '#dce2dc';
    ctx.fillRect(x+8, 310, 238, 55);
    ctx.fillStyle = '#aeb8b1';
    ctx.fillRect(x+124, 110, 3, 255);
    ctx.fillRect(x+8, 238, 238, 3);
  }
  const texture = new THREE.CanvasTexture(canvas);
  texture.colorSpace = THREE.SRGBColorSpace;
  return texture;
}

function garageContactShadowTexture() {
  const canvas = document.createElement('canvas');
  canvas.width = canvas.height = 128;
  const ctx = canvas.getContext('2d');
  const gradient = ctx.createRadialGradient(64, 64, 5, 64, 64, 62);
  gradient.addColorStop(0, 'rgba(0,0,0,0.52)');
  gradient.addColorStop(0.42, 'rgba(0,0,0,0.28)');
  gradient.addColorStop(1, 'rgba(0,0,0,0)');
  ctx.fillStyle = gradient;
  ctx.fillRect(0, 0, 128, 128);
  const texture = new THREE.CanvasTexture(canvas);
  texture.colorSpace = THREE.SRGBColorSpace;
  return texture;
}

/** Independent WebGL turntable used by the garage screen. */
export class Preview {
  constructor(canvas) {
    this.canvas = canvas;
    this.mobile = isTouchLayout();
    // A car preview can use a lighter cadence than a race, while staying smooth enough to rotate
    // under touch or mouse input.
    this.frameInterval = 1000 / (this.mobile ? 30 : 60);
    this.renderer = new THREE.WebGLRenderer({ canvas, antialias: true, alpha: true });
    this.renderer.setPixelRatio(Math.min(this.mobile ? 1.1 : 1.5, window.devicePixelRatio || 1));
    this.renderer.shadowMap.enabled = !this.mobile;
    this.renderer.shadowMap.type = THREE.PCFSoftShadowMap;
    // AgX keeps high-intensity paint, sky and trackside lights from collapsing into chalky white,
    // while holding saturated team colours together through the display transform.
    this.renderer.toneMapping = THREE.AgXToneMapping;
    this.renderer.toneMappingExposure = 0.98;

    this.scene = new THREE.Scene();
    this.scene.background = new THREE.Color(0xe1e5df);
    this.scene.fog = new THREE.Fog(0xd3d9d1, 24, 52);
    // A dedicated studio reflection gives paint and glass long, readable highlights instead of
    // reflecting the same blue sky as the outdoor race scene.
    this.scene.environment = buildStudioEnvironment(this.renderer);
    this.scene.environmentIntensity = this.mobile ? 0.88 : 1.18;
    this.camera = new THREE.PerspectiveCamera(28, 16 / 10, 0.1, 80);
    this.lookTarget = new THREE.Vector3(0, 0.62, 0);
    this.frameRadius = 2.55;
    this.frameHeight = 1.35;
    this.zoom = 1;
    this.orbit = true;
    this.interior = false;

    const floor = new THREE.Mesh(
      new THREE.CircleGeometry(38, 96),
      new THREE.MeshStandardMaterial({ map: showroomFloorTexture(), color: 0xffffff, roughness: 0.42, metalness: 0.2 })
    );
    floor.rotation.x = -Math.PI / 2;
    floor.position.y = -0.19;
    floor.receiveShadow = !this.mobile;
    this.scene.add(floor);

    const wall = new THREE.Mesh(
      new THREE.CylinderGeometry(12, 12, 8, 96, 1, true),
      new THREE.MeshBasicMaterial({ map: showroomWallTexture(), side: THREE.BackSide, toneMapped: false })
    );
    wall.position.y = 3.7;
    wall.frustumCulled = false;
    this.scene.add(wall);

    const plinthFoot = new THREE.Mesh(
      new THREE.CylinderGeometry(4.06, 4.06, 0.11, 96),
      new THREE.MeshStandardMaterial({ color: 0x656d67, roughness: 0.82, metalness: 0.08 })
    );
    plinthFoot.position.y = -0.15;
    plinthFoot.castShadow = !this.mobile;
    plinthFoot.receiveShadow = !this.mobile;
    this.scene.add(plinthFoot);

    const plinth = new THREE.Mesh(
      new THREE.CylinderGeometry(3.8, 3.96, 0.16, 96),
      new THREE.MeshStandardMaterial({ color: 0xa8aba3, roughness: 0.88, metalness: 0.02 })
    );
    plinth.position.y = -0.1;
    plinth.castShadow = !this.mobile;
    plinth.receiveShadow = !this.mobile;
    this.scene.add(plinth);

    this.contactShadow = new THREE.Mesh(
      new THREE.PlaneGeometry(2.7, 4.8),
      new THREE.MeshBasicMaterial({ map: garageContactShadowTexture(), transparent: true, depthWrite: false, opacity: this.mobile ? 0.7 : 0.46 })
    );
    this.contactShadow.rotation.x = -Math.PI / 2;
    this.contactShadow.position.y = -0.012;
    this.contactShadow.renderOrder = 1;
    this.contactShadow.visible = true;
    this.scene.add(this.contactShadow);

    this.scene.add(new THREE.HemisphereLight(0xa8c6e4, 0x1a1d22, 0.90));
    const key = new THREE.DirectionalLight(0xffffff, 2.8);
    key.position.set(4.2, 7, 4.4);
    key.castShadow = !this.mobile;
    key.shadow.mapSize.set(this.mobile ? 512 : 1024, this.mobile ? 512 : 1024);
    Object.assign(key.shadow.camera, { left: -5, right: 5, top: 5, bottom: -5, near: 0.5, far: 22 });
    key.shadow.bias = -0.0009;
    this.scene.add(key, key.target);
    const rim = new THREE.DirectionalLight(0xfff6e0, 1.4);
    rim.position.set(-5.5, 3.2, -4);
    this.scene.add(rim);
    const fill = new THREE.DirectionalLight(0xffd8a6, 0.75);
    fill.position.set(-1.5, 1.4, 6);
    this.scene.add(fill);

    this.yaw = 0.75;
    this.tilt = 0.15;
    this.group = null;
    this.running = false;
    this.dragging = false;
    this.dirty = true;
    this.lastTouch = 0;
    this.time = 0;

    this.applyCamera();
    this.bindDrag();

    this.onResize = () => this.queueResize();
    // The preview moves between views whose dimensions can change without resizing the window.
    if (typeof ResizeObserver === 'function') {
      this.resizeObserver = new ResizeObserver(this.onResize);
      this.resizeObserver.observe(this.canvas);
    } else {
      window.addEventListener('resize', this.onResize);
    }

    this.tick = (now) => {
      if (!this.running) return;
      if (document.hidden) {
        this.last = now;
        this.frameRequest = requestAnimationFrame(this.tick);
        return;
      }
      if (this.last && now - this.last < this.frameInterval) {
        this.frameRequest = requestAnimationFrame(this.tick);
        return;
      }
      const dt = Math.min(0.05, Math.max(0.001, (now - (this.last || now)) / 1000));
      this.last = now;
      this.time += dt;
      if (this.orbit && !matchMedia('(prefers-reduced-motion: reduce)').matches && !this.dragging && now - this.lastTouch > 2600) this.yaw += dt * 0.42;
      if (this.group) {
        this.group.rotation.y = this.yaw;
        this.contactShadow.rotation.y = this.group.rotation.y;
      }
      if (this.dirty || this.renderedYaw !== this.yaw) {
        this.renderer.render(this.scene, this.camera);
        this.renderedYaw = this.yaw;
        this.dirty = false;
      }
      this.frameRequest = requestAnimationFrame(this.tick);
    };
  }

  bindDrag() {
    let px = 0;
    let py = 0;
    const move = (e) => {
      if (!this.dragging) return;
      this.yaw += (e.clientX - px) * 0.008;
      this.tilt = clamp(this.tilt + (e.clientY - py) * 0.0022, 0.02, 0.52);
      px = e.clientX;
      py = e.clientY;
      this.lastTouch = performance.now();
      this.applyCamera();
    };
    this.canvas.addEventListener('pointerdown', (e) => {
      if (this.interior) this.setView('reset');
      setSelection(document.querySelector('.apex-viewbar'), 'view', null);
      this.dragging = true;
      px = e.clientX;
      py = e.clientY;
      this.lastTouch = performance.now();
      this.canvas.setPointerCapture?.(e.pointerId);
    });
    this.canvas.addEventListener('pointermove', move);
    this.canvas.addEventListener('wheel', e => {
      if (this.canvas.parentElement?.id !== 'garage-preview-stage') return;
      e.preventDefault();
      this.setView(e.deltaY < 0 ? 'in' : 'out');
    }, { passive: false });
    this.canvas.addEventListener('pointerup', () => {
      this.dragging = false;
      this.lastTouch = performance.now();
    });
    this.canvas.addEventListener('pointercancel', () => {
      this.dragging = false;
    });
  }

  setView(view) {
    if (view === 'in' || view === 'out') {
      this.zoom = clamp(this.zoom * (view === 'in' ? .88 : 1.14), .7, 1.55);
    } else {
      this.interior = view === 'cockpit';
      setSelection(document.querySelector('.apex-viewbar'), 'view', view === 'reset' ? null : view);
      const angles = { front: [0,.12], rear: [Math.PI,.12], side: [Math.PI/2,.09], top: [0,1.54] };
      const [yaw, tilt] = angles[view] || [.78,.18];
      this.yaw = yaw;
      this.tilt = tilt;
      if (view === 'reset' || this.interior) this.zoom = 1;
    }
    this.lastTouch = performance.now();
    this.applyCamera();
  }

  applyCamera() {
    this.dirty = true;
    const data = this.group?.userData;
    const layout = data?.cockpitLayout;
    const eye = layout?.eye || data?.eye;
    const cabinView = this.interior && eye;
    if (data?.driverBody) data.driverBody.visible = !cabinView;
    if (data?.greenhouse?.userData.exteriorCanopy) data.greenhouse.userData.exteriorCanopy.visible = !cabinView;
    this.camera.fov = cabinView ? 57*this.zoom : 28;
    this.camera.near = cabinView ? .04 : .1;
    this.camera.updateProjectionMatrix();
    if (cabinView) {
      this.yaw = 0;
      this.group.rotation.y = 0;
      this.camera.position.set(eye.x,eye.y+this.group.position.y,eye.z-(layout?.eyeRelief ?? .1));
      this.camera.lookAt(eye.x,eye.y+this.group.position.y-.12,3);
      return;
    }
    const verticalHalf = THREE.MathUtils.degToRad(this.camera.fov) / 2;
    const horizontalHalf = Math.atan(Math.tan(verticalHalf) * this.camera.aspect);
    const fit = Math.max(
      this.frameHeight * 0.5 / Math.tan(verticalHalf),
      this.frameRadius / Math.tan(horizontalHalf)
    ) * 0.99;
    const showroom = this.canvas.parentElement?.id === 'garage-preview-stage';
    const d = Math.max(showroom ? 6.9 : 6.8, fit * (showroom ? .95 : this.canvas.clientWidth <= 810 ? 1.08 : 1.16)) * this.zoom;
    this.camera.position.set(
      this.lookTarget.x,
      this.lookTarget.y + Math.sin(this.tilt) * d,
      this.lookTarget.z + Math.cos(this.tilt) * d
    );
    this.camera.lookAt(this.lookTarget);
    if(this.canvas.parentElement?.id==='home-preview-stage' && this.canvas.clientWidth > 810){
      this.camera.setViewOffset(this.canvas.clientWidth||1440,this.canvas.clientHeight||900,-(this.canvas.clientWidth||1440)*.12,(this.canvas.clientHeight||900)*.06,this.canvas.clientWidth||1440,this.canvas.clientHeight||900);
    }else this.camera.clearViewOffset();
  }

  queueResize() {
    if (!this.running || this.resizeFrame != null) return;
    // An observed canvas must not mutate its backing dimensions inside observer delivery.
    this.resizeFrame = requestAnimationFrame(() => {
      this.resizeFrame = null;
      if (this.running) this.resize();
    });
  }

  cancelResize() {
    if (this.resizeFrame != null) cancelAnimationFrame(this.resizeFrame);
    this.resizeFrame = null;
  }

  resize() {
    const w = this.canvas.clientWidth;
    const h = this.canvas.clientHeight;
    if (w <= 0 || h <= 0) return;
    const moved = this.resizeParent !== this.canvas.parentElement;
    this.resizeParent = this.canvas.parentElement;
    if (w === this.resizeWidth && h === this.resizeHeight) {
      if (moved) this.applyCamera();
      return;
    }
    this.resizeWidth = w;
    this.resizeHeight = h;
    this.renderer.setSize(w, h, false);
    this.camera.aspect = w / h;
    this.camera.updateProjectionMatrix();
    this.applyCamera();
  }

  setSpec(spec, color) {
    if (this.group) disposeObject(this.group);
    const raceQuality = getArtQuality();
    const raceDetailBoost = getArtDetailBoost();
    const raceMobile = getArtMobile();
    // The garage shows one car at close range, so desktop can afford the cinematic body loft,
    // wheel and cockpit detail without adding that geometry to the live race field. Touch devices
    // keep the medium showroom mesh and its smaller paint maps to protect battery and memory.
    setArtQuality(this.mobile ? 'medium' : 'high', !this.mobile, this.mobile);
    try {
      this.group = buildCarModel({ ...spec, color }, 1, { showroom: true });
    } finally {
      setArtQuality(raceQuality, raceDetailBoost, raceMobile);
    }
    const bounds = new THREE.Box3().setFromObject(this.group);
    const size = bounds.getSize(new THREE.Vector3());
    const center = bounds.getCenter(this.lookTarget);
    // Framing around a bounding radius keeps long GTs and short hatchbacks fully visible while
    // the turntable rotates. The horizontal FOV is checked again on every canvas resize below.
    this.frameRadius = Math.hypot(size.x, size.z) * 0.5;
    this.frameHeight = size.y;
    this.lookTarget.copy(center);
    this.lookTarget.y = Math.max(0.48, center.y * 0.92);
    this.group.position.y = 0.02;
    this.contactShadow.position.set(this.group.position.x, -0.012, this.group.position.z);
    this.group.rotation.y = this.yaw;
    this.scene.add(this.group);
    this.applyCamera();
  }

  start() {
    this.resize();
    if (this.running) return;
    this.running = true;
    this.last = performance.now();
    this.frameRequest = requestAnimationFrame(this.tick);
  }

  stop() {
    this.running = false;
    cancelAnimationFrame(this.frameRequest);
    this.frameRequest = null;
    this.cancelResize();
  }
}

export class Menu {
  constructor(settings) {
    this.s = settings;
    this.career = loadCareer();
    if (!this.career.ownedCars.includes(settings.car)) this.s.car = 'aurora';
    ensureDailyContracts(this.career);
    saveCareer(this.career);
    this.race = null;
    this.preview = null;
    this.current = 'boot';
    this.settingsBack = 'menu';
    this.viewed = specById(settings.car);
    this.garageView = 'showroom';
    this.careerView = 'leagues';
    this.selectedLeagueId = this.career.leagueProgress?.unlockedLeague || 'rookie';
    this.settingGroup = 'graphics';
    this.activeCareerEventId = '';
    this.pendingLeagueEntryEventId = '';
    this.rewardedCareerSessionId = -1;
    this.lastCareerReward = null;
    this.motion = new MenuMotion();
    this.recapAnimatedSessionId = -1;
    this.pendingRecap = null;
    this.rows = {};
    this.netLink = null;
    this.netRace = null;
    this.browseLink = null;
    this.onlineTimer = 0;
    this.publicOrigin = '';
    this.tunnelState = 'idle';
    this.tunnelMessage = '';
    this.tunnelNotice = '';
    this.hostPending = false;
    this.hostToken = 0;
    this.hostSearchStartedAt = 0;
    this.controlOrigin = '';
    this.tunnelStopPromise = null;
    this.lanOrigin = location.origin;
    this.screens = {
      menu: $('screen-menu'),
      tracks: $('screen-tracks'),
      career: $('screen-career'),
      garage: $('screen-garage'),
      settings: $('screen-settings'),
      controls: $('screen-controls'),
      loading: $('screen-loading'),
      pause: $('screen-pause'),
      results: $('screen-results'),
      error: $('screen-error'),
    };
    this.workshop=new Workshop(this);
    this.sessionKind='';
  }

  openTracks(launch = false, host = false, eventId = '', trackId = '') {
    this.trackPickerLaunch = launch;
    this.trackPickerHost = host || (!launch && this.netRace?.role === 'host');
    this.prepEvent = CAREER_EVENTS.find((event) => event.id === eventId) || null;
    this.prepSettings = { ...this.s };
    if (this.prepEvent) Object.assign(this.prepSettings, { laps: this.prepEvent.laps, opponents: this.prepEvent.opponents, difficulty: this.prepEvent.difficulty });
    this.pendingTrack = this.prepEvent?.trackId || trackId || (this.s.mode === 'drag' ? 'drag-strip' : this.s.trackId);
    this.prepStage = this.prepEvent ? 'setup' : 'track';
    this.renderTracks();
    this.show('tracks');
  }

  renderTracks() {
    const picker = $('track-picker');
    if (!picker) return;
    picker.innerHTML = TRACKS.map((config, index) => {
      const track = venueData(config.id);
      const [category, skill, description, accent] = VENUE_COPY[config.id];
      const drag = config.mode === 'drag';
      const selected = config.id === this.pendingTrack;
      const unavailable = drag && this.trackPickerHost && this.netRace?.seats.size > 1;
      const b = track.bounds;
      const k = Math.min(360 / (b.maxX - b.minX), 160 / (b.maxZ - b.minZ));
      const points = [];
      if (drag) points.push('45,115', '395,115');
      else for (let i = 0; i < track.n; i += 6) points.push(`${(220 + (track.px[i] - b.cx) * k).toFixed(1)},${(115 + (track.pz[i] - b.cz) * k).toFixed(1)}`);
      const d = `M${points.join(' L')}${drag ? '' : ' Z'}`;
      let minY = Infinity, maxY = -Infinity;
      for (const height of track.py) { minY = Math.min(minY, height); maxY = Math.max(maxY, height); }
      const metrics = drag ? '402,336 м · 2 пилота · механика' : `${(track.length / 1000).toFixed(2).replace('.', ',')} км · ${Math.round(maxY - minY)} м перепад · ${Math.round(track.halfWidth * 2)} м ширина`;
      return `<button type="button" class="track-card ${selected ? 'selected' : ''} venue-${config.theme}" style="--venue-accent:${accent};--course-photo:url(assets/venues/${config.id}.webp)" data-action="track-pick" data-track="${config.id}" aria-pressed="${selected}" ${unavailable ? 'disabled' : ''}>
        <div class="track-card-preview"><span>${category}</span><b class="venue-number" aria-hidden="true">${String(index + 1).padStart(2, '0')}</b><svg viewBox="0 0 440 230" aria-hidden="true"><path class="track-preview-shadow" d="${d}"/><path class="track-preview-line" d="${d}"/>${!drag ? `<circle cx="${points[0].split(',')[0]}" cy="${points[0].split(',')[1]}" r="5" fill="white"/>` : ''}</svg><i>${selected ? '✓ ВЫБРАНА' : 'ВЫБРАТЬ'}</i></div>
        <div class="track-card-copy"><b>${config.name}</b><strong>${skill}</strong><p>${description}</p><small>${unavailable ? 'Для дуэли в комнате нужен максимум один гость' : metrics}</small></div></button>`;
    }).join('');
    const config = trackById(this.pendingTrack);
    $('track-picker-name').textContent = config.name;
    $('track-picker-summary').textContent = this.trackPickerHost ? 'Условия заезда будут переданы гостям комнаты.' : `${specById(this.s.car).name} · ${config.mode === 'drag' ? 'дуэль на механике' : `${this.prepSettings.laps} ${pluralRu(this.prepSettings.laps, ['круг', 'круга', 'кругов'])} · ${DIFF_LABELS[this.prepSettings.difficulty]}`}`;
    $('track-picker-confirm').textContent = this.prepStage === 'track' ? 'Далее: условия →' : this.trackPickerLaunch ? 'На старт →' : 'Сохранить заезд';
    const unavailableDrag = config.mode === 'drag' && this.trackPickerHost && ((this.netRace?.seats.size || 0) > 1 || (this.trackPickerLaunch && !this.prepSettings.hostPlays && !this.netRace?.seats.size));
    $('track-picker-confirm').disabled = unavailableDrag;
    if (unavailableDrag) $('track-picker-confirm').textContent = (this.netRace?.seats.size || 0) > 1 ? 'В дуэли максимум один гость' : 'Нужен пилот в комнате';
    picker.classList.toggle('hidden', this.prepStage !== 'track');
    $('race-preparation').classList.toggle('hidden', this.prepStage !== 'setup');
    this.screens.tracks.classList.toggle('prep-setup-active', this.prepStage === 'setup');
    document.querySelectorAll('.prep-steps button').forEach((button) => {
      button.classList.toggle('on', button.dataset.stage === this.prepStage);
      button.setAttribute('aria-current', button.dataset.stage === this.prepStage ? 'step' : 'false');
      button.disabled = !!this.prepEvent && button.dataset.stage === 'track';
    });
    this.screens.tracks.querySelector('.screen-head h2').textContent=this.prepStage==='track'?'Выберите трассу':'Настройте заезд';
    $('prep-description').textContent=this.prepStage==='track'?'Четыре маршрута. Разный характер гонки.':this.prepEvent?'Условия этапа закреплены регламентом.':'Дистанция, соперники и управление.';
    this.renderPreparation();
  }

  renderPreparation() {
    const config = trackById(this.pendingTrack);
    const drag = config.mode === 'drag';
    const s = this.prepSettings;
    const electric = !!specById(s.car).batteryKwh;
    const event = this.prepEvent;
    const opponents = drag ? 1 : Number(s.opponents);
    const guests = this.trackPickerHost ? (this.netRace?.seats.size || 0) : 0;
    const fieldSize = drag ? 2 : Math.max(1, opponents + guests + (this.trackPickerHost && !s.hostPlays ? 0 : 1));
    const laps = drag ? 1 : Number(s.laps);
    const mode = drag ? 'drag' : 'circuit';
    const quoteOptions = { mode, trackId: config.id, laps, participants: fieldSize, opponents: fieldSize - 1, difficulty: s.difficulty, rewardScale: event?.rewardScale || 1 };
    const quote = calculateRaceReward({ ...quoteOptions, position: 1 });
    const summary=$('prep-venue');
    summary.style.setProperty('--venue-photo','url("assets/venues/'+config.id+'.webp")');
    summary.innerHTML = `<span>${event ? escapeHtml(event.title) : 'ТВОЙ ЗАЕЗД'}</span><h3>${config.name}</h3><p>${drag ? (electric ? '402,336 м · дуэль · электропривод' : '402,336 м · дуэль · ручная коробка') : `${laps} ${pluralRu(laps, ['круг', 'круга', 'кругов'])} · ${quote.distanceKm.toFixed(2).replace('.', ',')} км · ${fieldSize} ${pluralRu(fieldSize, ['пилот', 'пилота', 'пилотов'])}`}</p>${event ? '<small>Условия карьерного этапа закреплены. Призовой множитель включён в расчёт.</small>' : ''}`;
    const keys = ['laps', 'difficulty', 'opponents', 'transmission', 'playerLast'];
    const qualifyingPosition = !!event && event.mode !== 'drag' && !event.driftTargetSeconds
      && (eventRegulation(event).parc || this.workshop?.grid?.eventId === event.id);
    const advancedOpen = $('prep-controls').querySelector('details')?.open;
    const controls = keys.map((key) => {
      const row = SETTING_ROWS.find((item) => item.key === key);
      const fromQualifying = key === 'playerLast' && qualifyingPosition;
      const fixedReducer = electric && key === 'transmission';
      const value = fixedReducer ? 'reducer' : fromQualifying ? 'qualifying' : drag && key === 'laps' ? 1 : drag && key === 'opponents' ? 1 : drag && key === 'transmission' ? 'manual' : s[key];
      const options = fixedReducer ? [{ v:'reducer',label:'1 редуктор' }] : fromQualifying ? [{ v: 'qualifying', label: 'По квалификации' }] : drag && key === 'laps' ? [{ v: 1, label: '402,336 м' }] : row.options;
      const locked = fixedReducer || fromQualifying || (!!event && ['laps', 'opponents', 'difficulty'].includes(key)) || (drag && ['laps', 'opponents', 'transmission', 'playerLast'].includes(key));
      const hint = fixedReducer ? 'Электропривод с одной ступенью. Переключение не требуется.' : fromQualifying ? 'Место на решётке определяет действительный результат квалификации.' : key === 'laps' ? 'Длиннее дистанция — больше кредитов и опыта.' : key === 'difficulty' ? 'Множитель действует и на кредиты, и на опыт за любое место.' : key === 'opponents' ? 'Больше соперников — выше призовой фонд.' : row.hint;
      return `<div class="prep-control" data-setting="${key}"><b>${row.label}</b><div class="seg" role="group" aria-label="${row.label}">${options.map((option) => `<button type="button" data-action="prep-change" data-key="${key}" data-value="${option.v}" class="${String(option.v) === String(value) ? 'on' : ''}" aria-pressed="${String(option.v) === String(value)}" ${locked ? 'disabled' : ''}>${option.label}</button>`).join('')}</div><small>${hint}</small></div>`;
    });
    $('prep-controls').innerHTML = controls.slice(0, 3).join('') + `<details class="prep-advanced" ${advancedOpen ? 'open' : ''}><summary>Коробка и стартовая позиция</summary>${controls.slice(3).join('')}</details>`;
    $('prep-reward-title').textContent = fieldSize === 1 ? 'За финиш' : 'За победу';
    if (this.prepStage === 'setup') $('track-picker-summary').textContent = `${fieldSize === 1 ? 'Финиш' : 'Победа'}: ${formatCredits(quote.credits)} · ${quote.xp} XP`;
    $('prep-prize').innerHTML='<strong>'+formatCredits(quote.credits)+'</strong><span>+'+quote.xp+' XP</span>';
    $('prep-reward-factors').textContent = `${quote.distanceKm.toFixed(2).replace('.', ',')} км · сложность ×${quote.difficultyMultiplier.toFixed(2).replace('.', ',')}${quote.eventMultiplier !== 1 ? ` · серия ×${quote.eventMultiplier.toFixed(2).replace('.', ',')}` : ''}`;
    $('prep-reward-rows').innerHTML = Array.from({ length: fieldSize }, (_, i) => {
      const payout = calculateRaceReward({ ...quoteOptions, position: i + 1 });
      return `<tr><td><b>${i + 1}</b>${i === 0 ? ' Победа' : ''}</td><td>${formatCredits(payout.credits)}</td><td>+${payout.xp} XP</td></tr>`;
    }).join('');
    const leagueAwards = $('prep-league-awards');
    if (event?.leagueId && leagueAwards) {
      const leagueState = leaguePromotionProgress(this.career, event.leagueId);
      const league = leagueState.league;
      const trial = CAREER_EVENTS.find((item) => item.id === league.promotionEvent);
      const oldBestRating = Math.max(0, Number(this.career.leagueProgress?.bestEventRatingPoints?.[event.id]) || 0);
      const oldBestPosition = Math.max(0, Number(this.career.leagueProgress?.bestPositionByEvent?.[event.id]) || 0);
      const currentLeagueId = this.career.leagueProgress?.unlockedLeague || 'rookie';
      const isCurrentLeague = currentLeagueId === league.id;
      const requirement = league.id === 'apex-elite'
        ? 'Финальная лига: рейтинг продолжает накапливаться.'
        : `До ${LEAGUES[LEAGUES.findIndex((item) => item.id === league.id) + 1]?.name || 'следующей лиги'}: ${leagueState.points}/${league.promotionPoints} рейтинга, ${leagueState.podiums}/${league.promotionPodiums} подиума и победа в контрольном этапе${trial ? ` «${escapeHtml(trial.title)}»` : ''}.`;
      const leagueScope = isCurrentLeague
        ? 'Результат пойдёт в рейтинг текущей лиги.'
        : `Это этап лиги ${escapeHtml(league.name)}. Текущий рейтинг начисляется только за этапы лиги ${escapeHtml(LEAGUES.find((item) => item.id === currentLeagueId)?.name || currentLeagueId)}.`;
      $('prep-league-summary').innerHTML = `<b>${escapeHtml(league.name)} · ${league.title}</b><span>Сейчас: ${leagueState.points}${league.id === 'apex-elite' ? '' : ` / ${league.promotionPoints} рейтинга`} · ${leagueState.podiums}${league.id === 'apex-elite' ? '' : ` / ${league.promotionPodiums} подиума`}</span><p>${requirement} ${leagueScope}</p>`;
      $('prep-league-reward-rows').innerHTML = Array.from({ length: fieldSize }, (_, i) => {
        const standard = leaguePointsForPosition(event, i + 1, fieldSize, false);
        const cleanAward = leaguePointsForPosition(event, i + 1, fieldSize, true);
        const standardAdded = Math.max(0, standard.ratingPoints - oldBestRating);
        const cleanAdded = Math.max(0, cleanAward.ratingPoints - oldBestRating);
        return `<tr><td><b>${i + 1}</b>${i === 0 ? ' Победа' : ''}</td><td>${standard.points}</td><td>+${standardAdded}</td><td>+${cleanAdded}</td></tr>`;
      }).join('');
      const bestText = oldBestPosition
        ? `Уже зачтено за этап: P${oldBestPosition} и ${oldBestRating} рейтинга. В таблице показано только возможное добавление поверх этого результата.`
        : 'Первый результат этапа даст рейтинг из таблицы. Повторный заезд добавляет только разницу, если результат улучшен.';
      const goalText = event.driftTargetSeconds
        ? `Для начисления рейтинга нужно набрать не менее ${event.driftTargetSeconds} секунд контролируемого заноса.`
        : 'Рейтинг начисляется только за этот официальный этап, не за свободную гонку по той же трассе.';
      $('prep-league-note').textContent = `${bestText} Чистый финиш добавляет +1 рейтинг к очкам места. ${goalText}`;
      leagueAwards.hidden = false;
    } else if (leagueAwards) {
      leagueAwards.hidden = true;
    }
    const freeLeagueNote = $('prep-league-free-note');
    if (freeLeagueNote) {
      freeLeagueNote.hidden = !!event?.leagueId;
      freeLeagueNote.innerHTML = event?.leagueId ? '' : '<b>Свободный заезд · 0 рейтинга лиги</b><span>Он принесёт кредиты и опыт. Для перехода между лигами выбери официальный этап во вкладке «Карьера → Лиги».</span>';
    }
    const firstClear = event?.firstWinBonus && !(this.career.eventStats[event.id]?.wins > 0);
    $('prep-reward-bonuses').innerHTML = `<b>Дополнительно к таблице</b><p>Чистый заезд: +${formatCredits(quote.cleanCredits)} и +${quote.cleanXp} XP. Без столкновений, сбросов и фальстарта; вне трассы — не более 12 секунд.</p>${firstClear ? `<p>Первая победа в этапе: +${formatCredits(event.firstWinBonus.credits)} и +${event.firstWinBonus.xp} XP.</p>` : ''}<p>Первый рекорд или улучшение последнего оплаченного времени не менее чем на 0,5% (минимум 0,05 с): +100 CR и +35 XP. Спонсор, мастерство трассы и вехи карьеры дают отдельные бонусы по своим условиям; для них нужны соперники.</p><small>В таблице — точная основная награда за финиш на указанном месте. Дополнительные бонусы зависят от результата. Выйти до финиша — без награды.</small>`;
  }

  confirmTrack() {
    if (this.prepStage === 'track') {
      this.prepStage = 'setup';
      this.renderTracks();
      this.screens.tracks.scrollTop = 0;
      return;
    }
    const config = trackById(this.pendingTrack);
    if (this.trackPickerHost && config.mode === 'drag' && this.netRace?.seats.size > 1) {
      this.renderTracks();
      return;
    }
    if (this.prepEvent) {
      for (const key of ['transmission', 'playerLast']) this.s[key] = this.prepSettings[key];
      saveSettings(this.s);
      this.startRace({ solo: true, eventId: this.prepEvent.id });
      return;
    }
    if (this.trackPickerLaunch && this.trackPickerHost && config.mode === 'drag' && !this.prepSettings.hostPlays && !this.netRace?.seats.size) return;
    this.activeCareerEventId = '';
    Object.assign(this.s, this.prepSettings);
    this.s.mode = config.mode === 'drag' ? 'drag' : 'circuit';
    if (config.mode !== 'drag') this.s.trackId = config.id;
    saveSettings(this.s);
    this.syncSettings();
    this.syncSummaries();
    if (this.trackPickerLaunch) this.startRace(this.trackPickerHost ? {} : { solo: true });
    else {
      this.race?.applySettings(this.raceSettings());
      this.syncSettings();
      this.syncSummaries();
      this.show(this.trackPickerHost ? 'online' : 'menu');
    }
  }

  raceSettings() {
    const car = specById(this.s.car);
    const event = this.netRace ? null : CAREER_EVENTS.find((item) => item.id === this.activeCareerEventId);
    const vehicleSetup=activeSetup(this.career,car);
    const tune={...vehicleSetup.installed};
    const mode = event?.mode || this.s.mode || 'circuit';
    return {
      car: car.id,
      mode,
      trackId: event?.trackId || (mode === 'drag' ? 'drag-strip' : this.s.trackId),
      dragDistanceM: event?.distanceM || (mode === 'drag' ? 402.336 : 0),
      dragRivalCar: event?.rivalCar || '',
      carColor: playerColor(this.s, car),
      paintIndex: this.s.paints[car.id] | 0,
      laps: mode === 'drag' ? 1 : event?.laps ?? this.s.laps,
      opponents: mode === 'drag' ? 1 : event?.opponents ?? this.s.opponents,
      difficulty: event?.difficulty ?? this.s.difficulty,
      careerTune: tune,
      vehicleSetup,
      careerEventId: event?.id || '',
      careerRewardScale: event?.rewardScale || 1,
      camera: this.s.camera,
      transmission: car.batteryKwh ? 'auto' : mode === 'drag' ? 'manual' : this.s.transmission,
      quality: this.s.quality,
      frameRate: this.s.frameRate,
      adaptiveQuality: this.s.adaptiveQuality,
      playerLast: this.s.playerLast,
      touchStyle: this.s.touchStyle,
      nick: this.s.nick || 'Вы',
    };
  }

  async boot() {
    this.buildSettings();
    this.bindUi();
    this.race = new Race($('scene'), this.raceSettings(), {
      onState: (st) => this.onRaceState(st),
      onFinish: () => { if(!this.workshop.completeSession()){this.fillResults(); this.show('results');} },
      onCamera: (id) => this.onCameraCycle(id),
      onError: (err) => this.showError(err),
      onLocalMenu: () => this.show('menu'),
    });
    this.buildCarList();
    this.show('menu');
  }

  async ensureRaceWorld() {
    if (this.race.ready) return;
    this.show('loading');
    this.progress('Подготовка трассы…',0);
    this.worldBuild ??= this.race.build((label,pct)=>this.progress(label,pct));
    await this.worldBuild;
  }

  // ---------------------------------------------------------------- screens
  show(name) {
    if (name === 'online') name = 'menu';
    if (name === 'loading') {
      const id=this.race?.track?.id || (this.s.mode==='drag'?'drag-strip':this.s.trackId);
      const track=trackById(id);
      const loading=this.screens.loading;
      loading.style.setProperty('--course-photo', 'url("assets/venues/'+track.id+'.webp")');
      document.getElementById('loading-venue').textContent=track.name;
    }
    const previous = this.current;
    if (previous === 'workshop' && name !== 'workshop') this.workshop?.suspendLab();
    if (previous === 'garage' && name !== 'garage' && this.pendingLeagueEntryEventId) {
      this.pendingLeagueEntryEventId = '';
    }
    this.current = name;
    document.body.dataset.screen = name;
    const nav = $('apex-chrome');
    if (nav) {
      nav.hidden = !['menu','tracks','garage','career','competition','workshop','settings','controls'].includes(name) ||
        (this.race?.state === 'paused' && ['settings','controls'].includes(name));
      const route = {workshop:'garage',competition:'career',controls:'settings'}[name] || name;
      for (const button of $('apex-nav').querySelectorAll('[data-route]')) {
        if (button.dataset.route === route) button.setAttribute('aria-current', 'page');
        else button.removeAttribute('aria-current');
      }
    }
    this.race?.audio?.setRaceActive(name === 'race');
    if (name !== 'race') this.race?.rig?.resetLook();
    // The paddock has an opaque studio background. Only its showroom needs to render there.
    this.race?.setBackgroundActive?.(false);
    if (name !== 'garage') this.cancelEnginePreview();
    for (const [key, el] of Object.entries(this.screens)) {
      el?.classList.toggle('hidden', key !== name);
    }
    if(name==='pause'){
      const session=!!this.sessionKind;
      const end=this.screens.pause.querySelector('[data-action="finish-session"]');
      end.hidden=!session;
      end.textContent=this.sessionKind==='qualifying'?'Завершить квалификацию':'Завершить практику';
      this.screens.pause.querySelector('[data-action="restart"]').hidden=session;
      $('pause-context').textContent=[this.race?.track?.name,this.race?.player?.spec.name].filter(Boolean).join(' · ');
    }
    if(name!=='race')this.workshop.sessionBanner.hidden=true;
    const hudOn = name === 'race';
    this.race?.hud?.show(hudOn);
    this.race?.input.setKeyboardContext(hudOn);
    this.syncHudPreferences();
    const previewCanvas = $('preview');
    const previewStage = name === 'garage' ? $('garage-preview-stage')
      : name === 'menu' ? $('home-preview-stage') : null;
    if (previewStage && previewCanvas && previewCanvas.parentElement !== previewStage) {
      previewStage.prepend(previewCanvas);
    }
    // The home card uses the exact same car and studio renderer as the garage. Reparenting one
    // canvas avoids a second WebGL context and keeps the selected model, paint and camera coherent.
    // On phones the home car uses the same studio in a fixed pose, drawn only on changes.
    const needsPreview = name === 'garage' || name === 'menu';
    if (needsPreview) {
      try {
        if (!this.preview) this.preview = new Preview(previewCanvas);
        this.preview.orbit = false;
        if (previous !== name && (previous === 'menu' || name === 'menu')) this.preview.setView('reset');
        this.syncPreviewCar();
        this.preview.start();
      } catch (error) {
        this.preview?.stop();
        this.preview = null;
        this.previewSpecKey = '';
        this.syncPreviewCar();
        console.info('APEX: 3D car preview unavailable; using the static fallback.', error);
      }
    } else {
      this.preview?.stop();
    }
    $('home-preview-stage')?.classList.toggle('has-live-car', name === 'menu' && !!this.preview);
    const viewControls = document.querySelector('#screen-garage .apex-viewbar');
    if (name === 'garage' && viewControls) {
      viewControls.hidden = !this.preview;
      const hint = $('garage-preview-stage')?.querySelector('.stage-hint');
      if (hint) hint.textContent = this.preview ? 'Перетащите для поворота' : '3D-просмотр недоступен. Характеристики доступны в паспорте.';
    }
    if (name === 'career') this.renderCareer();
    this.closeBrowse();
    if (name !== 'race') this.race?.input.clearActions();
    if (previous && previous !== name && !['race','loading'].includes(name)) {
      const heading = this.screens[name]?.querySelector('h1,h2');
      if(name==='results'){
        this.screens.results.scrollTop=0;
        this.screens.results.querySelector('.modal-box').scrollTop=0;
      }
      if (heading) {
        heading.tabIndex = -1;
        heading.focus({ preventScroll: true });
      }
    }
    if (previous !== name) this.motion.enter(this.screens[name], name);
    if (name === 'results') this.playResultProgress();
  }

  playResultProgress() {
    if (!this.pendingRecap) return;
    const { model, sessionId } = this.pendingRecap;
    const animate = this.recapAnimatedSessionId !== sessionId;
    if (!animate && this.motion.tween.running) return;
    this.recapAnimatedSessionId = sessionId;
    presentRaceRecap($('results-career'), model, this.motion, animate);
  }

  progress(label, pct) {
    const l = $('loading-label');
    const bar = $('progress-bar');
    if (l) l.textContent = label;
    $('loading-progress')?.setAttribute('aria-valuenow', String(Math.round(clamp(pct,0,1)*100)));
    if (bar) bar.style.width = `${Math.round(clamp(pct, 0, 1) * 100)}%`;
  }

  showError(err) {
    console.error(err);
    const t = $('error-text');
    const message = err?.message || String(err);
    const webglFailure = /webgl|shader|context lost|renderer/i.test(message);
    if (t) {
      t.textContent = webglFailure
        ? 'Графический движок не смог открыть 3D-сцену.'
        : message;
    }
    this.show('error');
  }

  onRaceState(state) {
    if(state==='finished' && this.workshop.completeSession())return;
    if (this.race?.localResultsShown && this.race.player?.local && this.race.player.finished) {
      if (state === 'racing' || state === 'countdown' || state === 'paused') return;
      if (state === 'finished' && this.rewardedCareerSessionId === this.race.raceSessionId && this.current !== 'results') return;
    }
    if (state === 'idle') this.show('menu');
    else if (state === 'paused') this.show('pause');
    else if (state === 'countdown' || state === 'racing') this.show('race');
    else if (state === 'finished') {
      this.fillResults();
      this.show('results');
    }
  }

  onCameraCycle(id) {
    this.s.camera = id;
    saveSettings(this.s);
    this.syncSettings();
  }

  // ---------------------------------------------------------------- wiring
  bindUi() {
    document.addEventListener('click', (e) => {
      const btn = e.target.closest('[data-action]');
      if (!btn || btn.disabled) return;
      this.unlockAudio();
      this.act(btn.dataset.action, btn);
    });

    window.addEventListener('pointerdown', () => this.unlockAudio());
    for (const id of ['garage-class-filter','garage-sort','garage-eligible']) {
      $(id)?.addEventListener('change', () => this.filterGarage(true));
    }

    document.querySelectorAll('#steer-style button').forEach((b) =>
      b.addEventListener('click', () => this.set('touchStyle', b.dataset.steer))
    );
    document.querySelectorAll('#host-role button').forEach((b) =>
      b.addEventListener('click', () => this.set('hostPlays', b.dataset.role === 'play'))
    );
    document.querySelectorAll('#phone-quality button').forEach((b) =>
      b.addEventListener('click', () => this.set('quality', b.dataset.q))
    );
    document.querySelectorAll('#net-buffer button').forEach((b) =>
      b.addEventListener('click', () => this.set('netLag', b.dataset.lag))
    );
    $('join-code')?.addEventListener('keydown', (e) => {
      if (e.key === 'Enter') this.joinRoom(e.target.value);
    });

    window.addEventListener('keydown', (e) => {
      this.unlockAudio();
      if (e.repeat || e.defaultPrevented || document.querySelector('dialog[open]')) return;
      const editing = e.target.closest?.('input,textarea,select,[contenteditable]');
      if (e.code === 'KeyM' && !editing) this.set('muted', !this.s.muted);
      if (e.code === 'KeyP' && this.current === 'pause' && !editing) {
        e.preventDefault();
        this.act('resume');
      }
      if (e.code === 'Escape' && this.current !== 'race' && this.current !== 'countdown') {
        e.preventDefault();
        if (this.current === 'tracks') this.act('tracks-back');
        else if (this.current === 'pause' || this.current === 'settings' || this.current === 'controls' || this.current === 'garage') {
          this.act('back');
        } else if (this.current === 'online') {
          this.show(this.netRace?.role === 'client' ? 'race' : 'menu');
        } else if (this.current === 'workshop') this.workshop.action('back');
        else if (this.current === 'competition') this.workshop.action('competition-back');
        else if (this.current === 'career') this.act('paddock');
        else if (this.current === 'results') {
          this.act('quit');
        }
      }
    });
  }

  act(action, btn) {
    if (['online','host-room','host-start','host-tracks','host-race-settings','copy-invite','close-room','join-room','leave-room','leave-wait','refresh-rooms'].includes(action)) {
      this.show('menu');
      return;
    }
    // menus were silent until now: a press needs to be acknowledged by the ear as well as the eye
    if (action === 'back' || action === 'quit') this.sfx('back');
    else if (action !== 'resume' && action !== 'preview-engine') this.sfx('select');
    switch (action) {
      case 'paddock':
        this.show('menu');
        break;
      case 'garage-tab': {
        this.garageView = btn.dataset.view;
        const filters = document.querySelector('.apex-garage-filter');
        if (filters) filters.open = this.garageView === 'market';
        this.filterGarage(true);
        break;
      }
      case 'preview-view':
        this.preview?.setView(btn.dataset.view);
        break;
      case 'career-tab':
        this.setCareerView(btn.dataset.view);
        break;
      case 'program-contracts':
        this.show('career');
        this.setCareerView('contracts');
        break;
      case 'sponsor-select':
      case 'sponsor-renew': {
        const previousPrograms = structuredClone(this.career.programs);
        const changed = action === 'sponsor-select' ? selectSponsor(this.career, btn.dataset.sponsor) : renewSponsor(this.career, btn.dataset.sponsor);
        if (changed) {
          if (!saveCareer(this.career)) {
            this.career.programs = previousPrograms;
            notify('Не удалось сохранить программу. Проверь свободное место и доступ к хранилищу браузера.', 'error');
            break;
          }
          this.renderCareer();
          notify(action === 'sponsor-renew' ? 'Следующий контракт подписан' : 'Программа спонсора выбрана');
        }
        break;
      }
      case 'program-car-goal': {
        const previousPrograms = structuredClone(this.career.programs);
        if (setTargetCar(this.career, btn.dataset.car)) {
          if (!saveCareer(this.career)) {
            this.career.programs = previousPrograms;
            notify('Не удалось сохранить цель. Проверь свободное место и доступ к хранилищу браузера.', 'error');
            break;
          }
          this.refreshGarage();
          this.renderCareer();
          notify('Цель покупки сохранена');
        }
        break;
      }
      case 'program-car-market':
        this.garageView = 'market';
        if ($('garage-class-filter')) $('garage-class-filter').value = '';
        if ($('garage-eligible')) $('garage-eligible').checked = false;
        this.viewed = specById(btn.dataset.car);
        this.openGarage();
        this.filterGarage(false);
        break;
      case 'program-track':
        this.openTracks(true, false, '', btn.dataset.track);
        this.prepSettings.opponents = Math.max(3, this.prepSettings.opponents);
        this.prepStage = 'setup';
        this.renderTracks();
        break;
      case 'league-select':
        if (this.career.leagueProgress && LEAGUES.findIndex((league) => league.id === btn.dataset.league)
          <= LEAGUES.findIndex((league) => league.id === this.career.leagueProgress.unlockedLeague)) {
          this.selectedLeagueId = btn.dataset.league;
          this.setCareerView('events');
          this.renderCareer();
        }
        break;
      case 'settings-tab':
        this.setSettingsGroup(btn.dataset.view);
        break;
      case 'settings-reset':
        this.resetSettingsGroup();
        break;
      case 'finish-session':
        this.race?.endEngineeringSession();
        break;
      case 'confirm-quit':
        confirmAction({title:'Выйти в паддок?',message:this.sessionKind?'Результат текущей сессии будет потерян. Чтобы записать его, вернись к паузе и заверши сессию.':'Результат незавершённого заезда и награда не будут записаны.',cancel:'Остаться на паузе',accept:'Выйти в паддок',danger:true})
          .then(accepted => { if(accepted) this.act('quit'); });
        break;
      case 'retry-load':
        location.reload();
        break;
      case 'quick-start':
        this.startRace({solo:true});
        break;
      case 'practice-setup':
        this.openTracks(true, false, '', this.s.mode === 'drag' ? 'apex-park' : this.s.trackId);
        this.prepSettings.opponents=0;
        this.prepStage='setup';
        this.renderTracks();
        break;
      case 'race':
        this.openTracks(true);
        break;
      case 'tracks':
        this.openTracks(false);
        break;
      case 'race-setup':
        this.openTracks(true);
        this.prepStage = 'setup';
        this.renderTracks();
        break;
      case 'prep-stage':
        if (this.prepEvent && btn.dataset.stage === 'track') break;
        this.prepStage = btn.dataset.stage === 'track' ? 'track' : 'setup';
        this.renderTracks();
        this.screens.tracks.scrollTop = 0;
        break;
      case 'prep-change': {
        const key = btn.dataset.key;
        if (!['laps', 'opponents', 'difficulty', 'transmission', 'playerLast'].includes(key)) break;
        if (this.prepEvent && ['laps', 'opponents', 'difficulty'].includes(key)) break;
        const value = btn.dataset.value;
        this.prepSettings[key] = ['laps', 'opponents'].includes(key) ? Number(value) : ['playerLast'].includes(key) ? value === 'true' : value;
        this.renderTracks();
        document.querySelector(`#prep-controls [data-key="${key}"][data-value="${value}"]`)?.focus({ preventScroll: true });
        break;
      }
      case 'host-tracks':
        if (this.netRace?.role === 'host') this.openTracks(false, true);
        break;
      case 'track-pick':
        this.pendingTrack = btn.dataset.track;
        this.renderTracks();
        break;
      case 'tracks-back':
        if (this.prepStage === 'setup' && !this.prepEvent) {
          this.prepStage = 'track';
          this.renderTracks();
        } else this.show(this.prepEvent ? 'career' : this.trackPickerHost ? 'online' : 'menu');
        break;
      case 'tracks-confirm':
        this.confirmTrack();
        break;
      case 'drag':
        this.openTracks(true, false, '', 'drag-strip');
        this.prepStage = 'setup';
        this.renderTracks();
        break;
      case 'garage':
        this.openGarage();
        break;
      case 'career':
        this.show('career');
        break;
      case 'career-event':
        this.startCareerEvent(btn?.dataset.event || '');
        break;
      case 'settings':
        if (this.current !== 'settings') this.settingsBack = this.current || 'menu';
        this.show('settings');
        break;
      case 'host-race-settings':
        if (this.netRace?.role !== 'host') break;
        this.openTracks(false, true);
        this.prepStage = 'setup';
        this.renderTracks();
        break;
      case 'controls':
        if (this.current !== 'controls') this.controlsBack = this.current || 'menu';
        this.show('controls');
        break;
      case 'back':
        if (this.current === 'settings') this.show(this.settingsBack);
        else if (this.current === 'controls') this.show(this.controlsBack || 'menu');
        else if (this.current === 'pause') this.act('resume');
        else if (this.current === 'online') {
          this.show(this.netRace?.role === 'client' && this.race?.state !== 'idle' ? 'race' : 'menu');
        } else if (this.race?.state === 'paused') {
          this.race.resume();
          this.show(this.settingsBack);
        } else this.show('menu');
        break;
      case 'select-car':
        this.pickCar(btn?.dataset.car || this.viewed.id);
        break;
      case 'buy-car':
        this.confirmCarPurchase(btn?.dataset.car || this.viewed.id);
        break;
      case 'workshop':
        this.workshop.open();
        break;
      case 'upgrade-car':
        this.confirmUpgradePurchase(this.viewed.id, btn?.dataset.part || '');
        break;
      case 'paint':
        this.cyclePaint();
        break;
      case 'preview-engine':
        this.previewEngine();
        break;
      case 'race-now':
        if (this.pendingLeagueEntryEventId) {
          const event = CAREER_EVENTS.find((item) => item.id === this.pendingLeagueEntryEventId);
          if (event) this.showPendingLeagueSelectionNotice(event, this.viewed);
          break;
        }
        if (this.pickCar(this.viewed.id)) this.openTracks(true);
        break;
      case 'resume':
        if (this.needsRestart) this.startRace();
        else this.race?.resume();
        break;
      case 'restart':
        if (this.netRace?.role === 'client') {
          this.show('online');
          break;
        }
        this.startRace();
        break;
      case 'quit':
        if (this.netRace?.role === 'client') this.show('online');
        else {this.sessionKind='';this.race?.toMenu();}
        break;
      case 'online':
        this.show('online');
        break;
      case 'host-room':
        this.hostRoom();
        break;
      case 'host-start':
        if (this.netRace?.role !== 'host' || !this.netLink?.online) {
          this.race?.hud?.toast('Сначала откройте и подключите комнату', 'warn', 2200);
          break;
        }
        if (this.s.mode === 'drag' && !this.s.hostPlays && !this.netRace.seats.size) {
          this.race?.hud?.toast('Подключите пилота: серверный хост сам не участвует в драг-дуэли.', 'warn', 2600);
          break;
        }
        this.openTracks(true, true);
        this.prepStage = 'setup';
        this.renderTracks();
        break;
      case 'copy-invite':
        this.copyInvite(btn);
        break;
      case 'close-room':
        this.closeNet();
        break;
      case 'join-room':
        this.joinRoom($('join-code')?.value);
        break;
      case 'leave-room':
        this.closeNet();
        break;
      case 'leave-wait':
        this.closeNet();
        this.show('online');
        this.ensureBrowse();
        break;
      case 'refresh-rooms':
        this.ensureBrowse();
        break;
      default:
        break;
    }
  }

  sfx(kind) {
    const audio = this.race?.audio;
    if (audio?.ready) audio.ui(kind);
  }

  unlockAudio() {
    const audio = this.race?.audio;
    if (!audio) return;
    if (!audio.ready) {
      audio.configure(this.s);
      audio.init();
      if (!audio.ready) return;
      audio.setVolume(this.s.volume);
      audio.setMuted(this.s.muted);
    }
    audio.resume();
  }

  cancelEnginePreview() {
    clearTimeout(this.previewTimer);
    this.previewTimer = 0;
    this.race?.audio?.stopEnginePreview();
    const button = $('car-engine-preview');
    if (button) {
      button.dataset.playing = 'false';
      button.classList.remove('playing');
      button.innerHTML = '▶&nbsp; Слушать двигатель';
    }
  }

  previewEngine() {
    const audio = this.race?.audio;
    const button = $('car-engine-preview');
    if (!audio?.ready || !button) return;
    if (button.dataset.playing === 'true') {
      this.cancelEnginePreview();
      return;
    }
    const setup = activeSetup(this.career, this.viewed);
    if (!audio.previewEngine(tuneCarSpec(this.viewed, setup.installed), setup)) return;
    button.dataset.playing = 'true';
    button.classList.add('playing');
    button.innerHTML = '■&nbsp; Остановить звук';
    clearTimeout(this.previewTimer);
    this.previewTimer = setTimeout(() => this.cancelEnginePreview(), 3450);
  }

  startCareerEvent(id) {
    const event = CAREER_EVENTS.find((item) => item.id === id);
    if (!event) return;
    const unlockedLeague = this.career.leagueProgress?.unlockedLeague || 'rookie';
    const leagueUnlocked = LEAGUES.findIndex((league) => league.id === event.leagueId)
      <= LEAGUES.findIndex((league) => league.id === unlockedLeague);
    const previousWon = !event.requiresWin || (this.career.eventStats[event.requiresWin]?.wins || 0) > 0;
    if (!leagueUnlocked || careerLevel(this.career.xp) < event.unlockLevel || !previousWon) {
      this.renderCareer();
      return;
    }
    const spec = specById(this.s.car);
    const setup = activeSetup(this.career, spec);
    const inspection = inspectLeagueEntry(tuneCarSpec(spec, setup.installed), setup, this.career.upgrades[spec.id], event);
    const classFailure = this.hasLeagueClassFailure(inspection);
    if (!inspection.ok && classFailure) {
      this.showLeagueEntryBlocked(event, inspection, { carId: spec.id, previewCarId: event.monocupCar || spec.id });
      return;
    }
    this.pendingLeagueEntryEventId = '';
    if (!inspection.ok) {
      this.activeCareerEventId = event.id;
      this.workshop.open();
      notify(`Перед стартом нужно пройти техническую инспекцию: ${entryReasons(inspection).join(' ')}`, 'warn', 5600);
      return;
    }
    this.openTracks(true, false, event.id);
  }

  async startRace({ solo = false, eventId,workshopApproved=false,sessionKind='',engineeringFocus='' } = {}) {
    if (!this.race || this.startingRace) return;
    if (this.pendingLeagueEntryEventId) {
      const pendingEvent = CAREER_EVENTS.find((item) => item.id === this.pendingLeagueEntryEventId);
      if (pendingEvent) this.showPendingLeagueSelectionNotice(pendingEvent, this.viewed);
      return;
    }
    this.startingRace = true;
    try {
      if (eventId !== undefined) this.activeCareerEventId = eventId;
      else if (solo || this.netRace) this.activeCareerEventId = '';
      // Choosing the local race from the home screen must leave an online host/client session first.
      // Restarts and host race controls keep their current session unless "solo" was explicit.
      if (solo) {
        if (this.hostPending) {
          this.hostToken++;
          this.hostPending = false;
          this.stopPublicTunnel();
        }
        if (this.netRace) this.closeNet();
        else if (this.publicOrigin) this.stopPublicTunnel();
        this.publicOrigin = '';
        this.tunnelMessage = '';
      }
      const event=CAREER_EVENTS.find(x=>x.id===this.activeCareerEventId);
      if(this.workshop.grid&&this.workshop.grid.eventId!==event?.id){this.workshop.grid=null;this.workshop.lock=null;}
      if (event && !this.netRace) {
        const unlockedLeague = this.career.leagueProgress?.unlockedLeague || 'rookie';
        const leagueUnlocked = LEAGUES.findIndex((league) => league.id === event.leagueId)
          <= LEAGUES.findIndex((league) => league.id === unlockedLeague);
        const previousWon = !event.requiresWin || (this.career.eventStats[event.requiresWin]?.wins || 0) > 0;
        if (!leagueUnlocked || careerLevel(this.career.xp) < event.unlockLevel || !previousWon) {
          notify(`Чемпионат требует уровень ${event.unlockLevel}, доступ в лигу ${event.leagueId} и победу в предыдущем этапе.`, 'warn', 4800);
          this.show('career');
          this.renderCareer();
          return;
        }
        const spec = specById(this.s.car);
        const setup = activeSetup(this.career, spec);
        const leagueInspection = inspectLeagueEntry(tuneCarSpec(spec, setup.installed), setup, this.career.upgrades[spec.id], event);
        const classFailure = this.hasLeagueClassFailure(leagueInspection);
        if (classFailure) {
          this.showLeagueEntryBlocked(event, leagueInspection, { carId: spec.id, previewCarId: event.monocupCar || spec.id });
          return;
        }
        if (event.mode === 'drag' && !leagueInspection.ok) {
          this.activeCareerEventId = event.id;
          notify(`Машина не прошла инспекцию: ${entryReasons(leagueInspection).join(' ')}`, 'warn', 5200);
          this.workshop.open();
          return;
        }
      }
      if(event && event.mode!=='drag' && !event.driftTargetSeconds && !this.netRace) {
        if(!workshopApproved){this.workshop.competition();return;}
        const spec=specById(this.s.car),setup=activeSetup(this.career,spec),rule=eventRegulation(event);
        if(!sessionKind&&this.workshop.grid&&this.workshop.grid.fingerprint!==setupFingerprint(spec.id,event.trackId,setup)&&(!this.workshop.lock||this.workshop.lock.signature!==parcSignature(spec.id,event.trackId,setup)))this.workshop.grid=null;
        if(sessionKind!=='practice'&&!inspectLeagueEntry(tuneCarSpec(spec,setup.installed),setup,this.career.upgrades[spec.id],event).ok){this.workshop.competition();return;}
        if(sessionKind!=='practice'&&!inspect(tuneCarSpec(spec,setup.installed),setup,this.career.upgrades[spec.id],rule).ok){this.workshop.competition();return;}
        if(this.workshop.lock && this.workshop.lock.signature!==parcSignature(spec.id,event.trackId,setup)){this.workshop.grid=null;this.workshop.lock=null;this.workshop.competition();return;}
        if(!sessionKind&&rule.parc&&this.workshop.grid?.eventId!==event.id){this.workshop.competition();return;}
      }
      this.sessionKind=sessionKind;
      if (this.activeCareerEventId && !this.netRace && !sessionKind) {
        recordEventStart(this.career, this.activeCareerEventId);
        saveCareer(this.career);
      }
      this.needsRestart = false;
      this.unlockAudio();
      const sessionSettings=this.raceSettings();
      const rule=eventRegulation(event);
      sessionSettings.sessionKind=sessionKind;
      sessionSettings.engineeringFocus=sessionKind?(engineeringFocus||practiceFocus(specById(this.s.car),sessionSettings.vehicleSetup)):'';
      sessionSettings.sessionSeconds=rule.qualiSeconds;
      sessionSettings.sessionAttempts=rule.attempts;
      sessionSettings.qualifyingGrid=!sessionKind&&this.workshop.grid&&this.workshop.grid.eventId===event?.id?this.workshop.grid.rows.map(x=>x.nid):null;
      if(sessionKind && !event){sessionSettings.opponents=0;sessionSettings.mode='circuit';}
      if(sessionKind)sessionSettings.laps=rule.attempts;
      this.race.applySettings(sessionSettings);
      await this.ensureRaceWorld();
      if (this.race.graphicsWarmupPending) {
        this.show('loading');
        this.progress('Подготовка графики', 0.92);
        await new Promise(resolve => setTimeout(resolve, 32));
        if (this.race.graphicsWarmupPending) await this.race.warmupRenderer();
      }
      this.show('race');
      this.race.resetGrid();
    } catch (error) {
      this.showError(error);
    } finally {
      this.startingRace = false;
    }
  }

  hasLeagueClassFailure(inspection) {
    return inspection.checks.some((check) => !check.ok && ['Спортивный класс', 'Монокубок'].includes(check.name));
  }

  inspectCarForEvent(spec, event) {
    const setup = activeSetup(this.career, spec);
    return inspectLeagueEntry(tuneCarSpec(spec, setup.installed), setup, this.career.upgrades[spec.id], event);
  }

  showPendingLeagueSelectionNotice(event, spec) {
    const inspection = this.inspectCarForEvent(spec, event);
    if (this.hasLeagueClassFailure(inspection)) {
      this.showLeagueEntryBlocked(event, inspection, { openGarage: true, carId: spec.id });
      return;
    }
    showBlockingNotice({
      title: 'Подтверди машину для этапа',
      message: `${spec.name} допущен к этапу «${event.title}». Нажми основную кнопку выбора машины, чтобы продолжить подготовку.`,
      accept: 'Понятно',
      tone: 'warning',
    });
  }

  showLeagueEntryBlocked(event, inspection, { openGarage = true, carId = this.s.car, previewCarId = carId } = {}) {
    this.pendingLeagueEntryEventId = event.id;
    this.activeCareerEventId = '';
    this.viewed = specById(previewCarId);
    if (openGarage) this.openGarage();
    else this.refreshGarage();
    const eligible = event.monocupCar
      ? `Для моносерии нужна стандартная ${specById(event.monocupCar).name}.`
      : `Допущены автомобили ${event.allowedClasses.map((value) => `Class ${value}`).join(' / ')}.`;
    const reasons = inspection.checks
      .filter((check) => !check.ok && ['Спортивный класс', 'Монокубок'].includes(check.name))
      .map((check) => `${check.name}: ${check.detail}`);
    showBlockingNotice({
      title: 'Автомобиль не допущен',
      message: `${specById(carId).name} не подходит для этапа «${event.title}». Старт заблокирован. Выбери допущенную машину в гараже.`,
      details: [eligible, ...reasons],
      accept: 'Понятно',
      tone: 'warning',
    });
  }

  // ---------------------------------------------------------------- online
  isLoopbackPage() {
    const host = location.hostname.toLowerCase();
    return host === 'localhost' || host === '::1' || host.startsWith('127.');
  }

  async tunnelControl(path, options = {}) {
    if (!this.controlOrigin) {
      const response = await fetch('/control.json', { cache: 'no-store' });
      if (!response.ok) throw new Error(`локальная панель онлайн ответила ${response.status}`);
      const data = await response.json();
      const control = new URL(data.origin || '');
      if (control.protocol !== 'http:' || control.hostname !== '127.0.0.1' || control.username || control.password) {
        throw new Error('недопустимый адрес локальной панели онлайн');
      }
      this.controlOrigin = control.origin;
    }
    return fetch(`${this.controlOrigin}/tunnel/${path}`, {
      mode: 'cors',
      cache: 'no-store',
      ...options,
    });
  }

  async readTunnelStatus() {
    const response = await this.tunnelControl('status');
    if (!response.ok) throw new Error(`сервер онлайн-режима ответил ${response.status}`);
    return response.json();
  }

  publicTunnelNote(origin) {
    // Pinggy's free relay has a provider-owned one-time confirmation page for a new browser.
    // Tell the host what guests will see and that a provider restart may change the invite URL.
    if (/\.(?:free\.pinggy\.net|run\.pinggy-free\.link)$/i.test(new URL(origin).hostname)) {
      return 'Pinggy: при первом входе нажмите «Enter site». В этой бесплатной сессии провайдер указал лимит 60 минут; при смене адреса отправьте игрокам новый QR.';
    }
    return '';
  }

  async ensurePublicTunnel() {
    if (this.tunnelStopPromise) {
      await this.tunnelStopPromise;
      this.tunnelStopPromise = null;
    }
    let status = await this.readTunnelStatus();
    if (status.state === 'ready' && status.origin) {
      this.tunnelState = 'ready';
      this.publicOrigin = status.origin;
      this.tunnelNotice = status.verified === false ? status.message : this.publicTunnelNote(status.origin);
      return status.origin;
    }

    const started = await this.tunnelControl('start', { method: 'POST' });
    if (!started.ok) {
      let detail = '';
      try { detail = (await started.json()).message || ''; } catch { /* keep the HTTP status */ }
      throw new Error(detail || `сервер не запустил туннель (${started.status})`);
    }

    // start-online.ps1 can take 80s on the primary localhost.run route and then
    // fall back to Pinggy. Keep the UI waiting through both bounded attempts.
    const deadline = Date.now() + 230000;
    this.tunnelState = 'starting';
    this.publicOrigin = '';
    this.tunnelMessage = 'Поднимаю безопасное соединение для игры через Интернет…';
    this.refreshOnline();
    while (Date.now() < deadline) {
      status = await this.readTunnelStatus();
      if (status.state === 'ready' && status.origin) {
        this.tunnelState = 'ready';
        this.publicOrigin = status.origin;
        this.tunnelNotice = status.verified === false ? status.message : this.publicTunnelNote(status.origin);
        this.tunnelMessage = this.tunnelNotice || 'Внешнее соединение готово; создаю комнату…';
        this.refreshOnline();
        return status.origin;
      }
      if (status.state === 'failed' || status.state === 'stopped') {
        this.tunnelState = status.state;
        throw new Error(status.message || 'туннель завершился до проверки соединения');
      }
      this.tunnelState = status.state || 'waiting';
      this.tunnelMessage = status.message || 'Проверяю публичный HTTPS и игровой WebSocket…';
      this.refreshOnline();
      await new Promise((resolve) => setTimeout(resolve, 800));
    }
    throw new Error('публичный адрес не прошёл проверку за 230 секунд');
  }

  async refreshTunnelStatus() {
    if (!this.isLoopbackPage() || this.netRace?.role !== 'host' || this.hostPending) return;
    try {
      const status = await this.readTunnelStatus();
      if (status.state === 'ready' && status.origin) {
        this.tunnelState = 'ready';
        this.publicOrigin = status.origin;
        this.tunnelNotice = status.verified === false ? status.message : this.publicTunnelNote(status.origin);
        this.tunnelMessage = this.tunnelNotice;
      } else if (['reconnecting', 'starting', 'waiting'].includes(status.state)) {
        this.tunnelState = status.state;
        this.publicOrigin = '';
        this.tunnelNotice = '';
        this.tunnelMessage = status.message || 'Восстанавливаю внешний адрес комнаты…';
      } else if (status.state === 'failed' || status.state === 'stopped') {
        this.tunnelState = status.state;
        this.publicOrigin = '';
        this.tunnelNotice = '';
        this.tunnelMessage = status.state === 'stopped'
          ? 'Интернет-туннель остановлен.'
          : (status.message || 'Интернет-соединение не восстановлено. Проверьте подключение и попробуйте открыть комнату снова.');
      }
      this.refreshOnline();
    } catch {
      // A local room can still work even if the optional public-tunnel status endpoint is absent.
    }
  }

  stopPublicTunnel() {
    if (!this.isLoopbackPage()) return;
    this.tunnelState = 'stopping';
    this.publicOrigin = '';
    this.tunnelNotice = '';
    this.tunnelStopPromise = this.tunnelControl('stop', { method: 'POST' }).catch(() => null);
  }

  /** A phone picks a room from the relay's list, and to ask for the list it needs a pipe before it
   *  has joined anything. The relay answers {"t":"rooms"} from any socket, so this link introduces
   *  itself as nobody and takes no seat. */
  ensureBrowse() {
    if (this.netLink?.online) {
      this.netLink.listRooms();
      return;
    }
    if (this.browseLink?.online) {
      this.browseLink.listRooms();
      return;
    }
    if (!wsUrl()) return;
    const link = new NetLink({ browse: true, autoReconnect: false, name: 'список' });
    this.browseLink = link;
    link.onRooms = (rooms) => this.renderRooms(rooms);
    link.onOpen = () => link.listRooms();
    link.onClose = () => {
      if (this.browseLink !== link) return;
      this.browseLink = null;
      const box = $('room-list');
      if (box && this.current === 'online') {
        box.innerHTML = '<span class="card-note">сервер комнаты не отвечает: запустите `python server.py` на компьютере</span>';
      }
    };
    link.connect();
  }

  closeBrowse() {
    const link = this.browseLink;
    this.browseLink = null;
    try {
      link?.close?.();
    } catch {
      /* already down */
    }
  }

  /** Open a room only after an explicit click. On the desktop, public access is started on demand. */
  async hostRoom(code) {
    if (this.hostPending || this.netRace?.role === 'host') return;
    const token = ++this.hostToken;
    this.hostPending = true;
    this.closeNet({ stopTunnel: false });
    this.publicOrigin = '';
    this.tunnelState = 'starting';
    this.tunnelMessage = '';
    this.tunnelNotice = '';
    if(!this.race.ready){
      try{await this.ensureRaceWorld();}catch(error){this.hostPending=false;this.showError(error);return;}
      if(token!==this.hostToken)return;
      this.show('menu');
    }
    const hostname = location.hostname.toLowerCase();
    const publicPage = location.protocol === 'https:'
      && (hostname.endsWith('.free.pinggy.net') || hostname.endsWith('.run.pinggy-free.link')
        || hostname.endsWith('.onrender.com'));
    let publicReady = publicPage;
    if (this.isLoopbackPage()) {
      this.tunnelMessage = 'Подготавливаю онлайн-соединение…';
      this.refreshOnline();
      try {
        publicReady = !!(await this.ensurePublicTunnel());
      } catch (err) {
        if (token !== this.hostToken) return;
        this.publicOrigin = '';
        this.tunnelState = 'failed';
        this.hostPending = false;
        this.tunnelNotice = '';
        this.tunnelMessage = `Интернет-комната не создана: ${err?.message || err}. Повторите попытку после восстановления соединения.`;
        this.refreshOnline();
        return;
      }
    }
    if (token !== this.hostToken) return;

    const room = (code || roomCode()).toUpperCase();
    const link = new NetLink({ role: 'host', room, name: this.s.nick || 'хост', title: 'APEX · ' + room });
    this.netLink = link;
    link.onOpen = () => this.onNetOpen('host');
    link.onClose = (info) => this.onNetClose(info);
    link.onRooms = (rooms) => this.renderRooms(rooms);
    link.connect();
    this.netRace = new HostRace(this.race, link, {
      hostPlays: this.s.hostPlays,
      onSeats: () => { this.refreshSeats(); this.syncSettings(); this.refreshOnline(); if (this.current === 'tracks') this.renderTracks(); },
    });
    this.s.lastRoom = room;
    saveSettings(this.s);
    this.hostPending = false;
    if (!publicReady) this.tunnelState = 'idle';
    this.tunnelMessage = publicReady
      ? (this.tunnelNotice || 'Комната готова для игроков из Интернета.')
      : 'Комната доступна только в локальной сети Wi-Fi.';
    this.refreshOnline();
  }

  async joinRoom(code) {
    const room = String(code || '').toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 8);
    if (room.length < 3) {
      this.race?.hud?.toast('Введите код комнаты', 'warn', 1600);
      return;
    }
    if(!this.race.ready){
      try{await this.ensureRaceWorld();}catch(error){this.showError(error);return;}
      this.show('menu');
    }
    this.hostSearchStartedAt = 0;
    this.closeNet();
    const link = new NetLink({ role: 'client', room, name: this.s.nick || 'телефон' });
    this.netLink = link;
    link.onOpen = () => this.onNetOpen('client');
    link.onClose = (info) => this.onNetClose(info);
    link.onRooms = (rooms) => this.renderRooms(rooms);
    link.connect();
    this.netRace = new ClientRace(this.race, link, {
      car: this.s.car,
      paint: this.s.paints[this.s.car] | 0,
      lag: this.s.netLag === 'auto' ? undefined : +this.s.netLag,
      inputRate: isTouchLayout() ? 60 : 20,
    });
    // A phone that has just joined wants the same picture the desktop has, not another menu.
    this.show('race');
    if (this.race?.state === 'idle') this.race.hud?.touch?.show(false);
    this.refreshOnline();
  }

  onNetOpen(role) {
    this.race?.hud?.toast(role === 'host' ? `Комната ${this.netLink.room} открыта` : 'Стучимся в комнату', 'good', 2200);
    this.netLink.listRooms();
    this.refreshOnline();
  }

  onNetClose(info) {
    if (info?.reason === 'retry' || info?.reason === 'waiting') {
      if (this.netRace?.role === 'client') {
        if (info.waitingForHost) {
          if (!this.hostSearchStartedAt) this.hostSearchStartedAt = Date.now();
          const waited = Date.now() - this.hostSearchStartedAt;
          this.race?.hud?.setOnlineNotice?.(waited >= 30000 ? 'waitingHostLong' : 'waitingHost');
        } else {
          this.race?.hud?.setOnlineNotice?.('reconnecting');
        }
      }
      const secs = Math.round(info.retryIn);
      const what = info.waitingForHost ? `Хоста пока нет; повторяем поиск через ${secs} с`
        : info.reason === 'waiting' ? `${info.why}, стучимся ещё через ${secs} с`
        : `${info.why ? info.why + ', ' : ''}пробуем через ${secs} с`;
      if (!info.waitingForHost) this.race?.hud?.toast(what, 'warn', 2200);
      this.refreshOnline();
      return;
    }
    if (info?.why) {
      this.race?.hud?.toast(`${info.why}; игра остаётся местной`, 'warn', 2800);
      this.closeNet();
      return;
    }
    this.refreshOnline();
  }

  closeNet({ stopTunnel = true } = {}) {
    const wasHost = this.netRace?.role === 'host';
    this.closeBrowse();
    try {
      this.netRace?.stop?.();
    } catch {
      /* a half-built session has nothing left to shut down */
    }
    try {
      this.netLink?.close?.();
    } catch {
      /* already down */
    }
    this.netRace = null;
    this.netLink = null;
    if (this.race) this.race.net = null;
    this.race?.hud?.setOnlineNotice?.('');
    if (stopTunnel && wasHost) {
      this.tunnelMessage = '';
      this.stopPublicTunnel();
    }
    this.refreshOnline();
  }

  /** Invite origin: public tunnel when hosted remotely, or a discovered LAN origin for loopback hosting. */
  lanAddress() {
    if (this.publicOrigin) return this.publicOrigin;
    const configured = new URLSearchParams(location.search).get('inviteOrigin');
    if (configured && this.isLoopbackPage()) {
      try {
        const invite = new URL(configured);
        const hostname = invite.hostname.toLowerCase();
        const isPinggy = hostname === 'free.pinggy.net' || hostname.endsWith('.free.pinggy.net');
        if (invite.protocol === 'https:' && isPinggy && !invite.username && !invite.password && !invite.port && invite.pathname === '/') {
          return invite.origin;
        }
      } catch {
        // An invalid launcher parameter must never become a shared invitation address.
      }
    }
    return this.lanOrigin || `${location.protocol}//${location.host}`;
  }

  async discoverLanOrigin() {
    const host = location.hostname.toLowerCase();
    if (host !== 'localhost' && !host.startsWith('127.')) return;
    try {
      const response = await fetch('/network.json', { cache: 'no-store' });
      if (!response.ok) return;
      const data = await response.json();
      const ip = data.addresses?.find((address) => address && !address.startsWith('127.') && !address.startsWith('169.254.'));
      if (!ip) return;
      this.lanOrigin = `${location.protocol}//${ip}${location.port ? `:${location.port}` : ''}`;
      this.refreshOnline();
    } catch {
      // Keep the current address if network discovery is unavailable.
    }
  }

  async copyInvite(button) {
    const input = $('room-link');
    if (!input?.value) return;
    try {
      if (navigator.clipboard?.writeText) {
        await navigator.clipboard.writeText(input.value);
      } else {
        input.focus();
        input.select();
        if (!document.execCommand('copy')) throw new Error('copy failed');
        input.setSelectionRange(0, 0);
      }
      const before = button?.textContent || 'Копировать приглашение';
      if (button) {
        button.textContent = 'Ссылка скопирована';
        setTimeout(() => { button.textContent = before; }, 1800);
      }
    } catch {
      input.focus();
      input.select();
      input.setSelectionRange(0, input.value.length);
      if (button) button.textContent = 'Выделите и скопируйте ссылку';
    }
  }

  /** Ask the server for the symbol of its own invite link, so the picture and the address cannot drift apart. */
  async loadRoomQr(code) {
    const box = $('room-qr');
    const img = $('room-qr-img');
    if (!box || !img) return;
    if (!code) {
      box.classList.add('hidden');
      this.qrCode = '';
      return;
    }
    if (this.qrCode === code) {
      // Either already drawn or still on its way; the panel refreshes once a second, so this is the
      // only thing keeping the same symbol from being requested over and over.
      if (img.getAttribute('src')) box.classList.remove('hidden');
      return;
    }
    this.qrCode = code;
    try {
      const query = new URLSearchParams({ c: code, s: '10', o: this.lanAddress() });
      const response = await fetch(`/qr.json?${query}`, { cache: 'no-store' });
      if (!response.ok) throw new Error(String(response.status));
      const data = await response.json();
      if (this.qrCode !== code) return;                      // a newer room already replaced this one
      const link = $('room-link');
      if (link) link.value = data.url;
      img.src = data.image;
      box.classList.remove('hidden');
    } catch {
      // No symbol -- the server has no address a phone could reach, so the typed line is all there is.
      if (this.qrCode === code) {
        this.qrCode = '';
        box.classList.add('hidden');
      }
    }
  }

  refreshOnline() {
    const linked = !!this.netLink;
    const host = this.netRace?.role === 'host';
    const client = this.netRace?.role === 'client';
    const code = this.netLink?.room || '';
    const codeEl = $('room-code');
    if (codeEl) {
      codeEl.textContent = host && code ? code : '— — — —';
      codeEl.classList.toggle('pending', !(host && code));
    }
    const live = host && code && this.netLink?.online;
    const inviteReady = live && (!this.isLoopbackPage() || this.tunnelState === 'ready');
    const linkInput = $('room-link');
    if (linkInput) linkInput.value = inviteReady ? `${this.lanAddress()}/r/${code}` : '';
    const qrNote = $('qr-note');
    if (qrNote) {
      const origin = String(this.publicOrigin || '').toLowerCase();
      const pinggy = /\.free\.pinggy\.net(?:\/|$)/.test(origin)
        || /\.run\.pinggy-free\.link(?:\/|$)/.test(origin);
      qrNote.textContent = pinggy
        ? 'При первом открытии нажмите «Enter site» на странице Pinggy. После этого игра подключит гостя к комнате автоматически.'
        : 'Наведите камеру телефона на этот код — игра подключит гостя к комнате автоматически.';
    }
    this.loadRoomQr(inviteReady ? code : '');
    document.querySelector('[data-action="copy-invite"]')?.classList.toggle('hidden', !inviteReady);
    const addr = $('net-addr');
    if (addr) {
      addr.textContent = this.tunnelMessage || (this.netLink?.online
        ? `сервер: ${this.lanAddress()} · ${Math.round(this.netLink.rtt || 0)} мс`
        : `сервер: ${this.lanAddress()} (не подключён)`);
    }
    const actionOn = (name, on) => {
      const b = document.querySelector(`[data-action="${name}"]`);
      b?.classList.toggle('hidden', !on);
    };
    actionOn('host-room', !host);
    actionOn('host-start', !!host && !!this.netLink?.online);
    const hostButton = document.querySelector('[data-action="host-room"]');
    if (hostButton) {
      hostButton.disabled = this.hostPending;
      hostButton.textContent = this.hostPending ? 'Подключаю Интернет…' : 'Открыть комнату';
    }
    const startButton = document.querySelector('[data-action="host-start"]');
    const waitingForDragPilot = host && this.s.mode === 'drag' && !this.s.hostPlays && !this.netRace.seats.size;
    if (startButton) {
      startButton.disabled = waitingForDragPilot;
      startButton.textContent = waitingForDragPilot ? 'Ожидаем пилота для дуэли' : 'Запустить общий заезд';
    }
    actionOn('close-room', host);
    actionOn('host-race-settings', host);
    actionOn('host-tracks', host);
    actionOn('join-room', !client);
    actionOn('leave-room', client);
    $('host-role')?.classList.toggle('hidden', !host);
    document.querySelectorAll('#host-role button').forEach((b) => {
      b.classList.toggle('on', (b.dataset.role === 'play') === !!this.s.hostPlays);
    });
    document.querySelectorAll('#steer-style button').forEach((b) => b.classList.toggle('on', b.dataset.steer === this.s.touchStyle));
    document.querySelectorAll('#phone-quality button').forEach((b) => b.classList.toggle('on', b.dataset.q === this.s.quality));
    document.querySelectorAll('#net-buffer button').forEach((b) => b.classList.toggle('on', b.dataset.lag === String(this.s.netLag)));
    this.refreshSeats();
    const readout = $('net-readout');
    if (readout) {
      const net = this.netRace;
      const link = this.netLink;
      if (!net || !link?.online) readout.textContent = 'соединения нет';
      else if (host) readout.textContent = `хост · мест ${net.seats.size} · ${net.stats.hz} Гц · ${net.stats.kbps} кбит/с · ${Math.round(link.rtt)} мс`;
      else readout.textContent = `гость · ${net.snapHz} Гц · ${net.kbps} кбит/с · пинг ${Math.round(link.rtt)} мс · буфер ${Math.round(net.lag)} мс`;
    }
    const sum = $('menu-online-summary');
    if (sum) {
      sum.textContent = !linked ? 'комната для телефонов'
        : host ? `комната ${code}, мест ${this.netRace.seats.size}`
        : `в комнате ${code}`;
    }
    const raceSummary = $('room-race-summary');
    if (raceSummary) {
      raceSummary.classList.toggle('hidden', !host);
      const track = trackById(this.s.mode === 'drag' ? 'drag-strip' : this.s.trackId);
      raceSummary.textContent = this.s.mode === 'drag'
        ? `Формат: драг-дуэль · 402 м · механика · ${DIFF_LABELS[this.s.difficulty]}`
        : `Формат: ${track.name} · ${this.s.laps} кр. · ${this.s.opponents} ИИ · ${DIFF_LABELS[this.s.difficulty]}`;
    }
  }

  refreshSeats() {
    const box = $('seat-list');
    if (!box) return;
    const seats = this.netRace?.role === 'host' ? this.netRace.seatsList : [];
    box.innerHTML = seats
      .map((s) => `<span class="seat"><i></i>${escapeHtml(s.name)} · ${escapeHtml(s.car)}</span>`)
      .join('');
  }

  renderRooms(rooms) {
    const box = $('room-list');
    if (!box) return;
    if (!rooms.length) {
      box.innerHTML = '<span class="card-note">комнат не найдено — попросите у хоста ссылку-приглашение</span>';
      return;
    }
    box.innerHTML = '';
    for (const r of rooms) {
      const b = document.createElement('button');
      b.className = 'btn';
      b.innerHTML = `<b>${escapeHtml(r.code)}</b><span>${r.players} игр. · ${escapeHtml(r.title || '')}</span>`;
      b.addEventListener('click', () => {
        const input = $('join-code');
        if (input) input.value = r.code;
        this.joinRoom(r.code);
      });
      box.appendChild(b);
    }
  }

  // ---------------------------------------------------------------- settings
  buildSettings() {
    const grid = $('settings-grid');
    if (!grid) return;
    grid.innerHTML = '';
    const nav = $('settings-nav');
    if (nav) nav.innerHTML = SETTING_GROUPS.map(group =>
      '<button data-action="settings-tab" data-view="' + group.id + '">' + group.title + '</button>').join('');
    for (const groupInfo of SETTING_GROUPS) {
      const group = document.createElement('section');
      group.className = 'setting-group';
      group.dataset.settingGroup = groupInfo.id;
      const head = document.createElement('header');
      head.className = 'setting-group-head';
      const title = document.createElement('h3');
      title.textContent = groupInfo.title;
      const hint = document.createElement('p');
      hint.textContent = groupInfo.hint;
      head.append(title, hint);
      const rows = document.createElement('div');
      rows.className = 'setting-group-grid';

      for (const row of SETTING_ROWS.filter((item) => groupInfo.keys.includes(item.key))) {
        const wrap = document.createElement('div');
        wrap.className = 'setting';
        const label = document.createElement('label');
        label.textContent = row.label;
        const rowHint = row.hint ? Object.assign(document.createElement('small'), { textContent: row.hint }) : null;
        if (rowHint) label.appendChild(rowHint);
        wrap.appendChild(label);

        if (row.type === 'range') {
          const input = document.createElement('input');
          const output = document.createElement('output');
          input.type = 'range';
          input.min = '0';
          input.max = '100';
          input.step = '5';
          input.setAttribute('aria-label', row.label);
          output.className = 'setting-value';
          input.addEventListener('input', () => this.set(row.key, clamp(+input.value / 100, 0, 1)));
          wrap.append(input, output);
          this.rows[row.key] = { input, output };
        } else {
          const seg = document.createElement('div');
          seg.className = 'seg';
          seg.setAttribute('role','group');
          seg.setAttribute('aria-label', row.label);
          const options = row.key === 'quality' && isTouchLayout()
            ? row.options.filter((opt) => opt.v !== 'cinematic')
            : row.options;
          for (const opt of options) {
            const b = document.createElement('button');
            b.type = 'button';
            b.textContent = opt.label;
            b.dataset.value = String(opt.v);
            b.addEventListener('click', () => this.set(row.key, opt.v));
            seg.appendChild(b);
          }
          wrap.appendChild(seg);
          this.rows[row.key] = { seg, row, hint: rowHint };
        }
        rows.appendChild(wrap);
      }
      const foot = document.createElement('footer');
      foot.className = 'apex-setting-footer';
      foot.innerHTML = '<small>Изменения сохраняются автоматически</small><button type="button" class="btn ghost" data-action="settings-reset">Сбросить раздел</button>';
      group.append(head, rows, foot);
      grid.appendChild(group);
    }
    this.setSettingsGroup(this.settingGroup);
    this.syncSettings();
  }

  setSettingsGroup(id) {
    this.settingGroup = id;
    setSelection($('settings-nav'), 'view', id);
    if ($('settings-nav')) for (const group of $('settings-grid').children) group.hidden = group.dataset.settingGroup !== id;
  }

  async resetSettingsGroup() {
    const group = SETTING_GROUPS.find(item => item.id === this.settingGroup);
    if (!group || !await confirmAction({title:'Сбросить раздел «' + group.title + '»?',message:'Настройки этого раздела вернутся к значениям по умолчанию.',accept:'Сбросить'})) return;
    const defaults = {...DEFAULT_SETTINGS, ...audioSettings()};
    if (isTouchLayout()) defaults.quality = 'low';
    for (const key of group.keys) {
      if (this.s[key] !== defaults[key]) this.set(key,defaults[key]);
    }
    notify('Настройки раздела сброшены', 'success');
  }

  syncHudPreferences() {
    const hud = $('hud');
    if (!hud) return;
    hud.dataset.density = this.s.hudMode;
    hud.dataset.scale = this.s.hudScale;
    hud.dataset.map = String(this.s.hudMap);
    hud.dataset.notices = this.s.hudNotices;
  }

  set(key, value) {
    if (key === 'trackId' && this.s.mode === 'drag') {
      this.syncSettings();
      return;
    }
    if (key === 'mode' && value === 'drag' && this.netRace?.role === 'host' && this.netRace.seats.size > 1) {
      this.race?.hud?.toast('Для драг-дуэли оставьте в комнате одного гостя.', 'warn', 2600);
      this.syncSettings();
      return;
    }
    if (key === 'muted') value = !!value;
    if (AUDIO_FADERS.includes(key)) value = clamp(+value, 0, 1);
    // the volume fader fires on every pixel of a drag, and a click per pixel is a buzz, not feedback
    if (!AUDIO_FADERS.includes(key)) this.sfx('click');
    this.s[key] = value;
    saveSettings(this.s);

    const audio = this.race?.audio;
    if (audio?.ready) {
      if (key === 'volume') audio.setVolume(this.s.volume);
      if (key === 'muted') audio.setMuted(this.s.muted);
      if (AUDIO_KEYS.includes(key)) audio.configure(this.s);
    }
    if (key === 'touchStyle') this.race?.setTouchStyle(value);
    if (key === 'hostPlays') this.netRace?.setHostPlays?.(value);
    if (key === 'netLag') {
      this.netRace?.configure?.({ lag: value === 'auto' ? undefined : +value });
    }
    if (this.race && !AUDIO_KEYS.includes(key) && !['volume', 'muted', 'paints', 'touchStyle', 'hostPlays', 'netLag', 'nick', 'lastRoom', 'hudMode','hudScale','hudMap','hudNotices'].includes(key)) {
      this.race.applySettings(this.raceSettings());
    }
    if (key === 'muted' && this.current === 'race') {
      this.race?.hud?.toast(this.s.muted ? 'Звук выключен' : `Громкость ${Math.round(this.s.volume * 100)}%`, 'info', 1200);
    }
    this.syncSettings();
    this.syncHudPreferences();
    this.syncSummaries();
  }

  syncSettings() {
    const isDrag = this.s.mode === 'drag';
    const audioPanel = $('audio-diagnostics');
    if (audioPanel) audioPanel.hidden = !this.s.audioDiagnostics;
    for (const [key, ref] of Object.entries(this.rows)) {
      if (ref.input) {
        ref.input.value = String(Math.round(this.s[key] * 100));
        if (ref.output) ref.output.textContent = `${Math.round(this.s[key] * 100)}%`;
        continue;
      }
      const cur = String(key === 'transmission' && isDrag ? 'manual'
        : key === 'opponents' && isDrag ? 1 : this.s[key]);
      ref.seg?.querySelectorAll('button').forEach((b) => {
        const selected = b.dataset.value === cur;
        b.classList.toggle('on', selected);
        b.setAttribute('aria-pressed', String(selected));
        b.disabled = (key === 'transmission' && isDrag && b.dataset.value === 'auto')
          || (key === 'opponents' && isDrag && b.dataset.value !== '1')
          || (key === 'trackId' && isDrag)
          || (key === 'mode' && b.dataset.value === 'drag' && this.netRace?.role === 'host' && this.netRace.seats.size > 1);
      });
      if (ref.hint && key === 'transmission' && isDrag) {
        ref.hint.textContent = 'Обязательная механика: переключай передачи вручную — Shift / Ctrl на ПК, + / − на телефоне.';
      } else if (ref.hint && key === 'opponents' && isDrag) {
        ref.hint.textContent = 'В драг-режиме всегда одна дуэль: ты против одного соперника.';
      } else if (ref.hint && key === 'trackId' && isDrag) {
        ref.hint.textContent = 'Дуэль проходит на прямой APEX Drag Strip. Выбор круговой трассы временно отключён.';
      } else if (ref.hint && key === 'mode') {
        ref.hint.textContent = this.netRace?.role === 'host' && this.netRace.seats.size > 1
          ? 'Для дуэльного драга оставь в комнате не больше одного гостя.'
          : ref.row.hint;
      } else if (ref.hint) {
        ref.hint.textContent = ref.row.hint || '';
      }
    }
  }

  syncSummaries() {
    const car = specById(this.s.car);
    const nameEl = $('menu-car-name');
    if (nameEl) nameEl.textContent = car.name;
    const classEl = $('menu-car-class');
    if (classEl) classEl.textContent = car.klass;
    if (this.current === 'menu') this.syncPreviewCar();
    const opponents = $('menu-opponents-count');
    if (opponents) opponents.textContent = String(this.s.mode === 'drag' ? 1 : this.s.opponents).padStart(2, '0');
    const raceSummary = $('menu-race-summary');
    if (raceSummary) {
      const count = this.s.mode === 'drag' ? 1 : this.s.opponents;
      raceSummary.textContent = count ? `${count} ${pluralRu(count, ['соперник', 'соперника', 'соперников'])} на старте` : 'Свободная тренировка';
    }
    const sum = $('menu-settings-summary');
    if (sum) {
      const track = trackById(this.s.trackId);
      sum.textContent = this.s.mode === 'drag'
        ? 'Драг-дуэль · 402 м · ручная коробка'
        : `${this.s.laps} ${pluralRu(this.s.laps, ['круг', 'круга', 'кругов'])} · ${this.s.transmission === 'manual' ? 'Механика' : 'Автомат'}`;
    }
    const track = trackById(this.s.mode === 'drag' ? 'drag-strip' : this.s.trackId);
    const trackName = $('menu-track-name');
    if (trackName) trackName.textContent = track.name.toUpperCase();
    const trackDescription = $('menu-track-description');
    if (trackDescription) trackDescription.textContent = track.description.split(' · ')[0];
    const trackHeader = $('menu-track-header');
    if (trackHeader) trackHeader.textContent = track.name.toUpperCase();
    const trackLength = $('menu-track-length');
    if (trackLength) trackLength.textContent = this.s.mode === 'drag'
      ? '402 м'
      : `${(venueData(track.id).length / 1000).toFixed(2).replace('.', ',')} км`;
    const career = $('menu-career-summary');
    const rank = careerLevel(this.career.xp);
    if ($('apex-rank')) $('apex-rank').textContent = 'УР. ' + rank;
    if ($('apex-credits')) $('apex-credits').textContent = formatCredits(this.career.credits);
    const goal = $('menu-next-goal');
    if (goal) {
      const league = this.career.leagueProgress?.unlockedLeague || 'rookie';
      const progress = leaguePromotionProgress(this.career, league);
      goal.textContent = league === LEAGUES.at(-1).id
        ? 'Лига APEX Elite · чемпионаты и рекорды'
        : `${progress.league.name} · ${progress.points}/${progress.league.promotionPoints} очков до повышения`;
    }
    const purchaseGoal = carGoal(this.career);
    if (career) career.textContent = purchaseGoal ? `Цель: ${purchaseGoal.name} · ${formatCredits(Math.min(this.career.credits,purchaseGoal.price))} / ${formatCredits(purchaseGoal.price)}` : `Коллекция собрана · ${this.career.ownedCars.length} машин`;
    if ($('career-next-goal')) $('career-next-goal').innerHTML = renderNextGoal(this.career);
  }

  syncPreviewCar() {
    const spec = this.current === 'garage' ? this.viewed : specById(this.s.car);
    const stage=this.current==='garage'?$('garage-preview-stage'):$('home-preview-stage');
    if(stage){
      stage.classList.toggle('vehicle-poster',!this.preview);
      if(!this.preview)stage.style.setProperty('--vehicle-poster','url("assets/cars/'+spec.id+'.webp")');
    }
    if (!this.preview) return;
    const color = playerColor(this.s, spec);
    const key = `${spec.id}:${color}`;
    if (this.previewSpecKey === key) return;
    this.previewSpecKey = key;
    this.preview.setSpec(spec, color);
  }

  renderCareer() {
    const overview = $('career-overview');
    const leagueList = $('career-leagues');
    const events = $('career-events');
    const contractsBox = $('career-contracts');
    if (!overview || !leagueList || !events || !contractsBox) return;
    if (ensureDailyContracts(this.career)) saveCareer(this.career);
    const level = xpIntoLevel(this.career.xp);
    const unlockedLeagueId = this.career.leagueProgress?.unlockedLeague || 'rookie';
    const unlockedLeagueIndex = Math.max(0, LEAGUES.findIndex((league) => league.id === unlockedLeagueId));
    const currentLeague = LEAGUES[unlockedLeagueIndex];
    const currentProgress = leaguePromotionProgress(this.career, currentLeague.id);
    const nextLeague = LEAGUES[unlockedLeagueIndex + 1];
    const promotionEvent = currentLeague.promotionEvent
      ? CAREER_EVENTS.find((event) => event.id === currentLeague.promotionEvent)
      : null;
    overview.innerHTML = `
      <div class="career-sport-card">
        <div class="career-rank-line"><span>ТЕКУЩАЯ СПОРТИВНАЯ ЛИГА</span><b>${currentLeague.name}</b><strong>${currentLeague.id === 'apex-elite' ? 'ФИНАЛ' : `→ ${nextLeague?.name || ''}`}</strong></div>
        ${currentLeague.id === 'apex-elite' ? `<div class="career-promotion-finish"><b>Высшая лига открыта</b><span>Продолжай улучшать результаты в сериях APEX Elite.</span></div>` : `
          <div class="career-league-meter"><i style="--progress:${Math.min(100, currentProgress.points / currentLeague.promotionPoints * 100)}%"></i></div>
          <div class="career-promotion-steps" aria-label="Условия перехода в лигу ${nextLeague?.name || ''}">
            <div class="career-promotion-step ${currentProgress.points >= currentLeague.promotionPoints ? 'complete' : ''}"><b>Рейтинг</b><span>${currentProgress.points} / ${currentLeague.promotionPoints}${currentProgress.remainingPoints ? ` · ещё ${currentProgress.remainingPoints}` : ' · готово'}</span></div>
            <div class="career-promotion-step ${currentProgress.podiums >= currentLeague.promotionPodiums ? 'complete' : ''}"><b>Подиумы</b><span>${currentProgress.podiums} / ${currentLeague.promotionPodiums}${currentProgress.remainingPodiums ? ` · ещё ${currentProgress.remainingPodiums}` : ' · готово'}</span></div>
            <div class="career-promotion-step ${currentProgress.trialWon ? 'complete' : ''}"><b>Контрольный этап</b><span>${currentProgress.trialWon ? 'Победа есть' : `Нужна победа: ${escapeHtml(promotionEvent?.title || 'контрольный чемпионат')}`}</span></div>
          </div>
          <small class="career-promotion-note">Рейтинг дают только официальные этапы этой лиги. Свободная гонка по трассе приносит обычные награды, но не лиговые очки.</small>`}
      </div>
      <div class="career-rank-card">
        <div class="career-rank-line"><span>Ранг пилота</span><b>УР. ${level.level}</b><strong>${formatCredits(this.career.credits)}</strong></div>
        <div class="career-xp-track"><i style="--xp:${Math.round(level.progress * 100)}%"></i></div>
        <small>${this.career.xp - level.current} / ${level.next - level.current} XP до следующего уровня · уровень постепенно открывает чемпионаты и машины</small>
      </div>
      <div class="career-stat-card"><span>Заезды</span><b>${this.career.races}</b></div>
      <div class="career-stat-card"><span>Победы</span><b>${this.career.wins}</b></div>
      <div class="career-stat-card"><span>Подиумы</span><b>${this.career.podiums}</b></div>
      <div class="career-stat-card"><span>Гараж</span><b>${this.career.ownedCars.length}<small> / ${CAR_CATALOG.length}</small></b></div>`;

    leagueList.innerHTML = LEAGUES.map((league, index) => {
      const unlocked = index <= unlockedLeagueIndex;
      const progress = leaguePromotionProgress(this.career, league.id);
      const eventsInLeague = CAREER_EVENTS.filter((event) => event.leagueId === league.id);
      const nextLeague = LEAGUES[index + 1];
      const ratingText = league.id === 'apex-elite' ? 'Финальная категория' : `${progress.points} / ${league.promotionPoints} рейтинга`;
      const trialName = league.promotionEvent ? CAREER_EVENTS.find((event) => event.id === league.promotionEvent)?.title : '';
      const requirement = league.id === 'apex-elite'
        ? 'Все заводские серии и финалы открыты.'
        : `${progress.podiums}/${league.promotionPodiums} подиума · ${progress.trialWon ? 'контрольная победа ✓' : `победи: ${trialName}`} · далее ${nextLeague?.name || ''}`;
      return `<article class="career-league-card ${unlocked ? 'unlocked' : 'locked'} ${league.id === unlockedLeagueId ? 'current' : ''}">
        <div class="career-league-card-top"><span>${String(index + 1).padStart(2, '0')} / ${unlocked ? (league.id === unlockedLeagueId ? 'ТЕКУЩАЯ ЛИГА' : 'ОТКРЫТА') : 'ЗАКРЫТА'}</span><b>${unlocked ? '✓' : '⌑'}</b></div>
        <h4>${league.name}</h4><p>${league.title}</p>
        <div class="career-league-meter"><i style="--progress:${league.promotionPoints ? Math.min(100, progress.points / league.promotionPoints * 100) : 100}%"></i></div>
        <strong>${ratingText}</strong><small>${requirement}</small>
        <small>Чемпионатов: ${eventsInLeague.length} · соперники: ${DIFF_LABELS[league.ai]}</small>
        <button class="btn ${unlocked ? (league.id === unlockedLeagueId ? 'primary' : 'ghost') : 'ghost'}" data-action="league-select" data-league="${league.id}" ${unlocked ? '' : 'disabled'}>${unlocked ? 'Открыть чемпионаты' : `Порог ${league.promotionPoints} рейтинга`}</button>
      </article>`;
    }).join('');

    const selectedLeague = LEAGUES.find((league) => league.id === this.selectedLeagueId) || currentLeague;
    this.selectedLeagueId = selectedLeague.id;
    const series = CAREER_EVENTS.filter((event) => event.leagueId === selectedLeague.id);
    const playerSpec = specById(this.s.car);
    const playerSetup = activeSetup(this.career, playerSpec);
    const technical = new Map(series.map((event) => [event.id,
      inspectLeagueEntry(tuneCarSpec(playerSpec, playerSetup.installed), playerSetup, this.career.upgrades[playerSpec.id], event)]));
    const eventKicker = $('career-event-kicker');
    const eventHeading = $('career-event-heading');
    if (eventKicker) eventKicker.textContent = `${selectedLeague.name.toUpperCase()} · ЧЕМПИОНАТЫ`;
    if (eventHeading) eventHeading.textContent = selectedLeague.title;
    events.innerHTML = series.map((event, index) => {
      const previousWon = !event.requiresWin || (this.career.eventStats[event.requiresWin]?.wins || 0) > 0;
      const eventLeagueIndex = LEAGUES.findIndex((league) => league.id === event.leagueId);
      const leagueUnlocked = eventLeagueIndex >= 0 && eventLeagueIndex <= unlockedLeagueIndex;
      const levelUnlocked = level.level >= event.unlockLevel;
      const eventUnlocked = leagueUnlocked && levelUnlocked && previousWon;
      const stat = this.career.eventStats[event.id] || { starts: 0, wins: 0, bestPosition: 0 };
      const inspection = technical.get(event.id);
      const sportsClassFailure = inspection.checks.some((check) => !check.ok && ['Спортивный класс', 'Монокубок'].includes(check.name));
      const failedCount = inspection.checks.filter((check) => !check.ok).length;
      const raceInfo = event.mode === 'drag'
        ? `402,336 м · дуэль 1 на 1 · ручная коробка · ${DIFF_LABELS[event.difficulty]}${event.rivalCar ? ` · соперник: ${specById(event.rivalCar).name}` : ''}`
        : `${trackById(event.trackId).name} · ${event.laps} кр. · ${event.opponents} соперн. · ${DIFF_LABELS[event.difficulty]}${event.driftTargetSeconds ? ` · цель: ${event.driftTargetSeconds} с дрифта` : ''}`;
      const firstClear = event.firstWinBonus ? ` · первый выигрыш: +${formatCredits(event.firstWinBonus.credits)} и +${event.firstWinBonus.xp} XP` : '';
      const creditedPosition = this.career.leagueProgress?.bestPositionByEvent?.[event.id] || 0;
      const creditedRating = this.career.leagueProgress?.bestEventRatingPoints?.[event.id] || 0;
      const cleanWinAward = leaguePointsForPosition(event, 1, event.opponents + 1, true);
      const scoringSummary = creditedPosition
        ? `<div class="career-event-scoring"><b>Уже зачтено:</b> P${creditedPosition} · ${creditedRating} рейтинга. Повтор добавит только разницу при улучшении результата.</div>`
        : `<div class="career-event-scoring"><b>За чистую победу:</b> ${cleanWinAward.points} очков этапа и ${cleanWinAward.ratingPoints} рейтинга. Это первый результат; дальше засчитывается только улучшение.</div>`;
      const controlStage = selectedLeague.promotionEvent === event.id ? '<span class="career-event-control">КОНТРОЛЬНЫЙ ЭТАП · ПОБЕДА НУЖНА ДЛЯ ПОВЫШЕНИЯ</span>' : '';
      const buttonText = !leagueUnlocked ? `Нужна лига ${event.leagueId}`
        : !levelUnlocked ? `Откроется на ур. ${event.unlockLevel}`
          : !previousWon ? 'Нужна победа в предыдущем этапе'
            : failedCount ? (sportsClassFailure ? 'Подобрать машину' : 'Настроить техдопуск')
              : `Начать · ×${event.rewardScale.toFixed(2)}`;
      const classGate = sportsClassFailure && eventUnlocked
        ? `<div class="career-entry-gate" role="status"><b>СТАРТ ЗАБЛОКИРОВАН</b><span>${event.monocupCar ? `Нужна стандартная ${escapeHtml(specById(event.monocupCar).name)}.` : `Допуск: ${event.allowedClasses.map((id) => `Class ${escapeHtml(id)}`).join(' / ')}.`} Открой гараж и выбери подходящую машину.</span></div>`
        : '';
      return `<article class="career-event ${eventUnlocked ? '' : 'locked'} ${failedCount && eventUnlocked ? 'needs-inspection' : ''}">
        <div class="career-event-art" style="--event-photo:url(assets/venues/${event.mode==='drag'?'drag-strip':event.trackId}.webp)" aria-hidden="true"><span>${String(index + 1).padStart(2, '0')}</span></div>
        <div class="career-event-copy"><em>${event.badge} · CLASS ${event.allowedClasses.join(' / ')}${event.monocupCar ? ` · МОНО ${specById(event.monocupCar).name}` : ''}</em><b>${event.title}</b><small>${event.description}<br>${raceInfo}<br>Требование: ур. ${event.unlockLevel} пилота · до ${event.maxUpgrade}-го уровня пакетов.${firstClear}<br>Стартов: ${stat.starts} · побед: ${stat.wins}${stat.bestPosition ? ` · лучший финиш P${stat.bestPosition}` : ''}${failedCount && eventUnlocked ? `<br>Техдопуск: ${entryReasons(inspection).map(escapeHtml).join(' ')}` : ''}</small>${controlStage}${scoringSummary}${classGate}</div>
        <button class="btn ${eventUnlocked && !failedCount ? 'primary' : 'ghost'} career-event-action" data-action="career-event" data-event="${event.id}" ${eventUnlocked ? '' : 'disabled'}>${buttonText}</button>
      </article>`;
    }).join('');

    contractsBox.innerHTML = dailyContracts(this.career).map((contract) => `
      <article class="career-contract ${contract.complete ? 'complete' : ''}">
        <span class="career-contract-mark">${contract.complete ? '✓' : '◆'}</span>
        <div class="career-contract-copy"><b>${contract.title}</b><small>${contract.text}</small></div>
        <span class="career-contract-reward">${contract.complete ? 'ВЫПОЛНЕНО' : `+${contract.credits} CR<br>+${contract.xp} XP`}</span>
      </article>`).join('');
    const records = $('career-records');
    if (records) {
      const items = CAR_SPECS.flatMap(spec => {
        const mastery = this.career.mastery[spec.id];
        const drag = this.career.dragRecords?.[spec.id];
        if (!mastery?.races && !drag) return [];
        return ['<tr><td>' + spec.name + '</td><td>' + (mastery?.races ?? 0) + '</td><td>' +
          (mastery?.bestLapMs ? formatLapTime(mastery.bestLapMs) : '—') + '</td><td>' +
          (drag ? formatLapTime(drag) : '—') + '</td></tr>'];
      });
      records.innerHTML = renderTrackRecords(this.career) +
        (items.length ? '<details class="program-rules"><summary>Статистика машин и прежние рекорды</summary><div class="ws-table-wrap"><table><thead><tr><th>Машина</th><th>Заезды</th><th>Круг без привязки к трассе</th><th>Драг</th></tr></thead><tbody>' + items.join('') + '</tbody></table></div></details>' : '');
    }
    if ($('career-sponsors')) $('career-sponsors').innerHTML = renderSponsors(this.career);
    if ($('career-programs')) $('career-programs').innerHTML = renderVenues(this.career);
    if ($('career-milestones')) $('career-milestones').innerHTML = renderMilestones(this.career);
    this.setCareerView(this.careerView);
    this.syncSummaries();
  }

  setCareerView(view) {
    if (!['leagues','events','contracts','programs','profile'].includes(view)) view = 'leagues';
    const changed = this.careerView !== view;
    this.careerView = view;
    setSelection($('career-tabs'), 'view', view);
    for (const id of ['career-next-goal','career-overview','career-currency-guide']) if ($(id)) $(id).hidden = view !== 'leagues';
    for (const [id, tab] of [['career-league-panel','leagues'],['career-event-panel','events'],['career-contract-panel','contracts'],['career-program-panel','programs'],['career-records','profile']]) {
      if ($(id)) $(id).hidden = view !== tab;
    }
    if (changed) {
      $('screen-career')?.scrollTo({top:0});
      const panel = $('screen-career')?.querySelector('.career-panel:not([hidden]),#career-records:not([hidden])');
      if (panel) [...panel.querySelectorAll('.sponsor-card,.venue-program,.career-event,.career-league-card')].slice(0,8).forEach((element,index)=>this.motion.reveal(element,index));
    }
  }

  // ---------------------------------------------------------------- garage
  buildCarList() {
    const list = $('car-list');
    if (!list) return;
    list.innerHTML = '';
    const filter = $('garage-class-filter');
    if (filter && filter.options.length === 1) {
      for (const klass of new Set(CAR_SPECS.map(spec => spec.klass))) filter.append(new Option(klass,klass));
    }
    for (const entry of CAR_CATALOG) {
      const spec = specById(entry.id);
      const card = document.createElement('button');
      card.type = 'button';
      card.className = 'car-card';
      card.dataset.car = spec.id;
      card.dataset.catalogOrder = String(CAR_CATALOG.indexOf(entry));
      card.style.setProperty('--sw', `#${playerColor(this.s, spec).toString(16).padStart(6, '0')}`);
      card.innerHTML = `<img class="car-thumbnail" src="assets/cars/${spec.id}.webp" alt="" decoding="async"><span class="car-card-copy"><b>${spec.name}</b><small>${spec.klass}</small></span><span class="pick"></span>`;
      card.addEventListener('click', () => {
        this.unlockAudio();
        this.cancelEnginePreview();
        this.viewed = spec;
        this.refreshGarage();
      });
      list.appendChild(card);
    }
    this.syncSummaries();
    this.refreshGarage();
  }

  filterGarage(changeSelection = false) {
    const list = $('car-list');
    if (!list || !$('garage-tabs')) return;
    const view = this.garageView;
    const screen = $('screen-garage');
    screen.dataset.garageView = view;
    const market = view === 'market';
    const title = $('garage-title');
    const kicker = $('garage-kicker');
    const description = $('garage-description');
    if (title) title.textContent = market ? 'Автосалон' : view === 'parts' ? 'Мастерская' : 'Гараж';
    if (kicker) kicker.textContent = market ? 'APEX GRAND PRIX / FACTORY SELECT' : view === 'parts' ? 'APEX FACTORY / МАСТЕРСКАЯ' : 'APEX GRAND PRIX / ГАРАЖ';
    if (description) description.textContent = market
      ? 'Заводская коллекция APEX — изучите модели и условия доступа.'
      : view === 'parts' ? 'Настройте выбранную машину под свой стиль пилотирования.'
        : 'Твоя коллекция и подготовка к следующему заезду.';
    const banner = $('garage-market-banner');
    if (banner) banner.hidden = !market;
    const wallet = $('garage-market-credits');
    if (wallet) wallet.textContent = formatCredits(this.career.credits);
    const level = $('garage-market-level');
    if (level) level.textContent = `УР. ${careerLevel(this.career.xp)}`;
    const marketCount = $('garage-market-count');
    if (marketCount) marketCount.textContent = `${CAR_CATALOG.length} МОДЕЛЕЙ В КАТАЛОГЕ`;
    const stageLabel = $('garage-stage-label');
    if (stageLabel) stageLabel.textContent = market ? 'APEX FACTORY SELECT' : view === 'parts' ? 'ИНЖЕНЕРНЫЙ БОКС' : 'ВЫСТАВОЧНЫЙ БОКС';
    const stageIndex = $('garage-stage-index');
    if (stageIndex) stageIndex.textContent = String(Math.max(0, CAR_CATALOG.findIndex((entry) => entry.id === this.viewed.id) + 1)).padStart(2, '0');
    const hint = $('garage-stage-hint');
    if (hint) hint.textContent = market ? 'Перетащите автомобиль для осмотра · ракурс — ниже' : 'Перетащите для поворота';
    setSelection($('garage-tabs'),'view',view);
    const filter = view === 'market' ? $('garage-class-filter').value : '';
    const order = $('garage-sort').value;
    const eligible = $('garage-eligible');
    eligible.disabled = view !== 'market';
    const visible = [];
    const cards = [...list.children], original = cards.slice();
    const orderBy = card => order === 'price' ? carPurchaseStatus(this.career, card.dataset.car).price
      : order === 'speed' ? -topSpeedKmh(specById(card.dataset.car)) : +card.dataset.catalogOrder;
    cards.sort((a,b)=>orderBy(a)-orderBy(b)||+a.dataset.catalogOrder-+b.dataset.catalogOrder);
    if (cards.some((card,index)=>original[index]!==card)) list.append(...cards);
    for (const card of cards) {
      const spec = specById(card.dataset.car);
      const status = carPurchaseStatus(this.career,spec.id);
      const owned = this.career.ownedCars.includes(spec.id);
      const match = (view === 'market' || owned) && (!filter || spec.klass === filter) &&
        (view !== 'market' || !eligible.checked || status.canBuy);
      card.hidden = !match;
      card.title = owned ? `${spec.name} · уже в вашей коллекции` : `${spec.name} · ${formatCredits(status.price)} · ранг ${status.level}`;
      if (match) visible.push(card);
    }
    $('garage-empty').hidden = visible.length > 0;
    $('garage-count').textContent = visible.length + ' / ' + CAR_CATALOG.length;
    if (stageIndex) stageIndex.textContent = String(Math.max(0, CAR_CATALOG.findIndex((entry) => entry.id === this.viewed.id) + 1)).padStart(2, '0');
    if (changeSelection && visible.length && !visible.some(card => card.dataset.car === this.viewed.id)) {
      this.cancelEnginePreview();
      this.viewed = specById(visible[0].dataset.car);
    }
    if (changeSelection) this.refreshGarage();
  }

  openGarage() {
    this.show('garage');
    this.refreshGarage();
  }

  refreshGarage() {
    const spec = this.viewed;
    const color = playerColor(this.s, spec);
    const hex = `#${color.toString(16).padStart(6, '0')}`;
    const market = this.garageView === 'market';

    $('car-list')?.querySelectorAll('.car-card').forEach((card) => {
      const car = specById(card.dataset.car);
      const owned = this.career.ownedCars.includes(car.id);
      const selected = owned && car.id === this.s.car;
      const catalog = CAR_CATALOG.find((entry) => entry.id === car.id);
      card.classList.toggle('locked', !owned);
      card.classList.toggle('active', car.id === spec.id);
      card.setAttribute('aria-pressed',String(car.id === spec.id));
      card.classList.toggle('selected', selected);
      card.style.setProperty('--sw', `#${playerColor(this.s, car).toString(16).padStart(6, '0')}`);
      const badge = card.querySelector('.pick');
      if (badge) badge.textContent = owned ? (selected ? 'В ГАРАЖЕ ✓' : 'В КОЛЛЕКЦИИ') : `${formatCredits(catalog.price)} · ур. ${catalog.level}`;
      card.setAttribute('aria-label', owned ? `${car.name}, ${car.klass}, в вашей коллекции` : `${car.name}, ${car.klass}, ${formatCredits(catalog.price)}, требуется уровень ${catalog.level}`);
    });

    const owned = this.career.ownedCars.includes(spec.id);
    $('screen-garage').dataset.previewOwned = String(owned);
    const catalog = carPurchaseStatus(this.career, spec.id);
    const goalButton = $('car-goal-action');
    if (goalButton) {
      goalButton.hidden = owned;
      goalButton.dataset.car = spec.id;
      goalButton.disabled = this.career.programs.targetCarId === spec.id;
      goalButton.textContent = goalButton.disabled ? 'Твоя цель покупки ✓' : 'Сделать целью покупки';
    }
    const garageSetup=activeSetup(this.career,spec);
    const tuned = tuneCarSpec(spec, garageSetup.installed);
    const predicted=forecast(tuned,garageSetup);
    const classification = vehicleClassification(tuned, garageSetup);
    $('car-name').textContent = spec.name;
    $('car-class').textContent = `${spec.klass} · CLASS ${classification.classId} / ${classification.rating} PR · ${PAINT_NAMES[this.s.paints[spec.id] | 0]}${owned ? ` · мастерство ${carMasteryLevel(this.career.mastery[spec.id]?.xp || 0)}` : ''}`;
    $('car-blurb').textContent = spec.blurb;
    const infoKicker = $('garage-info-kicker');
    if (infoKicker) infoKicker.textContent = market ? `МОДЕЛЬ ${String(CAR_CATALOG.findIndex((entry) => entry.id === spec.id) + 1).padStart(2, '0')} / FACTORY SERIES` : 'ТВОЙ БОЛИД';
    const marketStatus = $('garage-market-status');
    if (marketStatus) {
      marketStatus.hidden = !market;
      marketStatus.textContent = owned ? 'В ВАШЕЙ КОЛЛЕКЦИИ'
        : catalog.canBuy ? 'ДОСТУПЕН К ПОКУПКЕ'
          : catalog.missingXp > 0 ? `ОТКРОЕТСЯ НА РАНГЕ ${catalog.level}`
            : `НУЖНО ЕЩЁ ${formatCredits(catalog.missingCredits)}`;
      marketStatus.dataset.state = owned ? 'owned' : catalog.canBuy ? 'available' : 'locked';
    }

    const p = tuned.phys;
    const stats = [
      ['Расчётная скорость', tuned.stats.speed, `≈${predicted.topKmh.toFixed(0)}`, 'км/ч'],
      ['Мощность', tuned.stats.accel, predicted.powerKw.toFixed(0), 'кВт'],
      ['Сцепление', tuned.stats.grip, `${((p.grip * 2.05) / 9.81).toFixed(2)} g`],
      ['Тормоза', tuned.stats.brake, `${p.brake.toFixed(1)} м/с²`],
      ['Занос', tuned.stats.drift, p.drift > 0.7 ? 'король' : p.drift > 0.55 ? 'охотно' : 'держится'],
    ];
    $('car-stats').innerHTML = stats
      .map(([label, v, note, unit]) => `<div class="stat${unit ? ' stat-major' : ''}"><span>${label}</span><i aria-hidden="true" style="--v:${clamp(v, 0, 100)}%"></i><b>${note}${unit ? ` <small>${unit}</small>` : ''}</b></div>`)
      .join('');

    $('car-nums').innerHTML = [
      ['Масса', `${Math.round(1180 * p.mass)} кг`],
      ['База', `${p.wb.toFixed(2)} м`],
      ['Руль', `${p.steer}°`],
      ['Вне трассы', p.offroad > 0.6 ? 'терпимо' : p.offroad > 0.4 ? 'штраф' : 'боль'],
      ['Привод', predicted.model.drive],
      ['Двигатель', predicted.model.electric ? 'Электро' : predicted.model.turbo ? 'Турбо' : 'Атмосферный'],
      ['Цвет', hex.toUpperCase()],
    ]
      .map(([k, v]) => `<span>${k}: <b>${v}</b></span>`)
      .join('');

    if ($('car-compare')) {
      const current = specById(this.s.car), setup = activeSetup(this.career,current);
      const reference = forecast(tuneCarSpec(current,setup.installed),setup);
      const cells = [['Расчётная скорость',predicted.topKmh,reference.topKmh,'км/ч'],['Мощность',predicted.powerKw,reference.powerKw,'кВт'],['Масса',predicted.mass,reference.mass,'кг']];
      $('garage-compare').hidden = spec.id === current.id;
      $('car-compare').innerHTML = '<p>Текущая машина: ' + current.name + '</p><div class="apex-compare-grid">' +
        cells.map(([label,a,b,unit]) => {
          const delta = Math.round(a-b);
          return '<span>' + label + '</span><b>' + Math.round(b) + ' → ' + Math.round(a) + ' ' + unit + '</b><small>' +
            (delta > 0 ? '+' : '') + delta + '</small>';
        }).join('') + '</div>';
    }
    const note = $('car-career-note');
    const leagueIndex = Math.max(0, LEAGUES.findIndex((league) => league.id === (this.career.leagueProgress?.unlockedLeague || 'rookie')));
    const eligibleSeries = CAREER_EVENTS.filter((event) =>
      LEAGUES.findIndex((league) => league.id === event.leagueId) <= leagueIndex
      && inspectLeagueEntry(tuned, garageSetup, this.career.upgrades[spec.id], event).ok)
      .slice(0, 4).map((event) => event.title);
    const pendingEvent = CAREER_EVENTS.find((event) => event.id === this.pendingLeagueEntryEventId);
    const pendingInspection = pendingEvent ? this.inspectCarForEvent(spec, pendingEvent) : null;
    const pendingClassFailure = pendingInspection ? this.hasLeagueClassFailure(pendingInspection) : false;
    const entryStatus = $('garage-entry-status');
    if (entryStatus) {
      entryStatus.hidden = !pendingEvent;
      if (pendingEvent) {
        entryStatus.className = `garage-entry-status ${pendingClassFailure ? 'blocked' : 'allowed'}`;
        entryStatus.setAttribute('role', pendingClassFailure ? 'alert' : 'status');
        const reasons = pendingClassFailure
          ? entryReasons(pendingInspection).filter((reason) => ['Спортивный класс:', 'Монокубок:'].some((name) => reason.startsWith(name))).map(escapeHtml).join('<br>')
          : 'Нажми «Выбрать для чемпионата», чтобы продолжить подготовку заезда.';
        entryStatus.innerHTML = `<b>${pendingClassFailure ? 'МАШИНА НЕ ДОПУЩЕНА · ВЫБОР ЗАБЛОКИРОВАН' : 'МАШИНА ДОПУЩЕНА · МОЖНО ПРОДОЛЖИТЬ'}</b><span>Этап: ${escapeHtml(pendingEvent.title)}</span><small>${reasons}</small>`;
      }
    }
    const technicalSummary = `<div class="garage-league-note"><b>ЛИГОВЫЙ ДОПУСК · CLASS ${classification.classId} · ${classification.rating} PR</b><small>${eligibleSeries.length ? `Подходящие открытые серии: ${eligibleSeries.map(escapeHtml).join(' · ')}` : 'Сейчас нет открытой серии для этой конфигурации.'}</small><small>PR — игровой расчёт по характеристикам и настройкам, не замер времени круга.</small></div>`;
    const primary = $('car-primary-action');
    if (primary) {
      primary.dataset.car = spec.id;
      primary.dataset.price = String(catalog.price);
    }
    const paint = document.querySelector('#screen-garage [data-action="paint"]');
    const raceNow = document.querySelector('#screen-garage [data-action="race-now"]');
    if (!owned) {
      const rankText = catalog.missingXp ? `Откроется на ранге ${catalog.level}` : `Требование по рангу выполнено · ур. ${catalog.playerLevel}`;
      note.innerHTML = technicalSummary + `<div class="garage-unlock-header"><b>${formatCredits(catalog.price)}</b><span>${rankText}</span></div><small>На счету: ${formatCredits(this.career.credits)}. ${catalog.missingCredits ? `До покупки не хватает ${formatCredits(catalog.missingCredits)}.` : 'Кредитов достаточно.'}</small>${catalog.missingXp ? `<small>До нужного ранга ещё ${Math.ceil(catalog.missingXp).toLocaleString('ru-RU')} XP.</small>` : ''}`;
      if (primary) {
        primary.hidden = false;
        primary.dataset.action = 'buy-car';
        primary.textContent = pendingClassFailure ? 'Не допущена к этапу' : pendingEvent && catalog.canBuy ? `Купить и выбрать · ${formatCredits(catalog.price)}` : catalog.canBuy ? `Купить · ${formatCredits(catalog.price)}` : catalog.missingXp ? `Откроется · ур. ${catalog.level}` : `Нужно ${formatCredits(catalog.missingCredits)}`;
        primary.disabled = !catalog.canBuy || pendingClassFailure;
      }
      paint?.classList.add('hidden');
      if (raceNow) raceNow.disabled = true;
    } else {
      const mastery = this.career.mastery[spec.id] || { xp: 0, races: 0, claimedMilestones: [] };
      const masteryTrack = carMasteryProgress(mastery.xp);
      const nextMilestone = CAR_MASTERY_REWARDS.find((reward) => !mastery.claimedMilestones?.includes(reward.level));
      const dragRecord = this.career.dragRecords?.[spec.id] || 0;
      note.innerHTML = technicalSummary + (market
        ? `<div class="garage-market-owned"><span>КОЛЛЕКЦИЯ ПИЛОТА</span><b>Этот автомобиль уже ваш</b></div><small>Выберите машину, чтобы подготовить её к заезду. Настройки, улучшения и цвет доступны в гараже.</small>`
        : `<div class="mastery-summary"><b>Мастерство · ур. ${masteryTrack.level}</b><span>${Math.floor(mastery.xp - masteryTrack.current)} / ${masteryTrack.next - masteryTrack.current} XP до следующего уровня</span></div>
        <div class="mastery-track"><i style="--mastery:${Math.round(masteryTrack.progress * 100)}%"></i></div>
        <small>${mastery.races} заездов на машине · ${nextMilestone ? `следующий рубеж: ур. ${nextMilestone.level} — ${nextMilestone.title}, +${formatCredits(nextMilestone.credits)} и +${nextMilestone.xp} XP` : 'все рубежи мастерства пройдены'}.</small>
        <small>${dragRecord ? `Лучший драг на этой машине: ${formatLapTime(dragRecord)}.` : 'Рекорд четверти мили на этой машине ещё не установлен.'}</small>
        <small>${formatCredits(this.career.credits)} на счету. После покупки установи пакет в инженерной мастерской. Регулировки бесплатны.</small>`);
      if (primary) {
        primary.dataset.action = 'select-car';
        primary.textContent = pendingClassFailure ? 'Не допущена к этапу' : pendingEvent
          ? (this.s.car === spec.id ? 'Продолжить чемпионат' : 'Выбрать для чемпионата')
          : market ? 'Выбрать этот автомобиль' : 'Выбрать машину';
        primary.hidden = !pendingEvent && this.s.car === spec.id;
        primary.disabled = pendingClassFailure || (!pendingEvent && this.s.car === spec.id);
      }
      paint?.classList.remove('hidden');
      if (raceNow) {
        raceNow.disabled = Boolean(pendingEvent);
        raceNow.title = pendingEvent ? 'Сначала подтверди подходящую машину для этапа' : '';
      }
    }
    if ($('garage-tabs')) {
      $('upgrade-panel').hidden = this.garageView !== 'parts';
      if (raceNow) raceNow.hidden = !owned || market;
    }
    this.filterGarage();
    this.renderUpgradePanel(spec.id, owned);
    if($('open-workshop')) {
      $('open-workshop').disabled=!owned;
      $('open-workshop').hidden = market;
    }
    if (paint) paint.hidden = market || !owned;

    this.syncPreviewCar();
    this.syncSummaries();
  }

  renderUpgradePanel(carId, owned) {
    const panel = $('upgrade-panel');
    if (!panel) return;
    const installedParts = activeSetup(this.career, specById(carId)).installed;
    panel.innerHTML = '<p class="upgrade-price-note">Цена зависит от характеристик машины, назначения пакета и его уровня. Для более быстрых и требовательных автомобилей подготовка обходится дороже.</p>' + UPGRADE_PARTS.map((part) => {
      const level = upgradeLevel(this.career, carId, part.id);
      const cost = upgradeCost(part, level, carId);
      const maxed = level >= 3;
      const canBuy = owned && !maxed && this.career.credits >= cost;
      const installed = installedParts[part.id];
      const text = !owned ? 'Сначала открой машину' : maxed ? 'Куплены все уровни' : canBuy ? `Купить уровень ${level+1} · ${formatCredits(cost)}` : `Нужно ещё ${formatCredits(cost - this.career.credits)}`;
      const effect = installed ? `Установлено · ${part.effects[installed - 1]}` : 'Установлен заводской пакет';
      const next = maxed ? 'Установка в мастерской' : part.effects[level];
      const priceLine = maxed ? '' : '<div class="upgrade-price-line"><span>Цена следующего уровня</span><b>' + formatCredits(cost) + ' CR</b></div>';
      return `<article class="upgrade-card">
        <div class="upgrade-card-head"><span aria-hidden="true">${part.icon}</span><b>${part.name}</b><strong aria-label="Куплено ${level} из 3">${level}/3</strong></div>
        ${priceLine}
        <small>${effect}</small>
        <div class="upgrade-effect">${maxed ? '' : '<span>Следующий уровень</span>'}<b>${next}</b></div>
        <div class="upgrade-levels" aria-label="Уровень ${level} из 3">${[1, 2, 3].map((n) => `<i class="${n <= level ? 'on' : ''}"></i>`).join('')}</div>
        <button class="btn ${canBuy ? 'ghost' : ''}" data-action="upgrade-car" data-part="${part.id}" ${canBuy ? '' : 'disabled'}>${text}</button>
      </article>`;
    }).join('');
  }

  cyclePaint() {
    if (!this.career.ownedCars.includes(this.viewed.id)) return;
    const k = ((this.s.paints[this.viewed.id] | 0) + 1) % PAINTS.length;
    this.s.paints[this.viewed.id] = k;
    saveSettings(this.s);
    if (this.viewed.id === this.s.car && this.race) {
      this.race.applySettings({ carColor: playerColor(this.s, this.viewed) });
    }
    this.refreshGarage();
  }

  pickCar(id) {
    if (!this.career.ownedCars.includes(id)) return false;
    const pendingEvent = CAREER_EVENTS.find((event) => event.id === this.pendingLeagueEntryEventId);
    if (pendingEvent) {
      const candidate = specById(id);
      const inspection = this.inspectCarForEvent(candidate, pendingEvent);
      if (this.hasLeagueClassFailure(inspection)) {
        this.showLeagueEntryBlocked(pendingEvent, inspection, { openGarage: false, carId: id, previewCarId: id });
        return false;
      }
    }
    const continueEventId = pendingEvent?.id || '';
    if (this.pendingLeagueEntryEventId && !pendingEvent) this.pendingLeagueEntryEventId = '';
    this.cancelEnginePreview();
    if (id !== this.s.car) {
      this.s.car = id;
      saveSettings(this.s);
      this.viewed = specById(id);
      if (this.race) this.race.applySettings(this.raceSettings());
    }
    this.syncSummaries();
    this.refreshGarage();
    if (continueEventId) {
      this.pendingLeagueEntryEventId = '';
      this.startCareerEvent(continueEventId);
    }
    return true;
  }

  async confirmCarPurchase(id) {
    const item = carPurchaseStatus(this.career,id);
    if (!item.canBuy) return;
    const pendingEvent = CAREER_EVENTS.find((event) => event.id === this.pendingLeagueEntryEventId);
    if (pendingEvent) {
      const inspection = this.inspectCarForEvent(specById(id), pendingEvent);
      if (this.hasLeagueClassFailure(inspection)) {
        this.showLeagueEntryBlocked(pendingEvent, inspection, { openGarage: false, carId: id, previewCarId: id });
        return;
      }
    }
    const name = specById(id).name;
    const message = 'Цена ' + formatCredits(item.price) + '. После покупки останется ' +
      formatCredits(this.career.credits-item.price) + '. Машина будет выбрана в гараже.';
    if (!await confirmAction({title:'Купить ' + name + '?',message,accept:'Купить машину'})) return;
    if (this.buyCar(id)) notify(name + ' куплен и выбран', 'success');
    else notify('Условия покупки изменились. Проверьте ранг и баланс.', 'error');
  }

  async confirmUpgradePurchase(carId, partId) {
    const part = UPGRADE_PARTS.find(item => item.id === partId);
    const level = upgradeLevel(this.career,carId,partId);
    if (!part || level >= 3 || !this.career.ownedCars.includes(carId)) return;
    const cost = upgradeCost(part, level, carId);
    if (this.career.credits < cost) return;
    const message = 'Цена ' + formatCredits(cost) + '. Остаток ' + formatCredits(this.career.credits-cost) +
      '. Купленный пакет можно установить в мастерской.';
    if (!await confirmAction({title:part.name + ' · уровень ' + (level+1),message,accept:'Купить пакет'})) return;
    if (this.buyUpgrade(carId,partId)) notify('Пакет куплен. Установка доступна в тюнинге.', 'success');
    else notify('Условия покупки изменились. Проверьте баланс.', 'error');
  }

  buyCar(id) {
    const pendingEvent = CAREER_EVENTS.find((event) => event.id === this.pendingLeagueEntryEventId);
    if (pendingEvent) {
      const inspection = this.inspectCarForEvent(specById(id), pendingEvent);
      if (this.hasLeagueClassFailure(inspection)) {
        this.showLeagueEntryBlocked(pendingEvent, inspection, { openGarage: false, carId: id, previewCarId: id });
        return false;
      }
    }
    const continueEventId = pendingEvent?.id || '';
    if (!purchaseCareerCar(this.career, id)) return false;
    saveCareer(this.career);
    this.s.car = id;
    saveSettings(this.s);
    this.viewed = specById(id);
    this.race?.applySettings(this.raceSettings());
    this.sfx('select');
    this.renderCareer();
    this.refreshGarage();
    if (continueEventId) {
      this.pendingLeagueEntryEventId = '';
      this.startCareerEvent(continueEventId);
    }
    return true;
  }

  buyUpgrade(carId, partId) {
    if (!this.career.ownedCars.includes(carId)) return false;
    const part = UPGRADE_PARTS.find((item) => item.id === partId);
    if (!part) return false;
    const level = upgradeLevel(this.career, carId, partId);
    const cost = upgradeCost(part, level, carId);
    if (level >= 3 || this.career.credits < cost) return false;
    this.career.workshop??={};
    this.career.workshop[carId]??={active:activeSetup(this.career,specById(carId)),saved:[]};
    this.career.credits -= cost;
    this.career.upgrades[carId][partId] = level + 1;
    saveCareer(this.career);
    if (carId === this.s.car && !this.netRace) this.race?.applySettings(this.raceSettings());
    this.sfx('select');
    this.renderCareer();
    this.refreshGarage();
    return true;
  }

  // ---------------------------------------------------------------- results
  fillResults() {
    if(this.sessionKind)return;
    if(this.workshop?.lock){this.workshop.lock=null;this.workshop.grid=null;}
    const race = this.race;
    if (!race) return;
    const isDrag = race.settings.mode === 'drag';
    const guest = this.netRace?.role === 'client';
    const again = document.querySelector('#screen-results [data-action="restart"]');
    const leave = document.querySelector('#screen-results [data-action="quit"]');
    if (again) again.hidden = guest;
    if (leave) leave.textContent = guest ? 'В комнату' : 'В меню';
    const rows = race.standingRows();
    const body = $('results-body');
    if (body) {
      body.innerHTML = rows
        .map(
          (r, i) => `<tr class="${r.isPlayer ? 'me' : ''}">
            <td>${i + 1}</td>
            <td><span class="chip-color" style="background:${r.colorCss}"></span>${escapeHtml(r.name)}${r.isPlayer && r.name!=='Вы'?' <span class="driver-mark">Вы</span>':''}<small class="mobile-result-detail">${escapeHtml(r.carTxt)}</small></td>
            <td>${escapeHtml(r.carTxt)}</td>
            <td>${escapeHtml(r.gapTxt)}<small class="mobile-result-detail">${isDrag ? 'Скорость ' : 'Лучший круг '}${escapeHtml(r.bestTxt)}</small></td>
            <td>${escapeHtml(r.bestTxt)}</td>
          </tr>`
        )
        .join('');
    }
    const p = race.player;
    const field = race.cars.length;
    if (p?.local && p.finished && this.rewardedCareerSessionId !== race.raceSessionId) {
      const stats = race.sessionStats || {};
      const progressBefore = captureProgress(this.career);
      this.lastCareerReward = recordCareerRace(this.career, {
        carId: p.spec.id,
        mode: race.settings.mode || 'circuit',
        trackId: race.track.id,
        position: p.position,
        participants: field,
        laps: race.laps,
        difficulty: race.settings.difficulty,
        opponents: Math.min(8, Math.max(0, race.cars.length - 1)),
        bestLapMs: p.bestLap,
        topSpeedKmh: stats.topSpeedKmh,
        offTrackSeconds: stats.offTrackSeconds,
        collisions: stats.collisions,
        resets: stats.resets,
        driftSeconds: stats.driftSeconds,
        dragTimeMs: p.dragTimeMs,
        falseStart: p.falseStart,
        distanceKm: (stats.distanceMeters || 0) / 1000,
        eventId: race.settings.careerEventId,
        rewardScale: race.settings.careerRewardScale,
      });
      this.rewardedCareerSessionId = race.raceSessionId;
      if (this.lastCareerReward) {
        this.lastCareerReward.progression = raceProgression(progressBefore, captureProgress(this.career), this.lastCareerReward);
        saveCareer(this.career);
        this.syncSummaries();
      }
    }
    const podium = p?.position > 0 && p.position <= 3 && field >= 3;
    $('results-title').textContent = p?.position === 1 ? 'Победа' : podium ? 'Подиум' : 'Финиш';
    $('screen-results').dataset.finish = p?.position === 1 ? 'win' : podium ? 'podium' : 'finish';
    $('result-position').textContent = p?.position > 0 ? `P${p.position}` : '—';
    $('result-context').textContent = p ? `${p.spec.name} · ${race.track.name}` : '';
    const headings = document.querySelectorAll('#screen-results thead th');
    if (headings[3]) headings[3].textContent = isDrag ? 'Время / отрыв' : 'Итог';
    if (headings[4]) headings[4].textContent = isDrag ? 'Скорость' : 'Лучший круг';
    const summary = $('results-summary');
    if (summary && p) {
      summary.innerHTML =
        (isDrag
          ? `<p class="result-finish-meta">${p.position}-е место из ${field} · 402,336 м</p>` +
            `<div class="result-metrics"><div><span>Время заезда</span><b>${formatLapTime(p.dragTimeMs || p.finishTime)}</b></div><div><span>Скорость на финише</span><b>${Math.round(p.dragTrapSpeedKmh || 0)} км/ч</b></div></div>` +
            `<p class="result-rules">${p.falseStart ? 'Фальстарт · штраф +1,000 с' : 'Чистый старт'} · соперников: ${race.cars.length - 1}</p>`
          : `<p class="result-finish-meta">${p.position}-е место из ${field} · ${race.laps} ${pluralRu(race.laps, ['круг', 'круга', 'кругов'])}</p>` +
            `<div class="result-metrics"><div><span>Общее время</span><b>${formatLapTime(p.finishTime)}</b></div><div><span>Лучший круг</span><b>${formatLapTime(p.bestLap)}</b></div></div>` +
            `<p class="result-rules">${DIFF_LABELS[race.settings.difficulty] || DIFF_LABELS.normal} · соперников: ${Math.max(0, race.cars.length - 1)}</p>`);
    }
    const reward = this.rewardedCareerSessionId === race.raceSessionId ? this.lastCareerReward : null;
    const rewardBox = $('results-career');
    if (rewardBox) {
      // Other drivers may finish after our local results opened. Refresh their rows above,
      // but keep this race's running reward sequence and its original before/after snapshot.
      if (reward && this.current === 'results' && this.pendingRecap?.sessionId === race.raceSessionId) return;
      this.motion.finish();
      this.pendingRecap = null;
      rewardBox.classList.toggle('hidden', !reward);
      if (reward) {
        const contractNames = reward.claimedContracts.map((contract) => contract.title).join(' · ');
        const details = [
          reward.newPersonalBest ? 'Новый личный рекорд круга' : '',
          reward.newDragRecord ? 'Новый рекорд четверти мили' : '',
          reward.eventFirstClear ? 'Этап серии пройден впервые — бонус выдан' : '',
          reward.clean ? 'Чистый заезд' : '',
          contractNames ? `Контракты: ${contractNames}` : '',
          ...reward.masteryRewards.map((milestone) => `Мастерство машины: ${milestone.title}`),
          ...(reward.programAwards || []).map(award => `${award.title}: +${formatCredits(award.credits)} / +${award.xp} XP`),
          reward.level > reward.previousLevel ? `Новый ранг пилота: ${reward.level}` : '',
        ].filter(Boolean).join(' · ');
        const feedback = reward.leagueFeedback || { reason: reward.eventId ? 'unknown' : 'free-race', leagueId: reward.leagueAward?.leagueId || '' };
        const currentLeagueId = this.career.leagueProgress?.unlockedLeague || 'rookie';
        const currentProgress = leaguePromotionProgress(this.career, currentLeagueId);
        const currentLeague = currentProgress.league;
        const nextLeague = LEAGUES[LEAGUES.findIndex((item) => item.id === currentLeague.id) + 1];
        const eventLeague = LEAGUES.find((item) => item.id === feedback.leagueId);
        let ratingMessage = '';
        let ratingState = 'zero';
        if (feedback.reason === 'free-race') {
          ratingMessage = 'Это свободный заезд, а не чемпионат лиги. Он даёт кредиты и опыт, но не рейтинг. Чтобы продвигаться, открой «Карьера → Лиги» и запусти этап с кнопки в карточке чемпионата.';
        } else if (feedback.reason === 'goal-not-met') {
          ratingMessage = `Начислено 0 рейтинга: цель этапа не выполнена. Нужно не менее ${feedback.requiredDriftSeconds} секунд контролируемого заноса; в этом заезде — ${Number(feedback.actualDriftSeconds || 0).toFixed(1).replace('.', ',')} с.`;
        } else if (feedback.reason === 'best-not-improved') {
          ratingMessage = `Новых очков нет: за этот этап уже зачтён лучший результат P${feedback.bestPosition || feedback.previousBestPosition} и ${feedback.previousBestRating} рейтинга. Повтор засчитывает только улучшение; одинаковый или более слабый результат не фармит рейтинг.`;
        } else if (feedback.eligible) {
          ratingState = 'awarded';
          ratingMessage = `Зачислено: +${feedback.pointsAdded} очков этапа и +${feedback.ratingAdded} рейтинга ${eventLeague ? `в лигу ${eventLeague.name}` : ''}. Очки этапа и рейтинг лиги — разные счётчики; повышение зависит от рейтинга, подиумов и победы в контрольном этапе.`;
          if (reward.leaguePromotion) ratingMessage += ` Повышение выполнено: ${reward.leaguePromotion.from} → ${reward.leaguePromotion.name}.`;
        } else {
          ratingMessage = 'Не удалось определить начисление рейтинга. Проверь этап в разделе карьеры.';
        }
        if (feedback.eligible && !reward.leaguePromotion && feedback.leagueId !== currentLeague.id) {
          ratingMessage += ` Этот результат относится к лиге ${eventLeague?.name || feedback.leagueId}; текущий прогресс ${currentLeague.name} от него не меняется.`;
        }
        const promotionStatus = currentLeague.id === 'apex-elite'
          ? `<div class="results-league-current"><b>Текущая лига: ${currentLeague.name}</b><span>Финальная серия открыта.</span></div>`
          : `<div class="results-league-current"><b>До ${nextLeague?.name || 'следующей лиги'}</b><span>Рейтинг: ${currentProgress.points}/${currentLeague.promotionPoints}${currentProgress.remainingPoints ? ` · ещё ${currentProgress.remainingPoints}` : ' · готово'} · Подиумы: ${currentProgress.podiums}/${currentLeague.promotionPodiums}${currentProgress.remainingPodiums ? ` · ещё ${currentProgress.remainingPodiums}` : ' · готово'} · Контрольная победа: ${currentProgress.trialWon ? 'есть' : `нужна (${escapeHtml(CAREER_EVENTS.find((item) => item.id === currentLeague.promotionEvent)?.title || 'этап')})`}</span></div>`;
        const promotionCard = `<section class="results-league-status ${ratingState}" role="status"><div class="results-league-status-head"><b>ЛИГОВЫЙ РЕЙТИНГ</b><strong>${feedback.eligible ? `+${feedback.ratingAdded || 0}` : '0'} РЕЙТИНГА</strong></div><p>${ratingMessage}</p>${promotionStatus}<button type="button" class="results-league-link" data-action="career">Открыть карьеру и выбрать чемпионат ↗</button></section>`;
        const model = reward.progression;
        rewardBox.innerHTML = renderRaceRecap(model, reward, `<p class="recap-bonus-details">За позицию, сложность, дистанцию и чистое пилотирование.${details ? ` ${details}.` : ''}${reward.dragRecordMs ? ` Рекорд ${formatLapTime(reward.dragRecordMs)}.` : ''}</p>${promotionCard}`);
        this.pendingRecap = { model, sessionId: race.raceSessionId };
        // Render exact saved values before the screen opens; animate once on entry.
        if (this.current === 'results') this.playResultProgress();
        else presentRaceRecap(rewardBox, model, this.motion, false);
      } else {
        rewardBox.textContent = '';
      }
    }
  }
}
