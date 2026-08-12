"use client";

import { useCallback, useEffect, useMemo, useState } from "react";
import {
  RUNGS,
  XP_PER_TASK,
  XP_RUNG_BONUS,
  rankForXp,
  type Rung,
} from "@/content/ladder";

const STORAGE_KEY = "risq-ladder-v1";

export type LadderState = {
  v: 1;
  capital: number;
  /** Namespaced `${rungId}:${taskId}` → done. */
  tasks: Record<string, boolean>;
  streak: number;
  lastActiveDay: string | null;
  /** Rung ids whose celebration has already been shown. */
  celebrated: string[];
};

const INITIAL: LadderState = {
  v: 1,
  capital: 2000,
  tasks: {},
  streak: 0,
  lastActiveDay: null,
  celebrated: [],
};

export const taskKey = (rungId: string, taskId: string) => `${rungId}:${taskId}`;

function today() {
  const d = new Date();
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
}

function yesterday() {
  const d = new Date();
  d.setDate(d.getDate() - 1);
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
}

function load(): LadderState {
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    if (!raw) return INITIAL;
    const parsed = JSON.parse(raw) as Partial<LadderState>;
    return {
      ...INITIAL,
      ...parsed,
      tasks: parsed.tasks ?? {},
      celebrated: parsed.celebrated ?? [],
    };
  } catch {
    return INITIAL;
  }
}

function save(state: LadderState) {
  try {
    localStorage.setItem(STORAGE_KEY, JSON.stringify(state));
  } catch {
    /* storage unavailable — the app still works for this session */
  }
}

/** Pulls the leading number out of strings like "0.5%" or "1% per account". */
export function parseRiskPercent(value: string): number | null {
  const match = value.match(/([\d.]+)\s*%/);
  return match ? Number(match[1]) : null;
}

export function useLadder() {
  const [state, setState] = useState<LadderState>(INITIAL);
  const [ready, setReady] = useState(false);
  /** Rung that just got completed and needs a celebration. */
  const [celebrating, setCelebrating] = useState<Rung | null>(null);

  // Justified setState-in-effect: progress lives in localStorage, which is
  // unreadable during SSR. Hydrating it after mount is the only correct option —
  // rendering it during SSR would guarantee a hydration mismatch.
  useEffect(() => {
    /* eslint-disable react-hooks/set-state-in-effect */
    setState(load());
    setReady(true);
    /* eslint-enable react-hooks/set-state-in-effect */
  }, []);

  useEffect(() => {
    if (ready) save(state);
  }, [state, ready]);

  /* --- Derived ---------------------------------------------------------- */

  const derived = useMemo(() => {
    const perRung = RUNGS.map((rung) => {
      const done = rung.tasks.filter(
        (t) => state.tasks[taskKey(rung.id, t.id)],
      ).length;
      return {
        rung,
        done,
        total: rung.tasks.length,
        complete: done === rung.tasks.length,
        progress: done / rung.tasks.length,
      };
    });

    // A rung is unlocked only once every earlier rung is fully complete.
    let unlockedThrough = 0;
    for (let i = 0; i < perRung.length; i++) {
      if (perRung[i].complete) unlockedThrough = i + 1;
      else break;
    }
    const currentIndex = Math.min(unlockedThrough, RUNGS.length - 1);

    const tasksDone = perRung.reduce((s, r) => s + r.done, 0);
    const rungsDone = perRung.filter((r) => r.complete).length;
    const xp = tasksDone * XP_PER_TASK + rungsDone * XP_RUNG_BONUS;
    const totalTasks = perRung.reduce((s, r) => s + r.total, 0);

    return {
      perRung,
      currentIndex,
      unlockedThrough,
      tasksDone,
      totalTasks,
      rungsDone,
      xp,
      overall: tasksDone / totalTasks,
      rank: rankForXp(xp),
      /** Cumulative profit target of the rung being worked on. */
      nextTarget: RUNGS[currentIndex]?.profitTarget ?? 0,
    };
  }, [state.tasks]);

  const isUnlocked = useCallback(
    (index: number) => index <= derived.unlockedThrough,
    [derived.unlockedThrough],
  );

  /* --- Actions ---------------------------------------------------------- */

  const toggleTask = useCallback(
    (rungId: string, taskId: string) => {
      const rungIndex = RUNGS.findIndex((r) => r.id === rungId);
      if (rungIndex === -1 || !isUnlocked(rungIndex)) return;

      setState((prev) => {
        const key = taskKey(rungId, taskId);
        const nextValue = !prev.tasks[key];
        const tasks = { ...prev.tasks, [key]: nextValue };

        // Streak only advances on a completion, never on an un-tick.
        let { streak, lastActiveDay } = prev;
        if (nextValue) {
          const t = today();
          if (lastActiveDay !== t) {
            streak = lastActiveDay === yesterday() ? streak + 1 : 1;
            lastActiveDay = t;
          } else if (streak === 0) {
            streak = 1;
          }
        }

        const next = { ...prev, tasks, streak, lastActiveDay };

        // Did this tick just finish the rung for the first time?
        const rung = RUNGS[rungIndex];
        const nowComplete = rung.tasks.every((t) => tasks[taskKey(rung.id, t.id)]);
        if (nextValue && nowComplete && !prev.celebrated.includes(rung.id)) {
          next.celebrated = [...prev.celebrated, rung.id];
          // Defer so the checkbox animation lands before the overlay appears.
          window.setTimeout(() => setCelebrating(rung), 420);
        }

        return next;
      });
    },
    [isUnlocked],
  );

  const setCapital = useCallback((capital: number) => {
    setState((prev) => ({ ...prev, capital }));
  }, []);

  const reset = useCallback(() => {
    setState({ ...INITIAL, capital: state.capital });
  }, [state.capital]);

  const dismissCelebration = useCallback(() => setCelebrating(null), []);

  return {
    ready,
    state,
    ...derived,
    isUnlocked,
    toggleTask,
    setCapital,
    reset,
    celebrating,
    dismissCelebration,
  };
}
