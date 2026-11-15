import * as THREE from '../vendor/three.module.js';

/* Desktop high/cinematic post-processing. A half-resolution depth pass adds restrained contact
 * shading, then bright highlights are extracted and blurred before the final display transform.
 * This adds shape and light response without blurring car or track detail; phones bypass it. */
const VERTEX = `
varying vec2 vUv;
void main() {
  vUv = uv;
  gl_Position = vec4(position.xy, 0.0, 1.0);
}`;

const EXTRACT = `
uniform sampler2D tScene;
uniform vec2 sourceTexel;
varying vec2 vUv;

vec3 bright(vec2 uv) {
  vec3 color = texture2D(tScene, uv).rgb;
  float brightness = max(max(color.r, color.g), color.b);
  float threshold = 0.84;
  float knee = 0.42;
  float soft = clamp(brightness - threshold + knee, 0.0, 2.0 * knee);
  soft = soft * soft / (4.0 * knee + 0.0001);
  float contribution = max(brightness - threshold, soft) / max(brightness, 0.0001);
  return color * contribution;
}

void main() {
  // Four sub-pixel taps keep thin lamps and sun glints from disappearing during the 2x downsample.
  vec2 tap = sourceTexel * 0.5;
  vec3 glow = bright(vUv + vec2(-tap.x, -tap.y));
  glow += bright(vUv + vec2( tap.x, -tap.y));
  glow += bright(vUv + vec2(-tap.x,  tap.y));
  glow += bright(vUv + vec2( tap.x,  tap.y));
  gl_FragColor = vec4(glow * 0.25, 1.0);
}`;

const BLUR = `
uniform sampler2D tInput;
uniform vec2 texel;
uniform vec2 axis;
varying vec2 vUv;

void main() {
  vec2 stepUv = texel * axis;
  vec3 sum = texture2D(tInput, vUv).rgb * 0.227027;
  sum += texture2D(tInput, vUv + stepUv * 1.384615).rgb * 0.316216;
  sum += texture2D(tInput, vUv - stepUv * 1.384615).rgb * 0.316216;
  sum += texture2D(tInput, vUv + stepUv * 3.230769).rgb * 0.070270;
  sum += texture2D(tInput, vUv - stepUv * 3.230769).rgb * 0.070270;
  gl_FragColor = vec4(sum, 1.0);
}`;

