import test from 'node:test';
import assert from 'node:assert/strict';
import * as THREE from '../vendor/three.module.js';
import { CinematicBloom } from '../src/postfx.js';

function fixture() {
  const passes = [], targets = [];
  const output = new THREE.WebGLRenderTarget(8, 8);
  let target = output;
  const renderer = {
    capabilities: { isWebGL2: true, maxSamples: 2 }, extensions: { has: () => true },
    toneMapping: THREE.AgXToneMapping,
    getDrawingBufferSize: size => size.set(1280, 720),
    setRenderTarget(value) { target = value; targets.push(value); },
    getRenderTarget: () => target,
    render(scene, camera) { passes.push({ scene, camera, target, toneMapping: this.toneMapping }); },
  };
  const effect = new CinematicBloom(renderer);
  return { effect, renderer, passes, targets, output, scene: new THREE.Scene(), camera: new THREE.PerspectiveCamera() };
}

test('cinematic performance tiers reduce real render passes reversibly without reallocating resources', () => {
  const { effect, renderer, passes, scene, camera } = fixture();
  const resources = [effect.target, effect.bloomTarget, effect.blurTarget, effect.aoTarget,
    effect.quad.geometry, effect.extractMaterial, effect.blurMaterial, effect.aoMaterial, effect.compositeMaterial];
  let disposed = 0;
  for (const resource of resources) resource.addEventListener('dispose', () => disposed++);
  assert.equal(typeof effect.setPerformanceLevel, 'function');
  for (const [level, count] of [[0, 6], [1, 3], [2, 1], [1, 3], [0, 6]]) {
    passes.length = 0;
    effect.setPerformanceLevel(level);
    effect.render(scene, camera);
    assert.equal(passes.length, count, `level ${level} renders exactly ${count} passes`);
    assert.equal(passes[0].scene, scene);
    assert.equal(renderer.toneMapping, THREE.AgXToneMapping);
    assert.equal(effect.compositeMaterial.uniforms.bloomStrength.value, level === 0 ? .48 : 0);
    assert.deepEqual([effect.target, effect.bloomTarget, effect.blurTarget, effect.aoTarget,
      effect.quad.geometry, effect.extractMaterial, effect.blurMaterial, effect.aoMaterial, effect.compositeMaterial], resources);
    assert.equal(disposed, 0, 'adaptive tiers do not free or resize existing GPU resources');
  }
  effect.setPerformanceLevel(2);
  effect.dispose();
  assert.equal(disposed, resources.length, 'bypassing the effect retains normal owned-resource teardown');
});

test('direct rendering preserves the caller render target and tone mapping', () => {
  const { effect, renderer, passes, targets, output, scene, camera } = fixture();
  effect.setPerformanceLevel?.(2);
  effect.render(scene, camera);
  assert.equal(passes.length, 1);
  assert.equal(passes[0].target, output);
  assert.equal(passes[0].toneMapping, THREE.AgXToneMapping);
  assert.equal(renderer.getRenderTarget(), output);
  assert.equal(renderer.toneMapping, THREE.AgXToneMapping);
  assert.equal(targets.length, 0, 'bypass never binds or clears an intermediate render target');
  effect.dispose();
});
