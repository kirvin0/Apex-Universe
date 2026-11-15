import { validateSetup } from './tuning.js';
import { CAR_SPECS, specById } from './cars.js';
import { TrackData, trackById } from './track.js';
import { createPrograms, normalizePrograms, recordPrograms } from './career-programs.js';
import { normalizeOwnedComponents } from './engineering-market.js';

/** Versioned, local-first progression data. New content should be added through these registries. */
export const CAREER_KEY = 'apex-gp-career-v1';
export const CAREER_VERSION = 10;
const safeInteger = (value, max = 1_000_000_000_000) => Number.isFinite(Number(value)) ? Math.max(0, Math.min(max, Math.floor(Number(value)))) : 0;

export const LEAGUES = [
  { id: 'rookie', name: 'Rookie', title: 'Начальная гоночная школа', ai: 'easy', promotionPoints: 31, promotionPodiums: 2, promotionEvent: 'club-sprint', ratingMultiplier: 1 },
  { id: 'bronze', name: 'Bronze', title: 'Клубные соревнования', ai: 'normal', promotionPoints: 41, promotionPodiums: 2, promotionEvent: 'apex-cup', ratingMultiplier: 1.1 },
  { id: 'silver', name: 'Silver', title: 'Серьёзный любительский автоспорт', ai: 'hard', promotionPoints: 42, promotionPodiums: 2, promotionEvent: 'port-cup', ratingMultiplier: 1.2 },
  { id: 'gold', name: 'Gold', title: 'Профессиональные гонки', ai: 'hard', promotionPoints: 46, promotionPodiums: 2, promotionEvent: 'endurance', ratingMultiplier: 1.3 },
  { id: 'apex-elite', name: 'APEX Elite', title: 'Высшая лига APEX Grand Prix', ai: 'insane', promotionPoints: 0, promotionPodiums: 0, promotionEvent: '', ratingMultiplier: 1.35 },
];
export const CHAMPIONSHIP_POINTS = [16, 12, 10, 8, 6, 4, 3, 2];
const LEAGUE_IDS = LEAGUES.map((league) => league.id);
const leagueById = (id) => LEAGUES.find((league) => league.id === id) || LEAGUES[0];
const leagueIndex = (id) => Math.max(0, LEAGUE_IDS.indexOf(id));

export function createLeagueProgress(unlockedLeague = 'rookie') {
  const unlocked = LEAGUE_IDS.includes(unlockedLeague) ? unlockedLeague : 'rookie';
  return {
    unlockedLeague: unlocked,
    ratingByLeague: Object.fromEntries(LEAGUE_IDS.map((id) => [id, 0])),
    championshipPointsByLeague: Object.fromEntries(LEAGUE_IDS.map((id) => [id, 0])),
    podiumsByLeague: Object.fromEntries(LEAGUE_IDS.map((id) => [id, 0])),
    bestEventPoints: {},
    bestEventRatingPoints: {},
    bestPositionByEvent: {},
  };
}

export const CAR_MASTERY_REWARDS = [
  { level: 2, credits: 350, xp: 100, title: 'Пилот машины' },
  { level: 4, credits: 850, xp: 220, title: 'Мастер машины' },
  { level: 6, credits: 1800, xp: 450, title: 'Легенда машины' },
];

export const CAR_CATALOG = [
  { id: 'aurora', price: 0, level: 1, starter: true },
  { id: 'veloce', price: 4500, level: 3 },
  { id: 'nord', price: 8000, level: 4 },
  { id: 'kerbside', price: 11000, level: 5 },
  { id: 'tempest', price: 14500, level: 6 },
  { id: 'cinder', price: 21000, level: 8 },
  { id: 'pinnacle', price: 28000, level: 10 },
  { id: 'volt', price: 36000, level: 11 },
  { id: 'stratos', price: 46000, level: 13 },
  { id: 'apex-gt', price: 58000, level: 15 },
];

export const UPGRADE_PARTS = [
  {
    id: 'engine', name: 'Силовой блок', icon: '↗',
    description: 'Тяга и максимальная скорость', costs: [500, 900, 1500],
    effects: ['+5% момента и мощности', '+10% момента и мощности', '+16% момента и мощности'],
    modifiers: [
      { phys: { base: 1.05 }, stats: { accel: 5, speed: 1 } },
      { phys: { base: 1.10 }, stats: { accel: 10, speed: 2 } },
      { phys: { base: 1.16 }, stats: { accel: 16, speed: 3 } },
    ],
  },
  {
    id: 'tyres', name: 'Гоночные шины', icon: '◉',
    description: 'Сцепление в поворотах', costs: [450, 850, 1400],
    effects: ['+4% сцепления', '+8% сцепления', '+13% сцепления'],
    modifiers: [
      { phys: { grip: 1.04 }, stats: { grip: 4 } },
      { phys: { grip: 1.08 }, stats: { grip: 8 } },
      { phys: { grip: 1.13 }, stats: { grip: 13 } },
    ],
  },
  {
    id: 'brakes', name: 'Тормозной пакет', icon: '▤',
    description: 'Тормозное усилие и контроль', costs: [400, 750, 1250],
    effects: ['+5% торможения', '+10% торможения', '+16% торможения'],
    modifiers: [
      { phys: { brake: 1.05 }, stats: { brake: 5 } },
      { phys: { brake: 1.10 }, stats: { brake: 10 } },
      { phys: { brake: 1.16 }, stats: { brake: 16 } },
    ],
  },
  {
    id: 'aero', name: 'Аэропакет', icon: '⌁',
    description: 'Прижимная сила на скорости', costs: [550, 950, 1600],
    effects: ['+15% прижимной силы', '+32% прижимной силы', '+52% прижимной силы'],
    modifiers: [
      { phys: { down: 1.15 }, stats: { grip: 2 } },
      { phys: { down: 1.32 }, stats: { grip: 4 } },
      { phys: { down: 1.52 }, stats: { grip: 6 } },
    ],
  },
];

