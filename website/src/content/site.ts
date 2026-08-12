/**
 * RISQ — site content.
 *
 * ⚠️ READ THIS BEFORE YOU GO LIVE ⚠️
 * Everything in `PERFORMANCE` is a PLACEHOLDER. Replace every value with your
 * own real, verified numbers and paste your real verification links.
 * Publishing invented performance figures for a trading product is both a
 * regulatory problem and the fastest way to lose the trust this whole site is
 * designed to build. Keep the disclaimers.
 */

export const BRAND = {
  name: "RISQ",
  arabic: "رِزْق",
  translit: "rizq",
  meaning:
    "provision — the sustenance that is written for you, which you are still obliged to go out and earn.",
  tagline: "Provision, engineered.",
  domain: "risq.trade",
  email: "salam@risq.trade",
};

export const NAV = [
  { label: "Manifesto", href: "/#manifesto" },
  { label: "The Engine", href: "/#engine" },
  { label: "Evidence", href: "/#evidence" },
  { label: "The Ladder", href: "/#ladder" },
  { label: "Access", href: "/#access" },
];

export const HERO = {
  eyebrow: "MT4 · MT5 · Swap-free by design",
  lineOne: "Built on",
  lineTwo: "discipline,",
  lineThree: "not luck.",
  sub: "RISQ is an execution engine for MetaTrader 4 and 5 — written by hand, over years, by one Muslim who was tired of watching his brothers get sold hype. It ships with something no other EA ships with: a staircase that takes you from your first $1,000 to your hundredth.",
  ctaPrimary: { label: "Climb the Ladder", href: "/ladder" },
  ctaSecondary: { label: "Inspect the engine", href: "/#engine" },
  ticker: [
    "no riba",
    "no gambling",
    "no black box",
    "no fake screenshots",
    "no lambos",
    "no signal groups",
    "no martingale",
    "no grid",
  ],
};

export const MANIFESTO = {
  eyebrow: "The Manifesto",
  heading: "We are not messing around.",
  /** Rendered word-by-word, revealed on scroll. */
  passage:
    "Most of what is sold to our community is gambling with an Arabic word taped over it. Martingale disguised as confidence. Grid disguised as strategy. A rented screenshot disguised as proof. RISQ was built the slow way — thousands of hours, tens of thousands of trades, one rule that never bent: if I would not run it on my own family's money, it does not ship.",
  pillars: [
    {
      arabic: "رِبَا",
      translit: "Riba",
      title: "No interest. Structurally.",
      body: "RISQ is designed to run on swap-free Islamic accounts, and never depends on carry, overnight interest or rollover to be profitable. Verify your broker's swap-free terms yourself — some replace swap with a fee. We tell you exactly what to check.",
    },
    {
      arabic: "غَرَر",
      translit: "Gharar",
      title: "No hidden uncertainty.",
      body: "Every risk parameter is visible, editable and documented. Fixed stop losses on every position. No martingale. No grid recovery. No averaging into losers. If a strategy needs to hide its risk to look good, it is not a strategy.",
    },
    {
      arabic: "مَيْسِر",
      translit: "Maysir",
      title: "No gambling mechanics.",
      body: "Position size is derived from account risk, not from hope. There is no double-down. There is no 'recovery mode'. A loss is closed at the level it was defined, and the engine moves on without emotion — because it has none.",
    },
    {
      arabic: "أَمَانَة",
      translit: "Amanah",
      title: "Your capital is a trust.",
      body: "Not a toy, not a lottery ticket, not our marketing budget. The Ladder exists specifically to stop you from over-risking money you cannot afford to lose. It will tell you to slow down. Most vendors will tell you to deposit more.",
    },
  ],
};

export const ENGINE = {
  eyebrow: "The Engine",
  heading: "Six layers. Every trade passes all six.",
  sub: "RISQ is not an indicator with a buy button. It is a sequence of filters, and a trade that fails any one of them is never taken. Most of the work this engine does is refusing to trade.",
  layers: [
    {
      n: "01",
      code: "REGIME",
      title: "Market regime classification",
      body: "Before anything else the engine asks one question: what kind of market is this? Trending, ranging, or unfit. Volatility envelope, session context and higher-timeframe structure decide. In an unfit regime, RISQ does nothing at all — and doing nothing is a position.",
      metric: "3 regimes · 1 refusal state",
    },
    {
      n: "02",
      code: "STRUCTURE",
      title: "Structural levels, not lagging lines",
      body: "Levels are mapped from actual swing structure and liquidity — where orders genuinely rest — rather than from a moving-average crossover that every retail chart on earth is already showing.",
      metric: "Multi-timeframe confluence",
    },
    {
      n: "03",
      code: "TRIGGER",
      title: "Confirmation before commitment",
      body: "A level being touched is not a signal. The engine waits for confirmation of intent at that level, within a defined window. If confirmation does not arrive in time, the setup expires. Missed trades are free; forced trades are not.",
      metric: "Time-boxed entries",
    },
    {
      n: "04",
      code: "SIZING",
      title: "Risk-first position sizing",
      body: "Lot size is calculated backwards from the stop distance and your configured risk percentage — never a fixed lot, never a multiplied lot. Wider stop, smaller size. The dollar amount at risk stays constant whether the stop is 8 pips or 80.",
      metric: "Fixed fractional · 0.25%–2%",
    },
    {
      n: "05",
      code: "GUARDS",
      title: "Layered capital protection",
      body: "Daily loss limiter, maximum open-risk aggregation, spread and slippage rejection, news-window blackout, correlation blocking across symbols, and an equity-floor kill switch that stops trading entirely instead of trying to trade its way out.",
      metric: "6 independent circuit breakers",
    },
    {
      n: "06",
      code: "EXITS",
      title: "Mechanical, unemotional exits",
      body: "Every position carries a hard stop from the moment it opens. Partial profit at defined structure, breakeven shift on a rule not a feeling, and a trail that follows structure. No position is ever left without a defined worst case.",
      metric: "Hard SL on 100% of trades",
    },
  ],
};

