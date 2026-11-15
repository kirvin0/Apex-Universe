import * as THREE from '../vendor/three.module.js';

/**
 * The procedural dome gives the circuit a stable, readable race-day sky. Desktop paint can use a
 * separate HDR light probe for broad reflections without letting a photographed cloud layer turn
 * the visible sky into a grey overcast sheet.
 */

export const SKY_VERT = `
varying vec3 vDir;
void main() {
  vDir = normalize(position);
  gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
  // A sky is infinitely distant. Keep it at the far depth plane even for short-range
  // auxiliary cameras, so rear-view rendering does not need a 1500 m world frustum.
  gl_Position.z = gl_Position.w;
}`;

export const SKY_FRAG = `
uniform vec3 topColor;
uniform vec3 bottomColor;
uniform vec3 horizonColor;
uniform vec3 antiColor;
uniform vec3 sunColor;
uniform vec3 sunDir;
uniform float time;
uniform float cloud;
uniform float cloudDetail;
uniform sampler2D photoSky;
uniform float photoSkyMix;
uniform float photoSkyRotation;
varying vec3 vDir;

float hash2(vec2 p) {
  // A compact 2D hash is enough for a projected cloud layer. The old sky did
  // three octaves of 3D value noise (24 hash evaluations) for every sky pixel.
  vec3 p3 = fract(vec3(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

float vnoise2(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x),
             mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), f.x), f.y);
}

float clouds(vec3 d) {
  // project the direction onto a flat ceiling a fixed height above the eye, so the layer has
  // perspective and not the swimming-texture look a spherical mapping gives
  float h = max(d.y, 0.075);
  vec2 uv = d.xz / h;
  // Offset the sampling window from the noise origin. Sampling (0,0) left a clear patch directly
  // overhead, which made the whole dome look cloudless from the chase camera.
  vec2 cloudOrigin = vec2(17.35, -9.8);
  vec2 drift = vec2(time * 0.0018, time * 0.00035);
  // A straight noise projection produced long, evenly layered streaks at the horizon. On the
  // desktop high/cinematic path, gently warp the sampling domain before adding fine cloud
  // structure; medium, low, and mobile retain their original shader cost.
  vec2 cloudUv = uv;
  if (cloudDetail > 1.5) {
    float warpX = vnoise2(uv * 0.15 + drift * 0.7 + cloudOrigin * 0.42);
    float warpY = vnoise2(uv * 0.15 - drift * 0.9 + vec2(-11.2, 6.8));
    cloudUv += vec2(warpX - 0.5, warpY - 0.5) * 1.65;
  }
  float broad = vnoise2(cloudUv * 0.38 + drift + cloudOrigin);
  float detail = broad;
  float f = broad;
  if (cloudDetail > 0.5) {
    detail = vnoise2(cloudUv * 0.82 - drift * 1.6 + 7.4);
    f = broad * 0.72 + detail * 0.28;
  }
  // High desktop quality gets a third, fine octave. It breaks the broad cotton-ball edges into
  // wisps and lit cloud shoulders without running extra full-screen shader work on phones.
  if (cloudDetail > 1.5) {
    float fine = vnoise2(cloudUv * 1.72 + drift * 2.3 - 13.7);
    float billow = vnoise2(cloudUv * 0.56 - drift * 0.7 + 4.2);
    f = broad * 0.48 + billow * 0.22 + detail * 0.20 + fine * 0.10;
    // Erode the broad banks with a small, drifting octave so their edges break into wisps instead
    // of reading as the same soft, rounded noise blobs on every circuit.
    float erosion = vnoise2(cloudUv * 3.4 + drift * 3.1 + vec2(-8.6, 5.2));
    f = clamp(f + (erosion - 0.5) * 0.15, 0.0, 1.0);
  }
  // a narrow band, or the whole dome fills and the sky reads as an overcast sheet instead of
  // dusk with weather in it
  // Leave substantial blue gaps between cloud banks. The lower earlier threshold covered most of
  // the view from a low chase camera and washed the day sky into an even grey sheet.
  // The old threshold almost never crossed on the game's low horizon camera, so the expensive
  // high-quality cloud field rendered as a completely empty blue dome. A wider coverage band gives
  // soft broken banks with clean gaps between them; it changes no sample count or mobile shader path.
  // Keep broken cloud banks above the horizon instead of letting the low chase-camera view fill
  // with a grey veil. The high-quality noise is still present, but more of the blue daylight
  // survives between the banks and along the racing line.
  return smoothstep(0.52, 0.70, f) * smoothstep(0.0, 0.38, d.y);
}

void main() {
  vec3 d = normalize(vDir);
  float s = max(dot(d, normalize(sunDir)), 0.0);
  float up = clamp(d.y, 0.0, 1.0);
  float photoWeight = photoSkyMix > 0.001
    ? smoothstep(0.015, 0.22, d.y) * photoSkyMix : 0.0;
  // The warmth is a wedge centred on the sun's own azimuth. Without this the whole dome goes
  // marmalade and the hills lose all silhouette on the shaded side of the circuit.
  vec2 az = normalize(d.xz + vec2(1e-4));
  vec2 azS = normalize(sunDir.xz + vec2(1e-4));
  float facing = pow(clamp(dot(az, azS) * 0.5 + 0.5, 0.0, 1.0), 1.5);

  vec3 col;
  if (d.y > -0.02) {
    // a dusk sky keeps its colour for the first ten degrees and only turns blue well overhead;
    // ramping linearly from the horizon is what makes the band behind the hills go muddy
    vec3 low = mix(antiColor, bottomColor, facing);
    // The chase camera spends most of its time looking just above the horizon. A softer ramp
    // brings the saturated blue down into that useful viewing band instead of leaving the whole
    // race sky pale and nearly uniform.
    // Carry the clear blue farther down into the chase-camera view. A linear ramp left almost all
    // visible sky between the pale horizon and the horizon line itself.
    col = mix(low, topColor, pow(up, 0.78));
    col = mix(col, horizonColor, pow(1.0 - up, 14.0) * (0.15 + 0.75 * facing));
    // A uniform branch removes the per-pixel value-noise entirely on mobile/low quality, where a
    // barely visible cloud layer cost more than its image detail justified.
    // The photographed layer covers most of the upper hemisphere on desktop. Keep the procedural
    // cloud noise for mobile and at the horizon, where it blends the sky into the authored world.
    if (cloud > 0.001 && photoWeight < 0.28) {
      float c = clouds(d) * cloud;
      vec3 warm = vec3(1.12, 1.06, 0.93);
      vec3 cool = vec3(0.38, 0.56, 0.76);
      // a cloud is lit by the sun itself, not by whichever way you happen to be looking, so the
      // shaded side stays cool blue instead of collapsing into flat grey
      vec3 lit = mix(cool, warm, clamp(pow(s, 1.6) * 0.7 + 0.16 + 0.3 * facing, 0.0, 1.0));
      // cloud bases are darker than their tops, which is the whole reason clouds read as volumes
      lit *= mix(0.72, 1.0, smoothstep(0.0, 0.34, up));
      col = mix(col, lit, c * 0.9);
    }
  } else {
    // below the horizon the dome is ground bounce, and it has to be dark or the sides of every
    // car in the game reflect a bright floor and lose all shape
    col = mix(antiColor * 0.34 + bottomColor * 0.2, vec3(0.09, 0.10, 0.11),
              clamp(-d.y * 2.6, 0.0, 1.0));
  }

  col += sunColor * pow(s, 1500.0) * 7.0;
  col += sunColor * pow(s, 22.0) * 0.30;
  col += sunColor * pow(s, 3.2) * 0.05;

  // High desktop presets can add a photographed, tone-mapped cloud layer. The image contains only
  // the upper sky; blend it out toward the horizon so the authored terrain and haze stay coherent.
  if (photoWeight > 0.001 && d.y > 0.0) {
    float u = fract(atan(d.z, d.x) * 0.15915494 + 0.5 + photoSkyRotation);
    float v = asin(clamp(d.y, 0.0, 1.0)) * 0.63661977;
    vec3 cloudSky = texture2D(photoSky, vec2(u, v)).rgb;
    // Generated equirectangular skies can retain a tiny left/right exposure mismatch. Feather the
    // longitude seam over a few degrees so it never appears as a vertical line when the camera
    // turns, without blurring the rest of the cloud detail.
    float seamBlend = 1.0 - smoothstep(0.0, 0.035, min(u, 1.0 - u));
    if (seamBlend > 0.001) {
      vec3 seamL = texture2D(photoSky, vec2(0.02, v)).rgb;
      vec3 seamR = texture2D(photoSky, vec2(0.98, v)).rgb;
      cloudSky = mix(cloudSky, (seamL + seamR) * 0.5, seamBlend);
    }
    col = mix(col, cloudSky, photoWeight);
  }

  gl_FragColor = vec4(col, 1.0);
  // ShaderMaterial does not apply the renderer's display transform automatically. Without these
  // chunks the sky, and the environment map reflected by every body panel, are sent to the screen
  // as unconverted linear RGB: blue turns dull slate and warm light turns muddy brown.
  #include <tonemapping_fragment>
  #include <colorspace_fragment>
}`;