export const CAREER_EVENTS = [
  {
    id: 'club-sprint', title: 'Клубный спринт', badge: 'ОТКРЫТЫЙ КЛАСС',
    description: 'Короткая дистанция, три соперника и борьба за чистый круг.',
    leagueId: 'rookie', allowedClasses: ['C'], regulationId: 'club', maxUpgrade: 0, pointsScale: 1, promotionTrial: true,
    trackId: 'apex-park', mode: 'circuit', laps: 2, opponents: 3, difficulty: 'easy', rewardScale: 0.9, level: 1,
  },
  {
    id: 'apex-cup', title: 'Кубок APEX', badge: 'ОСНОВНАЯ СЕРИЯ',
    description: 'Плотный пелотон. Победа требует точности и темпа.',
    leagueId: 'bronze', allowedClasses: ['C', 'B'], regulationId: 'sport', maxUpgrade: 1, pointsScale: 1, promotionTrial: true,
    trackId: 'apex-park', mode: 'circuit', laps: 3, opponents: 5, difficulty: 'normal', rewardScale: 1.2, level: 2,
  },
  {
    id: 'endurance', title: 'Гонка на выносливость', badge: 'ЭЛИТНЫЙ ЗАЕЗД',
    description: 'Пять кругов против полного поля на максимальном уровне ИИ.',
    leagueId: 'gold', allowedClasses: ['A', 'S'], regulationId: 'pro', maxUpgrade: 3, pointsScale: 1, promotionTrial: true,
    trackId: 'apex-park', mode: 'circuit', laps: 5, opponents: 7, difficulty: 'hard', rewardScale: 1.55, level: 4,
  },
  {
    id: 'sierra-climb', title: 'Сьерра-Альта: подъём', badge: 'ГОРНЫЙ ЭТАП',
    description: 'Три круга по узким связкам и высотным шпилькам.',
    leagueId: 'bronze', allowedClasses: ['C', 'B'], regulationId: 'sport', maxUpgrade: 1, pointsScale: 1,
    trackId: 'sierra-alta', mode: 'circuit', laps: 3, opponents: 4, difficulty: 'normal', rewardScale: 1.22, level: 2,
  },
  {
    id: 'port-cup', title: 'Кубок Порт Авроры', badge: 'ПРИБРЕЖНАЯ СЕРИЯ',
    description: 'Длинная прямая заканчивается тесным портовым шиканом.',
    leagueId: 'silver', allowedClasses: ['B', 'A'], regulationId: 'sport', maxUpgrade: 2, pointsScale: 1, promotionTrial: true,
    trackId: 'port-aurora', mode: 'circuit', laps: 3, opponents: 5, difficulty: 'hard', rewardScale: 1.28, level: 3,
  },
  {
    id: 'drift-invitational', title: 'Кубок контролируемого заноса', badge: 'DRIFT CHALLENGE',
    description: 'Победи соперников и проведи в заносе не меньше 18 секунд.',
    leagueId: 'rookie', allowedClasses: ['C'], regulationId: 'free', maxUpgrade: 1, pointsScale: 0.7,
    trackId: 'sierra-alta', mode: 'circuit', laps: 2, opponents: 3, difficulty: 'easy', rewardScale: 1.3, level: 4,
    driftTargetSeconds: 18,
  },
  {
    id: 'drag-open-night', title: 'Ночная лига: первый старт', badge: 'ДРАГ · ВХОДНОЙ КЛАСС',
    description: 'Тебя заметил механик ночного гаража. Победи в первой дуэли — получишь место в портовой лиге и деньги на следующую машину.',
    leagueId: 'rookie', allowedClasses: ['C'], regulationId: 'free', maxUpgrade: 0, pointsScale: 0.5,
    trackId: 'drag-strip', mode: 'drag', laps: 1, opponents: 1, difficulty: 'easy', rewardScale: 1.08, level: 1, rivalCar: 'aurora', firstWinBonus: { credits: 420, xp: 420 },
    distanceM: 402.336,
  },
  {
    id: 'drag-city-cup', title: 'Кубок портовых кварталов', badge: 'ДРАГ · ГОРОДСКАЯ СЕРИЯ',
    description: 'Чемпион порта считает твою победу случайностью. Возьми кубок у его Veloce и докажи, что первая гонка была началом серии.',
    leagueId: 'bronze', allowedClasses: ['C', 'B'], regulationId: 'free', maxUpgrade: 1, pointsScale: 0.5,
    trackId: 'drag-strip', mode: 'drag', laps: 1, opponents: 1, difficulty: 'normal', rewardScale: 1.38, level: 2, rivalCar: 'veloce', firstWinBonus: { credits: 650, xp: 350 },
    distanceM: 402.336, requiresWin: 'drag-open-night',
  },
  {
    id: 'drag-sponsor-trial', title: 'Контракт производителя', badge: 'ДРАГ · ЗАВОДСКОЙ ТЕСТ',
    description: 'Производитель зовёт на закрытый тест. Его пилот на Cinder проверит старт, чистоту переключений и скорость на финише.',
    leagueId: 'silver', allowedClasses: ['B', 'A', 'S'], regulationId: 'free', maxUpgrade: 2, pointsScale: 0.55,
    trackId: 'drag-strip', mode: 'drag', laps: 1, opponents: 1, difficulty: 'hard', rewardScale: 1.68, level: 2, rivalCar: 'cinder', firstWinBonus: { credits: 850, xp: 500 },
    distanceM: 402.336, requiresWin: 'drag-city-cup',
  },
  {
    id: 'drag-apex-final', title: 'Финал APEX Drag League', badge: 'ДРАГ · ФИНАЛЬНЫЙ ЗАЕЗД',
    description: 'Финал лиги: действующий чемпион на Apex GT-R, безумная сложность и главный приз. Победа закрепит твоё имя в таблице четверти мили.',
    leagueId: 'apex-elite', allowedClasses: ['X'], regulationId: 'free', maxUpgrade: 3, pointsScale: 0.5,
    trackId: 'drag-strip', mode: 'drag', laps: 1, opponents: 1, difficulty: 'insane', rewardScale: 2.05, level: 3, rivalCar: 'apex-gt', firstWinBonus: { credits: 1400, xp: 800 },
    distanceM: 402.336, requiresWin: 'drag-gold-cup',
  },
  {
    id: 'silver-aurora-cup', title: 'Aurora S1 · заводской кубок', badge: 'SILVER · МОНОКУБОК',
    description: 'Одинаковые заводские хэтчбеки. Результат решают траектория и стабильность, а не мощность пакетов.',
    leagueId: 'silver', allowedClasses: ['C'], monocupCar: 'aurora', regulationId: 'pro', maxUpgrade: 0, pointsScale: 1,
    trackId: 'apex-park', mode: 'circuit', laps: 3, opponents: 7, difficulty: 'hard', rewardScale: 1.35, level: 1,
  },
  {
    id: 'gold-aero-cup', title: 'Aero Track Cup', badge: 'GOLD · AERO TRACK',
    description: 'Длинный горный этап для подготовленных спортивных машин. Квалификация определяет стартовую решётку.',
    leagueId: 'gold', allowedClasses: ['A', 'S'], regulationId: 'pro', maxUpgrade: 3, pointsScale: 1,
    trackId: 'sierra-alta', mode: 'circuit', laps: 5, opponents: 7, difficulty: 'hard', rewardScale: 1.75, level: 1,
  },
  {
    id: 'elite-apex-cup', title: 'APEX Elite Championship', badge: 'APEX ELITE · ФИНАЛЬНАЯ СЕРИЯ',
    description: 'Полное поле сильнейших пилотов на трассе APEX Park. Темп зависит от решений пилота и фактических возможностей автомобиля.',
    leagueId: 'apex-elite', allowedClasses: ['S', 'X'], regulationId: 'pro', maxUpgrade: 3, pointsScale: 1,
    trackId: 'apex-park', mode: 'circuit', laps: 6, opponents: 7, difficulty: 'insane', rewardScale: 2.1, level: 1,
  },
  {
    id: 'elite-aurora-cup', title: 'APEX Elite · Aurora Cup', badge: 'APEX ELITE · МОНОКУБОК',
    description: 'Заводская Aurora S1 без пакетов. Элита возвращается к базовой машине и соревнуется мастерством.',
    leagueId: 'apex-elite', allowedClasses: ['C'], monocupCar: 'aurora', regulationId: 'pro', maxUpgrade: 0, pointsScale: 1,
    trackId: 'port-aurora', mode: 'circuit', laps: 4, opponents: 7, difficulty: 'insane', rewardScale: 1.9, level: 1,
  },
  {
    id: 'drag-gold-cup', title: 'Золотая четверть мили', badge: 'GOLD · КВАЛИФИКАЦИОННЫЙ ФИНАЛ',
    description: 'Квалификационная дуэль против заводской машины уровня Pinnacle. Стандарты класса и настройка решают исход старта.',
    leagueId: 'gold', allowedClasses: ['A', 'S', 'X'], regulationId: 'free', maxUpgrade: 3, pointsScale: 0.5,
    trackId: 'drag-strip', mode: 'drag', laps: 1, opponents: 1, difficulty: 'hard', rewardScale: 1.9, level: 1, rivalCar: 'pinnacle',
    distanceM: 402.336, requiresWin: 'drag-sponsor-trial',
  },
];

