import * as THREE from "https://esm.sh/three";
import { OrbitControls } from "https://esm.sh/three/addons/controls/OrbitControls.js";
import { EffectComposer } from "https://esm.sh/three/addons/postprocessing/EffectComposer.js";
import { RenderPass } from "https://esm.sh/three/addons/postprocessing/RenderPass.js";
import { UnrealBloomPass } from "https://esm.sh/three/addons/postprocessing/UnrealBloomPass.js";

// ─────────────────────────────────────────────
// MORPH STATE
// ─────────────────────────────────────────────
let currentShape = 0;
let targetShape  = 0;
let isTransitioning = false;
let morphProgress   = 0;
const TOTAL_SHAPES  = 3;

// Hold durations (seconds) per shape before auto-advancing
const HOLD_DURATIONS = [7, 6, 4]; // shape 0 = 7s, shape 1 = 6s, shape 2 = 4s
let holdTimer = 0;

// ─────────────────────────────────────────────
// THREE.JS SETUP
// ─────────────────────────────────────────────
const container = document.getElementById('swarm-container');
const scene = new THREE.Scene();
scene.fog = new THREE.FogExp2(0x000001, 0.0025);

const camera = new THREE.PerspectiveCamera(50, window.innerWidth / window.innerHeight, 0.1, 1000);

function updateCameraZ() {
  const aspect = window.innerWidth / window.innerHeight;
  const maxShapeExtent = 55.0;
  const fovRad = (camera.fov * Math.PI) / 180;
  let requiredZ = maxShapeExtent / Math.tan(fovRad / 2);
  if (aspect < 1.0) requiredZ /= aspect;
  camera.position.set(0, requiredZ * 0.35, requiredZ);
}
updateCameraZ();

const renderer = new THREE.WebGLRenderer({ antialias: false, powerPreference: "high-performance" });
renderer.setSize(window.innerWidth, window.innerHeight);
renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
renderer.setClearColor(0x000001);
renderer.toneMapping = THREE.ACESFilmicToneMapping;
renderer.toneMappingExposure = 1.1;
container.appendChild(renderer.domElement);

const controls = new OrbitControls(camera, renderer.domElement);
controls.enableDamping = true;
controls.dampingFactor = 0.03;
controls.enablePan = false;
controls.minDistance = 20;
controls.maxDistance = 300;
controls.autoRotate = true;
controls.autoRotateSpeed = 0.5;

// ─────────────────────────────────────────────
// BLOOM POST-PROCESSING
// ─────────────────────────────────────────────
const renderScene = new RenderPass(scene, camera);
const bloomPass = new UnrealBloomPass(
  new THREE.Vector2(window.innerWidth, window.innerHeight),
  1.6,
  0.65,
  0.25
);

const composer = new EffectComposer(renderer);
composer.addPass(renderScene);
composer.addPass(bloomPass);

// ─────────────────────────────────────────────
// PARTICLE GEOMETRY
// ─────────────────────────────────────────────
const particleCount = 135000;
const geometry = new THREE.BufferGeometry();
const positions = new Float32Array(particleCount * 3);
const ids = new Float32Array(particleCount);
const randoms = new Float32Array(particleCount * 3);

for (let i = 0; i < particleCount; i++) {
  ids[i] = i / particleCount;
  randoms[i * 3]     = Math.random();
  randoms[i * 3 + 1] = Math.random();
  randoms[i * 3 + 2] = Math.random();
}

geometry.setAttribute('position', new THREE.BufferAttribute(positions, 3));
geometry.setAttribute('aId',      new THREE.BufferAttribute(ids, 1));
geometry.setAttribute('aRandom',  new THREE.BufferAttribute(randoms, 3));

