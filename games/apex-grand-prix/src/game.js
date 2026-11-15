import {factorySetup,validateSetup,drivetrain} from './tuning.js';
import {Telemetry} from './motorsport.js';
import {watchGraphicsContext,waitForGraphicsTask} from './graphics-recovery.js';
import { startingGridCars } from './starting-grid.js';
import * as THREE from '../vendor/three.module.js';
import { TrackData, TRACKS, trackById } from './track.js';
import { buildTrack } from './trackMesh.js';
import { Vehicle } from './vehicle.js';
import { AIDriver } from './ai.js';
import { CameraRig } from './camera.js';
import { InputManager } from './input.js';
import { EngineAudio } from './audio.js';
import { Hud } from './hud.js';
import { CAR_SPECS, specById, AI_LIVERY } from './cars.js';
import { clamp, formatLapTime, tangentToYaw as trackYawAt } from './utils.js';
import { SkidMarks } from './skidmarks.js';
import { RearViewMirrors } from './mirrors.js';
import { skyUniforms, skyMesh, buildEnvironment, buildRaceHdrEnvironment } from './envmap.js';
import { setArtQuality, updateCockpitDisplay } from './carart.js';
import { TouchControls, isTouchLayout } from './touch.js';
import { tuneCarSpec, CAREER_EVENTS } from './career.js';
import { eligibleRoster } from './leagues.js';
import { CinematicBloom } from './postfx.js';
import { disposePreparedDepth } from './renderprep.js';
import { prepareCarBatches, updateCarBatches, shareCarMaterials, disposeCarBatches } from './renderbatch.js';
import { disposeStaticInstances, updateStaticInstances } from './spatialbatches.js';
// Car ids and the parked-car input belong to the protocol: both machines have to agree on them.
import { LOCAL_NID, AI_NID, seatNid, PARKED } from './netrace.js';

const AI_NAMES = ['Ковач', 'Бьянки', 'Нордстрём', 'Дюваль', 'Обри', 'Мартинес', 'Редкин', 'Танака'];
const UP = new THREE.Vector3(0, 1, 0);

const carPerformance = (spec) => {
  const s = spec.stats;
  // Pace on this circuit depends on getting out of the corners as well as terminal speed. Use the
  // same published car ratings the garage shows, rather than the car's name or its order in a list.
  return s.speed * 0.28 + s.accel * 0.22 + s.grip * 0.22 + s.brake * 0.18 + s.drift * 0.1;
};

/** One frame of breathing room for the browser between build stages — with a timer
 *  fallback so a hidden tab still finishes building instead of hanging on the loader. */
const nextFrame = () =>
  new Promise((resolve) => {
    let done = false;
    const finish = () => {
      if (done) return;
      done = true;
      resolve();
    };
    requestAnimationFrame(finish);
    setTimeout(finish, 50);
  });

function disposeNode(root) {
  disposeStaticInstances(root);
  disposeCarBatches(root);
  disposePreparedDepth(root);
  root.traverse((o) => {
    if (o.isMesh || o.isInstancedMesh || o.isPoints || o.isSprite) {
      if (o.isBatchedMesh) o.dispose();
      else {
        o.geometry?.dispose?.();
        if (o.isInstancedMesh) o.dispose();
      }
      const mats = Array.isArray(o.material) ? o.material : [o.material];
      for (const m of mats) {
        if (!m || m.userData?.apexShared) continue;
        for (const key of Object.keys(m)) {
          const v = m[key];
          if (v && v.isTexture && !v.userData?.apexShared) v.dispose();
        }
        m.dispose();
      }
    }
  });
  root.parent?.remove(root);
}

/** Low-poly, car-shaped proxy geometry for opponents outside the mobile detail radius. */
function lowDetailVehicleGeometry(cabin = false) {
  const stations = cabin
    ? [
      { z: -0.5, w: 0.28, top: 0.68, upper: 0.78 },
      { z: -0.3, w: 0.43, top: 0.72, upper: 0.92 },
      { z: 0.22, w: 0.42, top: 0.78, upper: 0.9 },
      { z: 0.5, w: 0.25, top: 0.72, upper: 0.78 },
    ]
    : [
      { z: -0.5, w: 0.27, h: 0.26 },
      { z: -0.43, w: 0.36, h: 0.34 },
      { z: -0.33, w: 0.45, h: 0.4 },
      { z: -0.18, w: 0.49, h: 0.46 },
      { z: 0.08, w: 0.5, h: 0.45 },
      { z: 0.27, w: 0.47, h: 0.42 },
      { z: 0.41, w: 0.39, h: 0.34 },
      { z: 0.5, w: 0.27, h: 0.25 },
    ];
  const ring = cabin
    ? [[-1, -1], [1, -1], [1, 0.16], [0.72, 1], [-0.72, 1], [-1, 0.16]]
    // Twelve points keep the shared distant silhouette rounded at the shoulders and wheel line.
    // The proxy is still one instanced draw, but no longer collapses into a beveled box at speed.
    : [[-1, -0.42], [-1.02, -0.1], [-0.96, 0.24], [-0.86, 0.58], [-0.66, 0.9], [-0.34, 1],
      [0.34, 1], [0.66, 0.9], [0.86, 0.58], [0.96, 0.24], [1.02, -0.1], [1, -0.42]];
  const positions = [];
  const indices = [];
  for (const s of stations) {
    for (const [x, y] of ring) {
      const topScale = cabin && y > 0.16 ? s.top : 1;
      const upperScale = cabin && y > 0.16 ? s.upper : 1;
      const xScale = cabin && y > 0.16 ? (y > 0.8 ? topScale : upperScale) : s.w;
      const yy = cabin ? y * 0.5 : y * s.h * 0.5;
      positions.push(x * s.w * xScale, yy, s.z);
    }
  }
  const stride = ring.length;
  for (let row = 0; row < stations.length - 1; row++) {
    for (let side = 0; side < stride; side++) {
      const a = row * stride + side;
      const b = row * stride + (side + 1) % stride;
      const c = (row + 1) * stride + (side + 1) % stride;
      const d = (row + 1) * stride + side;
      indices.push(a, b, c, a, c, d);
    }
  }
  for (const end of [0, stations.length - 1]) {
    const center = positions.length / 3;
    positions.push(0, 0, stations[end].z);
    const offset = end * stride;
    for (let side = 0; side < stride; side++) {
      const a = offset + side;
      const b = offset + (side + 1) % stride;
      if (end === 0) indices.push(center, b, a);
      else indices.push(center, a, b);
    }
  }
  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute('position', new THREE.Float32BufferAttribute(positions, 3));
  geometry.setIndex(indices);
  geometry.computeVertexNormals();
  return geometry;
}

export class Race {
  constructor(canvas, settings, hooks = {}) {
    this.canvas = canvas;
    this.settings = { opponents: 5, playerLast: true, frameRate: 'auto', adaptiveQuality: true, ...settings };
    if (this.settings.mode === 'drag') {
      this.settings.opponents = 1;
      this.settings.transmission = 'manual';
    }
    this.mobile = isTouchLayout();
    document.body?.classList.toggle('touch-layout', this.mobile);
    this.simStep = 1 / 60;
    // Physics, input and networking stay at 60 Hz independently of the chosen render cap.
    this.mobileTargetFps = this.targetFrameRate();
    this.renderInterval = 1000 / this.mobileTargetFps;
    // The menu background is decorative, so it can use a lighter cadence without affecting a race.
    this.idleRenderInterval = 1000 / (this.mobile ? 20 : 60);
    this.idleUpdateInterval = this.mobile ? 1 / 20 : 1 / 60;
    this.hudInterval = 1 / 30;
    this.hudAccumulator = 0;
    this.audioInterval = 1 / 30;
    this.audioAccumulator = 0;
    this.visualElapsed = 0;
    this.pausedSceneRendered = false;
    this.qualityPixelRatio = 0;
    this.renderPixelRatio = 0;
    this.adaptiveSlowSamples = 0;
    this.adaptiveFastSamples = 0;
    this.adaptiveLowFpsSamples = 0;
    this.adaptiveStableSamples = 0;
    this.adaptiveShadowsDisabled = false;
    this.renderWarmupUntil = 0;
    this.raceSessionId = 0;
    this.sessionStats = null;
    this.dragDistanceM = this.settings.dragDistanceM || 402.336;
    this.dragGoAt = 0;
    this.trackChangedForRoster = false;
    this.hooks = hooks;
    this.input = new InputManager();
    this.audio = new EngineAudio();
    this.state = 'idle';
    // The home screen uses the track as a live backdrop. Other menus have their own presentation,
    // so keep this renderer asleep there instead of drawing a hidden 3D scene behind every panel.
    this.backgroundActive = false;
    this.cars = [];
    this.ai = [];
    this.clock = 0;
    this.raceClock = 0;
    this.lapClock = 0;
    this.lights = -1;
    this.lightTimer = 0;
    this.lightsOut = false;
    this.demoS = 0;
    this.crashCool = 0;
    this.fps = 60;
    this.opponentCount = this.settings.mode === 'drag' ? 1 : clamp(this.settings.opponents, 0, 7);
    this.laps = this.settings.laps || 3;
    // Party play: `net` is a HostRace or ClientRace once the menu opens a room, and every branch
    // that decides who drives a car asks it first.
    this.net = null;
    this.pulseTaken = {};
    this.standings = [];
    // A phone has no Tab to hold, so its protocol button is a tap-to-toggle instead.
    this.standingsOpen = false;
  }

  async build(onProgress) {
    const step = async (label, pct) => {
      onProgress?.(label, pct);
      await nextFrame();
      await nextFrame();
    };
    await step('Инициализация рендера', 0.06);
    this.initRenderer();
    this.initSky();

    const initialTrack = this.settings.mode === 'drag' ? trackById('drag-strip') : trackById(this.settings.trackId);
    await step(`Черчение трассы: ${initialTrack.name}`, 0.3);
    this.track = new TrackData(initialTrack);
    // Pass the actual top preset through to the track builder. Collapsing cinematic to `high`
    // enabled post FX and car detail but silently skipped the track's cinematic mesh/material tiers.
    this.trackGroup = buildTrack(this.track, this.isCinematic() ? 'cinematic' : this.visualQuality(), this.mobile, this.isCinematic());
    this.scene.add(this.trackGroup);

    await step('Солнце и тени', 0.58);
    this.initLights();
    this.setVenueDaylight();

    await step('Отражения и материалы', 0.66);

    await step('Пит-лейн: подготовка болидов', 0.76);
    setArtQuality(this.visualQuality(), this.isCinematic(), this.mobile);
    this.initCars();

    await step('Дым, следы шин, искры', 0.92);
    this.initEffects();

    this.hud = new Hud(this.track, this.cars, { onAction: action => this.touchAction(action) });
    this.hud.show(false);
    this.syncTouchControls();
    await step('Подготовка графики к старту', 0.96);
    await this.warmupRenderer();
    await step('Готово', 1);
    this.ready = true;
    this.resolveGraphicsSceneReady?.();
    this.startLoop();
  }

  warmupRenderer(signal=this.contextWatcher?.signal) {
    if(this.graphicsWarmupTask&&this.graphicsWarmupSignal===signal)return this.graphicsWarmupTask;
    this.graphicsWarmupSignal=signal;
    const task=this.runGraphicsWarmup(signal).finally(()=>{if(this.graphicsWarmupTask===task)this.graphicsWarmupTask=null;});
    this.graphicsWarmupTask=task;
    return task;
  }

  async runGraphicsWarmup(signal) {
    // Include the asynchronously fetched probe's decode and PMREM work in the loading screen,
    // then compile with the final reflection map instead of changing shaders during the race.
    try{await waitForGraphicsTask(this.raceHdrLoadPromise,signal);}catch(error){if(signal?.aborted)return false;throw error;}
    const renderer = this.renderer;
    const target = renderer.getRenderTarget();
    const toneMapping = renderer.toneMapping;
    const saved = [];
    const scratch = new THREE.WebGLRenderTarget(32, 32, { type: this.postFx ? THREE.HalfFloatType : THREE.UnsignedByteType });
    scratch.texture.colorSpace = this.postFx ? THREE.LinearSRGBColorSpace : THREE.SRGBColorSpace;
    this.warmingGraphics = true;
    try {
      // Reveal hidden cockpit variants and submit off-camera casters on the loading screen. The
      // normal frustum warmup missed these programs and deferred compilation until a new corner
      // or camera view during the race.
      this.scene.traverse(node => {
        saved.push([node, node.visible, node.frustumCulled]);
        node.visible = true;
        node.frustumCulled = false;
      });
      if (this.postFx) {
        renderer.toneMapping = THREE.NoToneMapping;
      }
      renderer.setRenderTarget(scratch);
      await waitForGraphicsTask(renderer.compileAsync(this.scene, this.camera),signal);
      if(signal?.aborted)return false;
      renderer.render(this.scene, this.camera);
      this.graphicsWarmupPending = false;
    } catch(error){
      if(signal?.aborted){this.graphicsWarmupPending=true;return false;}
      throw error;
    } finally {
      for (const [node, visible, cull] of saved) { node.visible = visible; node.frustumCulled = cull; }
      renderer.setRenderTarget(target);
      renderer.toneMapping = toneMapping;
      scratch.dispose();
      this.warmingGraphics = false;
    }
    this.idleCamera(0);
    // Prime shadow targets, texture uploads and the desktop composite before interactive play.
    if (this.postFx) this.postFx.render(this.scene, this.camera);
    else renderer.render(this.scene, this.camera);
    return true;
  }

  syncTouchControls() {
    if (!this.hud) return;
    const box = document.getElementById('touch-controls');
    if (this.mobile && !this.touch && box) {
      this.touch = new TouchControls(document.getElementById('touch-controls'), this.input, {
        style: this.settings.touchStyle,
        onAction: (a) => this.touchAction(a),
      });
    }
    this.hud.touch = this.mobile ? this.touch || null : null;
    this.touch?.show(this.mobile && !this.hud.el.root?.classList.contains('hidden'));
  }

  initRenderer() {
    const q = this.visualQuality();
    this.renderer = new THREE.WebGLRenderer({
      canvas: this.canvas,
      // MSAA is permanent once the WebGL context is created. Desktop medium and high use it to
      // keep fence rails, livery edges and cockpit frames stable; low and phone rendering use a
      // smaller pixel budget instead to preserve frame time and battery.
      antialias: !this.mobile && q !== 'low',
      powerPreference: this.mobile ? 'low-power' : 'high-performance',
    });
    this.graphicsSceneReady=new Promise(resolve=>{this.resolveGraphicsSceneReady=resolve;});
    this.contextWatcher=watchGraphicsContext(this.canvas,{
      lost:state=>this.onGraphicsContextLost(state),
      restore:async({signal})=>{
        this.graphicsContextLost=false;this.graphicsRestoring=true;
        await waitForGraphicsTask(this.graphicsSceneReady,signal);
        await this.rebuildGraphicsResources(signal);
      },
      ready:()=>this.finishGraphicsRecovery(),
      failure:error=>{this.graphicsRestoring=false;this.graphicsContextLost=true;this.hooks.onError?.(new Error('Не удалось восстановить графику. Перезагрузи игру; сохранённый прогресс останется.',{cause:error}));}
    });
    this.applyQuality();
    this.camera = new THREE.PerspectiveCamera(64, window.innerWidth / window.innerHeight, 0.22, 2600);
    this.scene = new THREE.Scene();
    this.scene.matrixAutoUpdate = false;
    this.rig = new CameraRig(this.camera);
    this.rig.setMode(this.settings.camera || 'chase');
    this.rig.bindMouseLook(this.canvas, () =>
      (this.state === 'racing' || this.state === 'countdown')
      && !!this.player && !!this.hud && !this.hud.el.root.classList.contains('hidden')
      && !this.hud.el.root.classList.contains('waiting-online')
    );
    // scratch vectors for the audio pass, so panning rivals costs no allocation per frame
    this.camFwd = new THREE.Vector3(0, 0, 1);
    this.camRight = new THREE.Vector3(1, 0, 0);
    this.carCullSphere = new THREE.Sphere();
    const refreshLayout = () => {
      const mobile = isTouchLayout();
      document.body?.classList.toggle('touch-layout', mobile);
      if (mobile !== this.mobile) {
        this.mobile = mobile;
        this.mobileTargetFps = this.targetFrameRate();
        this.renderInterval = 1000 / this.mobileTargetFps;
        this.idleRenderInterval = 1000 / (mobile ? 20 : 60);
        this.idleUpdateInterval = mobile ? 1 / 20 : 1 / 60;
        this.audioInterval = 1 / 30;
        this.applyQuality();
      }
      this.syncTouchControls();
      this.resize();
    };
    window.addEventListener('resize', refreshLayout);
    window.addEventListener('orientationchange', refreshLayout);
    document.addEventListener('visibilitychange', () => {
      if (document.hidden && !this.net && (this.state === 'racing' || this.state === 'countdown')) this.pause();
    });
  }

