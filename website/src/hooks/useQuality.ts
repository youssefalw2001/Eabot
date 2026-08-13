"use client";

import { useSyncExternalStore } from "react";

/* ------------------------------------------------------------------------- */
/* Media queries as an external store                                        */
/* ------------------------------------------------------------------------- */

const listeners = new Map<string, Set<() => void>>();
const mqls = new Map<string, MediaQueryList>();

function getMql(query: string) {
  let mql = mqls.get(query);
  if (!mql) {
    mql = window.matchMedia(query);
    mqls.set(query, mql);
  }
  return mql;
}

function subscribe(query: string) {
  return (onStoreChange: () => void) => {
    let set = listeners.get(query);
    if (!set) {
      set = new Set();
      listeners.set(query, set);
    }
    set.add(onStoreChange);

    const mql = getMql(query);
    const handler = () => set?.forEach((fn) => fn());
    mql.addEventListener("change", handler);

    return () => {
      set?.delete(onStoreChange);
      mql.removeEventListener("change", handler);
    };
  };
}

/**
 * Reactive media query. Returns `false` during SSR, then the real value after
 * hydration — no setState-in-effect required, and it keeps tracking changes.
 */
export function useMediaQuery(query: string) {
  return useSyncExternalStore(
    subscribe(query),
    () => getMql(query).matches,
    () => false,
  );
}

/* ------------------------------------------------------------------------- */
/* Hydration flag                                                            */
/* ------------------------------------------------------------------------- */

const noopSubscribe = () => () => {};

/** True only once the client has hydrated. */
export function useMounted() {
  return useSyncExternalStore(
    noopSubscribe,
    () => true,
    () => false,
  );
}

/* ------------------------------------------------------------------------- */
/* WebGL support (measured once, lazily)                                     */
/* ------------------------------------------------------------------------- */

let webglSupport: boolean | null = null;

function hasWebGL() {
  if (webglSupport !== null) return webglSupport;
  try {
    const canvas = document.createElement("canvas");
    webglSupport = Boolean(
      window.WebGLRenderingContext &&
        (canvas.getContext("webgl2") || canvas.getContext("webgl")),
    );
  } catch {
    webglSupport = false;
  }
  return webglSupport;
}

/**
 * Render budget for the WebGL scene.
 *   0   → do not render WebGL at all (no support, or reduced motion)
 *   0.5 → mobile / low power: fewer particles, lower detail, no post-processing
 *   1   → full scene
 * Returns `null` until hydrated, so the server and first client render agree.
 */
export function useQuality(): number | null {
  const mounted = useMounted();
  const reduce = useMediaQuery("(prefers-reduced-motion: reduce)");
  const small = useMediaQuery("(max-width: 900px)");

  if (!mounted) return null;
  if (reduce || !hasWebGL()) return 0;

  const cores = navigator.hardwareConcurrency ?? 4;
  return small || cores <= 4 ? 0.5 : 1;
}
