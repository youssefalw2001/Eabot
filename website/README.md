# RISQ — website

Marketing site + **The Ladder** progression tracker for the RISQ MT4/MT5 Expert Advisor.

Brand root: **رِزْق** (_rizq_) — provision. The sustenance written for you, which you are
still obliged to go out and earn. The whole site is built around that tension:
divine provision, human discipline.

---

## Run it

```bash
npm install
npm run dev        # http://localhost:3000
npm run build && npm start
```

Node 20+. No environment variables, no database, no backend.

---

## Stack

| Concern        | Choice                                                    |
| -------------- | --------------------------------------------------------- |
| Framework      | Next.js 16 (App Router, Turbopack), React 19              |
| Styling        | Tailwind CSS v4 (CSS-first `@theme` tokens)                |
| Animation      | `motion` v13 (Framer Motion)                              |
| Smooth scroll  | `lenis`                                                   |
| 3D / WebGL     | `three` + `@react-three/fiber` + `@react-three/postprocessing` |
| Delight        | `canvas-confetti`                                         |
| Type           | Instrument Serif (display), Geist / Geist Mono, Amiri (Arabic) |

Everything is statically prerendered. Three routes: `/`, `/ladder`, `/risk-disclosure`.

---

## Where to edit things

All copy and product data lives in two files. **You should not need to touch a
component to change the words.**

| File                    | Contains                                                                 |
| ----------------------- | ------------------------------------------------------------------------ |
| `src/content/site.ts`   | Brand, nav, hero, manifesto, engine layers, specs, performance, pricing, sadaqah pledge, FAQ, risk disclosure, footer |
| `src/content/ladder.ts` | The eight rungs — targets, risk params, withdrawal splits, disciplines, all 40 tasks, XP and ranks |

---

## ⚠️ Before you publish — three things you MUST do

### 1. Replace the placeholder performance data

`src/content/site.ts` → `PERFORMANCE`. Right now `isPlaceholder: true`, which makes
the site openly display:

- a **"SAMPLE SHAPE · NOT REAL RESULTS"** watermark across the equity curve
- **"awaiting verified data"** on every stat card
- a visible placeholder notice

That is deliberate. Publishing invented performance figures for a trading product
is a regulatory problem in most jurisdictions, and it destroys the exact trust this
site is engineered to build. Put your real numbers in, paste your real Myfxbook /
FXBlue verification URLs, then flip `isPlaceholder` to `false` and the honest-mode
styling switches off automatically.

### 2. Set your prices

`PRICING.tiers[].price` are all `"—"`. Set them, then delete `PRICING.note`.

### 3. Date and review the risk disclosure

`RISK_DISCLOSURE` is a solid, honest starting point — it is **not** legal advice.
Have someone qualified in your jurisdiction review it, then set `updated`.

Also replace `BRAND.email` / `BRAND.domain`, and the `mailto:` links in
`src/components/sections/Pricing.tsx`.

---

## The Ladder — how it works

The differentiator. Not a course, a **state machine for the visitor's own capital**.

- **Eight rungs**, milestones measured in _cumulative realised profit_ — money that
  actually left the broker — not account balance. $0 (setup gate) → $1k → $2k → $5k
  → $10k → $25k → $50k → $100k.
- Each rung carries a hard risk ceiling, a daily loss cap, an equity floor, a
  **withdrawal split** (compound / cash out / sadaqah), one **discipline rep**, and
  five checkable tasks.
- **Rungs lock.** You cannot tick a task on rung 3 until rungs 0–2 are fully
  complete. The lock is the product.
- Rung 6 deliberately **lowers** risk. That is the lesson of the rung.
- Progress persists in `localStorage` under `risq-ladder-v1`. No account, no email,
  no server, nothing to breach.
- Dopamine, but pointed at discipline rather than gambling: XP, eight ranks,
  day-streaks, progress rings, spring-loaded checkboxes, confetti and a level-up
  overlay on each rung clear.

State lives in `src/hooks/useLadder.ts`; UI in `src/components/ladder/`.

---

## Notes for whoever maintains this

Things that are load-bearing and easy to break:

- **Gradient text must sit on the animated element itself.** `background-clip: text`
  on an ancestor cannot paint into a transformed/composited child — the text goes
  invisible. That is why `SplitText` takes `charClassName` rather than styling the
  wrapper.