  applyQuality() {
    const q = this.visualQuality();
    this.qualityPixelRatio = this.computeQualityPixelRatio();
    this.renderPixelRatio = this.qualityPixelRatio;
    this.adaptiveSlowSamples = 0;
    this.adaptiveFastSamples = 0;
    this.adaptiveLowFpsSamples = 0;
    this.adaptiveStableSamples = 0;
    this.adaptiveShadowsDisabled = false;
    this.renderer.setPixelRatio(this.renderPixelRatio);
    this.renderer.setSize(window.innerWidth, window.innerHeight, false);
    this.syncCinematicBloom();
    this.postFx?.setPerformanceLevel?.(0);
    // Real-time shadow maps are disproportionately expensive on mobile GPUs. The sky and
    // hemisphere fill keep the cars readable without asking the phone to redraw a shadow atlas.
    this.renderer.shadowMap.enabled = !this.mobile && q !== 'low';
    this.renderer.shadowMap.type = q === 'low' ? THREE.BasicShadowMap : THREE.PCFSoftShadowMap;
    // Use the same wide-range display transform as the showroom. AgX preserves livery hue in
    // bright highlights and gives the scanned road materials more natural highlight roll-off.
    this.renderer.toneMapping = THREE.AgXToneMapping;
    // The procedural sky and road albedo are both authored for open daylight. A little exposure
    // headroom on desktop restores colour in the shaded side of the car without lifting the
    // highlights into white; phones retain the cooler, lower-power baseline.
    this.renderer.toneMappingExposure = this.mobile ? 1.0
      : this.settings.quality === 'cinematic' ? 1.09 : q === 'high' ? 1.055 : 1.0;
    if (this.sun) {
      const size = this.mobile
        ? 512
        : (this.settings.quality === 'cinematic' ? 2048 : q === 'high' ? 1536 : q === 'medium' ? 1024 : 512);
      if (this.sun.shadow.mapSize.width !== size) {
        this.sun.shadow.map?.dispose?.();
        this.sun.shadow.map = null;
        this.sun.shadow.mapSize.set(size, size);
      }
      this.sun.castShadow = !this.mobile && q !== 'low';
      // Follow the player with a tighter orthographic shadow volume so a 2K/3K atlas spends more
      // texels on the road, cars and barriers near the camera instead of distant empty ground.
      // Keep the moving shadow atlas centred tightly on the racing line. A 200 m square throws
      // away most of the pixels on empty scenery and leaves car/kerb shadows visibly detached.
      const extent = this.settings.quality === 'cinematic' ? 68 : q === 'high' ? 82 : q === 'medium' ? 94 : 80;
      Object.assign(this.sun.shadow.camera, { left: -extent, right: extent, top: extent, bottom: -extent });
      this.sun.shadow.camera.updateProjectionMatrix();
    }
    this.applySkyQuality();
    this.syncRaceHdrEnvironment();
    this.syncRaceSkyPanorama();
    this.pausedSceneRendered = false;
    if (this.scene?.fog) this.scene.fog.far = q === 'low' ? 2100 : q === 'medium' ? 2900
      : this.isCinematic() ? 3900 : 3500;
  }

  visualQuality() {
    // Cinematic adds a desktop post-process to the existing high geometry/material tier.
    return this.settings.quality === 'cinematic' ? 'high' : this.settings.quality;
  }

  isCinematic() {
    return !this.mobile && this.settings.quality === 'cinematic';
  }

  syncCinematicBloom() {
    this.postFx?.dispose();
    this.postFx = null;
    // Maximum keeps its HDR reflections, full scene detail and shadows, while the extra AO/bloom
    // passes belong to Cinematic. Reserving those passes for the top preset preserves GPU headroom
    // on Maximum without changing the lighting or materials used by the race itself.
    if (this.mobile || !this.isCinematic()) {
      if (this.renderer?.info) this.renderer.info.autoReset = true;
      return;
    }
    const effect = new CinematicBloom(this.renderer, { cinematic: this.isCinematic() });
    if (effect.enabled) {
      this.postFx = effect;
      // Keep draw-call and triangle telemetry inclusive of the world and composite passes.
      this.renderer.info.autoReset = false;
    } else {
      effect.dispose();
      this.renderer.info.autoReset = true;
    }
  }

  applySkyQuality() {
    if (!this.skyUniforms) return;
    const q = this.visualQuality();
    // Preserve cloud detail at desktop quality, but leave enough open sky for the track to read
    // as a bright daytime race instead of a flat grey overcast scene.
    // Phones use one inexpensive noise octave so the sky still has depth without paying for the
    // multi-octave desktop cloud shader. The previous zero-cloud phone sky read as a flat backdrop.
    // Keep more clear sky above the circuit; the same shader octaves remain enabled, so this adds
    // colour separation without increasing GPU work.
    this.skyUniforms.cloud.value = this.mobile ? 0.12 : q === 'low' ? 0.09 : q === 'medium' ? 0.18
      : this.isCinematic() ? 0.62 : 0.52;
    // Medium uses two octaves; high adds fine wisps. The extra branches stay off phone GPUs.
    this.skyUniforms.cloudDetail.value = this.mobile || q === 'low' ? 0 : q === 'medium' ? 1 : 2;
  }

  computeQualityPixelRatio() {
    const q = this.visualQuality();
    const cinematic = this.isCinematic();
    const pixelCap = this.mobile
      ? (q === 'high' ? 1.55 : q === 'medium' ? 1.4 : 1.2)
      : (cinematic ? 2.0 : q === 'high' ? 1.7 : q === 'medium' ? 1.3 : 1.0);
    // A DPR cap alone still renders millions of pixels on a 4K display. Keep the output buffer
    // within a quality-tier budget, with the DPR cap remaining the upper bound on smaller screens.
    // These are backing-buffer pixels (CSS size x this scale), so mobile values must not be
    // fractions below 1: that was rendering a 390px-wide phone at only 280px before upscaling.
    const pixelBudget = this.mobile
      ? (q === 'high' ? 2_100_000 : q === 'medium' ? 1_350_000 : 900_000)
      : (cinematic ? 6_200_000 : q === 'high' ? 4_200_000 : q === 'medium' ? 3_000_000 : 1_900_000);
    const pixelBudgetCap = Math.sqrt(pixelBudget / Math.max(1, window.innerWidth * window.innerHeight));
    return Math.min(window.devicePixelRatio || 1, pixelCap, pixelBudgetCap);
  }

  targetFrameRate() {
    const selected = Number(this.settings.frameRate);
    return selected === 30 || selected === 60 ? selected : this.mobile ? 30 : 60;
  }

  setMobileRenderCadence(refreshHz) {
    if (!Number.isFinite(refreshHz) || refreshHz < 30) return;
    const target = this.targetFrameRate();
    if (Math.abs(target - this.mobileTargetFps) < 1.5) return;
    this.mobileTargetFps = target;
    this.renderInterval = 1000 / target;
  }

  adaptRenderResolution(renderCostMs, updateCostMs, presentedFps = NaN, missedRenderSlots = 0) {
    // Quality changes are an explicit preference. A temporary CPU spike must not silently leave
    // the chosen high-quality image at a smaller resolution or without its shadows.
    if (!this.settings.adaptiveQuality) return;
    const activeRace = this.state === 'racing' || this.state === 'countdown';
    // Ignore background and unfocused tabs: browsers throttle their callbacks even when the scene
    // is cheap, so that cadence is not useful evidence for changing quality.
    const focused = typeof document.hasFocus === 'function' ? document.hasFocus() : !document.hidden;
    if (!this.renderer || !activeRace || document.hidden || !focused) {
      this.adaptiveSlowSamples = 0;
      this.adaptiveFastSamples = 0;
      this.adaptiveLowFpsSamples = 0;
      this.adaptiveStableSamples = 0;
      if (!document.hidden && !activeRace && this.adaptiveShadowsDisabled) {
        this.renderer.shadowMap.enabled = !this.mobile && this.settings.quality !== 'low';
        this.adaptiveShadowsDisabled = false;
      }
      if (!document.hidden && !activeRace && this.postFx?.performanceLevel > 0) {
        this.postFx.setPerformanceLevel?.(0);
        this.pausedSceneRendered = false;
      }
      return;
    }
    // Race startup compiles materials, uploads scenery and settles the shadow atlas. Let those
    // one-off frames finish before lowering desktop resolution; only sustained in-race cadence
    // should trade image sharpness for speed. Phone thermals still use their immediate guard.
    if (!this.mobile && performance.now() < this.renderWarmupUntil) {
      this.adaptiveSlowSamples = 0;
      this.adaptiveFastSamples = 0;
      this.adaptiveLowFpsSamples = 0;
      this.adaptiveStableSamples = 0;
      return;
    }
    // render() timing measures CPU submission, not when the GPU finishes. In the foreground,
    // sustained presented FPS adds an end-to-end pressure signal for GPU-bound phones.
    const targetFps = this.targetFrameRate();
    // Use the presented cadence on desktop too. Startup shader compilation can make one CPU-side
    // render sample exceed 11 ms even while the game is holding 60 FPS; reducing resolution then
    // was leaving capable PCs permanently blurry because the old recovery threshold was 6.5 ms.
    const framePressure = (Number.isFinite(presentedFps) && presentedFps < targetFps - 1.5)
      || missedRenderSlots >= 2;
    const urgentFramePressure = (Number.isFinite(presentedFps) && presentedFps < targetFps - 4)
      || missedRenderSlots >= 6;
    // On desktop, CPU submission time does not say that the GPU missed its frame deadline. It was
    // repeatedly cutting a stable 60 FPS image to 0.9x just because submission crossed 14 ms once.
    // Use actual presented cadence there; phones keep the submission guard as extra thermal cover.
    const renderPressure = framePressure || (this.mobile && renderCostMs > 14);
    const slow = renderPressure;
    const fast = renderCostMs < 10
      && updateCostMs < (this.mobile ? 6 : 4)
      && (!Number.isFinite(presentedFps) || presentedFps >= targetFps - 1)
      && missedRenderSlots === 0;
    if (slow) {
      this.adaptiveSlowSamples++;
      this.adaptiveFastSamples = 0;
    } else if (fast) {
      this.adaptiveFastSamples++;
      this.adaptiveSlowSamples = 0;
    } else {
      this.adaptiveSlowSamples = 0;
      this.adaptiveFastSamples = 0;
    }

    const overloaded = (this.mobile || framePressure) && (renderCostMs > (this.mobile ? 24 : 18)
      || updateCostMs > (this.mobile ? 12 : 9)
      || (Number.isFinite(presentedFps) && presentedFps < targetFps - 8)
      || missedRenderSlots >= 6);
    const recovered = renderCostMs < (this.mobile ? 12 : 10)
      && updateCostMs < (this.mobile ? 6 : 4.5)
      && (!Number.isFinite(presentedFps) || presentedFps >= targetFps - 1)
      && missedRenderSlots === 0;
    if (overloaded) {
      this.adaptiveLowFpsSamples++;
      this.adaptiveStableSamples = 0;
    } else if (recovered) {
      this.adaptiveStableSamples++;
      this.adaptiveLowFpsSamples = 0;
    } else {
      this.adaptiveLowFpsSamples = 0;
      this.adaptiveStableSamples = 0;
    }

    // On desktop GPUs, the directional shadow pass can dominate the frame. Drop it only after
    // measured sustained frame work crosses the budget; restore it after a longer stable period.
    if (!this.mobile && !this.adaptiveShadowsDisabled && this.adaptiveLowFpsSamples >= 3) {
      this.renderer.shadowMap.enabled = false;
      this.adaptiveShadowsDisabled = true;
    } else if (this.adaptiveShadowsDisabled && this.adaptiveStableSamples >= 15) {
      this.renderer.shadowMap.enabled = this.settings.quality !== 'low';
      this.adaptiveShadowsDisabled = false;
    }

    // Reuse the existing HDR targets while shedding full-screen work. Recover one tier at a time
    // so the return of bloom/AO cannot oscillate after a single easy section of track.
    const effectLevel = this.postFx?.performanceLevel || 0;
    if (!this.mobile && this.postFx?.setPerformanceLevel) {
      if (this.adaptiveLowFpsSamples >= 6 && effectLevel < 2) this.postFx.setPerformanceLevel(2);
      else if (this.adaptiveLowFpsSamples >= 3 && effectLevel < 1) this.postFx.setPerformanceLevel(1);
      else if (this.adaptiveStableSamples >= 15 && effectLevel > 0) this.postFx.setPerformanceLevel(effectLevel - 1);
    }
    if (this.adaptiveStableSamples >= 15) this.adaptiveStableSamples = 0;

    // Keep the desktop drawing buffer fixed during a race. Resizing the canvas and every
    // post-processing target while the GPU is busy can briefly clear the scene (most visible
    // on fast cars when scenery load changes quickly). Desktop performance adaptation uses
    // shadows and full-screen effects; render scale stays as selected when the race was created.
    if (!this.mobile) return;

    let next = this.renderPixelRatio;
    // Keep the road markings and car edges sharp unless the measured render workload is high.
    // Low quality retains a lower floor for weaker GPUs and phones keep their thermal budget.
    const visualQuality = this.visualQuality();
    const desktopFloor = this.settings.quality === 'cinematic' ? 0.68
      : visualQuality === 'high' ? 0.84 : visualQuality === 'medium' ? 0.78 : 0.68;
    // Keep native resolution while the phone meets its 30 FPS target. If it cannot sustain that
    // cadence, allow a temporary scale floor of 0.8; the quadratic pixel reduction can relieve a
    // GPU-bound device, and the recovery path raises it again after stable frames return.
    const floor = Math.min(this.qualityPixelRatio, this.mobile ? 0.8 : desktopFloor);
    if (this.adaptiveSlowSamples >= (urgentFramePressure ? 1 : 2) && next > floor + 0.005) {
      next = Math.max(floor, next - 0.1);
      this.adaptiveSlowSamples = 0;
    } else if (this.adaptiveFastSamples >= 8 && next < this.qualityPixelRatio - 0.005) {
      next = Math.min(this.qualityPixelRatio, next + 0.04);
      this.adaptiveFastSamples = 0;
    }
    if (Math.abs(next - this.renderPixelRatio) < 0.005) return;
    this.renderPixelRatio = next;
    // WebGLRenderer.setPixelRatio already resizes its drawing buffer. Avoid doing it a second time.
    this.renderer.setPixelRatio(next);
    this.postFx?.resize();
    this.pausedSceneRendered = false;
  }

  resize() {
    if (!this.renderer) return;
    const qualityLimit = this.computeQualityPixelRatio();
    this.qualityPixelRatio = qualityLimit;
    if (this.renderPixelRatio > qualityLimit) {
      this.renderPixelRatio = qualityLimit;
      this.renderer.setPixelRatio(qualityLimit);
    }
    this.camera.aspect = window.innerWidth / window.innerHeight;
    this.camera.updateProjectionMatrix();
    this.renderer.setSize(window.innerWidth, window.innerHeight, false);
    this.postFx?.resize();
    this.pausedSceneRendered = false;
  }