export const SPECS = [
  { k: "Platforms", v: "MetaTrader 4 & MetaTrader 5" },
  { k: "Account type", v: "Designed for swap-free / Islamic" },
  { k: "Minimum capital", v: "See the Ladder, rung 1" },
  { k: "Timeframe", v: "Engine-managed" },
  { k: "Martingale / grid", v: "None. Ever." },
  { k: "Stop loss", v: "Hard SL on every position" },
  { k: "Risk model", v: "Fixed fractional, user-set" },
  { k: "Broker requirement", v: "Any ECN with tight spreads" },
  { k: "Prop-firm preset", v: "Included" },
  { k: "VPS", v: "Required — setup guide included" },
];

/**
 * ⚠️ PLACEHOLDERS — REPLACE ALL OF THIS WITH YOUR REAL VERIFIED DATA ⚠️
 */
export const PERFORMANCE = {
  isPlaceholder: true,
  disclaimer:
    "Illustrative placeholder data. Replace with your own third-party-verified track record before publishing. Past performance never guarantees future results.",
  verifyLinks: [
    { label: "Myfxbook — live, verified", href: "#REPLACE_WITH_YOUR_MYFXBOOK" },
    { label: "FXBlue — live, verified", href: "#REPLACE_WITH_YOUR_FXBLUE" },
    { label: "Full backtest report (HTML)", href: "#REPLACE_WITH_YOUR_REPORT" },
  ],
  stats: [
    { label: "Months tracked", value: 0, suffix: "", hint: "Replace with real value" },
    { label: "Trades recorded", value: 0, suffix: "", hint: "Replace with real value" },
    { label: "Max drawdown", value: 0, suffix: "%", hint: "Replace with real value" },
    { label: "Profit factor", value: 0, suffix: "", decimals: 2, hint: "Replace with real value" },
  ],
};

export const PRICING = {
  eyebrow: "Access",
  heading: "One engine. Three doors.",
  sub: "No upsells, no course funnel, no discord pump. You get the file, the presets, the Ladder, and a human being who answers.",
  note: "Prices are placeholders — set your own before launch.",
  tiers: [
    {
      id: "starter",
      name: "Single",
      arabic: "وَاحِد",
      price: "—",
      period: "one-time",
      pitch: "One live account. Everything you need to clear rung two.",
      features: [
        "RISQ for MT4 + MT5",
        "1 live + unlimited demo licences",
        "Broker & VPS setup guide",
        "Full Ladder access",
        "Preset library",
        "Lifetime updates",
      ],
      cta: "Start at rung zero",
      featured: false,
    },
    {
      id: "operator",
      name: "Operator",
      arabic: "مُشَغِّل",
      price: "—",
      period: "one-time",
      pitch: "For the ladder past rung five — multiple brokers, multiple containers.",
      features: [
        "Everything in Single",
        "5 live account licences",
        "Prop-firm challenge preset",
        "Portfolio correlation tooling",
        "Priority direct support",
        "Quarterly strategy briefings",
      ],
      cta: "Run the operation",
      featured: true,
    },
    {
      id: "council",
      name: "Council",
      arabic: "مَجْلِس",
      price: "—",
      period: "one-time",
      pitch: "Unlimited accounts, and a seat at the table where the engine gets built.",
      features: [
        "Everything in Operator",
        "Unlimited live licences",
        "1:1 onboarding call",
        "Input on the roadmap",
        "Early builds",
        "Ladder mentorship",
      ],
      cta: "Request a seat",
      featured: false,
    },
  ],
};