// A compact, depth-aware contact pass. It does not try to shade the whole scene: it only adds a
// restrained occlusion cue where nearby surfaces meet, which makes tyres, suspension and cockpit
// details sit in the scene instead of floating over it. Half-resolution depth sampling keeps the
// cost bounded on desktop; mobile never creates this pass.
const AMBIENT_OCCLUSION = `
uniform sampler2D tDepth;
uniform vec2 depthTexel;
uniform float nearPlane;
uniform float farPlane;
uniform float projectionY;
varying vec2 vUv;

float viewDistance(vec2 uv) {
  float depth = texture2D(tDepth, clamp(uv, vec2(0.001), vec2(0.999))).x;
  return (nearPlane * farPlane) / max(0.00001, farPlane - depth * (farPlane - nearPlane));
}

float occlusionAt(vec2 uv, float centerDepth, float bias, float falloff) {
  float sampleDepth = viewDistance(uv);
  float delta = centerDepth - sampleDepth - bias;
  return smoothstep(0.0, falloff, delta);
}

void main() {
  float centerDepth = viewDistance(vUv);
  if (centerDepth > 260.0 || centerDepth < nearPlane * 1.5) {
    gl_FragColor = vec4(1.0);
    return;
  }

  // Convert a small world-space contact radius to screen UVs. This naturally tightens the AO in
  // the far field, so the effect stays around car/track contact and does not outline the horizon.
  float radius = clamp(0.38 * projectionY / centerDepth, 0.0008, 0.045);
  vec2 px = depthTexel * 0.65;
  float bias = max(0.025, centerDepth * 0.0009);
  float falloff = max(0.14, centerDepth * 0.007);
  float occ = 0.0;
  occ += occlusionAt(vUv + vec2( 1.0, 0.0) * radius, centerDepth, bias, falloff);
  occ += occlusionAt(vUv + vec2(-1.0, 0.0) * radius, centerDepth, bias, falloff);
  occ += occlusionAt(vUv + vec2(0.0,  1.0) * radius, centerDepth, bias, falloff);
  occ += occlusionAt(vUv + vec2(0.0, -1.0) * radius, centerDepth, bias, falloff);
  occ += occlusionAt(vUv + vec2( 0.707,  0.707) * radius, centerDepth, bias, falloff);
  occ += occlusionAt(vUv + vec2(-0.707,  0.707) * radius, centerDepth, bias, falloff);
  occ += occlusionAt(vUv + vec2( 0.707, -0.707) * radius, centerDepth, bias, falloff);
  occ += occlusionAt(vUv + vec2(-0.707, -0.707) * radius, centerDepth, bias, falloff);
  // A shorter inner ring stabilizes close contact beneath the car without adding a temporal pass.
  occ += 0.45 * occlusionAt(vUv + px * vec2( 1.0, 0.0), centerDepth, bias, falloff);
  occ += 0.45 * occlusionAt(vUv + px * vec2(-1.0, 0.0), centerDepth, bias, falloff);
  occ += 0.45 * occlusionAt(vUv + px * vec2(0.0,  1.0), centerDepth, bias, falloff);
  occ += 0.45 * occlusionAt(vUv + px * vec2(0.0, -1.0), centerDepth, bias, falloff);
  float contact = clamp(occ / 9.8, 0.0, 1.0);
  gl_FragColor = vec4(vec3(1.0 - contact * 0.22), 1.0);
}`;

const COMPOSITE = `
uniform sampler2D tScene;
uniform sampler2D tBloom;
uniform sampler2D tAO;
uniform float bloomStrength;
uniform float aoStrength;
uniform float aspect;
varying vec2 vUv;

void main() {
  vec3 base = texture2D(tScene, vUv).rgb;
  float contact = texture2D(tAO, vUv).r;
  base *= mix(1.0, contact, aoStrength);
  vec3 color = base;
  #ifdef RACE_BLOOM
    color += texture2D(tBloom, vUv).rgb * bloomStrength;
  #endif
  float luminance = dot(color, vec3(0.2126, 0.7152, 0.0722));
  // A restrained split-tone grade separates cool shadow detail from the warm race-day sun. Keeping
  // it in the linear composite means the final AgX transform rolls both back into the same display
  // range as the HDR sky, paint reflections and track lights.
  float shadowGrade = 1.0 - smoothstep(0.035, 0.42, luminance);
  float highlightGrade = smoothstep(0.38, 1.15, luminance);
  color += vec3(0.002, 0.006, 0.012) * shadowGrade;
  color += vec3(0.014, 0.007, 0.001) * highlightGrade;
  color = mix(vec3(luminance), color, 1.085);
  color = max((color - 0.18) * 1.07 + 0.18, 0.0);

  // A very light lens falloff holds the eye in the racing line while preserving bright corners.
  vec2 centered = (vUv - 0.5) * vec2(aspect, 1.0);
  float falloff = 1.0 - smoothstep(0.18, 1.02, length(centered));
  color *= mix(0.955, 1.0, falloff);
  gl_FragColor = vec4(color, 1.0);
  #include <tonemapping_fragment>
  #include <colorspace_fragment>
}`;

