"use client";

import { Canvas, useFrame, useThree } from "@react-three/fiber";
import { Bloom, EffectComposer, Vignette } from "@react-three/postprocessing";
import { useEffect, useMemo, useRef } from "react";
import * as THREE from "three";
import { seededRandom } from "@/lib/utils";

/* ==========================================================================
   GLSL — hand-written gradient noise + fbm (no external shader deps)
   ========================================================================== */

const NOISE_GLSL = /* glsl */ `
  vec3 hash3(vec3 p) {
    p = vec3(
      dot(p, vec3(127.1, 311.7,  74.7)),
      dot(p, vec3(269.5, 183.3, 246.1)),
      dot(p, vec3(113.5, 271.9, 124.6))
    );
    return -1.0 + 2.0 * fract(sin(p) * 43758.5453123);
  }

  // Gradient (Perlin-style) noise in 3D.
  float gnoise(vec3 p) {
    vec3 i = floor(p);
    vec3 f = fract(p);
    vec3 u = f * f * (3.0 - 2.0 * f);
    return mix(
      mix(
        mix(dot(hash3(i + vec3(0.0, 0.0, 0.0)), f - vec3(0.0, 0.0, 0.0)),
            dot(hash3(i + vec3(1.0, 0.0, 0.0)), f - vec3(1.0, 0.0, 0.0)), u.x),
        mix(dot(hash3(i + vec3(0.0, 1.0, 0.0)), f - vec3(0.0, 1.0, 0.0)),
            dot(hash3(i + vec3(1.0, 1.0, 0.0)), f - vec3(1.0, 1.0, 0.0)), u.x), u.y),
      mix(
        mix(dot(hash3(i + vec3(0.0, 0.0, 1.0)), f - vec3(0.0, 0.0, 1.0)),
            dot(hash3(i + vec3(1.0, 0.0, 1.0)), f - vec3(1.0, 0.0, 1.0)), u.x),
        mix(dot(hash3(i + vec3(0.0, 1.0, 1.0)), f - vec3(0.0, 1.0, 1.0)),
            dot(hash3(i + vec3(1.0, 1.0, 1.0)), f - vec3(1.0, 1.0, 1.0)), u.x), u.y),
      u.z);
  }

  float fbm(vec3 p) {
    float amp = 0.5;
    float sum = 0.0;
    for (int i = 0; i < 5; i++) {
      sum += amp * gnoise(p);
      p *= 2.03;
      amp *= 0.5;
    }
    return sum;
  }
`;

const CORE_VERT = /* glsl */ `
  uniform float uTime;
  uniform float uAmp;
  uniform float uFreq;
  uniform float uPulse;

  varying vec3 vNormalV;
  varying vec3 vPosV;
  varying float vDisp;

  ${NOISE_GLSL}

  float field(vec3 p) {
    vec3 q = p * uFreq;
    q.y -= uTime * 0.14;
    q.z += uTime * 0.09;
    return fbm(q);
  }

  vec3 displace(vec3 p, vec3 n, out float d) {
    d = field(p);
    return p + n * d * uAmp * (1.0 + uPulse * 0.25);
  }

  void main() {
    vec3 n = normalize(normal);

    // Orthonormal tangent basis for analytic normal reconstruction.
    vec3 helper = abs(n.y) > 0.95 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0);
    vec3 t1 = normalize(cross(n, helper));
    vec3 t2 = normalize(cross(n, t1));
    float eps = 0.055;

    float d0;
    vec3 p0 = displace(position, n, d0);

    float dA;
    vec3 nA = normalize(position + t1 * eps);
    vec3 pA = displace(position + t1 * eps, nA, dA);

    float dB;
    vec3 nB = normalize(position + t2 * eps);
    vec3 pB = displace(position + t2 * eps, nB, dB);

    vec3 newNormal = normalize(cross(pA - p0, pB - p0));
    newNormal *= sign(dot(newNormal, n)); // keep outward facing

    vDisp = d0;
    vNormalV = normalize(normalMatrix * newNormal);

    vec4 viewPos = modelViewMatrix * vec4(p0, 1.0);
    vPosV = viewPos.xyz;
    gl_Position = projectionMatrix * viewPos;
  }
`;