export function skyUniforms() {
  return {
    // A clear race-day palette: saturated blue overhead, a luminous sky near the circuit and a
    // cool, readable anti-sun side. This keeps the world colourful without lifting black paint.
    topColor: { value: new THREE.Color(0x2479c4) },
    bottomColor: { value: new THREE.Color(0x88c6eb) },
    horizonColor: { value: new THREE.Color(0xcce3f1) },
    antiColor: { value: new THREE.Color(0x86adca) },
    sunColor: { value: new THREE.Color(0xfff3da) },
    // The showroom key light is above and to the right of the car; keep its reflection in the sky
    // map on the same side so body highlights agree with the visible light source.
    sunDir: { value: new THREE.Vector3(4.2, 7, 4.4).normalize() },
    time: { value: 0 },
    cloud: { value: 0.48 },
    cloudDetail: { value: 2 },
    photoSky: { value: null },
    photoSkyMix: { value: 0 },
    photoSkyRotation: { value: 0 },
  };
}

export function skyMaterial(uniforms) {
  return new THREE.ShaderMaterial({
    uniforms,
    vertexShader: SKY_VERT,
    fragmentShader: SKY_FRAG,
    side: THREE.BackSide,
    depthWrite: false,
  });
}

export function skyMesh(uniforms, radius = 1500) {
  const m = new THREE.Mesh(new THREE.SphereGeometry(radius, 48, 24), skyMaterial(uniforms));
  m.frustumCulled = false;
  m.renderOrder = -1;
  return m;
}