// Championship access advances in small pilot-level steps alongside league results.
export const CHAMPIONSHIP_UNLOCK_LEVELS = Object.freeze({
  'club-sprint': 1,
  'drift-invitational': 1,
  'drag-open-night': 1,
  'apex-cup': 2,
  'sierra-climb': 2,
  'drag-city-cup': 2,
  'port-cup': 4,
  'drag-sponsor-trial': 4,
  'silver-aurora-cup': 4,
  endurance: 6,
  'gold-aero-cup': 6,
  'drag-gold-cup': 6,
  'elite-apex-cup': 8,
  'elite-aurora-cup': 8,
  'drag-apex-final': 8,
});
for (const event of CAREER_EVENTS) {
  event.unlockLevel = CHAMPIONSHIP_UNLOCK_LEVELS[event.id] || event.level || 1;
  const bonus = [{credits:350,xp:160},{credits:650,xp:220},{credits:1000,xp:280},{credits:1400,xp:360},{credits:2200,xp:480}][leagueIndex(event.leagueId)];
  event.firstWinBonus ||= { ...bonus };
}

export const DAILY_CONTRACTS = [
  { id: 'finish', title: 'До самого флага', text: 'Завершить любой заезд', credits: 220, xp: 70, condition: () => true },
  { id: 'podium', title: 'Подиум', text: 'Финишировать в тройке лидеров', credits: 300, xp: 90, condition: (result) => result.position <= 3 },
  { id: 'win', title: 'Первая позиция', text: 'Выиграть гонку', credits: 420, xp: 120, condition: (result) => result.position === 1 },
  { id: 'clean', title: 'Чистая линия', text: 'Финишировать без сброса, фальстарта и столкновений', credits: 360, xp: 110, condition: (result) => !result.resets && !result.falseStart && !result.collisions && (Number(result.offTrackSeconds) || 0) <= 12 },
  { id: 'drift', title: 'Угол атаки', text: 'Набрать 8 секунд в контролируемом заносе', credits: 280, xp: 85, condition: (result) => (Number(result.driftSeconds) || 0) >= 8 },
  { id: 'speed', title: 'На пределе', text: 'Разогнаться до 180 км/ч', credits: 260, xp: 80, condition: (result) => (Number(result.topSpeedKmh) || 0) >= 180 },
  { id: 'personal-best', title: 'Твой рекорд', text: 'Побить личное время круга на этой машине', credits: 320, xp: 95, condition: (result, personalBest) => result.mode !== 'drag' && personalBest },
  { id: 'drag-finish', title: 'На четверть мили', text: 'Завершить драг-заезд', credits: 300, xp: 95, condition: (result) => result.mode === 'drag' && !result.falseStart },
  { id: 'drag-record', title: 'Идеальный старт', text: 'Установить личный рекорд на драг-полосе', credits: 360, xp: 110, condition: (_result, _personalBest, newDragRecord) => newDragRecord },
  { id: 'new-track', title: 'Новая территория', text: 'Финишировать на Sierra Alta или Port Aurora', credits: 300, xp: 95, condition: (result) => ['sierra-alta', 'port-aurora'].includes(result.trackId) && result.mode !== 'drag' },
];

const STARTER_CARS = CAR_CATALOG.filter((car) => car.starter).map((car) => car.id);
const ALL_CARS = CAR_SPECS.map((car) => car.id);
const DIFFICULTY_REWARD = { easy: 0.75, normal: 1, hard: 1.25, insane: 1.55 };
const PLACE_CREDITS = [360, 270, 215, 170, 140, 115, 95, 75];
const PLACE_XP = [105, 75, 55, 40, 30, 22, 16, 12];

export function careerLevel(xp = 0) {
  let level = 1;
  while (level < 99 && xp >= xpForLevel(level + 1)) level++;
  return level;
}

export function xpForLevel(level) {
  const n = Math.max(0, Math.floor(level) - 1);
  return 180 * n + 100 * n * n;
}

/** Garage rendering and the purchase transaction use the same current catalog entry. */
export function carPurchaseStatus(profile, carId) {
  const entry = CAR_CATALOG.find((car) => car.id === carId);
  if (!entry) return null;
  const owned = profile.ownedCars.includes(carId);
  const playerLevel = careerLevel(profile.xp);
  const missingCredits = Math.max(0, entry.price - profile.credits);
  const missingXp = Math.max(0, xpForLevel(entry.level) - profile.xp);
  return { ...entry, owned, playerLevel, missingCredits, missingXp, canBuy: !owned && missingCredits === 0 && missingXp === 0 };
}

export function purchaseCareerCar(profile, carId) {
  const status = carPurchaseStatus(profile, carId);
  if (!status?.canBuy) return false;
  profile.credits -= status.price;
  profile.ownedCars.push(status.id);
  if (profile.programs?.targetCarId === status.id) profile.programs.targetCarId = '';
  return true;
}

export function xpIntoLevel(xp = 0) {
  const level = careerLevel(xp);
  const current = xpForLevel(level);
  const next = xpForLevel(level + 1);
  return { level, current, next, progress: Math.min(1, (xp - current) / Math.max(1, next - current)) };
}

export function carMasteryLevel(xp = 0) {
  return 1 + Math.floor(Math.sqrt(Math.max(0, xp) / 320));
}