  initSky() {
    this.sunOffset = new THREE.Vector3(84, 210, -130);
    this.skyUniforms = skyUniforms();
    // one direction for both the dome and the shadow-casting light, or the highlights on the cars
    // point somewhere the sun is not
    this.skyUniforms.sunDir.value.copy(this.sunOffset).normalize();
    // The bright disc in the bundled race sky is at u≈0.86. Rotate its azimuth to the
    // same direction as the directional sun so the sky and the car highlights agree.
    const sunU = Math.atan2(this.skyUniforms.sunDir.value.z, this.skyUniforms.sunDir.value.x)
      / (Math.PI * 2) + 0.5;
    this.skyUniforms.photoSkyRotation.value = 0.86 - sunU;
    this.applySkyQuality();
    const sky = skyMesh(this.skyUniforms, 1500);
    this.sky = sky;
    this.scene.add(sky);
    // Match distant haze to the bright daytime horizon. A neutral grey veil was flattening the
    // entire circuit and erasing the separation between the green infield and the blue ridges.
    const haze = this.skyUniforms.bottomColor.value.clone()
      .lerp(this.skyUniforms.horizonColor.value, 0.14)
      .multiplyScalar(0.88);
    const visualQuality = this.visualQuality();
    const fogFar = visualQuality === 'low' ? 2100 : visualQuality === 'medium' ? 2900
      : this.isCinematic() ? 3900 : 3500;
    // Delay the haze so the close racing line stays crisp, then let it blend the far terrain into
    // the bright horizon instead of cutting the world off at a grey wall.
    this.scene.fog = new THREE.Fog(haze, 1120, fogFar);
    this.proceduralEnvironmentTarget = buildEnvironment(this.renderer, this.skyUniforms);
    this.environmentTarget = this.proceduralEnvironmentTarget;
    this.scene.environment = this.environmentTarget.texture;
    this.syncRaceHdrEnvironment();
    this.syncRaceSkyPanorama();
  }

  /** High presets blend the bundled race-day panorama into the procedural sky. */
  syncRaceSkyPanorama() {
    const uniforms = this.skyUniforms;
    if (!uniforms) return;
    const wantsPanorama = ['high', 'cinematic'].includes(this.settings.quality);
    // Use one blend on both the first load and quality changes; the custom panorama has stronger
    // blue/cloud separation than the older grey plate and can carry more of the desktop sky.
    const mix = this.mobile ? 0.46 : this.isCinematic() ? 0.72 : 0.54;
    if (!wantsPanorama) {
      uniforms.photoSkyMix.value = 0;
      if (this.skyPanoramaTexture) {
        uniforms.photoSky.value = null;
        this.skyPanoramaTexture.dispose();
        this.skyPanoramaTexture = null;
      }
      this.syncRaceSkyEnvironment(null);
      return;
    }
    if (this.skyPanoramaTexture) {
      uniforms.photoSky.value = this.skyPanoramaTexture;
      uniforms.photoSkyMix.value = mix;
      this.syncRaceSkyEnvironment(this.skyPanoramaTexture);
      return;
    }
    if (this.skyPanoramaLoading) return;

    this.skyPanoramaLoading = true;
    const url = new URL(this.mobile
      ? '../assets/graphics/apex-race-sky-mobile-v1.jpg'
      : '../assets/graphics/apex-race-sky-equirect-v1.png', import.meta.url);
    new THREE.TextureLoader().load(url.href, (texture) => {
      this.skyPanoramaLoading = false;
      if (this.renderer && ['high', 'cinematic'].includes(this.settings.quality)) {
        texture.colorSpace = THREE.SRGBColorSpace;
        texture.wrapS = THREE.RepeatWrapping;
        texture.wrapT = THREE.ClampToEdgeWrapping;
        texture.anisotropy = this.mobile ? 2 : this.isCinematic() ? 12 : 8;
        texture.generateMipmaps = true;
        texture.minFilter = THREE.LinearMipmapLinearFilter;
        texture.magFilter = THREE.LinearFilter;
        this.skyPanoramaTexture = texture;
        this.skyUniforms.photoSky.value = texture;
        // Let the authored sky carry the desktop cloud detail while blending into the procedural
        // horizon. Phones keep a lighter mix so this texture remains a small bandwidth cost.
        this.skyUniforms.photoSkyMix.value = this.mobile ? 0.46 : this.isCinematic() ? 0.72 : 0.54;
        this.syncRaceSkyEnvironment(texture);
        this.pausedSceneRendered = false;
      } else {
        texture.dispose();
      }
    }, undefined, (error) => {
      this.skyPanoramaLoading = false;
      console.info('APEX: photographed sky unavailable; using the procedural sky.', error);
    });
  }

  /**
   * Mobile skips the large HDR probe to protect memory and startup time. Once the small, bundled
   * race sky is decoded, prefilter it once into a compact reflection probe. This runs only while
   * entering a high-quality session; the race loop samples the finished map without extra passes.
   */
  syncRaceSkyEnvironment(texture) {
    const useSkyProbe = !!texture && this.mobile
      && ['high', 'cinematic'].includes(this.settings.quality)
      && this.renderer && this.scene;
    if (!useSkyProbe) {
      if (this.raceSkyEnvironmentTarget) {
        if (this.environmentTarget === this.raceSkyEnvironmentTarget) {
          this.environmentTarget = this.proceduralEnvironmentTarget;
          if (this.scene) this.scene.environment = this.proceduralEnvironmentTarget?.texture || null;
        }
        this.raceSkyEnvironmentTarget.dispose();
        this.raceSkyEnvironmentTarget = null;
      }
      return;
    }
    if (this.raceSkyEnvironmentTarget) {
      this.environmentTarget = this.raceSkyEnvironmentTarget;
      this.scene.environment = this.raceSkyEnvironmentTarget.texture;
      return;
    }
    try {
      const reflectionSource = texture.clone();
      reflectionSource.mapping = THREE.EquirectangularReflectionMapping;
      reflectionSource.offset.x = this.skyUniforms?.photoSkyRotation?.value || 0;
      reflectionSource.needsUpdate = true;
      const pmrem = new THREE.PMREMGenerator(this.renderer);
      pmrem.compileEquirectangularShader();
      const target = pmrem.fromEquirectangular(reflectionSource);
      pmrem.dispose();
      reflectionSource.dispose();
      this.raceSkyEnvironmentTarget = target;
      this.environmentTarget = target;
      this.scene.environment = target.texture;
    } catch (error) {
      console.info('APEX: compact race reflections unavailable; keeping the procedural mobile probe.', error);
    }
  }

  /** Desktop high presets use the bundled HDRI for broad, directionally rich paint reflections.
   *  The procedural dome remains the visible sky and the always-available fallback; phones avoid
   *  both the float texture allocation and PMREM conversion. */
  syncRaceHdrEnvironment() {
    if (!this.scene || !this.proceduralEnvironmentTarget) return;
    const wantsHdr = !this.mobile && ['high', 'cinematic'].includes(this.settings.quality);
    if (!wantsHdr) {
      this.environmentTarget = this.proceduralEnvironmentTarget;
      this.scene.environment = this.proceduralEnvironmentTarget.texture;
      this.pausedSceneRendered = false;
      return;
    }
    if (this.raceHdrTarget) {
      this.environmentTarget = this.raceHdrTarget;
      this.scene.environment = this.raceHdrTarget.texture;
      this.raceHdrName = this.raceHdrName || 'racetrack-hdr';
      return;
    }
    if (this.raceHdrLoadPromise) return this.raceHdrLoadPromise;
    const renderer = this.renderer;
    this.raceHdrLoadPromise = buildRaceHdrEnvironment(renderer)
      .then((result) => {
        if (!result?.target) return;
        this.raceHdrTarget = result.target;
        this.raceHdrName = result.name || 'racetrack-hdr';
        // A resize or quality change can happen while the local HDR is being decoded. Only swap
        // the reflection probe in when the desktop high preset is still active.
        if (this.renderer === renderer && !this.mobile
            && ['high', 'cinematic'].includes(this.settings.quality)) {
          this.environmentTarget = result.target;
          this.scene.environment = result.target.texture;
          this.pausedSceneRendered = false;
        }
      })
      .catch((error) => {
        // Keep the existing procedural probe if WebGL float support or the bundled asset is absent.
        console.info('APEX: HDR reflections unavailable; using the procedural sky probe.', error);
      })
      .finally(() => { this.raceHdrLoadPromise = null; });
    return this.raceHdrLoadPromise;
  }

  setVenueDaylight() {
    // Choose daylight by venue, with a common neutral white balance on the cars.
    const light = {
      park:     {sun:[95,170,-125], key:0xfff0d4, sky:0x477fa7, haze:0xc3d5d6, near:740},
      mountain: {sun:[-155,138,-75],key:0xffefd6, sky:0x5886a5, haze:0xb2c6cd, near:450},
      harbor:   {sun:[65,155,155],  key:0xf2f5ef, sky:0x71929e, haze:0xc7d5d5, near:490},
      drag:     {sun:[-145,106,90], key:0xffe5bd, sky:0x7696aa, haze:0xd1cbba, near:860},
    }[this.track.theme];
    if (!light) return;
    this.sunOffset.fromArray(light.sun);
    const direction=this.skyUniforms.sunDir.value.copy(this.sunOffset).normalize();
    this.skyUniforms.photoSkyRotation.value=.86-(Math.atan2(direction.z,direction.x)/(Math.PI*2)+.5);
    this.skyUniforms.topColor.value.setHex(light.sky);
    this.skyUniforms.horizonColor.value.setHex(light.haze);
    this.skyUniforms.sunColor.value.setHex(light.key);
    this.scene.fog.color.setHex(light.haze);
    this.scene.fog.near=light.near;
    this.sun.color.setHex(light.key);
    this.sun.position.copy(this.sun.target.position).add(this.sunOffset);
  }

  initLights() {
    const q = this.visualQuality();
    // the environment map already carries the sky's diffuse contribution, so the fill lights are
    // reduced to what a map cannot do: a crisp directional term and shadows
    // Keep a soft sky fill for legibility, but leave enough room between lit surfaces and shade
    // for the cars, trees and barriers to keep their form under the race-day sun.
    // A modest sky fill keeps dark paint, tyres and tree canopies readable without flattening the
    // directional daylight or changing mobile draw cost.
    // Desktop cinematic/high already has a real HDR reflection probe and a strong directional
    // sun. A full-strength hemisphere on top of both flattened the lighting across road, foliage,
    // and body panels; let the sun shape the scene while keeping phone presets bright and legible.
    const skyFill = this.mobile ? 1.14 : this.isCinematic() ? 0.64 : q === 'high' ? 0.72 : 0.84;
    this.scene.add(new THREE.HemisphereLight(0xc7e6ff, 0x71885f, skyFill));
    const sun = new THREE.DirectionalLight(0xfff3dc, 3.0);
    sun.position.copy(this.sunOffset);
    sun.target.position.set(0, 0, 0);
    sun.castShadow = !this.mobile && q !== 'low';
    const size = this.mobile
      ? 512
        : (this.settings.quality === 'cinematic' ? 2048 : q === 'high' ? 1536 : q === 'medium' ? 1024 : 512);
    sun.shadow.mapSize.set(size, size);
    const extent = this.settings.quality === 'cinematic' ? 68 : q === 'high' ? 82 : q === 'medium' ? 94 : 80;
    Object.assign(sun.shadow.camera, { left: -extent, right: extent, top: extent, bottom: -extent, near: 1, far: 430 });
    sun.shadow.bias = -0.00025;
    // A large normal bias hides acne but pushes the shadow off the tyres and underbody, making the
    // car look as if it floats. Tighten it now that the map covers a smaller, higher-resolution area.
    sun.shadow.normalBias = 0.018;
    this.scene.add(sun);
    this.scene.add(sun.target);
    this.sun = sun;
  }

  initCars() {
    if (this.net?.role === 'client' && this.net.roster) {
      this.buildFromRoster(this.net.roster);
      return;
    }
    const spectate = this.net?.role === 'host' && !this.net.hostPlays;
    const seats = this.net?.role === 'host' ? this.net.seatsList : [];
    const activeSeats = this.settings.mode === 'drag' ? seats.slice(0, 1) : seats;
    const stockPlayerSpec = specById(this.settings.car);
    const selectedSetup=validateSetup(stockPlayerSpec,this.settings.vehicleSetup,this.settings.careerTune||{}).setup;
    const playerSpec = this.net ? stockPlayerSpec : tuneCarSpec(stockPlayerSpec, selectedSetup.installed);
    if(!this.net)playerSpec.setup=selectedSetup;
    const racers = [];
    if (!spectate) {
      racers.push({
        kind: 'local',
        nid: LOCAL_NID,
        name: this.settings.nick || 'Вы',
        spec: this.settings.carColor ? { ...playerSpec, color: this.settings.carColor } : playerSpec,
        paint: this.settings.paintIndex ?? 0,
      });
    }
    // A phone takes the grid slot next to the host's own car, ahead of the AI: whoever is watching
    // a race live should see the humans in front of the computers.
    for (const s of activeSeats) {
      racers.push({ kind: 'remote', nid: seatNid(s.id), name: s.name, spec: specById(s.car), paint: s.paint });
    }
    const careerEvent = this.net ? null : CAREER_EVENTS.find((event) => event.id === this.settings.careerEventId);
    const eventRoster = careerEvent ? eligibleRoster(careerEvent) : CAR_SPECS;
    const raceRoster = eventRoster.length ? eventRoster : [playerSpec];
    const otherSpecs = raceRoster.filter((c) => c.id !== playerSpec.id);
    const weakest = otherSpecs.length
      ? otherSpecs.reduce((a, b) => carPerformance(a) < carPerformance(b) ? a : b)
      : raceRoster[0];
    const specs = raceRoster.filter((c) => c.id !== weakest.id || raceRoster.length === 1);
    // Rotate the catalog around the selected model so it is represented as an AI rival too, even
    // when it appears late in the garage list. This also lets every model enter a capped grid as
    // the player's choice changes instead of permanently hiding the last few catalog entries.
    const playerSpecIndex = specs.findIndex((car) => car.id === playerSpec.id);
    const aiSpecs = playerSpecIndex > 0
      ? [...specs.slice(playerSpecIndex), ...specs.slice(0, playerSpecIndex)]
      : specs;
    const aiCount = this.settings.mode === 'drag' ? Math.max(0, 2 - racers.length) : this.opponentCount;
    for (let i = 0; i < aiCount; i++) {
      const base = this.settings.mode === 'drag' && i === 0 && this.settings.dragRivalCar
        ? specById(this.settings.dragRivalCar)
        : aiSpecs[i % aiSpecs.length];
      const livery = AI_LIVERY[i % AI_LIVERY.length];
      racers.push({
        kind: 'ai',
        nid: AI_NID + i,
        name: AI_NAMES[i % AI_NAMES.length],
        spec: { ...base, color: livery.color, accent: livery.accent },
        livery,
      });
    }
    this.assembleField(startingGridCars(racers, { ...this.settings, qualifyingGrid: null }));
  }

  /** Build one Vehicle per racer, laid out on the staggered grid, and hand the AI their drivers. */
  opponentModelDetail() {
    // Full cockpit, wheel, brake and tyre detail belongs on every desktop car at both high and
    // cinematic quality. Cinematic used to fall through to the reduced mesh, so upgrading the
    // player car left the rivals visibly hollow. Phones and medium/low desktop retain the cheaper
    // mesh to protect frame time and battery.
    return !this.mobile && (this.visualQuality() === 'high' || this.visualQuality() === 'cinematic')
      ? 'full'
      : 'reduced';
  }