/** Prefilter the sky into a mip chain the standard materials can sample. Small and one-off: the
 *  cost is a handful of frames at load, and it is what the whole image hangs on. */
export function buildEnvironment(renderer, uniforms) {
  const pmrem = new THREE.PMREMGenerator(renderer);
  const scene = new THREE.Scene();
  const dome = skyMesh(uniforms, 100);
  scene.add(dome);
  const target = pmrem.fromScene(scene, 0.02, 1, 400);
  scene.remove(dome);
  dome.geometry.dispose();
  dome.material.dispose();
  pmrem.dispose();
  return target;
}

/** Decode the small Radiance RGBE subset used by the bundled Poly Haven HDRI. */
export function decodeRadianceHdr(buffer) {
  const bytes = new Uint8Array(buffer);
  let offset = 0;
  const readLine = () => {
    const start = offset;
    while (offset < bytes.length && bytes[offset] !== 10) offset++;
    const line = new TextDecoder().decode(bytes.subarray(start, offset)).replace(/\r$/, '');
    offset++;
    return line;
  };

  if (!readLine().startsWith('#?RADIANCE')) throw new Error('Неизвестный формат HDR окружения.');
  let format = '';
  while (offset < bytes.length) {
    const line = readLine();
    if (line === '') break;
    if (line.startsWith('FORMAT=')) format = line.slice(7);
  }
  if (format !== '32-bit_rle_rgbe') throw new Error('Поддерживается только Radiance RGBE.');
  const resolution = readLine().match(/^([+-])Y\s+(\d+)\s+([+-])X\s+(\d+)$/);
  if (!resolution) throw new Error('Не удалось прочитать размер HDR окружения.');
  const height = Number(resolution[2]);
  const width = Number(resolution[4]);
  if (!width || !height || width > 4096 || height > 2048) throw new Error('Недопустимый размер HDR окружения.');

  const rgba = new Float32Array(width * height * 4);
  const scanline = new Uint8Array(width * 4);
  const channel = new Uint8Array(width);
  const ySign = resolution[1];
  const xSign = resolution[3];
  const putPixel = (x, y, r, g, b, e) => {
    const sx = xSign === '+' ? x : width - 1 - x;
    const sy = ySign === '-' ? y : height - 1 - y;
    const p = (sy * width + sx) * 4;
    if (e) {
      const scale = 2 ** (e - 136);
      rgba[p] = r * scale;
      rgba[p + 1] = g * scale;
      rgba[p + 2] = b * scale;
    }
    rgba[p + 3] = 1;
  };

  for (let y = 0; y < height; y++) {
    const marker = offset;
    const a = bytes[offset++];
    const b = bytes[offset++];
    const encodedWidth = (bytes[offset++] << 8) | bytes[offset++];
    if (a !== 2 || b !== 2 || (bytes[marker + 2] & 0x80) || encodedWidth !== width) {
      // Older non-RLE scanlines store packed RGBE pixels directly; decode their repeat marker too.
      offset = marker;
      let previous = [0, 0, 0, 0];
      let shift = 0;
      let x = 0;
      while (x < width) {
        const pixel = [bytes[offset++], bytes[offset++], bytes[offset++], bytes[offset++]];
        if (pixel[0] === 1 && pixel[1] === 1 && pixel[2] === 1) {
          const count = pixel[3] * (2 ** shift);
          for (let i = 0; i < count && x < width; i++, x++) putPixel(x, y, ...previous);
          shift += 8;
        } else {
          previous = pixel;
          putPixel(x++, y, ...pixel);
          shift = 0;
        }
      }
      continue;
    }

    for (let c = 0; c < 4; c++) {
      let x = 0;
      while (x < width) {
        const code = bytes[offset++];
        if (code > 128) {
          const count = code - 128;
          if (!count || x + count > width) throw new Error('Повреждена строка HDR окружения.');
          channel.fill(bytes[offset++], x, x + count);
          x += count;
        } else {
          if (!code || x + code > width) throw new Error('Повреждена строка HDR окружения.');
          channel.set(bytes.subarray(offset, offset + code), x);
          offset += code;
          x += code;
        }
      }
      for (let x = 0; x < width; x++) scanline[x * 4 + c] = channel[x];
    }
    for (let x = 0; x < width; x++) {
      const p = x * 4;
      putPixel(x, y, scanline[p], scanline[p + 1], scanline[p + 2], scanline[p + 3]);
    }
  }
  return { data: rgba, width, height };
}