export function carMasteryProgress(xp = 0) {
  const level = carMasteryLevel(xp);
  const current = 320 * (level - 1) ** 2;
  const next = 320 * level ** 2;
  return { level, current, next, progress: Math.min(1, (xp - current) / Math.max(1, next - current)) };
}

const CAREER_MIGRATIONS = {
  1: (old) => ({
    ...old,
    version: 2,
    mastery: Object.fromEntries(Object.entries(old.mastery || {}).map(([id, entry]) => [id, {
      ...entry,
      // Normalize the old mastery shape while retaining existing claimed milestones.
      claimedMilestones: CAR_MASTERY_REWARDS
        .filter((reward) => reward.level <= carMasteryLevel(Number(entry?.xp) || 0))
        .map((reward) => reward.level),
    }])),
  }),
  2: (old) => ({
    ...old,
    version: 3,
    // Keep prior records intact when introducing new profile fields.
    dragRecords: old.dragRecords && typeof old.dragRecords === 'object' ? old.dragRecords : {},
  }),
  3: (old) => ({...old,version:4}),
  4: (old) => ({...old,version:5,workshop:{}}),
  5: (old) => ({ ...old, version: 6, leagueProgress: old.leagueProgress || null }),
  // Start the new league season with a clean career for every browser profile.
  // Settings are stored separately, so this resets progression without touching preferences.
  6: () => createCareer(),
  // Recalculate league scores on the slower scale while preserving the rest of an existing career.
  7: (old) => ({ ...old, version: 8, leagueProgress: rebalanceLeagueProgress(old.leagueProgress, old.eventStats) }),
  8: (old) => ({ ...old, version: 9, programs: normalizePrograms(old.programs) }),
  9: (old) => ({ ...old, version: 10 }),
};

function migrateCareer(raw) {
  let migrated = raw;
  while (migrated.version < CAREER_VERSION) {
    const upgrade = CAREER_MIGRATIONS[migrated.version];
    if (!upgrade) return null;
    migrated = upgrade(migrated);
  }
  return migrated.version === CAREER_VERSION ? migrated : null;
}

export function upgradeLevel(profile, carId, partId) {
  return Math.max(0, Math.min(3, Number(profile?.upgrades?.[carId]?.[partId]) || 0));
}

function clampUpgradeIndex(value) {
  return Math.max(0, Math.min(1, Number(value) || 0));
}

function upgradeCostIndex(spec, partId) {
  const stats = spec.stats || {};
  const phys = spec.phys || {};
  const marketPrice = CAR_CATALOG.find((entry) => entry.id === spec.id)?.price || 0;
  const marketIndex = clampUpgradeIndex(marketPrice / 80000);
  const powerIndex = clampUpgradeIndex((0.55 * Number(stats.accel || 0) + 0.45 * Number(stats.speed || 0) - 50) / 50);
  const speedIndex = clampUpgradeIndex((Number(stats.speed || 0) - 50) / 50);
  const gripIndex = clampUpgradeIndex((Number(stats.grip || 0) - 50) / 50);
  const brakeIndex = clampUpgradeIndex((Number(stats.brake || 0) - 50) / 50);
  const massIndex = clampUpgradeIndex((Number(phys.mass || 1) - 0.85) / 0.45);
  const downforceIndex = clampUpgradeIndex((Number(phys.down || 0) - 0.00005) / 0.00022);

  if (partId === 'engine') return 0.80 * powerIndex + 0.20 * marketIndex;
  if (partId === 'tyres') return 0.50 * gripIndex + 0.35 * powerIndex + 0.15 * marketIndex;
  if (partId === 'brakes') return 0.45 * brakeIndex + 0.30 * massIndex + 0.15 * powerIndex + 0.10 * marketIndex;
  if (partId === 'aero') return 0.40 * speedIndex + 0.40 * downforceIndex + 0.10 * powerIndex + 0.10 * marketIndex;
  return 0.55 * powerIndex + 0.45 * marketIndex;
}

/** Higher-performance cars and specialist packages cost more; later levels use the existing stepped base costs. */
export function upgradeCost(part, level, carId) {
  const baseCost = Number(part?.costs?.[level]) || 0;
  if (!baseCost || !carId) return baseCost;
  const spec = typeof carId === 'string' ? CAR_SPECS.find((car) => car.id === carId) : carId;
  if (!spec?.stats) return baseCost;
  const factor = 1 + 0.85 * upgradeCostIndex(spec, part.id);
  return Math.round((baseCost * factor) / 25) * 25;
}

export function tuneCarSpec(specOrId, upgrades) {
  const spec = typeof specOrId === 'string' ? specById(specOrId) : specOrId;
  const tuned = { ...spec, stockPhys: spec.phys, phys: { ...spec.phys }, stats: { ...spec.stats } };
  const level = (id) => Math.max(0, Math.min(3, Number(upgrades?.[id]) || 0));
  for (const part of UPGRADE_PARTS) {
    const modifier = part.modifiers[level(part.id) - 1];
    if (!modifier) continue;
    for (const [key, multiplier] of Object.entries(modifier.phys || {})) {
      if (Number.isFinite(tuned.phys[key])) tuned.phys[key] *= multiplier;
    }
    for (const [key, bonus] of Object.entries(modifier.stats || {})) {
      if (Number.isFinite(tuned.stats[key])) tuned.stats[key] = Math.min(100, tuned.stats[key] + bonus);
    }
  }
  return tuned;
}

export function createCareer() {
  const ownedCars = [...STARTER_CARS];
  return {
    version: CAREER_VERSION,
    credits: 900,
    xp: 0,
    races: 0,
    wins: 0,
    podiums: 0,
    distanceKm: 0,
    ownedCars,
    upgrades: Object.fromEntries(ALL_CARS.map((id) => [id, { engine: 0, tyres: 0, brakes: 0, aero: 0, components: normalizeOwnedComponents(id) }])),
    workshop: {},
    mastery: {},
    dragRecords: {},
    eventStats: {},
    leagueProgress: createLeagueProgress(),
    daily: { date: '', contractIds: [], claimed: [] },
    programs: createPrograms(),
  };
}

function initialLegacyLeague(raw) {
  const wins = Math.max(0, Math.floor(Number(raw?.wins) || 0));
  const podiums = Math.max(wins, Math.floor(Number(raw?.podiums) || 0));
  if (wins >= 30 && podiums >= 45) return 'apex-elite';
  if (wins >= 18 && podiums >= 27) return 'gold';
  if (wins >= 9 && podiums >= 14) return 'silver';
  if (wins >= 2 || podiums >= 4) return 'bronze';
  return 'rookie';
}