  assembleField(racers) {
    this.graphicsWarmupPending = true;
    const grid = this.gridSlots(racers.length);
    this.cars.forEach((c) => disposeNode(c.mesh));
    this.cars = [];
    this.ai = [];
    const materialPool = new Map();

    racers.forEach((r, i) => {
      const car = new Vehicle(r.spec, this.track, {
        num: i + 1,
        isPlayer: r.kind === 'local',
        livery: r.livery,
        detail: r.kind === 'local' ? 'full' : this.opponentModelDetail(),
      });
      shareCarMaterials(car.mesh, materialPool);
      prepareCarBatches(car.mesh, this.renderer);
      car.name = r.name;
      car.nid = r.nid;
      car.paintIndex = r.paint;
      car.color = r.spec.color ?? car.color;
      car.local = r.kind === 'local';
      car.remote = r.kind === 'remote';
      car.manual = !car.powertrain.electric && r.kind === 'local' && this.settings.transmission === 'manual';
      if (car.remote) {
        car.remoteInput = { throttle: 0, brake: 1, steer: 0, handbrake: false, reverse: false };
        car.remoteAge = 0;
      }
      const slot = grid[i] || grid[0];
      car.placeAt(slot.x, slot.z, slot.yaw);
      car.progress = car.surface.s - this.track.length;
      this.scene.add(car.mesh);
      this.cars.push(car);
      if (r.kind === 'ai') {
        // The class is chosen here and rolled into a driver inside AIDriver: the row of the grid a car
        // starts on makes it a shade quicker or slower than its team-mate, which is what keeps a
        // lower-tier field from arriving at the first corner four-wide and identical. In the elite
        // tier the field keeps its individual styles, but does not lose raw pace because of grid row.
        const paceJitter = this.settings.difficulty === 'insane' ? 0.006 : 0.028;
        const driver = new AIDriver(car, this.track, {
          tier: this.settings.difficulty,
          jitter: (i % 3) * paceJitter,
          seed: i + 1,
        });
        car.driver = driver;
        car.aiInput = PARKED;
        car.aiAccumulator = 0;
        if (this.settings.mode === 'drag') {
          const base = { easy: 0.58, normal: 0.4, hard: 0.27, insane: 0.17 }[this.settings.difficulty] || 0.4;
          car.dragReaction = base + ((i * 37) % 7) * (this.settings.difficulty === 'insane' ? 0.012 : 0.035);
          car.dragShiftPoint = 0.78 + ((i * 13) % 5) * 0.035;
          car.manual = !car.powertrain.electric;
        }
        this.ai.push(driver);
      }
    });

    // With nobody at the wheel on this machine the camera still needs a subject, and the leader is
    // what a spectator looks for.
    this.player = this.cars.find((c) => c.local) || this.cars[0] || null;
    this.rig?.syncCockpitOcclusion(this.player);
    this.fieldSize = this.cars.length;
    this.aiCount = this.ai.length;
    this.laps = this.settings.laps || 3;
    this.resortStandings(true);
    this.createOpponentLod();
    this.hud?.attach(this.cars);
  }

  createOpponentLod() {
    const previous = this.opponentLod;
    if (previous) {
      this.scene?.remove(previous.group);
      previous.group.traverse((node) => {
        node.geometry?.dispose?.();
        if (node.isInstancedMesh) node.dispose();
        if (Array.isArray(node.material)) node.material.forEach((material) => material?.dispose?.());
        else node.material?.dispose?.();
      });
    }
    const opponents = this.cars.filter((car) => !car.local && car !== this.player);
    if (!opponents.length || !this.scene) {
      this.opponentLod = null;
      return;
    }

    // Only distant rivals use this shared silhouette. Near the player, detailed models remain; the
    // proxy also covers remote human cars so an online grid does not multiply draw calls.
    const group = new THREE.Group();
    const translucentRemote = this.net?.role === 'client';
    const bodyGeometry = lowDetailVehicleGeometry(false);
    const bodyMaterial = new THREE.MeshStandardMaterial({
      color: 0xffffff, roughness: 0.43, metalness: 0.24,
      transparent: translucentRemote, opacity: translucentRemote ? 0.58 : 1, depthWrite: !translucentRemote,
    });
    const body = new THREE.InstancedMesh(bodyGeometry, bodyMaterial, opponents.length);
    body.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    body.frustumCulled = false;
    body.castShadow = false;
    body.receiveShadow = false;
    body.visible = false;

    const cabin = new THREE.InstancedMesh(
      lowDetailVehicleGeometry(true),
      new THREE.MeshStandardMaterial({
        color: 0x19242b, roughness: 0.22, metalness: 0.16,
        transparent: translucentRemote, opacity: translucentRemote ? 0.42 : 1, depthWrite: !translucentRemote,
      }),
      opponents.length
    );
    cabin.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    cabin.frustumCulled = false;
    cabin.castShadow = false;
    cabin.receiveShadow = false;
    cabin.visible = false;

    const wheels = new THREE.InstancedMesh(
      new THREE.CylinderGeometry(0.5, 0.5, 1, 8, 1),
      new THREE.MeshStandardMaterial({
        color: 0x15191d, roughness: 0.92,
        transparent: translucentRemote, opacity: translucentRemote ? 0.5 : 1, depthWrite: !translucentRemote,
      }),
      opponents.length * 4
    );
    wheels.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    wheels.frustumCulled = false;
    wheels.castShadow = false;
    wheels.receiveShadow = false;
    wheels.visible = false;

    // Distant cars keep readable front/rear signatures while their full cockpit and panel meshes
    // are culled. One instanced draw covers every proxy car, so this costs almost nothing on mobile.
    const lights = new THREE.InstancedMesh(
      new THREE.BoxGeometry(1, 0.028, 0.012),
      new THREE.MeshBasicMaterial({
        color: 0xffffff, toneMapped: false,
        transparent: translucentRemote, opacity: translucentRemote ? 0.62 : 1,
        depthWrite: !translucentRemote,
      }),
      opponents.length * 2
    );
    lights.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    lights.frustumCulled = false;
    lights.castShadow = false;
    lights.receiveShadow = false;
    lights.visible = false;

    group.add(body, cabin, wheels, lights);
    const silhouettes = new Map();
    const slots = opponents.map(car => {
      const make = car.mesh.userData.farSilhouette;
      if (!make) return null;
      if (!silhouettes.has(make)) silhouettes.set(make, { count: 0 });
      const batch = silhouettes.get(make);
      return { batch, slot: batch.count++ };
    });
    for (const [make, batch] of silhouettes) {
      const material = bodyMaterial.clone();
      material.vertexColors = true;
      material.side = THREE.DoubleSide;
      material.forceSinglePass = true;
      const mesh = new THREE.InstancedMesh(make(), material, batch.count);
      mesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
      mesh.frustumCulled = false;
      mesh.visible = false;
      group.add(mesh);
      batch.mesh = mesh;
    }
    this.scene.add(group);
    this.opponentLod = {
      group, cars: opponents, body, cabin, wheels, lights, silhouettes, slots,
      detailDistanceSq: this.opponentDetailDistance() ** 2,
      distanceSq: new Float64Array(opponents.length),
      selectionSq: new Float64Array(opponents.length),
      detailOrder: opponents.map((_, i) => i),
      detailFlags: new Uint8Array(opponents.length),
      // 255 means the proxy transform has not yet been initialized. Thereafter transforms only
      // change when an opponent is distant or crosses the LOD boundary.
      farFlags: new Uint8Array(opponents.length).fill(255),
      dummy: new THREE.Object3D(),
      wheelRotation: new THREE.Quaternion().setFromAxisAngle(new THREE.Vector3(0, 0, 1), Math.PI / 2),
      wheelOffsets: [
        [-1, 1], [1, 1], [-1, -1], [1, -1],
      ],
    };
    for (let i = 0; i < opponents.length; i++) {
      const car = opponents[i];
      const color = new THREE.Color(car.color ?? car.spec.color ?? 0xffffff);
      body.setColorAt(i, color);
      const custom = slots[i];
      if (custom) custom.batch.mesh.setColorAt(custom.slot, color);
      lights.setColorAt(i * 2, new THREE.Color(0xa8bbc4));
      lights.setColorAt(i * 2 + 1, new THREE.Color(0xa91220));
    }
    if (lights.instanceColor) lights.instanceColor.needsUpdate = true;
    this.updateOpponentLod();
  }

  updateOpponentLod() {
    const lod = this.opponentLod;
    const focus = this.player;
    if (!lod || !focus) return;
    lod.detailDistanceSq = this.opponentDetailDistance() ** 2;
    const {
      dummy, cars, body, cabin, wheels, lights, wheelRotation, wheelOffsets, silhouettes, slots,
      detailDistanceSq, distanceSq, selectionSq, detailOrder, detailFlags, farFlags,
    } = lod;
    const small = 0.0001;
    let hasDistantOpponent = false;
    let hasSharedSilhouette = false;
    for (const batch of silhouettes.values()) batch.visible = false;
    let matricesChanged = false;
    let coloursChanged = false;
    const write = (mesh, index, car, ox, oy, oz, sx, sy, sz, wheel = false) => {
      const angle = -car.yaw;
      const sin = Math.sin(angle);
      const cos = Math.cos(angle);
      dummy.position.set(
        car.pos.x + ox * cos + oz * sin,
        car.pos.y + oy,
        car.pos.z - ox * sin + oz * cos
      );
      dummy.quaternion.setFromAxisAngle(UP, angle);
      if (wheel) dummy.quaternion.multiply(wheelRotation);
      dummy.scale.set(sx, sy, sz);
      dummy.updateMatrix();
      mesh.setMatrixAt(index, dummy.matrix);
    };
    for (let i = 0; i < cars.length; i++) {
      const car = cars[i];
      const dx = car.pos.x - focus.pos.x;
      const dz = car.pos.z - focus.pos.z;
      const d2 = dx * dx + dz * dz;
      distanceSq[i] = d2;
      // A small preference for a model already in the detailed set prevents two packed cars from
      // swapping model tiers every frame when they run side by side.
      selectionSq[i] = d2 * (farFlags[i] === 0 ? 0.94 : 1);
      detailOrder[i] = i;
    }
    detailOrder.sort((a, b) => selectionSq[a] - selectionSq[b]);
    detailFlags.fill(0);
    const detailBudget = this.opponentDetailBudget();
    let detailed = 0;
    for (const i of detailOrder) {
      const wasDetailed = farFlags[i] === 0;
      const hysteresis = wasDetailed ? 1.12 : 1;
      if (distanceSq[i] <= detailDistanceSq * hysteresis && detailed < detailBudget) {
        detailFlags[i] = 1;
        detailed++;
      }
    }

    for (let i = 0; i < cars.length; i++) {
      const car = cars[i];
      const wasFar = farFlags[i] === 1;
      const initialized = farFlags[i] !== 255;
      const far = detailFlags[i] === 0;
      const custom = slots[i];
      hasDistantOpponent ||= far;
      hasSharedSilhouette ||= far && !custom;
      if (custom) custom.batch.visible ||= far;
      car.mesh.visible = !far;
      // Close rivals are already rendered with their full models. Do not rebuild their invisible
      // proxy matrices every frame; only update a proxy while it is visible or on a boundary change.
      if (far || wasFar || !initialized) {
        const b = car.spec.body;
        const scale = far ? 1 : small;
        const genericScale = custom ? small : scale;
        write(body, i, car, 0, 0.45, 0, b.W * genericScale, genericScale, b.L * 0.96 * genericScale);
        write(cabin, i, car, 0, 0.72, -b.L * 0.055, b.W * 0.58 * genericScale, 0.33 * genericScale, b.L * 0.31 * genericScale);
        if (custom) write(custom.batch.mesh, custom.slot, car, 0, 0, 0, scale, scale, scale);
        for (let w = 0; w < 4; w++) {
          const [side, end] = wheelOffsets[w];
          const wi = i * 4 + w;
          write(wheels, wi, car, side * (custom ? b.track * 0.5 : b.W * 0.43),
            b.wheelR, end * (custom ? car.spec.phys.wb * 0.5 : b.L * 0.31),
            b.wheelR * 2 * scale, 0.19 * scale, b.wheelR * 2 * scale, true);
        }
        // The front strip is a cool reflector and the rear strip a ruby lamp; both read at distance
        // without duplicating the detailed headlight assemblies or introducing per-car draw calls.
        const proxyLamps = custom?.batch.mesh.geometry.userData.proxyLamps;
        write(lights, i * 2, car, 0, proxyLamps?.head ?? (custom ? .374 : .45), b.L * (custom ? .498 : .475), b.W * 0.36 * scale, scale, scale);
        write(lights, i * 2 + 1, car, 0, proxyLamps?.tail ?? (custom ? .483 : .45), -b.L * (custom ? .499 : .475), b.W * 0.52 * scale, scale, scale);
        matricesChanged = true;
        coloursChanged = true;
      }
      farFlags[i] = far ? 1 : 0;
    }
    if (matricesChanged) {
      body.instanceMatrix.needsUpdate = true;
      cabin.instanceMatrix.needsUpdate = true;
      wheels.instanceMatrix.needsUpdate = true;
      lights.instanceMatrix.needsUpdate = true;
    }
    if (coloursChanged && lights.instanceColor) lights.instanceColor.needsUpdate = true;
    for (const batch of silhouettes.values()) {
      batch.mesh.visible = batch.visible;
      if (matricesChanged) batch.mesh.instanceMatrix.needsUpdate = true;
    }
    body.visible = hasSharedSilhouette;
    cabin.visible = hasSharedSilhouette;
    wheels.visible = hasDistantOpponent;
    lights.visible = hasDistantOpponent;
  }

  opponentDetailBudget() {
    const quality = this.visualQuality();
    if (this.mobile) return quality === 'high' ? 2 : 1;
    if (this.isCinematic()) return 7;
    if (quality === 'high') return 3;
    if (quality === 'low') return 1;
    return 3;
  }

  opponentDetailDistance() {
    // Spend full body, cockpit and wheel geometry where it can be read on screen. At a distance,
    // the coloured instanced silhouettes keep the grid identifiable while avoiding hundreds of
    // tiny material draws for cars only a few pixels tall.
    const quality = this.visualQuality();
    if (this.mobile) return quality === 'high' ? 26 : quality === 'medium' ? 20 : 16;
    if (this.isCinematic()) return 120;
    if (quality === 'high') return 64;
    if (quality === 'low') return 22;
    return 40;
  }

  /** Staggered starting grid laid out just before the finish line, pole nearest the line. */
  gridSlots(count) {
    const t = this.track;
    const slots = [];
    if (this.settings.mode === 'drag') {
      const lanes = [-2.6, 2.6];
      for (let i = 0; i < count; i++) {
        const lateral = lanes[i % 2];
        const row = Math.floor(i / 2);
        const f = t.at(t.dragStartS - row * 8);
        slots.push({ x: f.x + f.rx * lateral, z: f.z + f.rz * lateral, yaw: trackYawAt(f.tx, f.tz) });
      }
      return slots;
    }
    for (let row = 0; row < count; row++) {
      const s = t.length - 36 - row * 15;
      const side = row % 2 === 0 ? -1 : 1;
      const f = t.at(s);
      const off = side * 3.4;
      slots.push({ x: f.x + f.rx * off, z: f.z + f.rz * off, yaw: trackYawAt(f.tx, f.tz) });
    }
    return slots;
  }

  /** The phone's side of the field: identical cars to the host's, only nobody drives them but us. */
  buildFromRoster(ros) {
    const racers = (ros.s || []).map((s) => ({
      kind: s.i === this.net.you ? 'local' : 'ghost',
      nid: s.i,
      name: s.n,
      spec: specById(s.c),
      paint: s.p | 0,
      ai: s.k === 'a',
    }));
    this.aiCount = racers.filter((r) => r.ai).length;
    this.opponentCount = Math.max(0, racers.length - 1);
    const grid = this.gridSlots(racers.length);
    const keep = new Map(this.cars.map((c) => [c.nid, c]));
    for (const c of this.cars) if (!racers.some((r) => r.nid === c.nid)) disposeNode(c.mesh);
    this.cars = [];
    this.ai = [];
    racers.forEach((r, i) => {
      let car = keep.get(r.nid);
      if (car && (car.spec.id !== r.spec.id || car.num - 1 !== i)) {
        disposeNode(car.mesh);
        car = null;
      }
      if (!car) {
        car = new Vehicle(r.spec, this.track, {
          num: i + 1,
          isPlayer: r.kind === 'local',
          livery: r.livery,
          detail: r.kind === 'local' ? 'full' : this.opponentModelDetail(),
        });
        car.meshInWorld = false;
        this.scene.add(car.mesh);
      }
      if (this.trackChangedForRoster) car.meshInWorld = false;
      car.track = this.track;
      car.name = r.name;
      car.nid = r.nid;
      car.paintIndex = r.paint;
      car.local = r.kind === 'local';
      car.remote = false;
      car.ghost = r.kind === 'ghost';
      car.aiGhost = !!r.ai;
      car.isPlayer = car.local;
      car.manual = !car.powertrain.electric && car.local && (ros.g?.tr === 'manual');
      if (this.settings.mode === 'drag' && car.aiGhost) {
        const index = i + 1;
        const base = { easy: 0.58, normal: 0.4, hard: 0.27, insane: 0.17 }[this.settings.difficulty] || 0.4;
        car.dragReaction = base + ((index * 37) % 7) * (this.settings.difficulty === 'insane' ? 0.012 : 0.035);
        car.dragShiftPoint = 0.78 + ((index * 13) % 5) * 0.035;
        car.manual = !car.powertrain.electric;
      }
      car.driver = null;
      if (car.ghost) car.remoteInput = null;
      // A newly-created local seat is not special here: it needs a physical grid slot too. The old
      // code skipped placeAt for the local car, leaving a phone's first network car at world (0,0,0).
      // Keep existing world positions on later roster refreshes so a lobby update cannot teleport
      // a driver back to the start while the race is already moving.
      if (!car.meshInWorld) {
        const slot = grid[i] || grid[0];
        car.placeAt(slot.x, slot.z, slot.yaw);
        car.meshInWorld = true;
      }
      this.cars.push(car);
    });
    this.player = this.cars.find((c) => c.local) || this.cars[0] || null;
    if (ros.g?.lp) this.laps = ros.g.lp;
    this.trackChangedForRoster = false;
    this.dragDistanceM = Math.max(1, Number(ros.g?.dm) || this.dragDistanceM || 402.336);
    this.fieldSize = this.cars.length;
    this.resortStandings(true);
    this.hud?.attach(this.cars);
    // Online clients used to keep every remote car at full detail: the host path built the LOD
    // proxies, but the roster path did not. A full phone lobby can contain eight detailed cars.
    this.createOpponentLod();
  }