- **`isolate` on the hero section is required.** Without a stacking context the
  WebGL background layer paints behind the opaque `body` background and vanishes.
- **`next/font` subsets to `latin`.** `→` (U+2192) and `↔` are **not** in that
  subset and render as tofu boxes. `↑` and `↓` are. Use SVG for arrows.
- **Reduced motion is a real code path**, not an afterthought: Lenis is bypassed,
  WebGL is not mounted at all (`useQuality()` returns 0), `SplitText` renders plain
  text, confetti is suppressed. Test it.
- Shaders are hand-written GLSL in `src/components/hero/HeroScene.tsx` — a custom
  gradient-noise fbm with analytic normal reconstruction via tangent offsets, so no
  external shader dependency. Uniforms are driven through `mat.current.uniforms`,
  not the memoised object, because R3F v9 copies into the material's own stable
  uniforms.

---

## Research — animation & 3D references used

The libraries and skill/reference repos consulted while building this, for whoever
picks it up next. Descriptions are paraphrased summaries.

**Core libraries**

- [motiondivision/motion](https://github.com/motiondivision/motion) — Motion
  (formerly Framer Motion); the animation engine used throughout.
- [darkroomengineering/lenis](https://github.com/darkroomengineering/lenis) —
  smooth scroll. If you ever add GSAP ScrollTrigger, the required wiring is
  `lenis.on('scroll', ScrollTrigger.update)` plus
  `gsap.ticker.add(t => lenis.raf(t * 1000))` and `gsap.ticker.lagSmoothing(0)`.
- [pmndrs/react-three-fiber](https://github.com/pmndrs/react-three-fiber) — React
  renderer for Three.js. v9 pairs with React 19.
- [pmndrs/react-postprocessing](https://github.com/pmndrs/react-postprocessing) and
  [postprocessing](https://www.npmjs.com/package/postprocessing) — the Bloom and
  Vignette pass on the hero.

**Technique references**

- [devmartinese/awwwards-animations-skill](https://github.com/devmartinese/awwwards-animations-skill)
  — awwwards/FWA-level React animation patterns: scroll experiences, magnetic
  cursors, physics, audio-reactive visuals. Source of the magnetic-button spring
  values used here (stiffness 150, damping 15).
- [github/awesome-copilot — gsap-framer-scroll-animation](https://github.com/github/awesome-copilot/blob/main/skills/gsap-framer-scroll-animation/SKILL.md)
  — ScrollTrigger pinning/scrubbing alongside Motion's `useScroll` / `useTransform`.
- [iart-ai/webgl-animation-skills](https://github.com/iart-ai/webgl-animation-skills)
  — GLSL fragment shaders: gradients, noise/fbm, SDFs, domain warping, ShaderMaterial
  wiring.
- [C-Jeril/framer-motion-skills](https://github.com/C-Jeril/framer-motion-skills) —
  Motion component/variant/gesture usage reference.
- [MariusBallot/07-2021-Awwwards-Course-Documentation](https://github.com/MariusBallot/07-2021-Awwwards-Course-Documentation)
  — assets and demos from an Awwwards course on interactive 3D web scenes.
- [dage/shader-gradients](https://github.com/dage/shader-gradients) — GPU animated
  gradient shaders.
- [Lancer-LuckyE/PerlinNoise_Project](https://github.com/Lancer-LuckyE/PerlinNoise_Project)
  — Perlin noise displacement waves in Three.js.
- [celineBayle/studioGusto](https://github.com/celineBayle/studioGusto) — 3D
  particle scene techniques.
- [Ali-Sanati/awwwards-portfolio](https://github.com/Ali-Sanati/awwwards-portfolio)
  — scroll-driven 3D site built with R3F, GSAP and Tailwind.

_Content from these sources was rephrased for compliance with licensing restrictions._

---

## Honesty, on purpose

This site does not tell anyone that RISQ is halal — it explains precisely how the
software is built (swap-free by design, no dependence on interest or rollover, no
martingale, no grid, hard stop on every position) and tells the visitor to take
those mechanics to a scholar they trust. It does not promise returns. It does not
show a screenshot as proof. The Ladder actively tells people to slow down and to
reduce risk as they grow.

Keep it that way. It is the most valuable asset on the site.