export const SADAQAH = {
  eyebrow: "The Pledge",
  arabic: "صَدَقَة",
  heading: "2.5% of every sale leaves this business.",
  body: "Not a marketing line — a standing instruction. A fixed 2.5% of every RISQ licence is given away, and the Ladder builds the same habit into your own withdrawals from rung two onward. Provision that never leaves your hand was never provision. It was hoarding.",
  points: [
    "2.5% of gross revenue, given — not 2.5% of profit after we have paid ourselves",
    "The Ladder makes sadaqah a checkable task, not an afterthought",
    "Zakat guidance built into rung four, with a fixed annual date",
  ],
};

export const FAQ = [
  {
    q: "Is this halal?",
    a: "We are engineers, not scholars, and we will not issue a ruling for you — that would be dishonest. What we can tell you precisely is how it is built: RISQ is designed for swap-free Islamic accounts, it never relies on interest or rollover, it uses no martingale or grid, and every position carries a defined stop. Take these mechanics to a scholar you trust, along with your broker's specific contract terms, and get your own answer. Anyone who tells you 'trust me bro, it's halal' is selling, not advising.",
  },
  {
    q: "What returns should I expect?",
    a: "Any specific number here would be a lie, and you should distrust every vendor who gives you one. Returns depend on your capital, your broker's spreads and execution, your risk setting, and the market regime you happen to walk into. What we do promise is transparency: fixed risk per trade, hard stops, visible parameters, and a Ladder that measures your progress in money actually withdrawn rather than screenshots.",
  },
  {
    q: "Can I lose money?",
    a: "Yes. Trading leveraged instruments carries substantial risk and you can lose some or all of your capital. RISQ is engineered to control risk, not to eliminate it — that is not a thing that exists. Rung one of the Ladder exists specifically to stop you funding an account with money you cannot afford to lose.",
  },
  {
    q: "What makes the Ladder different from a course?",
    a: "A course sells you information. The Ladder is a state machine for your own capital: eight rungs, each with hard risk parameters, a withdrawal rule, a discipline rep, and a checklist you cannot skip. It tracks in your browser, it locks rungs you have not earned, and it will actively tell you to reduce risk at rung six when your ego says otherwise.",
  },
  {
    q: "Do I need a VPS?",
    a: "Yes, and this is not negotiable. An EA on a laptop that sleeps, updates or loses wifi is a half-executed strategy, which is worse than no strategy. Rung zero includes the VPS setup and a latency target. Budget for it before you fund anything.",
  },
  {
    q: "How much capital do I need to start?",
    a: "Enough that 0.5% per trade is a meaningful position at your broker's minimum lot, and little enough that losing all of it would not change how you eat this month. Those two constraints together give you your number, and it is personal. The Ladder's rung-one calculator works it out with you.",
  },
  {
    q: "Why is there no Discord full of profit screenshots?",
    a: "Because a screenshot proves nothing and a hype room makes people over-risk. You get verified third-party track record links, the actual settings, and a checklist. If you want dopamine, we put it in the Ladder — where it rewards discipline instead of gambling.",
  },
  {
    q: "Who built this?",
    a: "One person, by hand, over years, alongside a full-time life — because nobody was building the thing he actually wanted to run on his own family's money. That is the whole origin story. No fund, no team of ten, no investor deck.",
  },
];

export const RISK_DISCLOSURE = {
  heading: "Risk disclosure",
  updated: "Review and date this before you publish.",
  paragraphs: [
    "Trading foreign exchange, CFDs and other leveraged instruments carries a high level of risk and may not be suitable for all investors. You may sustain a loss of some or all of your deposited capital. You should not deposit money that you cannot afford to lose.",
    "RISQ is a software tool — an Expert Advisor for the MetaTrader platforms. It is not a managed account, not an investment product, and not a promise of profit. You retain full control of, and full responsibility for, your capital, your broker relationship, your settings and your decisions.",
    "Nothing on this website constitutes financial, investment, legal, tax or religious advice. The Ladder is an educational discipline framework, not personalised advice. Consult appropriately qualified and licensed professionals — and, for questions of Islamic permissibility, a scholar you trust — before acting.",
    "Past performance, backtested results and hypothetical results are not indicative of future results. Backtested performance is achieved with the benefit of hindsight and does not account for real execution conditions such as slippage, spread widening, requotes, latency, or broker-specific behaviour.",
    "Where this site displays performance statistics, they are provided for illustration and must be independently verified via the linked third-party verification services before any reliance is placed on them.",
  ],
};

export const FOOTER = {
  columns: [
    {
      title: "Product",
      links: [
        { label: "The Engine", href: "/#engine" },
        { label: "Evidence", href: "/#evidence" },
        { label: "Access", href: "/#access" },
        { label: "The Ladder", href: "/ladder" },
      ],
    },
    {
      title: "Understand",
      links: [
        { label: "Manifesto", href: "/#manifesto" },
        { label: "FAQ", href: "/#faq" },
        { label: "Risk disclosure", href: "/risk-disclosure" },
      ],
    },
  ],
  dua: "رَبِّ زِدْنِي عِلْمًا",
  duaTranslit: "Rabbi zidni ilma — my Lord, increase me in knowledge.",
};