  carByNid(id) {
    return this.cars.find((c) => c.nid === id) || null;
  }

  /** A phone's seat id is the relay's connection number, kept in a band of its own so it can never
   *  collide with the host's car or an AI index inside a snapshot. */
  static seatNid(connId) {
    return seatNid(connId);
  }

  rankFromNet() {
    this.standings = [...this.cars].sort((a, b) => a.position - b.position);
  }

  /** The host said the field changed: rebuild without losing the camera subject. */
  setField() {
    const running = this.state !== 'idle';
    this.initCars();
    this.hud?.attach(this.cars);
    // A seat appearing or disappearing changes the grid, so a race in progress is re-launched from
    // the start line rather than continuing with cars teleported into the middle of a corner.
    if (running) this.start();
    else this.placeOnGrid();
  }

  initEffects() {
    const tex = this.smokeTexture();
    this.dust = [];
    const pool = this.mobile
      ? (this.visualQuality() === 'high' ? 28 : this.visualQuality() === 'medium' ? 20 : 12)
      : (this.visualQuality() === 'low' ? 24 : this.visualQuality() === 'medium' ? 40 : 60);
    for (let i = 0; i < pool; i++) {
      const s = new THREE.Sprite(
        new THREE.SpriteMaterial({ map: tex, transparent: true, opacity: 0, depthWrite: false, color: 0xdddddd })
      );
      s.visible = false;
      s.userData = { life: 0, max: 1, vel: new THREE.Vector3(), size: 1 };
      this.scene.add(s);
      this.dust.push(s);
    }
    this.dustCursor = 0;

    this.markCount = this.visualQuality() === 'low' ? 3200 : this.mobile ? 6000 : 10000;
    this.skidMarks = new SkidMarks(this.track, this.markCount);
    this.marks = this.skidMarks.mesh;
    this.scene.add(this.marks);
    this.initContactShadows();
  }

  /** A shared soft contact shadow keeps cars grounded when shadow maps are unavailable or adaptive. */
  initContactShadows() {
    const canvas = document.createElement('canvas');
    canvas.width = canvas.height = 128;
    const ctx = canvas.getContext('2d');
    const gradient = ctx.createRadialGradient(64, 64, 4, 64, 64, 62);
    gradient.addColorStop(0, 'rgba(0,0,0,0.62)');
    gradient.addColorStop(0.42, 'rgba(0,0,0,0.34)');
    gradient.addColorStop(1, 'rgba(0,0,0,0)');
    ctx.fillStyle = gradient;
    ctx.fillRect(0, 0, 128, 128);
    const texture = new THREE.CanvasTexture(canvas);
    texture.colorSpace = THREE.SRGBColorSpace;
    const geometry = new THREE.PlaneGeometry(1, 1);
    geometry.rotateX(-Math.PI / 2);
    const material = new THREE.MeshBasicMaterial({
      map: texture, color: 0x111519, transparent: true,
      opacity: this.mobile ? 0.72 : this.visualQuality() === 'low' ? 0.56 : 0.34,
      depthWrite: false, side: THREE.DoubleSide, toneMapped: false, forceSinglePass: true,
    });
    const carShadowCapacity = Math.max(16, this.cars.length);
    this.contactShadows = new THREE.InstancedMesh(geometry, material, carShadowCapacity);
    this.contactShadows.name = 'mobile-car-contact-shadows';
    this.contactShadows.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    this.contactShadows.frustumCulled = false;
    this.contactShadows.renderOrder = 1;

    // A single broad ellipse grounds the chassis, but it cannot show the four separate tyre
    // contact patches. Add those in one instanced draw so all cars keep the same clear connection
    // to the road on phones (where the directional shadow map is deliberately disabled) and on
    // desktop when the adaptive renderer turns its shadow atlas off.
    const wheelCanvas = document.createElement('canvas');
    wheelCanvas.width = wheelCanvas.height = 64;
    const wheelCtx = wheelCanvas.getContext('2d');
    const wheelGradient = wheelCtx.createRadialGradient(32, 32, 3, 32, 32, 31);
    wheelGradient.addColorStop(0, 'rgba(0,0,0,0.82)');
    wheelGradient.addColorStop(0.38, 'rgba(0,0,0,0.56)');
    wheelGradient.addColorStop(0.76, 'rgba(0,0,0,0.12)');
    wheelGradient.addColorStop(1, 'rgba(0,0,0,0)');
    wheelCtx.fillStyle = wheelGradient;
    wheelCtx.fillRect(0, 0, 64, 64);
    const wheelTexture = new THREE.CanvasTexture(wheelCanvas);
    wheelTexture.colorSpace = THREE.SRGBColorSpace;
    const wheelMaterial = new THREE.MeshBasicMaterial({
      map: wheelTexture, color: 0x080a0d, transparent: true,
      opacity: this.mobile ? 0.78 : 0.58,
      depthWrite: false, side: THREE.DoubleSide, toneMapped: false, forceSinglePass: true,
    });
    this.wheelContactShadows = new THREE.InstancedMesh(geometry, wheelMaterial, carShadowCapacity * 4);
    this.wheelContactShadows.name = 'tyre-contact-shadows';
    this.wheelContactShadows.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    this.wheelContactShadows.frustumCulled = false;
    this.wheelContactShadows.renderOrder = 1;
    this.contactShadowDummy = new THREE.Object3D();
    this.scene.add(this.contactShadows);
    this.scene.add(this.wheelContactShadows);
    this.updateContactShadows();
  }

  updateContactShadows() {
    const shadows = this.contactShadows;
    const tyreShadows = this.wheelContactShadows;
    if (!shadows || !tyreShadows) return;
    const dummy = this.contactShadowDummy;
    let bodyCount = 0;
    let tyreCount = 0;
    for (const car of this.cars) {
      if (bodyCount >= shadows.instanceMatrix.count) break;
      const body = car.spec.body;
      dummy.position.set(car.pos.x, car.surface.y + 0.018, car.pos.z);
      dummy.rotation.set(0, -car.yaw, 0);
      dummy.scale.set(body.W * 1.58, 1, body.L * 1.3);
      dummy.updateMatrix();
      shadows.setMatrixAt(bodyCount++, dummy.matrix);

      const wheelRadius = body.wheelR;
      const wScale = body.W / 1.9;
      for (const wheel of car.mesh.userData?.wheels || []) {
        if (tyreCount >= tyreShadows.instanceMatrix.count) break;
        const dx = wheel.userData.hx;
        const dz = wheel.userData.hz;
        const wx = car.pos.x - car.right.x * dx + car.forward.x * dz;
        const wz = car.pos.z - car.right.z * dx + car.forward.z * dz;
        const groundY = car.pos.y + wheel.position.y - wheelRadius + 0.012;
        const tyreWidth = (wheel.userData.front ? 0.25 : 0.29) * wScale;
        dummy.position.set(wx, groundY, wz);
        dummy.rotation.set(0, -car.yaw, 0);
        // The footprint is wider than it is long: a soft ellipse keeps the dark mark under the
        // actual contact patch instead of painting a second, miniature car shadow on the asphalt.
        dummy.scale.set(tyreWidth * 1.42, 1, wheelRadius * 0.92);
        dummy.updateMatrix();
        tyreShadows.setMatrixAt(tyreCount++, dummy.matrix);
      }
    }
    shadows.count = bodyCount;
    shadows.instanceMatrix.needsUpdate = true;
    tyreShadows.count = tyreCount;
    tyreShadows.instanceMatrix.needsUpdate = true;
  }

  clearMarks() {
    this.skidMarks?.clear();
  }

  smokeTexture() {
    const c = document.createElement('canvas');
    c.width = c.height = 64;
    const x = c.getContext('2d');
    const g = x.createRadialGradient(32, 32, 2, 32, 32, 30);
    g.addColorStop(0, 'rgba(255,255,255,0.9)');
    g.addColorStop(0.45, 'rgba(255,255,255,0.4)');
    g.addColorStop(1, 'rgba(255,255,255,0)');
    x.fillStyle = g;
    x.fillRect(0, 0, 64, 64);
    const t = new THREE.CanvasTexture(c);
    t.colorSpace = THREE.SRGBColorSpace;
    return t;
  }

  spawnPuff(x, y, z, color, size, life, vx, vy, vz) {
    if (!this.dust?.length) return;
    const s = this.dust[this.dustCursor++ % this.dust.length];
    s.visible = true;
    s.position.set(x, y, z);
    s.material.color.setHex(color);
    s.material.opacity = 0.8;
    s.scale.setScalar(size);
    const u = s.userData;
    u.life = life;
    u.max = life;
    u.size = size;
    u.vel.set(vx, vy, vz);
  }

  addSkidMark(car) {
    this.skidMarks?.updateCar(car);
  }

  // ------------------------------------------------------------ race flow
  start() {
    if (this.net?.role === 'client') {
      // a phone cannot start a race two rooms might be watching; the host's lights arrive as state
      this.hud?.toast('Старт даёт хост', 'info', 1800);
      return;
    }
    for(const driver of this.ai){driver.strictLimits=this.settings.sessionKind==='qualifying';driver.widePull=0;driver.driftHold=0;driver.buildSpeedProfile();}
    this.beginRaceSession();
    this.renderWarmupUntil = performance.now() + 7000;
    this.state = 'countdown';
    this.lights = 0;
    this.lightTimer = 0;
    this.goDelay = 0.8;
    this.lightsOut = false;
    this.raceClock = 0;
    this.lapClock = 0;
    this.dragGoAt = 0;
    this.cars.forEach((car) => {
      car.falseStart = false;
      car.dragPenaltyMs = 0;
      car.dragLaunched = false;
      car.remoteDragIntent = false;
    });
    this.input.setEnabled(false);
    this.hud?.show(true);
    if (this.settings.mode !== 'drag') this.hud?.centerMessage(this.track.name, this.track.description, 2200);
    this.hud?.setLights(this.settings.mode === 'drag' ? 0 : -1, this.settings.mode);
    if (this.settings.mode === 'drag') this.syncDragTree(0);
    this.clearMarks();
    this.resortStandings(true);
    this.net?.publish?.();
    this.net?.cmd('grid');
    if(!this.graphicsContextLost&&!this.graphicsRestoring)this.hooks.onState?.(this.state);
    else if(!this.net)this.pause();
  }

  beginRaceSession() {
    this.raceSessionId++;
    this.localResultsShown = false;
    this.telemetry=this.settings.sessionKind&&this.player?new Telemetry(this.player.spec.id,this.track.id,this.player.setup,{
      initialThermal:this.player.thermal,
      conditions:{ambient:this.player.thermalInput?.ambient??25,mode:this.settings.mode,transmission:this.settings.transmission},
      focus:this.settings.engineeringFocus||'engine'
    }):null;
    this.sessionStats = {
      distanceMeters: 0,
      offTrackSeconds: 0,
      driftSeconds: 0,
      topSpeedKmh: 0,
      collisions: 0,
      resets: 0,
      lastCollisionClock: -1e9,
    };
  }

  syncDragTree(index, falseStart = false) {
    const lamps = this.trackGroup?.getObjectByName?.('drag-start-tree')?.userData?.dragLamps;
    if (!lamps) return;
    lamps.amber.forEach((lamp, i) => {
      lamp.material.emissiveIntensity = index >= i + 1 ? 2.1 : 0.015;
    });
    lamps.green.material.emissiveIntensity = index >= 4 ? 2.1 : 0.015;
    lamps.red.material.emissiveIntensity = falseStart || index === -2 ? 2.1 : 0.015;
  }

  placeOnGrid() {
    this.audio?.prepareGrid?.();
    // Settings can change without initCars(). Reorder the existing vehicles on every restart.
    // Keep the array itself: the HUD and host roster share it.
    const ordered = startingGridCars(this.cars, this.settings, { client: this.net?.role === 'client' });
    this.cars.splice(0, this.cars.length, ...ordered);
    const slots = this.gridSlots(this.cars.length);
    this.cars.forEach((car, i) => {
      const slot = slots[i] || slots[0];
      car.resetEnergy?.();
      car.placeAt(slot.x, slot.z, slot.yaw);
      car.progress = car.surface.s - this.track.length;
      car.lap = 1;
      car.lapsDone = 0;
      car.started = false;
      car.gateCount = 0;
      car.lapTimes = [];
      car.bestLap = 0;
      car.validBest=0;car.lapInvalid=false;car.lastS=undefined;car.tyreTemp?.fill(65);car.tyreWear?.fill(0);
      car.finished = false;
      car.finishTime = 0;
      car.dragDistanceM = 0;
      car.dragRawTimeMs = 0;
      car.dragTimeMs = 0;
      car.dragTrapSpeedKmh = 0;
      car.dragLastS = car.surface.s;
      car.falseStart = false;
      car.dragPenaltyMs = 0;
      car.dragLaunched = false;
      if (car.remote) {
        car.remoteInput = { throttle: 0, brake: 1, steer: 0, handbrake: false, reverse: false };
        car.remoteAge = 0;
        car.remoteParked = false;
      }
    });
    this.resortStandings(true);
  }

  resetGrid() {
    this.placeOnGrid();
    this.clearMarks();
    this.start();
  }

  /** A phone's own restart: put the cars where the host says they are and wait for its lights. */
  resetGridLocal() {
    this.beginRaceSession();
    this.placeOnGrid();
    this.clearMarks();
    this.net?.feeds?.clear?.();
    this.input.setEnabled(false);
    this.hud?.show(true);
    this.hooks.onState?.(this.state);
  }

  /** A thumb button does what the matching key does by the same route: the button only puts the
   *  action in the input queue, so pause, camera and reset cannot drift apart from the keyboard. */
  touchAction(action) {
    if (action === 'standings') { this.standingsOpen = !this.standingsOpen; return; }
    if (action === 'fullscreen') { this.toggleFullscreen(); return; }
    this.input.pressed.add(action);
  }

  async toggleFullscreen() {
    const doc = document;
    const root = doc.documentElement;
    const active = doc.fullscreenElement || doc.webkitFullscreenElement;
    try {
      if (active) {
        const exit = doc.exitFullscreen || doc.webkitExitFullscreen;
        if (!exit) throw new Error('fullscreen exit unavailable');
        await exit.call(doc);
        return;
      }
      if (root.requestFullscreen) {
        await root.requestFullscreen({ navigationUI: 'hide' });
        return;
      }
      if (root.webkitRequestFullscreen) {
        await root.webkitRequestFullscreen();
        return;
      }
      this.hud?.toast('В Safari: «Поделиться» → «На экран Домой» откроет игру без панелей, пока ссылка хоста активна', 'warn', 6000);
    } catch {
      this.hud?.toast('Браузер не разрешил полный экран', 'warn', 3000);
    }
  }