const CORE_FRAG = /* glsl */ `
  precision highp float;

  uniform vec3 uDark;
  uniform vec3 uGold;
  uniform vec3 uHot;
  uniform vec3 uEmerald;
  uniform float uTime;

  varying vec3 vNormalV;
  varying vec3 vPosV;
  varying float vDisp;

  void main() {
    vec3 N = normalize(vNormalV);
    vec3 V = normalize(-vPosV);

    // Two rim lights: warm key from upper right, cool fill from lower left.
    vec3 keyDir  = normalize(vec3( 0.72, 0.80,  0.62));
    vec3 fillDir = normalize(vec3(-0.65, -0.35, 0.35));

    float key  = max(dot(N, keyDir), 0.0);
    float fill = max(dot(N, fillDir), 0.0);
    float fres = pow(1.0 - clamp(dot(N, V), 0.0, 1.0), 3.4);

    // Base is obsidian almost everywhere — gold only pools in the deepest troughs.
    float pool = smoothstep(0.08, 0.46, -vDisp);
    vec3 col = mix(uDark, uGold * 0.11, pool);

    // Restrained, contrasty diffuse and a tight specular. The object should read
    // as dark volcanic rock catching one light, not as a glowing ball.
    col += uGold * pow(key, 1.7) * 0.17;
    col += uHot * pow(key, 48.0) * 0.34;
    col += uEmerald * fill * 0.045;

    // Molten veins: thin fissures where the displacement field crosses zero.
    float vein = 1.0 - smoothstep(0.0, 0.018, abs(vDisp));
    col += mix(uGold, uHot, 0.5) * vein * 0.70;

    // Fresnel rim — tight, so it draws the silhouette rather than flooding it.
    col += mix(uGold, uHot, 0.28) * fres * 0.80;

    // Slow breathing so it never looks like a still render.
    col *= 0.93 + 0.07 * sin(uTime * 0.6);

    gl_FragColor = vec4(col, 1.0);
  }
`;

/* ==========================================================================
   The core
   ========================================================================== */

function MoltenCore({ detail, quality }: { detail: number; quality: number }) {
  const mesh = useRef<THREE.Mesh>(null);
  const mat = useRef<THREE.ShaderMaterial>(null);

  const uniforms = useMemo(
    () => ({
      uTime: { value: 0 },
      uAmp: { value: 0.26 },
      uFreq: { value: 1.95 },
      uPulse: { value: 0 },
      uDark: { value: new THREE.Color("#080a12") },
      uGold: { value: new THREE.Color("#d9b45c") },
      uHot: { value: new THREE.Color("#fff4d4") },
      uEmerald: { value: new THREE.Color("#10b981") },
    }),
    [],
  );

  useFrame((state, delta) => {
    const t = state.clock.elapsedTime;
    // Drive the uniforms through the material itself rather than the memoised
    // object: R3F v9 copies values into the material's own stable uniforms.
    if (mat.current) {
      mat.current.uniforms.uTime.value = t;
      // slow heartbeat
      mat.current.uniforms.uPulse.value = Math.sin(t * 0.9) * 0.5 + 0.5;
    }
    if (mesh.current) {
      mesh.current.rotation.y += delta * 0.075;
      mesh.current.rotation.x = Math.sin(t * 0.18) * 0.16;
    }
  });

  return (
    <mesh ref={mesh} scale={quality < 1 ? 1.05 : 1.12}>
      <icosahedronGeometry args={[1, detail]} />
      <shaderMaterial
        ref={mat}
        vertexShader={CORE_VERT}
        fragmentShader={CORE_FRAG}
        uniforms={uniforms}
      />
    </mesh>
  );
}

/* ==========================================================================
   Wireframe cage — the "structure" layer, an 8-fold nod to the seal
   ========================================================================== */

function Cage() {
  const group = useRef<THREE.Group>(null);

  useFrame((state, delta) => {
    if (!group.current) return;
    group.current.rotation.y -= delta * 0.045;
    group.current.rotation.z = Math.sin(state.clock.elapsedTime * 0.12) * 0.2;
  });

  return (
    <group ref={group}>
      <mesh scale={1.66}>
        <icosahedronGeometry args={[1, 1]} />
        <meshBasicMaterial
          color="#d9b45c"
          wireframe
          transparent
          opacity={0.07}
        />
      </mesh>
      <mesh scale={2.15} rotation={[Math.PI / 5, 0, Math.PI / 7]}>
        <octahedronGeometry args={[1, 0]} />
        <meshBasicMaterial
          color="#6ee7b7"
          wireframe
          transparent
          opacity={0.04}
        />
      </mesh>
    </group>
  );
}

/* ==========================================================================
   Dust — a shell of provision, drifting
   ========================================================================== */