function normalizeLeagueProgress(rawProgress, legacy = {}) {
  const historyIndex = rawProgress ? 0 : leagueIndex(initialLegacyLeague(legacy));
  const savedIndex = rawProgress && LEAGUE_IDS.includes(rawProgress.unlockedLeague)
    ? leagueIndex(rawProgress.unlockedLeague)
    : 0;
  const profile = createLeagueProgress(LEAGUE_IDS[Math.max(historyIndex, savedIndex)]);
  const safeNumber = (value) => Math.max(0, Math.min(1_000_000, Math.floor(Number(value) || 0)));
  for (const league of LEAGUES) {
    profile.ratingByLeague[league.id] = safeNumber(rawProgress?.ratingByLeague?.[league.id]);
    profile.championshipPointsByLeague[league.id] = safeNumber(rawProgress?.championshipPointsByLeague?.[league.id]);
    profile.podiumsByLeague[league.id] = safeNumber(rawProgress?.podiumsByLeague?.[league.id]);
  }
  for (const event of CAREER_EVENTS) {
    const points = safeNumber(rawProgress?.bestEventPoints?.[event.id]);
    const ratingPoints = safeNumber(rawProgress?.bestEventRatingPoints?.[event.id]);
    const bestPosition = safeNumber(rawProgress?.bestPositionByEvent?.[event.id]);
    if (points) profile.bestEventPoints[event.id] = points;
    if (ratingPoints) profile.bestEventRatingPoints[event.id] = ratingPoints;
    if (bestPosition > 0) profile.bestPositionByEvent[event.id] = Math.min(16, bestPosition);
  }
  return profile;
}

function rebalanceLeagueProgress(rawProgress, eventStats = {}) {
  const progress = createLeagueProgress('rookie');
  const oldMultipliers = { rookie: 1, bronze: 1.05, silver: 1.1, gold: 1.15, 'apex-elite': 1.2 };
  for (const event of CAREER_EVENTS) {
    const position = Math.max(0, Math.floor(Number(rawProgress?.bestPositionByEvent?.[event.id]) || 0));
    if (!position) continue;
    const participants = Math.max(2, Math.floor(Number(event.opponents) || 1) + 1);
    const oldPoints = Math.max(0, Math.floor(Number(rawProgress?.bestEventPoints?.[event.id]) || 0));
    const oldRating = Math.max(0, Math.floor(Number(rawProgress?.bestEventRatingPoints?.[event.id]) || 0));
    const oldBaseRating = Math.round(oldPoints * (oldMultipliers[event.leagueId] || 1));
    const wasClean = oldPoints > 0 && oldRating > oldBaseRating;
    const award = leaguePointsForPosition(event, Math.min(position, participants), participants, wasClean);
    progress.bestEventPoints[event.id] = award.points;
    progress.bestEventRatingPoints[event.id] = award.ratingPoints;
    progress.bestPositionByEvent[event.id] = Math.min(position, participants);
    progress.championshipPointsByLeague[event.leagueId] += award.points;
    progress.ratingByLeague[event.leagueId] += award.ratingPoints;
    if (position <= 3) progress.podiumsByLeague[event.leagueId]++;
  }
  for (let index = 0; index < LEAGUES.length - 1; index++) {
    const league = LEAGUES[index];
    const trialWon = (eventStats?.[league.promotionEvent]?.wins || 0) > 0;
    if (progress.ratingByLeague[league.id] < league.promotionPoints
      || progress.podiumsByLeague[league.id] < league.promotionPodiums
      || !trialWon) break;
    progress.unlockedLeague = LEAGUES[index + 1].id;
  }
  return progress;
}
export function loadCareer() {
  let raw = null;
  try {
    raw = JSON.parse(localStorage.getItem(CAREER_KEY) || 'null');
  } catch {
    raw = null;
  }
  if (!raw || !Number.isInteger(raw.version)) return createCareer();
  raw = migrateCareer(raw);
  if (!raw) return createCareer();

  const profile = createCareer({ legacy: false });
  profile.credits = safeInteger(raw.credits);
  profile.xp = safeInteger(raw.xp);
  profile.races = safeInteger(raw.races);
  profile.wins = safeInteger(raw.wins);
  profile.podiums = Math.max(profile.wins, safeInteger(raw.podiums));
  profile.distanceKm = Number.isFinite(Number(raw.distanceKm)) ? Math.max(0, Math.min(1e9, Number(raw.distanceKm))) : 0;
  profile.ownedCars = [...new Set((Array.isArray(raw.ownedCars) ? raw.ownedCars : []).filter((id) => ALL_CARS.includes(id)))];
  for (const id of STARTER_CARS) if (!profile.ownedCars.includes(id)) profile.ownedCars.push(id);
  for (const carId of ALL_CARS) {
    for (const part of UPGRADE_PARTS) profile.upgrades[carId][part.id] = upgradeLevel(raw, carId, part.id);
    profile.upgrades[carId].components = normalizeOwnedComponents(carId,raw.upgrades?.[carId]?.components);
    const entry = raw.mastery?.[carId];
    if (entry && typeof entry === 'object') {
      profile.mastery[carId] = {
        xp: safeInteger(entry.xp),
        races: safeInteger(entry.races),
        wins: safeInteger(entry.wins),
        bestLapMs: safeInteger(entry.bestLapMs, 86_400_000),
        claimedMilestones: Array.isArray(entry.claimedMilestones)
          ? [...new Set(entry.claimedMilestones.map(Number).filter((level) => CAR_MASTERY_REWARDS.some((reward) => reward.level === level)))]
          : [],
      };
    }
  }
  if (raw.dragRecords && typeof raw.dragRecords === 'object') {
    for (const id of ALL_CARS) profile.dragRecords[id] = safeInteger(raw.dragRecords[id], 86_400_000);
  }
  if (raw.eventStats && typeof raw.eventStats === 'object') {
    for (const event of CAREER_EVENTS) {
      const stat = raw.eventStats[event.id];
      if (stat && typeof stat === 'object') {
        profile.eventStats[event.id] = {
          starts: safeInteger(stat.starts),
          wins: safeInteger(stat.wins),
          bestPosition: safeInteger(stat.bestPosition, 16),
          bestDragMs: safeInteger(stat.bestDragMs, 86_400_000),
        };
      }
    }
  }
  profile.leagueProgress = normalizeLeagueProgress(raw.leagueProgress, raw);
  profile.programs = normalizePrograms(raw.programs);
  // A drag time has known venue provenance, unlike legacy circuit lap times.
  for (const [id,time] of Object.entries(profile.dragRecords)) {
    if (!time) continue;
    const record = profile.programs.venues['drag-strip'].records[id] ||= {bestLapMs:0,bestDragMs:0,rewardedLapMs:0,rewardedDragMs:0};
    if (!record.bestDragMs || time < record.bestDragMs) record.bestDragMs = time;
    if (!record.rewardedDragMs) record.rewardedDragMs = time;
  }
  if (raw.daily && typeof raw.daily === 'object') {
    profile.daily = {
      date: typeof raw.daily.date === 'string' ? raw.daily.date : '',
      contractIds: Array.isArray(raw.daily.contractIds) ? [...new Set(raw.daily.contractIds.filter((id) => DAILY_CONTRACTS.some((c) => c.id === id)))] : [],
      claimed: Array.isArray(raw.daily.claimed) ? [...new Set(raw.daily.claimed.filter((id) => DAILY_CONTRACTS.some((c) => c.id === id)))] : [],
    };
  }
  if(raw.workshop && typeof raw.workshop==='object') for(const spec of CAR_SPECS) {
    const entry=raw.workshop[spec.id];if(!entry)continue;
    const purchased=profile.upgrades[spec.id];
    profile.workshop[spec.id]={active:validateSetup(spec,entry.active,purchased).setup,
      saved:(Array.isArray(entry.saved)?entry.saved:[]).slice(0,30).filter(x=>typeof x?.name==='string'&&x.setup?.carId===spec.id).map(x=>({name:x.name.slice(0,60),trackId:String(x.trackId||'apex-park').slice(0,40),setup:validateSetup(spec,x.setup,purchased).setup,...(Number.isFinite(x.updatedAt)&&x.updatedAt>0&&x.updatedAt<=8640000000000000?{updatedAt:x.updatedAt}:{})}))};
  }
  ensureDailyContracts(profile);
  return profile;
}