/** Use an offline, high-dynamic-range racetrack light probe for desktop reflections. */
export async function buildRaceHdrEnvironment(renderer, { timeoutMs = 5000 } = {}) {
  if (!renderer.capabilities.isWebGL2 || !renderer.extensions.has('EXT_color_buffer_float')
      || !renderer.extensions.has('OES_texture_float_linear')) return null;

  // The race scene uses a real, 2K circuit capture so paint picks up asphalt, barriers and the
  // grassy verge instead of reflecting only a low-resolution cloud field. Keep the old bundled
  // sky as a local fallback for damaged or incomplete installs; this path is never requested on
  // phones or the medium/low desktop presets.
  const probes = [
    {
      name: 'zwartkops-curve-afternoon-2k',
      url: new URL('../assets/graphics/zwartkops_curve_afternoon_2k.hdr', import.meta.url),
    },
    {
      name: 'cloud-layers-1k-fallback',
      url: new URL('../assets/graphics/cloud_layers_1k.hdr', import.meta.url),
    },
  ];
  let image = null;
  let probeName = '';
  let lastError = null;
  const controller = new AbortController();
  let timeout;
  // One deadline covers both optional probes and their bodies. Racing must be able to start
  // with procedural reflections, and a late body must never resume CPU/GPU work after fallback.
  const deadline = new Promise((_, reject) => {
    timeout = setTimeout(() => {
      const error = new Error('Истекло время загрузки HDR окружения.');
      controller.abort(error);
      reject(error);
    }, timeoutMs);
  });
  try {
    for (const probe of probes) {
      try {
        const response = await Promise.race([fetch(probe.url, { signal: controller.signal }), deadline]);
        if (!response.ok) throw new Error(`HDR окружение ${probe.url.pathname} недоступно (HTTP ${response.status}).`);
        const buffer = await Promise.race([response.arrayBuffer(), deadline]);
        image = decodeRadianceHdr(buffer);
        probeName = probe.name;
        break;
      } catch (error) {
        if (controller.signal.aborted) throw error;
        lastError = error;
      }
    }
  } finally {
    clearTimeout(timeout);
  }
  if (!image) throw lastError || new Error('HDR окружение недоступно.');
  // The photographed probe is captured at a much higher exposure than this game's daylight
  // lights. Feeding it straight into the IBL makes clearcoat and pale asphalt overpower the
  // base colour, especially after AgX display mapping. Calibrate only the reflection probe; keep
  // its directional colour and local contrast intact so paint still picks up the real circuit.
  const raceReflectionExposure = 0.22;
  for (let i = 0; i < image.data.length; i += 4) {
    image.data[i] *= raceReflectionExposure;
    image.data[i + 1] *= raceReflectionExposure;
    image.data[i + 2] *= raceReflectionExposure;
  }
  const source = new THREE.DataTexture(image.data, image.width, image.height, THREE.RGBAFormat, THREE.FloatType);
  source.mapping = THREE.EquirectangularReflectionMapping;
  source.colorSpace = THREE.LinearSRGBColorSpace;
  source.flipY = true;
  source.generateMipmaps = false;
  source.minFilter = THREE.LinearFilter;
  source.magFilter = THREE.LinearFilter;
  source.needsUpdate = true;

  const pmrem = new THREE.PMREMGenerator(renderer);
  try {
    pmrem.compileEquirectangularShader();
    const target = pmrem.fromEquirectangular(source);
    source.dispose();
    return { target, name: probeName };
  } catch (error) {
    source.dispose();
    throw error;
  } finally {
    pmrem.dispose();
  }
}