  setTouchStyle(style) {
    this.settings.touchStyle = style;
    this.touch?.setStyle(style);
  }

  clearEffects() {
    this.rearViewMirrors?.dispose();
    this.rearViewMirrors = null;
    const effectMaps = new Set();
    for (const s of this.dust || []) {
      this.scene.remove(s);
      if (s.material.map) effectMaps.add(s.material.map);
      s.material.dispose();
    }
    for (const texture of effectMaps) if (!texture.userData.apexShared) texture.dispose();
    this.dust = [];
    if (this.marks) {
      this.skidMarks.dispose();
      this.skidMarks = null;
      this.marks = null;
    }
    if (this.contactShadows) {
      this.scene.remove(this.contactShadows);
      this.contactShadows.geometry.dispose();
      this.contactShadows.dispose();
      this.contactShadows.material.map?.dispose();
      this.contactShadows.material.dispose();
      this.contactShadows = null;
    }
    if (this.wheelContactShadows) {
      this.scene.remove(this.wheelContactShadows);
      this.wheelContactShadows.dispose();
      // The plane geometry is shared with contactShadows and is disposed above.
      this.wheelContactShadows.material.map?.dispose();
      this.wheelContactShadows.material.dispose();
      this.wheelContactShadows = null;
    }
    this.contactShadowDummy = null;
  }

  /** Live settings changes without tearing down the WebGL context. */
  applySettings(next) {
    const before = { ...this.settings };
    const tuneChanged = (next.careerTune && JSON.stringify(next.careerTune) !== JSON.stringify(before.careerTune)) || (next.vehicleSetup && JSON.stringify(next.vehicleSetup)!==JSON.stringify(before.vehicleSetup));
    Object.assign(this.settings, next);
    this.settings.mode = this.settings.mode === 'drag' ? 'drag' : 'circuit';
    if (this.settings.mode === 'drag') {
      this.settings.opponents = 1;
      this.settings.transmission = 'manual';
    }
    if (!TRACKS.some((item) => item.id === this.settings.trackId && item.mode !== 'drag')) this.settings.trackId = 'apex-park';
    this.dragDistanceM = Math.max(1, Number(this.settings.dragDistanceM) || 402.336);
    const desiredTrack = trackById(this.settings.mode === 'drag' ? 'drag-strip' : this.settings.trackId);
    const trackChanged = !!this.track && desiredTrack.id !== this.track.id;
    const qualityChanged = next.quality && next.quality !== before.quality;
    this.opponentCount = this.settings.mode === 'drag' ? 1 : clamp(this.settings.opponents, 0, 7);
    this.laps = this.settings.mode === 'drag' ? 1 : (this.settings.laps || 3);
    const guest = this.net?.role === 'client';
    this.setMobileRenderCadence(60);
    if (!this.renderer) return; // Garage selections are consumed by the first race build.
    if (next.adaptiveQuality !== undefined && next.adaptiveQuality !== before.adaptiveQuality) this.applyQuality();
    if (trackChanged || qualityChanged) {
      this.applyQuality();
      if (trackChanged) {this.track = new TrackData(desiredTrack);this.setVenueDaylight();}
      disposeNode(this.trackGroup);
      this.trackGroup = buildTrack(this.track, this.isCinematic() ? 'cinematic' : this.visualQuality(), this.mobile, this.isCinematic());
      this.graphicsWarmupPending = true;
      this.scene.add(this.trackGroup);
      this.clearEffects();
      this.initEffects();
      this.hud?.setTrack(this.track);
      if (trackChanged && guest) this.trackChangedForRoster = true;
      if (!guest) {
        // Rebuild car meshes with the same detail tier as the freshly rebuilt track. Previously a
        // live quality change updated the renderer and scenery but kept the old body tessellation.
        setArtQuality(this.visualQuality(), this.isCinematic(), this.mobile);
        this.initCars();
      }
    } else if (
      !guest && (
        next.car !== before.car ||
        (next.carColor !== undefined && next.carColor !== before.carColor) ||
        next.difficulty !== before.difficulty ||
        next.opponents !== before.opponents ||
        next.mode !== before.mode ||
        false
      )
    ) {
      this.initCars();
    }
    if(tuneChanged&&!this.net&&this.player?.local){
      const stock=specById(this.settings.car),setup=validateSetup(stock,this.settings.vehicleSetup,this.settings.careerTune||{}).setup;
      const tuned=tuneCarSpec(stock,setup.installed);tuned.setup=setup;
      this.player.spec=tuned;this.player.phys=tuned.phys;this.player.setup=setup;this.player.powertrain=drivetrain(tuned,setup);
    }
    if (next.camera) {
      this.rig.setMode(next.camera);
      this.rig.syncCockpitOcclusion(this.player);
      this.pausedSceneRendered = false;
    }
    if (next.transmission && this.player?.local) {
      this.player.manual = !this.player.powertrain.electric && next.transmission === 'manual';
      this.hud?.toast(this.player.powertrain.electric ? 'Электропривод · 1 редуктор' : this.player.manual ? 'Механика: Shift вверх, Ctrl вниз' : 'Коробка: автомат', 'info', 2200);
    }
    if (this.net?.role === 'host' && !guest) this.net.publish?.();
  }

  setGraphicsRecoveryStatus(text){
    const node=document.getElementById?.('graphics-recovery-status');
    if(node){node.textContent=text;node.hidden=!text;}
  }

  onGraphicsContextLost(state){
    this.graphicsContextLost=true;this.graphicsRestoring=false;this.pausedSceneRendered=false;
    if(this.canvas?.dataset){this.canvas.dataset.apexContext='lost';this.canvas.dataset.apexContextLosses=String(state.losses);}
    this.input?.setEnabled(false);
    if(!this.net)this.pause();
    else this.hooks.onLocalMenu?.();
    this.setGraphicsRecoveryStatus('Видеокарта прервала отрисовку. Управление остановлено; восстанавливаем графику.');
  }

  async rebuildGraphicsResources(signal=this.contextWatcher?.signal){
    await waitForGraphicsTask(this.raceHdrLoadPromise,signal);
    if(this.graphicsContextLost||signal?.aborted)return;
    this.scene.environment=null;
    const targets=new Set([this.proceduralEnvironmentTarget,this.raceHdrTarget,this.raceSkyEnvironmentTarget]);
    for(const target of targets)target?.dispose();
    this.raceHdrTarget=null;this.raceSkyEnvironmentTarget=null;this.raceHdrLoadPromise=null;this.raceHdrName='';
    this.proceduralEnvironmentTarget=buildEnvironment(this.renderer,this.skyUniforms);
    this.environmentTarget=this.proceduralEnvironmentTarget;this.scene.environment=this.environmentTarget.texture;
    this.rearViewMirrors?.dispose();this.rearViewMirrors=null;
    this.syncCinematicBloom();
    if(this.sun?.shadow){this.sun.shadow.map?.dispose();this.sun.shadow.map=null;this.sun.shadow.needsUpdate=true;}
    this.renderer.shadowMap.needsUpdate=true;
    await waitForGraphicsTask(this.syncRaceHdrEnvironment(),signal);
    if(this.graphicsContextLost||signal?.aborted)return;
    this.syncRaceSkyEnvironment(this.skyPanoramaTexture);
    await this.warmupRenderer(signal);
  }

  finishGraphicsRecovery(){
    this.graphicsRestoring=false;this.graphicsContextLost=false;this.pausedSceneRendered=false;
    if(this.canvas?.dataset)this.canvas.dataset.apexContext='ready';
    this.setGraphicsRecoveryStatus('Графика восстановлена. Можно продолжить заезд.');
    if(this.net&&(this.state==='racing'||this.state==='countdown')){
      this.input?.setEnabled(this.state==='racing');this.hooks.onState?.(this.state);
    }
  }

  pause() {
    if (this.state !== 'racing' && this.state !== 'countdown') return;
    if (this.net?.role === 'client') {
      // a phone stopping does not stop a race other people are driving: step out to the panel,
      // which hides the HUD and so releases every thumb control, while the ghosts keep arriving
      this.hud?.toast('Гонку останавливает хост', 'info', 1600);
      this.hooks.onLocalMenu?.();
      return;
    }
    this.prevState = this.state;
    this.state = 'paused';
    this.input.setEnabled(false);
    this.net?.cmd('pause');
    this.hooks.onState?.(this.state);
  }

  resume() {
    if(this.graphicsContextLost||this.graphicsRestoring)return;
    if (this.state !== 'paused') return;
    this.setGraphicsRecoveryStatus('');
    this.state = this.prevState || 'racing';
    this.input.setEnabled(this.state === 'racing');
    this.net?.cmd('resume');
    this.hooks.onState?.(this.state);
  }

  toMenu() {
    this.state = 'idle';
    this.input.setEnabled(false);
    this.placeOnGrid();
    this.clearMarks();
    this.hud?.show(false);
    this.hud?.centerMessage('');
    this.hud?.hideLights();
    this.syncDragTree(-1);
    if (this.net?.role === 'host') {
      this.net.cmd('menu');
      this.net.publish?.();
    }
    this.hooks.onState?.(this.state);
  }

  /** Put any car back on the asphalt ahead of where it was, at the speed it had. */
  respawnCar(car) {
    if (!car) return;
    const t = this.track;
    const i = t.idx((car.surface.s + 4) % t.length);
    const off = t.lineOffset[i];
    const speed = Math.min(car.speed, 12);
    car.placeAt(t.px[i] + t.rx[i] * off, t.pz[i] + t.rz[i] * off, trackYawAt(t.tx[i], t.tz[i]));
    if (this.settings.mode === 'drag') car.dragLastS = car.surface.s;
    car.vx = t.tx[i] * speed;
    car.vz = t.tz[i] * speed;
    if (car.local) {
      this.rig.addShake(0.3);
      this.audio.respawn();
      this.hud?.toast('Сброс на трассу', 'info', 1200);
    } else if (car.remote) {
      this.net?.event({ e: 'toast', x: `${car.name}: сброс на трассу`, i: car.nid });
    }
  }

  respawn() {
    if (this.state === 'racing' && this.player?.local && this.sessionStats) {this.sessionStats.resets++;this.player.lapInvalid=true;}
    this.respawnCar(this.player?.local ? this.player : null);
  }

  /** Manual gear change (Shift up / Ctrl down). Silent refusal if the car is on automatic. */
  shiftCar(car, up) {
    if (!car || !car.manual) return;
    const ok = up ? car.shiftUp() : car.shiftDown();
    // the clack itself comes from the gearbox state the audio already watches, so a refusal is the only extra signal
    if (!ok && car.local) this.audio.shiftRefused();
  }

  shift(up) {
    this.shiftCar(this.player?.local ? this.player : null, up);
  }

  // ------------------------------------------------------------ timing
  dragAIInput(car) {
    if (this.state !== 'racing') return PARKED;
    const elapsed = this.raceClock - this.dragGoAt;
    if (elapsed < (car.dragReaction || 0.4)) return PARKED;
    car.dragLaunched = true;
    if (car.rpm >= (car.dragShiftPoint || 0.84) && car.gear < car.powertrain.gears) car.shiftUp();
    return { throttle: 1, brake: 0, steer: 0, handbrake: false, reverse: false };
  }

  updateRaceTiming() {
    if (this.state !== 'racing' || this.net?.role === 'client') return; // the race book belongs to the host
    const t = this.track;
    if (this.settings.mode === 'drag') {
      const distance = this.dragDistanceM;
      for (const car of this.cars) {
        const s = car.surface.s;
        const prev = car.dragLastS ?? s;
        let delta = s - prev;
        if (delta > t.length * 0.5) delta -= t.length;
        else if (delta < -t.length * 0.5) delta += t.length;
        car.dragLastS = s;
        if (this.state === 'racing' && !car.finished && delta > 0) car.dragDistanceM = (car.dragDistanceM || 0) + delta;
        car.progress = car.dragDistanceM || 0;
        car.started = this.state === 'racing' || car.started;
        if (!car.finished && car.dragDistanceM >= distance) {
          car.finished = true;
          car.dragRawTimeMs = Math.max(1, Math.round((this.raceClock - this.dragGoAt) * 1000));
          car.dragPenaltyMs = car.falseStart ? 1000 : 0;
          car.dragTimeMs = car.dragRawTimeMs + car.dragPenaltyMs;
          car.dragTrapSpeedKmh = car.speedKmh;
          car.finishTime = car.dragTimeMs;
          if (car.local) this.onPlayerFinish(car);
          if (car.remote) this.net?.event({ e: 'finish', i: car.nid, p: car.position, t: car.finishTime });
        }
      }
      this.resortStandings();
      this.checkRaceOver();
      return;
    }

    const L = t.length;
    const G = t.gates;
    for (const car of this.cars) {
      const s = car.surface.s;
      const prev = car.lastS ?? s;
      car.lastS = s;

      if(this.settings.sessionKind && car.offTrack>.15 && car.started)car.lapInvalid=true;
      if (car.started) {
        const expect = car.gateCount + 1;
        if (expect < G) {
          const gi = Math.floor((expect * t.n) / G);
          const rel = (car.surface.index - gi + t.n) % t.n;
          if (rel <= 10) car.gateCount = expect;
        }
      }

      const crossedLine = prev > L * 0.9 && s < L * 0.1;
      if (crossedLine) {
        if (!car.started) {
          car.started = true;
          car.lap = 1;
          car.lapStart = this.raceClock;
          car.gateCount = 0;car.lapInvalid=false;
          if (car.local) this.hud?.centerMessage('Круг 1', '', 800);
        } else if (car.gateCount >= G - 1) {
          const lapMs = Math.max(0, (this.raceClock - car.lapStart) * 1000);
          car.lapTimes.push(lapMs);
          const valid=!car.lapInvalid;
          const isBest = valid && (!car.bestLap || lapMs < car.bestLap);
          if (isBest) car.bestLap = lapMs;
          if(valid&&(!car.validBest||lapMs<car.validBest))car.validBest=lapMs;
          if(this.settings.sessionKind&&car.local&&!valid)this.hud?.toast('Круг аннулирован: границы трассы или сброс','warn',2400);
          car.lapInvalid=false;
          car.lapStart = this.raceClock;
          car.lapsDone++;
          car.lap = car.lapsDone + 1;
          car.gateCount = 0;
          if (car.local) this.onPlayerLap(car, lapMs, isBest);
          if (car.remote) this.net?.event({
            e: 'lap', i: car.nid, t: Math.round(lapMs), best: isBest ? 1 : 0,
            n: car.lapsDone, left: this.laps - car.lapsDone,
          });
          if (car.lapsDone >= this.laps && !car.finished) {
            car.finished = true;
            car.finishTime = Math.round(this.raceClock * 1000);
            if (car.local) this.onPlayerFinish(car);
            if (car.remote) this.net?.event({ e: 'finish', i: car.nid, p: car.position, t: car.finishTime });
          }
        } else {
          car.gateCount = 0;
        }
      }

      car.progress = car.lapsDone * L + s - (car.started ? 0 : L);
    }
    this.resortStandings();
    this.checkRaceOver();
  }

  finishReady(car) {
    if (!car?.finished) return false;
    // A rival can still beat a penalised drag time during the one-second penalty window.
    if (this.settings.mode === 'drag' && car.falseStart && this.cars.some((other) => other !== car && !other.finished)) {
      return (this.raceClock - this.dragGoAt) * 1000 >= car.finishTime;
    }
    return true;
  }

  showLocalFinish() {
    if (this.localResultsShown || !this.player?.local || !this.finishReady(this.player)) return;
    this.localResultsShown = true;
    this.input.setEnabled(false);
    this.hud?.hideLights();
    this.audio?.finishFanfare?.(this.player.position);
    this.hooks.onFinish?.();
  }

  /** Solo ends at the player's finish. Online humans receive their own results independently;
   *  the shared session ends when the human drivers finish, without waiting for the AI. */
  endEngineeringSession() {
    if(!this.settings.sessionKind||this.net||!['racing','countdown','paused'].includes(this.state))return;
    this.state='finished';this.input.setEnabled(false);this.hud?.hideLights();this.hooks.onState?.('finished');
  }