export function saveCareer(profile) {
  try {
    localStorage.setItem(CAREER_KEY, JSON.stringify(profile));
    return true;
  } catch {
    return false;
  }
}

export function ensureDailyContracts(profile, now = new Date()) {
  const date = `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}-${String(now.getDate()).padStart(2, '0')}`;
  if (profile.daily?.date === date && profile.daily.contractIds.length === 3) return false;
  const ids = DAILY_CONTRACTS
    .map((contract) => ({ id: contract.id, rank: hash(`${date}:${contract.id}`) }))
    .sort((a, b) => a.rank - b.rank)
    .slice(0, 3)
    .map((item) => item.id);
  profile.daily = { date, contractIds: ids, claimed: [] };
  return true;
}

export function dailyContracts(profile) {
  ensureDailyContracts(profile);
  return profile.daily.contractIds.map((id) => ({
    ...DAILY_CONTRACTS.find((contract) => contract.id === id),
    complete: profile.daily.claimed.includes(id),
  }));
}

const rewardTrackLengths = new Map();

/** One calculation serves the pre-race quote and the actual completed-race payout. */
export function calculateRaceReward(options = {}) {
  const drag = options.mode === 'drag';
  const opponents = Math.max(0, Math.min(8, safeInteger(options.opponents)));
  const field = Math.max(1, Math.min(16, safeInteger(options.participants) || opponents + 1));
  const position = Math.max(1, Math.min(field, safeInteger(options.position) || 1));
  const laps = drag ? 1 : Math.max(1, Math.min(8, Math.floor(Number(options.laps) || 3)));
  const trackId = trackById(drag ? 'drag-strip' : options.trackId).id;
  if (!rewardTrackLengths.has(trackId)) rewardTrackLengths.set(trackId, new TrackData(trackById(trackId)).length);
  const distanceKm = drag ? 0.402336 : rewardTrackLengths.get(trackId) * laps / 1000;
  const difficultyMultiplier = Object.hasOwn(DIFFICULTY_REWARD,options.difficulty) ? DIFFICULTY_REWARD[options.difficulty] : 1;
  const fieldMultiplier = opponents === 0 ? 0.55 : 0.78 + opponents * 0.055;
  const eventMultiplier = Math.max(0.5, Math.min(2.1, Number.isFinite(Number(options.rewardScale)) ? Number(options.rewardScale) || 1 : 1));
  const multiplier = difficultyMultiplier * fieldMultiplier * eventMultiplier;
  const placeIndex = Math.min(PLACE_CREDITS.length - 1, position - 1);
  const tail = 0.8 ** Math.max(0, position - PLACE_CREDITS.length);
  // Planned distance is used, so driving backwards or adding kilometres cannot increase a payout.
  const distanceUnits = distanceKm / 2.656;
  const baseCredits = (drag ? 30 + PLACE_CREDITS[placeIndex] * 0.085 : (130 + PLACE_CREDITS[placeIndex] * 0.45) * distanceUnits) * tail;
  const baseXp = (drag ? 6 + PLACE_XP[placeIndex] * 0.055 : (55 + PLACE_XP[placeIndex] * 0.5) * distanceUnits) * tail;
  const cleanCredits = Math.round((drag ? 8 : 30 * distanceUnits) * multiplier);
  const cleanXp = Math.round((drag ? 3 : 10 * distanceUnits) * multiplier);
  return {
    credits: Math.round(baseCredits * multiplier) + (options.clean ? cleanCredits : 0),
    xp: Math.round(baseXp * multiplier) + (options.clean ? cleanXp : 0),
    cleanCredits, cleanXp, distanceKm, difficultyMultiplier, eventMultiplier,
  };
}

export function normalizeRaceResult(raw) {
  if (!raw || !Number.isFinite(Number(raw.position)) || Number(raw.position) < 1) return null;
  const opponents = Math.min(8, safeInteger(raw.opponents));
  const participants = Math.max(1, Math.min(16, safeInteger(raw.participants) || opponents + 1));
  const hasCleanTelemetry = ['offTrackSeconds','collisions','resets'].every(key => typeof raw[key] === 'number' && Number.isFinite(raw[key]) && raw[key] >= 0);
  const mode = raw.mode === 'drag' ? 'drag' : 'circuit';
  return { ...raw, mode, carId: ALL_CARS.includes(raw.carId) ? raw.carId : 'aurora',
    trackId: trackById(mode === 'drag' ? 'drag-strip' : raw.trackId).id,
    position: Math.min(participants, Math.floor(Number(raw.position))), participants, opponents,
    laps: Math.max(1, Math.min(8, safeInteger(raw.laps) || 1)),
    hasCleanTelemetry, falseStart: !!raw.falseStart,
    collisions: safeInteger(raw.collisions), resets: safeInteger(raw.resets),
    offTrackSeconds: Number.isFinite(Number(raw.offTrackSeconds)) ? Math.max(0,Number(raw.offTrackSeconds)) : 0,
    bestLapMs: safeInteger(raw.bestLapMs,86_400_000), dragTimeMs: safeInteger(raw.dragTimeMs,86_400_000),
    driftSeconds: Number.isFinite(Number(raw.driftSeconds)) ? Math.max(0,Math.min(6000,Number(raw.driftSeconds))) : 0,
    distanceKm: Number.isFinite(Number(raw.distanceKm)) ? Math.max(0,Math.min(1000,Number(raw.distanceKm))) : 0,
    topSpeedKmh: Number.isFinite(Number(raw.topSpeedKmh)) ? Math.max(0,Math.min(600,Number(raw.topSpeedKmh))) : 0,
    difficulty: Object.hasOwn(DIFFICULTY_REWARD,raw.difficulty) ? raw.difficulty : 'normal',
  };
}