// ─────────────────────────────────────────────
// VERTEX SHADER
// ─────────────────────────────────────────────
const vertexShader = `
  uniform float uTime;
  uniform float uMorphProgress;
  uniform int   uCurrentShape;
  uniform int   uTargetShape;

  attribute float aId;
  attribute vec3  aRandom;

  varying vec3  vColor;
  varying float vAlpha;
  varying float vDepth;
  varying float vGlowMult;

  #define PI  3.14159265359
  #define TAU 6.28318530718

  float safePow(float base, float exp) {
    return pow(max(abs(base), 0.00001), exp);
  }

  vec3 safeNormalize(vec3 v) {
    float len = length(v);
    return len > 0.00001 ? v / len : vec3(0.0, 1.0, 0.0);
  }

  float cubicInOut(float t) {
    return t < 0.5
      ? 4.0 * t * t * t
      : 1.0 - safePow(-2.0 * t + 2.0, 3.0) / 2.0;
  }

  mat3 rotateY(float a) {
    float s = sin(a), c = cos(a);
    return mat3(c,0.,s, 0.,1.,0., -s,0.,c);
  }

  // ── Shape 0 : Pulsar ──────────────────────
  vec3 getPulsarPos(float id, vec3 rnd) {
    float t = uTime * 2.5;
    if (rnd.x < 0.1) {
      float u = rnd.y * TAU;
      float v = acos(2.0 * rnd.z - 1.0);
      float r = 2.0 + sin(u*12.0+t)*0.15 + cos(v*8.0-t)*0.15;
      return vec3(r*sin(v)*cos(u), r*cos(v), r*sin(v)*sin(u));
    }
    else if (rnd.x < 0.25) {
      float isTop = (rnd.y > 0.5) ? 1.0 : -1.0;
      float h     = safePow(abs(rnd.y*2.0-1.0), 3.0) * 70.0;
      float taper = safePow(1.0 - (h/70.0), 2.0);
      float r     = rnd.z * 1.5 * taper;
      float u     = id * TAU * 150.0;
      float wobble= sin(h*0.15 - t*8.0) * 0.8 * taper;
      return vec3(r*cos(u)+wobble, h*isTop, r*sin(u)+wobble);
    }
    else {
      float lines   = 42.0;
      float lineId  = floor((rnd.x-0.25)/0.75*lines);
      float lineAng = (lineId/lines) * TAU;
      float v       = rnd.y * PI;
      float maxL    = 12.0 + fract(lineId*17.5) * 25.0;
      float r       = maxL * safePow(sin(v), 2.0);
      float twist   = sin(v*PI - t) * 0.8;
      lineAng      += t*2.0 + twist;
      float noise   = sin(v*15.0 - t*4.0) * 0.4;
      return vec3((r+noise)*cos(lineAng), (maxL*0.6)*cos(v), (r+noise)*sin(lineAng));
    }
  }

  // ── Shape 1 : Spiral Galaxy ───────────────
  vec3 getGalaxyPos(float id, vec3 rnd) {
    float t = uTime * 0.2;
    if (rnd.x < 0.2) {
      float u = rnd.y * TAU;
      float v = acos(2.0*rnd.z - 1.0);
      float r = 5.0 * safePow(rnd.y, 2.5);
      return vec3(r*sin(v)*cos(u), r*cos(v)*0.25, r*sin(v)*sin(u));
    }
    else {
      float arms  = (rnd.x > 0.8) ? 4.0 : 2.0;
      float armId = floor(fract(rnd.x*23.0)*arms);
      float u     = rnd.y * TAU * 1.8;
      float baseR = 2.5 * exp(0.32 * u);
      float cluster = sign(rnd.z-0.5) * safePow(abs(rnd.z-0.5)*2.0, 2.0);
      float spread  = cluster * baseR * 0.25;
      float clumps  = sin(baseR*3.0) * 0.5;
      float r       = baseR + spread + clumps;
      float angle   = u + (armId*TAU/arms) - t;
      angle        += sin(r*2.0 - t*3.0)*0.1*cluster;
      float yThick  = exp(-r*0.12) * 2.0;
      float y       = cluster*yThick + sin(angle*4.0)*0.3;
      return vec3(r*cos(angle), y, r*sin(angle)) * 0.85;
    }
  }

  // ── Shape 2 : Black Hole ──────────────────
  vec3 getBlackHolePos(float id, vec3 rnd) {
    float t           = uTime * 1.5;
    float eventHorizon= 5.0;
    float maxDisk     = 38.0;
    vec3  pos;

    if (rnd.x < 0.7) {
      float u        = rnd.y * TAU;
      float r        = eventHorizon + sqrt(rnd.z)*(maxDisk-eventHorizon);
      float velocity = t * (55.0 / safePow(r, 1.2));
      float angle    = u + velocity;
      float thickStr = exp(-(r-eventHorizon)*0.25) * 3.5;
      float clusterY = sign(rnd.x-0.35)*safePow(abs(rnd.x-0.35)*2.8, 2.0);
      float y        = clusterY*thickStr;
      y += sin(r*5.0-t*4.0)*cos(angle*8.0)*0.4;
      pos = vec3(r*cos(angle), y, r*sin(angle));
    }
    else if (rnd.x < 0.9) {
      float u      = rnd.y * TAU;
      float v      = rnd.z * PI;
      float r      = eventHorizon * (1.0 + 0.05*rnd.z);
      float angle1 = u + t*18.0;
      float angle2 = v + t*8.0;
      float dist   = sin(angle1*3.0+t)*0.5;
      pos = vec3(
        (r+dist)*cos(angle1)*sin(angle2),
        (r+dist)*cos(angle2)*1.5,
        (r+dist)*sin(angle1)*sin(angle2)
      );
    }
    else {
      float u       = rnd.y * TAU;
      float h       = (rnd.z-0.5)*2.0;
      float heightSq= sign(h)*safePow(abs(h),1.5)*25.0;
      float r       = eventHorizon + 0.2 + safePow(abs(h),2.0)*8.0;
      float angle   = u + t*12.0 - heightSq*0.4;
      pos = vec3(r*cos(angle), heightSq, r*sin(angle));
    }

    return pos * 1.35;
  }

  // ── Dispatch ──────────────────────────────
  vec3 getPos(int shape, float id, vec3 rnd) {
    if (shape == 0) return getPulsarPos(id, rnd);
    if (shape == 1) return getGalaxyPos(id, rnd);
    if (shape == 2) return getBlackHolePos(id, rnd);
    return vec3(0.0);
  }

  vec3 getColor(int shape, float id, vec3 rnd, vec3 pos) {
    if (shape == 0) {
      if (rnd.x < 0.1)  return vec3(1.0, 0.2, 1.0);
      if (rnd.x < 0.25) return vec3(0.0, 0.9, 1.0);
      float lineId = floor((rnd.x-0.25)/0.75*42.0);
      return mix(vec3(0.4,0.0,1.0), vec3(0.1,0.5,1.0), fract(lineId*0.3));
    }
    if (shape == 1) {
      if (rnd.x < 0.2) return mix(vec3(1.0,0.8,0.2), vec3(1.0,0.3,0.0), rnd.y);
      vec3  bright    = mix(vec3(0.0,1.0,0.8), vec3(0.0,0.5,1.0), rnd.y);
      vec3  dark      = vec3(0.02,0.0,0.15);
      float clusterV  = safePow(abs(rnd.z-0.5)*2.0, 1.5);
      return mix(bright, dark, clusterV);
    }
    if (shape == 2) {
      vec3 hot  = vec3(1.0,0.5,0.1);
      vec3 mid  = vec3(0.8,0.1,0.0);
      vec3 cold = vec3(0.2,0.0,0.1);
      vec3 base;
      if (rnd.x > 0.7 && rnd.x < 0.9) {
        base = mix(vec3(1.0,0.8,0.3), hot, rnd.y);
      } else if (rnd.x >= 0.9) {
        base = mix(hot, mid, rnd.z);
      } else {
        float dn = length(pos.xz) / 38.0;
        if (dn < 0.3) base = mix(hot, mid, dn*3.33);
        else          base = mix(mid, cold, (dn-0.3)*1.42);
      }
      float doppler = clamp(pos.x/20.0, -1.0, 1.0);
      vec3  blue    = vec3(0.0,0.4,1.0);
      vec3  red     = vec3(1.0,0.0,0.0);
      if (doppler > 0.0) {
        base  = mix(base, blue, doppler*0.8);
        base *= (1.0 + doppler*0.5);
      } else {
        base  = mix(base, red, abs(doppler)*0.8);
        base *= (1.0 - abs(doppler)*0.5);
      }
      return base;
    }
    return vec3(1.0);
  }

  float getAlpha(int shape, vec3 rnd) {
    if (shape == 0) {
      if (rnd.x < 0.1)  return 1.0;
      if (rnd.x < 0.25) return 0.7;
      return 0.25;
    }
    if (shape == 1) {
      if (rnd.x < 0.2) return 0.8;
      float cv = safePow(abs(rnd.z-0.5)*2.0, 1.5);
      return mix(0.6, 0.15, cv);
    }
    if (shape == 2) {
      if (rnd.x > 0.7 && rnd.x < 0.9) return 0.9;
      if (rnd.x >= 0.9) return 0.4;
      return 0.5;
    }
    return 0.5;
  }

  float getGlowMult(int shape) {
    if (shape == 0) return 2.2;
    if (shape == 1) return 1.4;
    if (shape == 2) return 1.1;
    return 1.0;
  }

  void main() {
    vec3 p1 = getPos(uCurrentShape, aId, aRandom);
    vec3 p2 = getPos(uTargetShape,  aId, aRandom);

    vec3  c1 = getColor(uCurrentShape, aId, aRandom, p1);
    vec3  c2 = getColor(uTargetShape,  aId, aRandom, p2);
    float a1 = getAlpha(uCurrentShape, aRandom);
    float a2 = getAlpha(uTargetShape,  aRandom);
    float g1 = getGlowMult(uCurrentShape);
    float g2 = getGlowMult(uTargetShape);

    float morph  = cubicInOut(uMorphProgress);
    vGlowMult    = mix(g1, g2, morph);
    vAlpha       = mix(a1, a2, morph);
    vColor       = mix(c1, c2, morph);

    vec3 finalPos = mix(p1, p2, morph);

    // Explosion / swirl during transition
    float breatheMask = sin(uMorphProgress * PI);
    float distFromCenter = length(finalPos);
    float shearVelocity  = (20.0 / (distFromCenter+1.0)) * breatheMask;
    finalPos = rotateY(shearVelocity + breatheMask*PI*2.0) * finalPos;
    vec3 chaosVec = safeNormalize(finalPos + vec3(sin(aId*PI), cos(aId*TAU), sin(aId*PI*1.5)));
    finalPos += chaosVec * breatheMask * (15.0 + aRandom.y*20.0);

    float twinkle = 0.7 + 0.3*sin(uTime*10.0 + aId*TAU*100.0);
    vAlpha *= twinkle * (1.0 - breatheMask*0.5);

    vec4 mvPosition = modelViewMatrix * vec4(finalPos, 1.0);
    gl_Position     = projectionMatrix * mvPosition;
    vDepth          = -mvPosition.z;

    float baseSize = 4.0 + aRandom.x * 6.0;
    gl_PointSize   = baseSize * (65.0 / max(vDepth, 0.1));
  }
`;