  checkRaceOver() {
    if(this.settings.sessionKind && !this.net){
      if(this.cars.every(c=>c.finished)||this.raceClock>=this.settings.sessionSeconds)this.endEngineeringSession();
      return;
    }
    if (this.state !== 'racing') return;
    const humans = this.cars.filter((car) => car.local || car.remote);
    const complete = this.net
      ? (humans.length ? humans.every((car) => this.finishReady(car)) : this.cars.length && this.cars.every((car) => car.finished))
      : this.player?.local && this.finishReady(this.player);
    if (complete) {
      this.state = 'finished';
      this.input.setEnabled(false);
      this.hud?.centerMessage('ФИНИШ', '', 2600);
      if (!this.localResultsShown) this.audio.finishFanfare(this.player?.position || 1);
      if (this.player?.local) this.localResultsShown = true;
      if (this.net?.role === 'host') {
        this.net.broadcast?.();
        this.net.cmd('state');
      }
      this.hooks.onState?.('finished');
    } else this.showLocalFinish();
  }

  onPlayerLap(car, lapMs, isBest) {
    const left = this.laps - car.lapsDone;
    this.hud?.toast(
      isBest ? `Лучший круг ${formatLapTime(lapMs)}` : `Круг ${car.lapsDone}: ${formatLapTime(lapMs)}`,
      isBest ? 'best' : 'info'
    );
    if (left === 1) {
      this.hud?.centerMessage('ПОСЛЕДНИЙ КРУГ', 'Атакуй!', 1600);
      this.net?.event({ e: 'last' });
    } else if (left === 2) this.hud?.centerMessage('Предпоследний круг', '', 1200);
    this.audio.lapChime();
  }

  onPlayerFinish(car = this.player) {
    if (car?.local) this.input.setEnabled(false);
    const time = this.settings.mode === 'drag' ? car?.dragTimeMs : car?.finishTime;
    const detail = this.settings.mode === 'drag' && car?.falseStart ? ' · штраф +1,000 с' : '';
    this.hud?.centerMessage('ФИНИШ', `${formatLapTime(time)}${detail}`, 2600);
    this.net?.event({ e: 'finish', i: car?.nid, p: car?.position, t: car?.finishTime });
  }

  resortStandings(initial = false) {
    const sorted = [...this.cars].sort((a, b) => {
      if (a.finished && b.finished) return a.finishTime - b.finishTime;
      if (a.finished) return -1;
      if (b.finished) return 1;
      return b.progress - a.progress;
    });
    sorted.forEach((c, i) => { c.position = i + 1; });
    this.standings = sorted;
    if (initial) this.startPositions = new Map(this.cars.map((c) => [c, c.position]));
  }

  standingRows() {
    const leader = this.standings?.[0];
    if (!leader) return [];
    const L = this.track.length;
    return this.standings.map((c) => {
      const gapM = leader.progress - c.progress;
      let gapTxt;
      if (this.settings.mode === 'drag') {
        if (c === leader) gapTxt = c.finished ? formatLapTime(c.finishTime) : 'ЛИДЕР';
        else if (c.finished && leader.finished) gapTxt = `+${((c.finishTime - leader.finishTime) / 1000).toFixed(3)} с`;
        else gapTxt = `+${(gapM / Math.max(8, leader.speed)).toFixed(1)} с`;
      } else if (c === leader) gapTxt = c.finished ? formatLapTime(c.finishTime) : 'ЛИДЕР';
      else if (c.finished && leader.finished) gapTxt = `+${((c.finishTime - leader.finishTime) / 1000).toFixed(1)} с`;
      else if (gapM > L * 0.9) gapTxt = `+${Math.round(gapM / L)} круг`;
      else gapTxt = `+${(gapM / (this.track.idealPace || 25)).toFixed(1)} с`;
      if (!c.finished && (this.state === 'finished' || this.localResultsShown)) gapTxt = this.state === 'finished' ? 'Не финишировал' : 'В гонке';
      return {
        name: c.local ? 'Вы' : c.name,
        carTxt: c.spec.name,
        isPlayer: c.local,
        colorCss: `#${(c.color ?? 0x888888).toString(16).padStart(6, '0')}`,
        lapTxt: this.settings.mode === 'drag'
          ? `${Math.max(0, Math.ceil(this.dragDistanceM - (c.dragDistanceM || 0)))} м`
          : c.started ? `${Math.min(c.lapsDone + 1, this.laps)}/${this.laps}` : 'СТАРТ',
        gapTxt,
        bestTxt: this.settings.mode === 'drag'
          ? (c.dragTrapSpeedKmh ? `${Math.round(c.dragTrapSpeedKmh)} км/ч` : '—')
          : c.bestLap ? formatLapTime(c.bestLap) : '—',
      };
    });
  }

  // ------------------------------------------------------------ loop
  update(dt) {
    if (!this.ready || this.warmingGraphics) return;
    this.clock += dt;
    if (this.skyUniforms) this.skyUniforms.time.value = this.clock;

    if (this.state === 'idle') {
      this.visualElapsed = Math.min(0.1, this.visualElapsed + dt);
      this.idleCamera(dt);
      return;
    }

    if (this.input.consume('pause')) {
      if (this.state === 'paused') this.resume();
      else this.pause();
    }
    if (this.state === 'paused') {
      this.hud?.toggleStandings(this.tabOpen());
      return;
    }

    this.visualElapsed = Math.min(0.1, this.visualElapsed + dt);

    if (this.state === 'countdown' && !this.net?.guest) {
      this.lightTimer += dt;
      const finalAmber = this.settings.mode === 'drag' ? 3 : 5;
      const allRed = this.lights >= finalAmber;
      const hold = allRed ? this.goDelay : 0.8;
      if (this.lightTimer > hold) {
        this.lightTimer = 0;
        if (!allRed) {
          this.lights++;
          this.audio.countdownStep(this.lights);
          this.hud?.setLights(this.lights, this.settings.mode, !!this.player?.falseStart);
          if (this.settings.mode === 'drag') this.syncDragTree(this.lights, this.cars.some((car) => car.falseStart));
          if (this.lights >= finalAmber) this.goDelay = 0.55 + Math.random() * 0.8;
        } else {
          this.lightsOut = true;
          this.state = 'racing';
          this.telemetry?.beginRecording(this.player);
          if (this.settings.mode === 'drag') {
            this.dragGoAt = this.raceClock;
            for (const car of this.cars) {
              car.dragDistanceM = 0;
              car.dragLastS = car.surface.s;
              car.dragRawTimeMs = 0;
              car.dragTimeMs = 0;
              car.dragTrapSpeedKmh = 0;
              car.dragLaunched = false;
              car.started = true;
              car.lapStart = this.dragGoAt;
              car.progress = 0;
            }
          }
          this.input.setEnabled(!this.graphicsContextLost&&!this.graphicsRestoring);
          if (this.settings.mode === 'drag') {
            this.hud?.setLights(4, 'drag');
            this.syncDragTree(4);
            setTimeout(() => {
              this.hud?.hideLights();
              this.syncDragTree(-1);
            }, 520);
          } else this.hud?.hideLights();
          this.audio.countdownStep(5);
          this.hud?.centerMessage('ПОЕХАЛИ!', '', 900);
          if(!this.graphicsContextLost&&!this.graphicsRestoring)this.hooks.onState?.(this.state);
        }
      }
    }

    this.input.sample(dt);

    const player = this.player;
    if (this.settings.mode === 'drag' && this.state === 'countdown') {
      if (player?.local && this.input.throttle > 0.18 && !player.falseStart) {
        player.falseStart = true;
        player.dragPenaltyMs = 1000;
        this.hud?.toast('Фальстарт · штраф +1,000 с', 'warn', 2400);
      }
      if (this.cars.some((car) => car.falseStart)) {
        this.hud?.setLights(this.lights, 'drag', true);
        this.syncDragTree(this.lights, true);
      }
    }
    this.pulseTaken = {};
    if (player) {
      if (this.input.consume('camera')) {
        const mode = this.rig.cycle(1);
        this.hooks.onCamera?.(mode);
        this.hud?.toast(this.rig.label, 'info', 1500);
      }
      // pulses are taken once a frame and read by the network layer on its way out, because a phone
      // has to tell the host it reset even though it has already reset itself
      for (const key of ['reset', 'shiftUp', 'shiftDown', 'horn']) this.pulseTaken[key] = this.input.consume(key);
      if (this.pulseTaken.reset) this.respawn();
      if (this.pulseTaken.horn) this.audio.horn();
      if (this.input.consume('auxLights')) {
        const lamps = player.mesh?.userData.auxLights;
        if (lamps) {
          const on = lamps.emissiveIntensity < 1;
          lamps.emissiveIntensity = on ? 2.1 : .25;
          this.hud?.toast(on ? 'Раллийный свет включён' : 'Раллийный свет выключен', 'info', 1500);
        }
      }
      if (this.pulseTaken.shiftUp) this.shift(true);
      if (this.pulseTaken.shiftDown) this.shift(false);
    }

    this.net?.update(dt);

    for (const car of this.cars) {
      let input;
      if (car.ghost) {
        // posed from somebody else's numbers every frame; simulating it too would fight them
        continue;
      }
      if (car.finished) {
        input = PARKED;
      } else if (car.local) {
        input = (this.state === 'racing' || this.state === 'finished')
          ? this.input.driveInput(car.forwardSpeed)
          : PARKED;
      } else if (car.remote) {
        input = (this.state === 'racing' || this.state === 'finished')
          ? car.remoteInput || PARKED
          : PARKED;
      } else if (this.settings.mode === 'drag') {
        input = this.dragAIInput(car);
      } else {
        if (car.driver && this.mobile) {
          // AI decisions do not need the physics integrator's 60 Hz cadence. Hold its latest
          // control for the intervening step and pass the accumulated time to its state timers.
          car.aiAccumulator = (car.aiAccumulator || 0) + dt;
          const aiStep = 1 / 30;
          if (car.aiAccumulator + 1e-9 >= aiStep) {
            const aiDt = car.aiAccumulator;
            car.aiAccumulator %= aiStep;
            car.aiInput = car.driver.update(aiDt, this.cars, {
              state: this.state,
              lightsOut: this.lightsOut,
              clock: this.clock,
            });
          }
          input = car.aiInput || PARKED;
        } else {
          input = car.driver
            ? car.driver.update(dt, this.cars, {
                state: this.state,
                lightsOut: this.lightsOut,
                clock: this.clock,
              })
            : PARKED;
        }
      }
      car.networkStock=!!this.net;
      car.update(dt, input);
    }

    this.resolveCollisions();

    if (this.state === 'racing' && player?.local && !player.finished && this.sessionStats) {
      const stats = this.sessionStats;
      this.telemetry?.update(dt,player);
      stats.distanceMeters += player.speed * dt;
      if (player.offTrack > 0.15) stats.offTrackSeconds += dt;
      if (player.speed > 10 && player.drifting > 0.5) stats.driftSeconds += dt;
      stats.topSpeedKmh = Math.max(stats.topSpeedKmh, player.speedKmh);
    }

    if (this.state === 'racing' || this.state === 'finished') {
      if (this.state === 'racing') this.raceClock += dt;
      this.updateRaceTiming();
      const clockStart = this.settings.mode === 'drag' ? this.dragGoAt : (player?.lapStart ?? 0);
      this.lapClock = Math.max(0, (this.raceClock - clockStart) * 1000);
    }

    this.effectsStep(dt);
    if (player) {
      // The camera is sampled at the 60 Hz simulation rate, while phone rendering may be 30 Hz.
      // Bring the subject shell, ride height and wheel-derived slope into the same physics step
      // before placing a cockpit/hood camera. Previously render() synced the body after this block,
      // so braking, throttle pitch and impacts could draw the roof on a different pose than the eye.
      if (player.meshDirty) player.syncMesh();
      this.rig.update(dt, player, this.track, { state: this.state });
      this.camera.getWorldDirection(this.camFwd);
      // right = forward x up, flattened: the audio only needs the horizontal image
      this.camRight.set(-this.camFwd.z, 0, this.camFwd.x);
      if (this.camRight.lengthSq() > 1e-6) this.camRight.normalize();
      this.audioAccumulator += dt;
      if (this.audioAccumulator + 1e-9 >= this.audioInterval) {
        this.audioAccumulator %= this.audioInterval;
        this.audio.update(player, this.rig.mode, {
          camera: this.camera.position,
          fwd: this.camFwd,
          right: this.camRight,
          cars: this.cars,
          state: this.state,
          length: this.track.length,
        });
      }
    }
    if (this.sky) this.sky.position.copy(this.camera.position);
    if (this.sun && player) {
      this.sun.position.copy(player.pos).add(this.sunOffset);
      this.sun.target.position.copy(player.pos);
      this.sun.target.updateMatrixWorld();
    }

    this.hud?.toggleStandings(this.tabOpen());
    this.hudAccumulator += dt;
    if (this.hudAccumulator + 1e-9 >= this.hudInterval) {
      this.hudAccumulator %= this.hudInterval;
      this.hud?.update({
        car: player,
        fieldSize: this.fieldSize,
        laps: this.laps,
        aiDifficulty: this.ai.length || this.aiCount ? this.settings.difficulty : '',
        aiCount: this.ai.length || this.aiCount || 0,
        raceState: this.state,
        raceClock: this.raceClock * 1000,
        lapClock: this.lapClock,
        mode: this.settings.mode,
        dragDistanceM: this.dragDistanceM,
        gapText: this.gapText(),
        cameraLabel: this.rig.label,
        cameraMode: this.rig.mode,
        netChip: this.netChip(),
      });
      if (this.tabOpen()) this.hud?.renderStandings(this.standingRows());
    }
  }

  /** One line in the corner that says what the link is actually doing. */
  netChip() {
    const net = this.net;
    if (!net?.link?.online) return net ? 'нет связи' : '';
    const ping = Math.round(net.link.rtt || 0);
    if (net.role === 'host') {
      const seats = net.seats.size;
      return `${ping} мс · ${seats} игроков`;
    }
    return `${ping} мс · ${net.snapHz} Гц`;
  }

  /** The protocol table: held with Tab on a keyboard, tapped open on a thumb pad. */
  tabOpen() {
    return this.input.isDown('standings') || this.standingsOpen;
  }

  gapText() {
    const list = this.standings;
    if (!list || !this.player) return '';
    const i = this.player.position - 1;
    const ahead = list[i - 1];
    const behind = list[i + 1];
    const fmt = (c) => {
      const gapM = Math.abs(c.progress - this.player.progress);
      if (this.settings.mode === 'drag') return `${(gapM / Math.max(10, this.player.speed)).toFixed(1)} с`;
      if (gapM > this.track.length * 0.9) return `${gapM > 0 ? '' : '-'}круг`;
      return `${(gapM / Math.max(10, this.player.speed)).toFixed(1)} с`;
    };
    const parts = [];
    if (ahead) parts.push(`▲ ${ahead.name} ${fmt(ahead)}`);
    if (behind) parts.push(`▼ ${behind.name} ${fmt(behind)}`);
    return parts.join('   ');
  }