/** Apply a finished local or online driver's result exactly once in the caller. */
export function recordCareerRace(profile, result) {
  result = normalizeRaceResult(result);
  if (!result) return null;
  ensureDailyContracts(profile);
  profile.programs ||= createPrograms();
  const activeDeal = profile.programs.sponsors[profile.programs.activeSponsor];
  if (activeDeal && !activeDeal.finished) activeDeal.leagueId ||= profile.leagueProgress?.unlockedLeague || 'rookie';
  const carId = ALL_CARS.includes(result.carId) ? result.carId : 'aurora';
  const isDrag = result.mode === 'drag';
  const position = Math.max(1, Math.floor(Number(result.position) || 1));
  const laps = Math.max(1, Math.floor(Number(result.laps) || 1));
  const difficulty = DIFFICULTY_REWARD[result.difficulty] ? result.difficulty : 'normal';
  const opponents = Math.max(0, Math.min(8, Math.floor(Number(result.opponents) || 0)));
  const clean = result.hasCleanTelemetry && !result.resets && !result.collisions && !result.falseStart && result.offTrackSeconds <= 12;
  const competitive = result.participants > 1 && opponents > 0;
  const payout = calculateRaceReward({ ...result, position, laps, difficulty, opponents, clean });
  const creditsEarned = payout.credits;
  const xpEarned = payout.xp;
  const previousLevel = careerLevel(profile.xp);
  const mastery = profile.mastery[carId] || (profile.mastery[carId] = { xp: 0, races: 0, wins: 0, bestLapMs: 0, claimedMilestones: [] });
  if (!Array.isArray(mastery.claimedMilestones)) mastery.claimedMilestones = [];
  const previousMasteryLevel = carMasteryLevel(mastery.xp);
  const dragTimeMs = Math.max(0, Math.floor(Number(result.dragTimeMs) || 0));
  const previousDragRecord = Math.max(0, Number(profile.dragRecords?.[carId]) || 0);
  const newDragRecord = isDrag && !result.falseStart && dragTimeMs > 0 && (!previousDragRecord || dragTimeMs < previousDragRecord);
  const venueRecord = profile.programs.venues[result.trackId]?.records[carId] || {};
  const recordTime = isDrag ? dragTimeMs : result.bestLapMs;
  const previousVenueBest = isDrag ? previousDragRecord : venueRecord.bestLapMs || 0;
  const wasPersonalBest = isDrag ? newDragRecord : recordTime > 0 && (!previousVenueBest || recordTime < previousVenueBest);
  const recordBaseline = (isDrag ? venueRecord.rewardedDragMs || previousDragRecord : venueRecord.rewardedLapMs || previousVenueBest) || 0;
  const recordBonus = wasPersonalBest && (!recordBaseline || recordBaseline - recordTime >= Math.max(50,recordBaseline*.005));
  const recordBonusCredits = recordBonus ? 100 : 0;
  let bonusCredits = recordBonusCredits;
  let bonusXp = recordBonus ? 35 : 0;

  profile.races++;
  if (competitive && position === 1) { profile.wins++; mastery.wins++; }
  if (competitive && position <= 3) profile.podiums++;
  profile.distanceKm += Math.max(0, Number(result.distanceKm) || 0);
  mastery.races++;
  mastery.xp += xpEarned;
  if (!isDrag && result.bestLapMs > 0 && (!mastery.bestLapMs || result.bestLapMs < mastery.bestLapMs)) mastery.bestLapMs = result.bestLapMs;
  if (newDragRecord) profile.dragRecords[carId] = dragTimeMs;

  const masteryRewards = [];
  const currentMasteryLevel = carMasteryLevel(mastery.xp);
  for (const milestone of CAR_MASTERY_REWARDS) {
    if (milestone.level <= previousMasteryLevel || milestone.level > currentMasteryLevel || mastery.claimedMilestones.includes(milestone.level)) continue;
    mastery.claimedMilestones.push(milestone.level);
    masteryRewards.push(milestone);
    bonusCredits += milestone.credits;
    bonusXp += milestone.xp;
  }

  const claimedNow = [];
  for (const contract of dailyContracts(profile)) {
    if (contract.complete || !contractMet(contract.id, result, wasPersonalBest, newDragRecord)) continue;
    profile.daily.claimed.push(contract.id);
    claimedNow.push(contract);
    bonusCredits += contract.credits;
    bonusXp += contract.xp;
  }

  const eventId = CAREER_EVENTS.some((event) => event.id === result.eventId) ? result.eventId : '';
  const event = CAREER_EVENTS.find((item) => item.id === eventId);
  const eventGoalMet = !event?.driftTargetSeconds || (Number(result.driftSeconds) || 0) >= event.driftTargetSeconds;
  let eventFirstClear = false;
  if (eventId) {
    const stat = profile.eventStats[eventId] || (profile.eventStats[eventId] = { starts: 0, wins: 0, bestPosition: 0 });
    if (competitive && position === 1 && eventGoalMet) {
      eventFirstClear = stat.wins === 0;
      stat.wins++;
      if (eventFirstClear && event.firstWinBonus) {
        bonusCredits += event.firstWinBonus.credits;
        bonusXp += event.firstWinBonus.xp;
      }
    }
    if (!stat.bestPosition || position < stat.bestPosition) stat.bestPosition = position;
    if (isDrag && dragTimeMs && !result.falseStart) stat.bestDragMs = stat.bestDragMs ? Math.min(stat.bestDragMs, dragTimeMs) : dragTimeMs;
  }

  const leagueAward = competitive && event?.leagueId ? recordLeagueResult(profile, event, {
    position,
    participants: Math.max(1, Math.floor(Number(result.participants) || opponents + 1)),
    clean,
    goalMet: eventGoalMet,
    driftSeconds: Math.max(0, Number(result.driftSeconds) || 0),
  }) : null;
  const leagueFeedback = leagueAward || {
    eventId: '',
    leagueId: '',
    eligible: false,
    reason: 'free-race',
    pointsAdded: 0,
    ratingAdded: 0,
  };

  const programReward = recordPrograms(profile, result, {competitive,clean,goalMet:eventGoalMet,recordBonus,recordBaseline});
  bonusCredits += programReward.credits;
  bonusXp += programReward.xp;
  profile.credits += creditsEarned + bonusCredits;
  profile.xp += xpEarned + bonusXp;
  ensureDailyContracts(profile);
  return {
    credits: creditsEarned + bonusCredits,
    raceCredits: creditsEarned,
    bonusCredits,
    xp: xpEarned + bonusXp,
    raceXp: xpEarned,
    bonusXp,
    recordBonusCredits,
    programAwards: programReward.awards,
    clean,
    newPersonalBest: wasPersonalBest && !isDrag,
    claimedContracts: claimedNow,
    masteryRewards,
    masteryLevel: currentMasteryLevel,
    previousLevel,
    level: careerLevel(profile.xp),
    eventId,
    eventGoalMet,
    eventFirstClear,
    leagueAward,
    leagueFeedback,
    leaguePromotion: leagueAward?.promotion || null,
    newDragRecord,
    dragRecordMs: profile.dragRecords?.[carId] || 0,
  };
}