// ─────────────────────────────────────────────
// FRAGMENT SHADER
// ─────────────────────────────────────────────
const fragmentShader = `
  varying vec3  vColor;
  varying float vAlpha;
  varying float vDepth;
  varying float vGlowMult;

  void main() {
    vec2  uv   = gl_PointCoord.xy - vec2(0.5);
    float dist = length(uv);
    if (dist > 0.5) discard;

    float core = exp(-dist * 14.0);
    float halo = exp(-dist * 4.0);
    vec3  col  = vColor * vGlowMult;
    col        = mix(col, vec3(1.0), core * 0.6);

    float depthFade  = smoothstep(250.0, 15.0, vDepth);
    float finalAlpha = vAlpha * (halo*0.5 + core) * depthFade;

    gl_FragColor = vec4(col, finalAlpha);
  }
`;

// ─────────────────────────────────────────────
// SHADER MATERIAL
// ─────────────────────────────────────────────
const material = new THREE.ShaderMaterial({
  uniforms: {
    uTime:         { value: 0 },
    uMorphProgress:{ value: 0.0 },
    uCurrentShape: { value: 0 },
    uTargetShape:  { value: 0 }
  },
  vertexShader,
  fragmentShader,
  transparent: true,
  depthWrite:  false,
  blending:    THREE.AdditiveBlending
});