function Dust({ count }: { count: number }) {
  const points = useRef<THREE.Points>(null);

  const { positions, sizes } = useMemo(() => {
    const rand = seededRandom(20260812);
    const positions = new Float32Array(count * 3);
    const sizes = new Float32Array(count);
    for (let i = 0; i < count; i++) {
      // Spherical shell with a bias toward the equator for a "ring" read.
      const theta = rand() * Math.PI * 2;
      const u = rand() * 2 - 1;
      const phi = Math.acos(u * 0.72);
      const r = 1.9 + Math.pow(rand(), 1.6) * 2.6;
      positions[i * 3] = Math.sin(phi) * Math.cos(theta) * r;
      positions[i * 3 + 1] = Math.cos(phi) * r * 0.62;
      positions[i * 3 + 2] = Math.sin(phi) * Math.sin(theta) * r;
      sizes[i] = 0.008 + rand() * 0.026;
    }
    return { positions, sizes };
  }, [count]);

  useFrame((state, delta) => {
    if (!points.current) return;
    points.current.rotation.y += delta * 0.028;
    points.current.rotation.x = Math.sin(state.clock.elapsedTime * 0.1) * 0.06;
  });

  return (
    <points ref={points}>
      <bufferGeometry>
        <bufferAttribute
          attach="attributes-position"
          args={[positions, 3]}
          count={count}
        />
        <bufferAttribute
          attach="attributes-aSize"
          args={[sizes, 1]}
          count={count}
        />
      </bufferGeometry>
      <shaderMaterial
        transparent
        depthWrite={false}
        blending={THREE.AdditiveBlending}
        uniforms={{ uColor: { value: new THREE.Color("#e8cf94") } }}
        vertexShader={/* glsl */ `
          attribute float aSize;
          varying float vFade;
          void main() {
            vec4 mv = modelViewMatrix * vec4(position, 1.0);
            gl_Position = projectionMatrix * mv;
            gl_PointSize = aSize * 320.0 / max(-mv.z, 0.001);
            vFade = clamp(1.0 - (length(position) - 1.9) / 3.0, 0.05, 1.0);
          }
        `}
        fragmentShader={/* glsl */ `
          uniform vec3 uColor;
          varying float vFade;
          void main() {
            vec2 c = gl_PointCoord - 0.5;
            float d = length(c);
            if (d > 0.5) discard;
            float alpha = smoothstep(0.5, 0.0, d) * vFade * 0.85;
            gl_FragColor = vec4(uColor, alpha);
          }
        `}
      />
    </points>
  );
}

/* ==========================================================================
   Rig — pointer parallax on the camera, damped
   ========================================================================== */

function Rig({ strength = 0.34 }: { strength?: number }) {
  const target = useRef(new THREE.Vector3(0, 0, 0));
  const pointer = useRef({ x: 0, y: 0 });

  // Listen on the window rather than the canvas: the canvas is pointer-events:none
  // so the copy on top of it stays selectable.
  useEffect(() => {
    const onMove = (e: PointerEvent) => {
      pointer.current.x = (e.clientX / window.innerWidth) * 2 - 1;
      pointer.current.y = -((e.clientY / window.innerHeight) * 2 - 1);
    };
    window.addEventListener("pointermove", onMove, { passive: true });
    return () => window.removeEventListener("pointermove", onMove);
  }, []);

  // Read the camera off the frame state rather than closing over it, so the
  // mutation is clearly against an external object and not a render local.
  useFrame((state) => {
    const px = pointer.current.x * strength;
    const py = pointer.current.y * strength;
    state.camera.position.x += (px - state.camera.position.x) * 0.035;
    state.camera.position.y += (py - state.camera.position.y) * 0.035;
    state.camera.lookAt(target.current);
  });
  return null;
}

/* ==========================================================================
   Scene
   ========================================================================== */

/**
 * Art direction: on wide screens the core is pushed right so the headline owns
 * the left third. On narrow screens it centres and shrinks behind the copy.
 */
function SceneContent({
  detail,
  dust,
  quality,
}: {
  detail: number;
  dust: number;
  quality: number;
}) {
  const { size } = useThree();
  const wide = size.width / size.height > 1.25;

  return (
    <>
      {/* On narrow screens the copy sits on top of the core, so lift it clear
          of the headline and shrink it rather than letting it compete. */}
      <group
        position={[wide ? 1.32 : 0, wide ? 0.08 : 1.15, 0]}
        scale={wide ? 0.74 : 0.5}
      >
        <MoltenCore detail={detail} quality={quality} />
        <Cage />
      </group>
      <Dust count={dust} />
      <Rig />
    </>
  );
}

export default function HeroScene({ quality = 1 }: { quality?: number }) {
  const detail = quality >= 1 ? 28 : 14;
  const dust = quality >= 1 ? 1500 : 500;

  return (
    <Canvas
      dpr={quality >= 1 ? [1, 1.75] : [1, 1.35]}
      camera={{ position: [0, 0, 4.1], fov: 42 }}
      gl={{
        antialias: false,
        powerPreference: "high-performance",
        alpha: true,
        stencil: false,
      }}
      style={{ background: "transparent" }}
    >
      <SceneContent detail={detail} dust={dust} quality={quality} />
      {quality >= 1 && (
        <EffectComposer multisampling={0}>
          <Bloom
            intensity={0.55}
            luminanceThreshold={0.55}
            luminanceSmoothing={0.28}
            mipmapBlur
            radius={0.68}
          />
          <Vignette offset={0.3} darkness={0.62} eskil={false} />
        </EffectComposer>
      )}
    </Canvas>
  );
}