export function championshipPointsForPosition(position, participants = 8, scale = 1) {
  const field = Math.max(1, Math.min(16, Math.floor(Number(participants) || 1)));
  const place = Math.max(1, Math.min(field, Math.floor(Number(position) || field)));
  if (field < 2) return 0;
  const normalizedRank = (place - 1) * (CHAMPIONSHIP_POINTS.length - 1) / (field - 1);
  const lower = Math.floor(normalizedRank);
  const upper = Math.min(CHAMPIONSHIP_POINTS.length - 1, lower + 1);
  const fraction = normalizedRank - lower;
  const base = CHAMPIONSHIP_POINTS[lower] * (1 - fraction) + CHAMPIONSHIP_POINTS[upper] * fraction;
  return Math.round(base * Math.max(0, Math.min(1, Number(scale) || 1)));
}

export function leaguePointsForPosition(event, position, participants = 8, clean = false) {
  if (!event?.leagueId) return { points: 0, ratingPoints: 0, cleanBonus: 0 };
  const points = championshipPointsForPosition(position, participants, event.pointsScale);
  const cleanBonus = points > 0 ? 1 : 0;
  const ratingBase = Math.round(points * leagueById(event.leagueId).ratingMultiplier);
  return { points, ratingPoints: ratingBase + (clean ? cleanBonus : 0), cleanBonus };
}
function recordLeagueResult(profile, event, result) {
  const existingProgress = profile.leagueProgress || createLeagueProgress();
  const previousBestPosition = existingProgress.bestPositionByEvent?.[event.id] || 0;
  const previousBestRating = existingProgress.bestEventRatingPoints?.[event.id] || 0;
  if (!result.goalMet) return {
    eventId: event.id,
    leagueId: event.leagueId,
    eligible: true,
    reason: 'goal-not-met',
    points: 0,
    ratingPoints: 0,
    pointsAdded: 0,
    ratingAdded: 0,
    previousBestPosition,
    previousBestRating,
    actualDriftSeconds: result.driftSeconds || 0,
    requiredDriftSeconds: event.driftTargetSeconds || 0,
    goalMet: false,
    promotion: null,
  };
  profile.leagueProgress ||= createLeagueProgress();
  const progress = profile.leagueProgress;
  const league = leagueById(event.leagueId);
  const award = leaguePointsForPosition(event, result.position, result.participants, result.clean);
  const points = award.points;
  const oldPoints = progress.bestEventPoints[event.id] || 0;
  const ratingPoints = award.ratingPoints;
  const oldRatingPoints = progress.bestEventRatingPoints[event.id] || 0;
  const oldBestPosition = progress.bestPositionByEvent[event.id] || 0;
  const better = points > oldPoints
    || (points === oldPoints && points > 0 && (!oldBestPosition || result.position < oldBestPosition))
    || ratingPoints > oldRatingPoints;
  const reason = !oldBestPosition ? 'first-result' : better ? 'improved-result' : 'best-not-improved';
  if (better) {
    progress.bestEventPoints[event.id] = Math.max(points, oldPoints);
    progress.bestEventRatingPoints[event.id] = Math.max(ratingPoints, oldRatingPoints);
    progress.bestPositionByEvent[event.id] = oldBestPosition ? Math.min(oldBestPosition, result.position) : result.position;
    progress.championshipPointsByLeague[event.leagueId] += Math.max(0, points - oldPoints);
    progress.ratingByLeague[event.leagueId] += Math.max(0, ratingPoints - oldRatingPoints);
    if (result.position <= 3 && (!oldBestPosition || oldBestPosition > 3)) progress.podiumsByLeague[event.leagueId]++;
  }

  const current = leagueById(progress.unlockedLeague);
  const trialWon = current.promotionEvent && (profile.eventStats[current.promotionEvent]?.wins || 0) > 0;
  let promotion = null;
  if (current.promotionEvent
    && progress.ratingByLeague[current.id] >= current.promotionPoints
    && progress.podiumsByLeague[current.id] >= current.promotionPodiums
    && trialWon) {
    const next = LEAGUES[leagueIndex(current.id) + 1];
    if (next) {
      progress.unlockedLeague = next.id;
      promotion = { from: current.id, to: next.id, name: next.name };
    }
  }
  return {
    eventId: event.id,
    leagueId: event.leagueId,
    points,
    ratingPoints,
    eligible: true,
    reason,
    pointsAdded: better ? Math.max(0, points - oldPoints) : 0,
    ratingAdded: better ? Math.max(0, ratingPoints - oldRatingPoints) : 0,
    previousBestPosition: oldBestPosition,
    previousBestRating: oldRatingPoints,
    bestPosition: progress.bestPositionByEvent[event.id] || 0,
    unlockedLeague: progress.unlockedLeague,
    promotion,
    goalMet: true,
  };
}

export function leaguePromotionProgress(profile, leagueId = profile?.leagueProgress?.unlockedLeague || 'rookie') {
  const league = leagueById(leagueId);
  const progress = profile?.leagueProgress || createLeagueProgress();
  const trialWon = league.promotionEvent && (profile?.eventStats?.[league.promotionEvent]?.wins || 0) > 0;
  return {
    league,
    points: progress.ratingByLeague[league.id] || 0,
    remainingPoints: league.promotionPoints ? Math.max(0, league.promotionPoints - (progress.ratingByLeague[league.id] || 0)) : 0,
    championshipPoints: progress.championshipPointsByLeague[league.id] || 0,
    podiums: progress.podiumsByLeague[league.id] || 0,
    remainingPodiums: league.promotionPodiums ? Math.max(0, league.promotionPodiums - (progress.podiumsByLeague[league.id] || 0)) : 0,
    trialWon: !!trialWon,
    ready: league.id !== 'apex-elite'
      && (progress.ratingByLeague[league.id] || 0) >= league.promotionPoints
      && (progress.podiumsByLeague[league.id] || 0) >= league.promotionPodiums
      && !!trialWon,
  };
}

export function recordEventStart(profile, eventId) {
  const event = CAREER_EVENTS.find((item) => item.id === eventId);
  if (!event) return false;
  const stat = profile.eventStats[eventId] || (profile.eventStats[eventId] = { starts: 0, wins: 0, bestPosition: 0 });
  // Starts are committed immediately so leaving an event is still visible in the event record.
  stat.starts++;
  return true;
}

function contractMet(id, result, personalBest, newDragRecord = false) {
  const contract = DAILY_CONTRACTS.find((item) => item.id === id);
  return !!contract?.condition?.(result, personalBest, newDragRecord);
}

function hash(value) {
  let h = 2166136261;
  for (let i = 0; i < value.length; i++) h = Math.imul(h ^ value.charCodeAt(i), 16777619);
  return h >>> 0;
}