const particles = new THREE.Points(geometry, material);
scene.add(particles);

// ─────────────────────────────────────────────
// AUTO-ADVANCE (no UI controls)
// ─────────────────────────────────────────────
function triggerMorph() {
  if (!isTransitioning) {
    targetShape    = (currentShape + 1) % TOTAL_SHAPES;
    isTransitioning= true;
    morphProgress  = 0;
    holdTimer      = 0;
  }
}

window.addEventListener('resize', () => {
  camera.aspect = window.innerWidth / window.innerHeight;
  camera.updateProjectionMatrix();
  updateCameraZ();
  renderer.setSize(window.innerWidth, window.innerHeight);
  composer.setSize(window.innerWidth, window.innerHeight);
});

// ─────────────────────────────────────────────
// ANIMATION LOOP
// ─────────────────────────────────────────────
const clock = new THREE.Clock();

function animate() {
  requestAnimationFrame(animate);

  const delta       = clock.getDelta();
  const elapsedTime = clock.getElapsedTime();

  controls.update();

  if (isTransitioning) {
    // Morph speed: completes in ~2.2s
    morphProgress += delta * 0.45;
    if (morphProgress >= 1) {
      morphProgress   = 0;
      currentShape    = targetShape;
      isTransitioning = false;
      holdTimer       = 0;
    }
  } else {
    // Count hold time, then auto-advance to next shape
    holdTimer += delta;
    if (holdTimer >= HOLD_DURATIONS[currentShape]) {
      triggerMorph();
    }
  }

  material.uniforms.uTime.value          = elapsedTime;
  material.uniforms.uMorphProgress.value = morphProgress;
  material.uniforms.uCurrentShape.value  = currentShape;
  material.uniforms.uTargetShape.value   = targetShape;

  composer.render();
}

animate();