  effectsStep(dt) {
    for (const car of this.cars) {
      const slipping = (Math.abs(car.slip) > 0.2 || car.drifting > 0.35) && car.speed > 6;
      const b = car.spec.body;
      if (car.offTrack > 0.12 && car.speed > 4) {
        for (const side of [1, -1]) {
          if (Math.random() > 0.6) continue;
          const x = car.pos.x - car.forward.x * b.L * 0.3 + car.right.x * side * b.track * 0.4;
          const z = car.pos.z - car.forward.z * b.L * 0.3 + car.right.z * side * b.track * 0.4;
          this.spawnPuff(x, car.pos.y + 0.3, z, 0xc2b190, 1.1 + Math.random(), 0.7,
            (Math.random() - 0.5) * 2, 1.5 + Math.random(), (Math.random() - 0.5) * 2);
        }
      } else if (slipping && Math.random() > 0.72) {
        const x = car.pos.x - car.forward.x * b.L * 0.42;
        const z = car.pos.z - car.forward.z * b.L * 0.42;
        this.spawnPuff(x, car.pos.y + 0.5, z, 0xeaeaea, 1.4 + Math.random() * 1.4, 0.9,
          (Math.random() - 0.5) * 1.4, 1.8, (Math.random() - 0.5) * 1.4);
      }
      if (car.impact > 0.25 && Math.random() > 0.55) {
        const dir = Math.sign(car.surface.lateral || 1);
        const x = car.pos.x + car.right.x * dir * 1.1;
        const z = car.pos.z + car.right.z * dir * 1.1;
        this.spawnPuff(x, car.pos.y + 0.7, z, 0xffcf8f, 0.6, 0.3,
          (Math.random() - 0.5) * 5, 3 + Math.random() * 2, (Math.random() - 0.5) * 5);
      }
    }

    const p = this.player;
    // Every car owns four wheel trails; simultaneous drifts cannot starve other cars of marks.
    if (this.skidMarks) {
      for (const car of this.cars) this.addSkidMark(car);
      this.skidMarks.flush();
    }

    for (const s of this.dust) {
      const u = s.userData;
      if (!u.life) continue;
      u.life -= dt;
      if (u.life <= 0) {
        s.visible = false;
        u.life = 0;
        continue;
      }
      s.position.addScaledVector(u.vel, dt);
      u.vel.multiplyScalar(1 - 1.7 * dt);
      u.vel.y += 1.5 * dt;
      const k = u.life / u.max;
      s.material.opacity = 0.7 * k;
      s.scale.setScalar(u.size * (1 + (1 - k) * 2.3));
    }

    if (p && p.impact > 0.18) this.rig.addShake(p.impact * 0.45);
    if (p && p.impact > 0.4 && !this.crashCool) {
      this.crashCool = 0.32;
      this.audio.wallHit(p.impact);
    }
    if (this.crashCool) this.crashCool = Math.max(0, this.crashCool - dt);
  }

  resolveCollisions() {
    const cars = this.cars;
    for (let i = 0; i < cars.length; i++) {
      for (let j = i + 1; j < cars.length; j++) {
        const a = cars[i];
        const b = cars[j];
        const dx = b.pos.x - a.pos.x;
        const dz = b.pos.z - a.pos.z;
        const d2 = dx * dx + dz * dz;
        const hL = (a.spec.body.L + b.spec.body.L) * 0.42;
        const hW = (a.spec.body.W + b.spec.body.W) * 0.5 + 0.12;
        if (d2 > (hL + hW) * (hL + hW) || d2 < 1e-6) continue;
        const d = Math.sqrt(d2);
        /* A car is not a circle. The centre-to-centre reach used here was a third of the length,
           which is a fair nose-to-tail figure and far too generous side by side: two cars three
           metres apart, door to door, were being shoved into one another every frame, so a pack spent
           a whole race scraping along its neighbours' flanks instead of racing them. The reach is
           measured along the car's own two axes now, and the tighter of the two frames decides --
           reading it in one frame alone would let a car crossing the nose at an angle pass straight
           through the other one. */
        const spanA = Math.hypot(
          (dx * a.forward.x + dz * a.forward.z) / hL,
          (dx * a.right.x + dz * a.right.z) / hW
        );
        const spanB = Math.hypot(
          (dx * b.forward.x + dz * b.forward.z) / hL,
          (dx * b.right.x + dz * b.right.z) / hW
        );
        const e = Math.min(spanA, spanB);
        if (e > 1) continue;
        const nx = dx / d;
        const nz = dz / d;
        const overlap = Math.min(1.1, (d * (1 - e)) / Math.max(0.2, e));
        const ma = a.phys.mass;
        const mb = b.phys.mass;
        /* A ghost is somebody else's car, posed from their snapshots 20 times a second. Shoving it
           aside does nothing -- the next snapshot puts it back -- and while it is being shoved it
           steals push from the car we actually own. So a ghost is treated as a wall, and two ghosts
           simply pass each other, since neither machine has authority over the other. */
        const fa = !!a.ghost;
        const fb = !!b.ghost;
        if (fa && fb) continue;
        const wa = fa ? 0 : 1;
        const wb = fb ? 0 : 1;
        const push = wa * mb + wb * ma;
        a.pos.x -= (nx * overlap * wb * mb) / push;
        a.pos.z -= (nz * overlap * wb * mb) / push;
        b.pos.x += (nx * overlap * wa * ma) / push;
        b.pos.z += (nz * overlap * wa * ma) / push;
        a.meshDirty = true;
        b.meshDirty = true;
        const relN = (b.vx - a.vx) * nx + (b.vz - a.vz) * nz;
        if (relN < 0) {
          const imp = (-(1 + 0.28) * relN) / (wa * mb + wb * ma || 1);
          a.vx -= nx * imp * mb * wa;
          a.vz -= nz * imp * mb * wa;
          b.vx += nx * imp * ma * wb;
          b.vz += nz * imp * ma * wb;
          const strength = Math.min(1, Math.abs(relN) / 13);
          if ((a.isPlayer || b.isPlayer) && strength > 0.12) {
            this.rig.addShake(strength * 0.4);
            if (strength > 0.16) this.audio.contactHit(strength * 0.7);
            if (strength > 0.3 && this.state === 'racing' && !this.player?.finished && this.sessionStats && this.clock - this.sessionStats.lastCollisionClock > 0.8) {
              this.sessionStats.collisions++;
              this.sessionStats.lastCollisionClock = this.clock;
            }
          }
          if (!a.isPlayer && !b.isPlayer && strength > .42 && this.player
            && this.player.pos.distanceToSquared(a.pos) < 26 ** 2) {
            this.audio.contactHit(strength * .55, a.pos);
          }
          a.impact = Math.max(a.impact, strength);
          b.impact = Math.max(b.impact, strength);
        }
      }
    }
  }

  idleCamera(dt) {
    const t = this.track;
    this.demoS = (this.demoS + dt * 26) % t.length;
    const look = t.at((this.demoS + 42) % t.length);
    const cam = t.at(this.demoS);
    const side = Math.sin(this.clock * 0.11) * 3;
    this.camera.position.set(cam.x + cam.rx * side, cam.y + 2.6 + Math.sin(this.clock * 0.23) * 0.5, cam.z + cam.rz * side);
    this.camera.up.set(0, 1, 0);
    this.camera.lookAt(look.x, look.y + 1.2, look.z);
    if (Math.abs(this.camera.fov - 60) > 0.1) {
      this.camera.fov = 60;
      this.camera.updateProjectionMatrix();
    }
    if (this.sun) {
      // Keep the preview light on the same azimuth as the sun disk and the race scene. A separate
      // hard-coded menu direction made body highlights and cast shadows disagree with the sky.
      this.sun.position.set(cam.x, cam.y, cam.z).add(this.sunOffset);
      this.sun.target.position.set(cam.x, cam.y, cam.z);
      this.sun.target.updateMatrixWorld();
    }
    if (this.sky) this.sky.position.copy(this.camera.position);
  }

  render() {
    if (!this.renderer || !this.ready || this.warmingGraphics || this.graphicsContextLost || this.graphicsRestoring) return;
    const paused = this.state === 'paused';
    if (paused && this.pausedSceneRendered) return;
    const visualDt = this.visualElapsed;
    this.visualElapsed = 0;
    if (this.rig.mode === 'cockpit' && this.player?.mesh?.userData?.mirrorSurfaces?.length) {
      // The camera already follows this physics step. Update the owner's pose before testing
      // mirror visibility; at speed last frame's glass can be behind the current driver eye.
      if (this.player.meshDirty) this.player.syncMesh();
      this.rearViewMirrors ??= new RearViewMirrors(this.renderer, { mobile:this.mobile });
      const proxies = this.opponentLod?.group;
      const proxyVisible = proxies?.visible;
      this.rearViewMirrors.update(this.scene, this.player.mesh, {
        traffic:this.cars,viewCamera:this.camera,exclude:this.dust,
        prepareView: camera => {
          if (proxies) proxies.visible=false;
          updateStaticInstances(this.trackGroup,camera,null);
        },
        restoreView: () => {
          if (proxies) proxies.visible=proxyVisible;
        },
      });
    }
    updateStaticInstances(this.trackGroup, this.camera, this.renderer.shadowMap.enabled ? this.sun : null);
    for (const car of this.cars) if (car.viewCulled) {
      car.mesh.visible = true;car.mesh.matrixWorldAutoUpdate = true;car.viewCulled = false;
    }
    this.updateOpponentLod();
    for (const car of this.cars) {
      // Distant rivals are drawn by low-poly instanced proxies. Updating their hidden wheel rigs
      // performs four extra track-surface scans per car and frame without changing a pixel.
      if (this.opponentLod && car !== this.player && !car.mesh.visible) continue;
      const bounds = this.trackGroup.userData.spatialInstances;
      if (bounds?.enabled) {
        this.carCullSphere.center.copy(car.pos);this.carCullSphere.center.y += 1;
        this.carCullSphere.radius = Math.max(4.5, car.spec.body.L * 0.9);
        if (!bounds.view.intersectsSphere(this.carCullSphere)
          && !bounds.shadow?.intersectsSphere(this.carCullSphere)) {
          car.mesh.visible = false;car.mesh.matrixWorldAutoUpdate = false;car.viewCulled = true;
          continue;
        }
      }
      for (const batch of car.mesh.userData.shadowBatches || []) batch.visible = this.renderer.shadowMap.enabled;
      if (visualDt > 0) car.animateWheels(visualDt);
      if (car.meshDirty) car.syncMesh();
      updateCarBatches(car.mesh);
    }
    if (this.rig.mode === 'cockpit' && this.player?.mesh?.userData?.cockpitDisplay) {
      updateCockpitDisplay(this.player.mesh.userData.cockpitDisplay, this.player);
    }
    this.updateContactShadows();
    if (this.postFx) {
      this.renderer.info.reset();
      this.postFx.render(this.scene, this.camera);
    } else {
      this.renderer.render(this.scene, this.camera);
    }
    this.pausedSceneRendered = paused;
  }

  startLoop() {
    if (this.running) return;
    this.running = true;
    let last = performance.now();
    let renderAccumulator = 0;
    let accumulator = 0;
    let idleAccumulator = 0;
    let tickFrames = 0;
    let renderFrames = 0;
    let updateMs = 0;
    let renderMs = 0;
    let missedRenderSlots = 0;
    let fpsSampleStart = performance.now();
    const tick = (now) => {
      if (!this.running) return;
      tickFrames++;
      const elapsed = Math.min(0.1, Math.max(0, (now - last) / 1000));
      last = now;
      const idleVisible = (this.state !== 'idle' && (!document.hidden || !!this.net))
        || (this.backgroundActive && !document.hidden);
      if (idleVisible) {
        accumulator = Math.min(accumulator + elapsed, this.simStep * 6);
        renderAccumulator = Math.min(renderAccumulator + elapsed * 1000, 100);
      }
      else {
        // No camera motion, physics or draw calls while a modal menu covers the home backdrop.
        accumulator = 0;
        renderAccumulator = 0;
        idleAccumulator = 0;
      }
      try {
        let steps = 0;
        while (idleVisible && accumulator + 1e-9 >= this.simStep && steps < 6) {
          const updateStart = performance.now();
          if (this.state === 'idle') {
            idleAccumulator += this.simStep;
            if (idleAccumulator + 1e-9 >= this.idleUpdateInterval) {
              this.update(idleAccumulator);
              idleAccumulator = 0;
            }
          } else {
            idleAccumulator = 0;
            this.update(this.simStep);
          }
          accumulator -= this.simStep;
          steps++;
          updateMs += performance.now() - updateStart;
        }
        const frameInterval = this.state === 'idle' ? this.idleRenderInterval : this.renderInterval;
        // Carry fractional time forward. A threshold against the last callback rounded a 60 Hz
        // target down to 40–50 FPS on displays whose rAF timestamps land just below 16.67 ms;
        // the accumulator distributes frames evenly on 60/90/120/144 Hz panels instead.
        // rAF timestamps are quantized (commonly to 0.1 ms). A 0.01 ms tolerance made a 33.3 ms
        // pair miss the 33.333 ms deadline, producing visible 50/16.7 ms alternation at a 30 FPS
        // cap. Stay within timestamp precision while preserving cadence on faster displays.
        const frameTolerance = Math.min(0.75, frameInterval * 0.045);
        if (idleVisible && !document.hidden && renderAccumulator + frameTolerance >= frameInterval) {
          const renderStart = performance.now();
          this.render();
          renderMs += performance.now() - renderStart;
          renderFrames++;
          renderAccumulator = Math.max(0, renderAccumulator - frameInterval);
          // A late frame already shows the newest simulation state; discard whole stale render
          // slots instead of following a hitch with a burst of unnecessary catch-up renders.
          if (renderAccumulator >= frameInterval) {
            missedRenderSlots += Math.floor(renderAccumulator / frameInterval);
            renderAccumulator %= frameInterval;
          }
        } else if (document.hidden || !idleVisible) {
          renderAccumulator = 0;
        }
        const sampleNow = performance.now();
        const sampleElapsed = sampleNow - fpsSampleStart;
        if (sampleElapsed >= 1000) {
          this.setMobileRenderCadence((tickFrames * 1000) / sampleElapsed);
          const presentedFps = (renderFrames * 1000) / sampleElapsed;
          this.fps = Math.round(presentedFps);
          this.adaptRenderResolution(
            renderMs / Math.max(1, renderFrames),
            updateMs / Math.max(1, tickFrames),
            presentedFps,
            missedRenderSlots
          );
          // Quiet DOM telemetry separates refresh rate, simulation cost, and scene draw load.
          const telemetry = this.canvas?.dataset;
          if (telemetry) {
            telemetry.apexFps = String(this.fps);
            telemetry.apexState = this.state;
            telemetry.apexFocused = String(document.hasFocus?.() ?? !document.hidden);
            telemetry.apexContext = this.graphicsContextLost ? 'lost' : this.graphicsRestoring?'restoring':'ready';
            telemetry.apexGeometries = String(this.renderer?.info?.memory?.geometries ?? 0);
            telemetry.apexTextures = String(this.renderer?.info?.memory?.textures ?? 0);
            telemetry.apexPrograms = String(this.renderer?.info?.programs?.length ?? 0);
            if (performance.memory) telemetry.apexHeapMb = (performance.memory.usedJSHeapSize / 1048576).toFixed(1);
            telemetry.apexRaf = String(Math.round((tickFrames * 1000) / sampleElapsed));
            telemetry.apexUpdateMs = (updateMs / tickFrames).toFixed(2);
            telemetry.apexRenderMs = (renderMs / Math.max(1, renderFrames)).toFixed(2);
            telemetry.apexMissedFrames = String(missedRenderSlots);
            telemetry.apexDrawCalls = String(this.renderer?.info?.render?.calls ?? 0);
            telemetry.apexTriangles = String(this.renderer?.info?.render?.triangles ?? 0);
            telemetry.apexPixelRatio = (this.renderer?.getPixelRatio?.() ?? this.renderPixelRatio).toFixed(2);
            telemetry.apexPostFx = this.postFx?.enabled
              ? (this.postFx.performanceLevel===2?'direct':this.postFx.performanceLevel===1?'ao-only':this.isCinematic() ? 'cinematic-ao-bloom' : 'high-ao')
              : 'off';
            telemetry.apexEnvironment = this.environmentTarget === this.raceHdrTarget && this.raceHdrTarget
              ? (this.raceHdrName || 'racetrack-hdr')
              : this.environmentTarget === this.raceSkyEnvironmentTarget && this.raceSkyEnvironmentTarget
                ? 'race-sky-probe' : 'procedural-sky';
          }
          tickFrames = 0;
          renderFrames = 0;
          updateMs = 0;
          renderMs = 0;
          missedRenderSlots = 0;
          fpsSampleStart = sampleNow;
        }
      } catch (err) {
        this.running = false;
        this.hooks.onError?.(err);
        throw err;
      }
      // rAF can run at 60 Hz even when no 3D backdrop is wanted; sleep between checks instead.
      if (!idleVisible) setTimeout(() => requestAnimationFrame(tick), 250);
      else requestAnimationFrame(tick);
    };
    requestAnimationFrame(tick);
  }

  stop() {
    this.running = false;
  }

  setBackgroundActive(active) {
    this.backgroundActive = !!active;
    this.pausedSceneRendered = false;
  }
}
