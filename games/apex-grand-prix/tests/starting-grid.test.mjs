import test from 'node:test';
import assert from 'node:assert/strict';
import { startingGridCars } from '../src/starting-grid.js';

const player = { nid: 0, local: true };
const a = { nid: 100 }, b = { nid: 101 }, guest = { nid: 20, remote: true };

test('switching between pole and last reorders an existing field, without replacing vehicles', () => {
  const original = [a, b, player];
  const pole = startingGridCars(original, { playerLast: false });
  assert.deepEqual(pole, [player, a, b]);
  assert.deepEqual(startingGridCars(pole, { playerLast: true }), original);
  assert.deepEqual(original, [a, b, player]);
  assert.equal(pole[0], player);
  assert.deepEqual(startingGridCars([{ kind: 'ai' }, { kind: 'local' }], { playerLast: false }).map(c => c.kind), ['local', 'ai']);
});

test('qualifying overrides the manual choice; incomplete or duplicate IDs never overlap slots', () => {
  assert.deepEqual(startingGridCars([player, a, b], { playerLast: false, qualifyingGrid: [101, 0, 100] }), [b, player, a]);
  assert.deepEqual(startingGridCars([player, a, b], { playerLast: false, qualifyingGrid: [101, 101, 999] }), [b, player, a]);
  assert.deepEqual(startingGridCars([player, a, b], { playerLast: true, qualifyingGrid: [] }), [a, b, player]);
  for (const sessionKind of ['practice', 'qualifying']) {
    assert.deepEqual(startingGridCars([a, b, player], { playerLast: false, sessionKind, qualifyingGrid: [100, 101, 0] }), [player, a, b]);
  }
});

test('online host preference updates the published order; guests preserve that host order', () => {
  const hostOrder = startingGridCars([guest, a, player], { playerLast: false });
  assert.deepEqual(hostOrder, [player, guest, a]);
  const clientCars = [{ nid: 0 }, { nid: 20, local: true }, a];
  assert.deepEqual(startingGridCars(clientCars, { playerLast: false, qualifyingGrid: [20] }, { client: true }), clientCars);
  assert.deepEqual(startingGridCars([guest, a], { playerLast: false }), [guest, a]);
  assert.deepEqual(startingGridCars([a, player], { mode: 'drag', playerLast: false, qualifyingGrid: [100, 0] }), [player, a]);
});

// The production placement and live-settings paths need no renderer, only track projection.
const noop = () => {}, gradient = { addColorStop: noop };
const context = new Proxy({ createImageData: (w,h) => ({data:new Uint8ClampedArray(w*h*4)}), getImageData: (w,h) => ({data:new Uint8ClampedArray(w*h*4)}), createLinearGradient: () => gradient, createRadialGradient: () => gradient, measureText: () => ({width:20}) }, {get:(t,k)=>k in t?t[k]:noop,set:(t,k,v)=>(t[k]=v,true)});
globalThis.document = { createElement: () => ({ width:256,height:256,getContext: () => context }) };
globalThis.window = {innerWidth:1280,innerHeight:720,devicePixelRatio:1};
Object.defineProperty(globalThis,'navigator',{value:{maxTouchPoints:0},configurable:true});
const THREE = await import('../vendor/three.module.js');
THREE.TextureLoader.prototype.load = function(){return new THREE.Texture();};
const { Race } = await import('../src/game.js');
const { TrackData, trackById } = await import('../src/track.js');

function raceFixture(trackId, opponents) {
  const track = new TrackData(trackById(trackId));
  const car = (nid, local = false) => ({
    nid, local, mesh: {}, surface: { s: 0 },
    placeAt(x, z, yaw) { this.pos = { x, z, yaw }; this.surface = track.project(x, z); },
  });
  const p = car(0, true);
  const cars = Array.from({ length: opponents }, (_, i) => car(100 + i)).concat(p);
  return {
    cars, track, player: p, net: null, hud: null,
    settings: { car: 'aurora', mode: 'circuit', trackId, opponents, difficulty: 'normal', quality: 'medium', laps: 3, playerLast: true },
    gridSlots: Race.prototype.gridSlots,
    placeOnGrid: Race.prototype.placeOnGrid,
    resortStandings: Race.prototype.resortStandings,
    setMobileRenderCadence() {}, clearMarks() {},
    initCars() { assert.fail('Changing only the start position must not rebuild cars'); },
    start() { this.startedFrom = this.player.position; },
  };
}

test('actual applySettings → resetGrid honours repeated pole/last changes on every circuit and field size', () => {
  for (const track of ['apex-park', 'sierra-alta', 'port-aurora']) {
    for (const opponents of [0, 1, 3, 7]) {
      const race = raceFixture(track, opponents);
      const array = race.cars, identities = new Set(race.cars), meshes = new Set(race.cars.map(c => c.mesh));
      Race.prototype.resetGrid.call(race);
      assert.equal(race.startedFrom, opponents + 1);
      for (const last of [false, false, true, false, true, true, false]) {
        Race.prototype.applySettings.call(race, { ...race.settings, playerLast: last });
        Race.prototype.resetGrid.call(race);
        assert.equal(race.startedFrom, last ? opponents + 1 : 1, `${track}, ${opponents} AI, last=${last}`);
        assert.equal(race.cars, array, 'HUD/roster retain the same array');
        assert(race.cars.every(c => identities.has(c) && meshes.has(c.mesh)));
        assert.equal(race.startPositions.get(race.player), race.startedFrom);
      }
    }
  }
});

test('actual grid placement follows qualified IDs and keeps the same authoritative order for a guest', () => {
  const race = raceFixture('apex-park', 3);
  race.settings.playerLast = false;
  race.settings.qualifyingGrid = [101, 0, 102, 100];
  race.placeOnGrid();
  assert.equal(race.player.position, 2);
  assert.deepEqual(race.cars.map(c => c.nid), [101, 0, 102, 100]);
  race.net = { role: 'client' };
  race.settings.qualifyingGrid = null;
  race.settings.playerLast = true;
  race.placeOnGrid();
  assert.equal(race.player.position, 2);
});