export class CinematicBloom {
  constructor(renderer, { cinematic = true } = {}) {
    this.renderer = renderer;
    this.cinematic = cinematic;
    this.performanceLevel = 0;
    this.size = new THREE.Vector2();
    this.enabled = renderer.capabilities.isWebGL2 && renderer.extensions.has('EXT_color_buffer_float');
    if (!this.enabled) return;

    this.target = new THREE.WebGLRenderTarget(1, 1, {
      type: THREE.HalfFloatType,
      format: THREE.RGBAFormat,
      minFilter: THREE.LinearFilter,
      magFilter: THREE.LinearFilter,
      depthBuffer: true,
      stencilBuffer: false,
      generateMipmaps: false,
      samples: Math.min(2, renderer.capabilities.maxSamples || 0),
    });
    this.target.depthTexture = new THREE.DepthTexture(1, 1, THREE.UnsignedIntType);
    this.bloomTarget = cinematic ? this.makeBloomTarget() : null;
    this.blurTarget = cinematic ? this.makeBloomTarget() : null;
    this.aoTarget = this.makeAmbientOcclusionTarget();
    this.target.texture.colorSpace = THREE.LinearSRGBColorSpace;
    if (cinematic) this.bloomTarget.texture.colorSpace = THREE.LinearSRGBColorSpace;
    if (cinematic) this.blurTarget.texture.colorSpace = THREE.LinearSRGBColorSpace;

    this.extractMaterial = new THREE.ShaderMaterial({
      uniforms: {
        tScene: { value: this.target.texture },
        sourceTexel: { value: new THREE.Vector2(1, 1) },
      },
      vertexShader: VERTEX,
      fragmentShader: EXTRACT,
      depthTest: false,
      depthWrite: false,
      toneMapped: false,
    });
    this.blurMaterial = new THREE.ShaderMaterial({
      uniforms: {
        tInput: { value: this.bloomTarget?.texture ?? null },
        texel: { value: new THREE.Vector2(1, 1) },
        axis: { value: new THREE.Vector2(1, 0) },
      },
      vertexShader: VERTEX,
      fragmentShader: BLUR,
      depthTest: false,
      depthWrite: false,
      toneMapped: false,
    });
    this.aoMaterial = new THREE.ShaderMaterial({
      uniforms: {
        tDepth: { value: this.target.depthTexture },
        depthTexel: { value: new THREE.Vector2(1, 1) },
        nearPlane: { value: 0.22 },
        farPlane: { value: 2600 },
        projectionY: { value: 1.6 },
      },
      vertexShader: VERTEX,
      fragmentShader: AMBIENT_OCCLUSION,
      depthTest: false,
      depthWrite: false,
      toneMapped: false,
    });
    this.compositeMaterial = new THREE.ShaderMaterial({
      defines: cinematic ? { RACE_BLOOM: 1 } : {},
      uniforms: {
        tScene: { value: this.target.texture },
        tBloom: { value: this.bloomTarget?.texture ?? null },
        tAO: { value: this.aoTarget.texture },
        bloomStrength: { value: cinematic ? 0.48 : 0.30 },
        aoStrength: { value: cinematic ? 0.82 : 0.62 },
        aspect: { value: 1 },
      },
      vertexShader: VERTEX,
      fragmentShader: COMPOSITE,
      depthTest: false,
      depthWrite: false,
      toneMapped: true,
    });
    this.scene = new THREE.Scene();
    this.camera = new THREE.OrthographicCamera(-1, 1, 1, -1, 0, 1);
    this.quad = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), this.compositeMaterial);
    this.quad.frustumCulled = false;
    this.scene.add(this.quad);
    this.resize();
  }

  makeBloomTarget() {
    const target = new THREE.WebGLRenderTarget(1, 1, {
      type: THREE.HalfFloatType,
      format: THREE.RGBAFormat,
      minFilter: THREE.LinearFilter,
      magFilter: THREE.LinearFilter,
      depthBuffer: false,
      stencilBuffer: false,
      generateMipmaps: false,
      samples: 0,
    });
    target.texture.generateMipmaps = false;
    return target;
  }

  makeAmbientOcclusionTarget() {
    const target = new THREE.WebGLRenderTarget(1, 1, {
      type: THREE.UnsignedByteType,
      format: THREE.RGBAFormat,
      minFilter: THREE.LinearFilter,
      magFilter: THREE.LinearFilter,
      depthBuffer: false,
      stencilBuffer: false,
      generateMipmaps: false,
      samples: 0,
    });
    target.texture.generateMipmaps = false;
    target.texture.colorSpace = THREE.NoColorSpace;
    return target;
  }

  resize() {
    if (!this.enabled) return;
    this.renderer.getDrawingBufferSize(this.size);
    const width = Math.max(1, Math.floor(this.size.x));
    const height = Math.max(1, Math.floor(this.size.y));
    const bloomWidth = Math.max(1, Math.floor(width / 2));
    const bloomHeight = Math.max(1, Math.floor(height / 2));
    if (this.target.width !== width || this.target.height !== height) this.target.setSize(width, height);
    if (this.aoTarget.width !== bloomWidth || this.aoTarget.height !== bloomHeight) {
      this.bloomTarget?.setSize(bloomWidth, bloomHeight);
      this.blurTarget?.setSize(bloomWidth, bloomHeight);
      this.aoTarget.setSize(bloomWidth, bloomHeight);
    }
    this.extractMaterial.uniforms.sourceTexel.value.set(1 / width, 1 / height);
    this.blurMaterial.uniforms.texel.value.set(1 / bloomWidth, 1 / bloomHeight);
    this.aoMaterial.uniforms.depthTexel.value.set(1 / width, 1 / height);
    this.compositeMaterial.uniforms.aspect.value = width / height;
  }

  setPerformanceLevel(level = 0) {
    this.performanceLevel = Math.max(0, Math.min(2, Math.floor(Number.isFinite(level) ? level : 0)));
    if (this.compositeMaterial) {
      this.compositeMaterial.uniforms.bloomStrength.value = this.performanceLevel === 0 ? (this.cinematic ? .48 : .30) : 0;
    }
  }

  render(scene, camera) {
    const renderer = this.renderer;
    if (!this.enabled || this.performanceLevel >= 2) {
      renderer.render(scene, camera);
      return;
    }

    // Keep the scene in linear HDR while it is drawn into the intermediate target. Applying AgX
    // here and again in COMPOSITE compresses the road and paint twice, washing out their contrast.
    // The composite pass applies the display transform exactly once after bloom is added.
    const sceneToneMapping = renderer.toneMapping;
    renderer.toneMapping = THREE.NoToneMapping;
    try {
      renderer.setRenderTarget(this.target);
      renderer.render(scene, camera);
    } finally {
      renderer.toneMapping = sceneToneMapping;
    }

    this.aoMaterial.uniforms.nearPlane.value = camera.near;
    this.aoMaterial.uniforms.farPlane.value = camera.far;
    this.aoMaterial.uniforms.projectionY.value = camera.projectionMatrix.elements[5];
    this.quad.material = this.aoMaterial;
    renderer.setRenderTarget(this.aoTarget);
    renderer.render(this.scene, this.camera);

    if (this.cinematic && this.performanceLevel === 0) {
      this.quad.material = this.extractMaterial;
      renderer.setRenderTarget(this.bloomTarget);
      renderer.render(this.scene, this.camera);

      this.quad.material = this.blurMaterial;
      this.blurMaterial.uniforms.tInput.value = this.bloomTarget.texture;
      this.blurMaterial.uniforms.axis.value.set(1, 0);
      renderer.setRenderTarget(this.blurTarget);
      renderer.render(this.scene, this.camera);
      this.blurMaterial.uniforms.tInput.value = this.blurTarget.texture;
      this.blurMaterial.uniforms.axis.value.set(0, 1);
      renderer.setRenderTarget(this.bloomTarget);
      renderer.render(this.scene, this.camera);
    }

    this.quad.material = this.compositeMaterial;
    renderer.setRenderTarget(null);
    renderer.render(this.scene, this.camera);
  }

  dispose() {
    if (!this.enabled) return;
    this.target.dispose();
    this.bloomTarget?.dispose();
    this.blurTarget?.dispose();
    this.aoTarget.dispose();
    this.quad.geometry.dispose();
    this.extractMaterial.dispose();
    this.blurMaterial.dispose();
    this.aoMaterial.dispose();
    this.compositeMaterial.dispose();
    this.scene.clear();
    this.enabled = false;
  }
}
