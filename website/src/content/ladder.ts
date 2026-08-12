/**
 * THE RISQ LADDER
 * ---------------
 * The progression system that separates RISQ from every other EA vendor.
 *
 * Other vendors sell you a file. We hand you a staircase.
 *
 * Milestones are expressed in CUMULATIVE WITHDRAWN/REALISED PROFIT — not account
 * balance — because the only number that changed your life is the one that left
 * the broker and landed in your hand.
 *
 * EDIT THIS FILE to tune the curriculum. The UI is fully data-driven.
 */

export type LadderTask = {
  id: string;
  label: string;
  detail: string;
};

export type Rung = {
  id: string;
  /** Display index. Rung 0 is the setup gate. */
  index: number;
  title: string;
  arabic: string;
  translit: string;
  meaning: string;
  /** Cumulative realised profit required to clear this rung, in USD. */
  profitTarget: number;
  /** One-line promise of what this rung actually gives them. */
  promise: string;
  /** The longer read. */
  body: string;
  /** Hard risk parameters for this rung. */
  params: {
    riskPerTrade: string;
    maxDailyLoss: string;
    maxOpenRisk: string;
    equityFloor: string;
  };
  /** What comes out vs what stays in. */
  withdrawal: {
    rule: string;
    reinvest: number; // % of realised profit compounded
    cashOut: number; // % of realised profit withdrawn
    sadaqah: number; // % set aside for charity
  };
  /** The mental rep for this stage. */
  discipline: {
    arabicVirtue: string;
    virtue: string;
    rule: string;
  };
  /** Estimated weeks at this rung — a range, honestly framed. */
  estWeeks: [number, number];
  tasks: LadderTask[];
  /** Unlocked at completion — the dopamine payload. */
  unlock: string;
};

export const RUNGS: Rung[] = [
  {
    id: "niyyah",
    index: 0,
    title: "The Intention",
    arabic: "نِيَّة",
    translit: "Niyyah",
    meaning: "Intention",
    profitTarget: 0,
    promise: "Build the foundation before you build the wealth.",
    body: "Nobody blows an account on rung four. They blow it here, by skipping here. Rung zero has no profit target on purpose — the target is a correctly configured environment and a written intention. You do not attach RISQ to a live account until every box below is green.",
    params: {
      riskPerTrade: "Demo only",
      maxDailyLoss: "n/a",
      maxOpenRisk: "n/a",
      equityFloor: "n/a",
    },
    withdrawal: {
      rule: "Nothing in, nothing out. This rung costs time, not money.",
      reinvest: 0,
      cashOut: 0,
      sadaqah: 0,
    },
    discipline: {
      arabicVirtue: "إخلاص",
      virtue: "Ikhlas — sincerity",
      rule: "Write down why you want this money and who it serves besides you. One paragraph. Keep it where you can see it.",
    },
    estWeeks: [2, 3],
    tasks: [
      {
        id: "swap-free",
        label: "Open a swap-free (Islamic) account",
        detail:
          "Confirm in writing with your broker that the account carries no overnight interest and no disguised 'administration fee' replacement. Screenshot the confirmation.",
      },
      {
        id: "vps",
        label: "Deploy a VPS within 5ms of your broker's server",
        detail:
          "RISQ must never sleep. A home laptop that closes at night is a broken installation, not a strategy.",
      },
      {
        id: "settings",
        label: "Load the RISQ preset for your broker's spread profile",
        detail:
          "Match the preset to your symbol suffix, digits and spread. Verify the EA smiley is active and AutoTrading is enabled.",
      },
      {
        id: "demo-200",
        label: "Run 14 days / 200+ trades on demo, untouched",
        detail:
          "You are not testing the EA here. You are testing whether you can leave it alone. Do not intervene once.",
      },
      {
        id: "journal",
        label: "Open your journal and write your niyyah",
        detail:
          "Date it. State your capital, your risk ceiling, your withdrawal rule, and the point at which you would stop. Signed.",
      },
    ],
    unlock: "Live deployment clearance",
  },
  {
    id: "bidayah",
    index: 1,
    title: "The First Thousand",
    arabic: "البِدَايَة",
    translit: "Al-Bidayah",
    meaning: "The Beginning",
    profitTarget: 1000,
    promise: "Your first $1,000 of realised profit — the hardest thousand you will ever make.",
    body: "This thousand is not about the money. A thousand dollars will not change your life. What changes your life is proving that the process produces a number at all. Risk stays deliberately small — small enough that boredom, not fear, becomes your main enemy. That is the point. Boredom is a skill.",
    params: {
      riskPerTrade: "0.5%",
      maxDailyLoss: "2%",
      maxOpenRisk: "1.5%",
      equityFloor: "-8% from peak, then pause",
    },
    withdrawal: {
      rule: "Withdraw nothing yet. Every dollar compounds until the first thousand is closed.",
      reinvest: 100,
      cashOut: 0,
      sadaqah: 0,
    },
    discipline: {
      arabicVirtue: "صَبْر",
      virtue: "Sabr — patience",
      rule: "You may look at the account once per day, at the same time each day. Not more. Set an alarm and honour it.",
    },
    estWeeks: [6, 14],
    tasks: [
      {
        id: "live-min",
        label: "Fund live with money you can genuinely afford to lose",
        detail:
          "Not rent. Not debt. Not borrowed. If losing it would change how you eat this month, it is the wrong amount.",
      },
      {
        id: "risk-lock",
        label: "Lock risk at 0.5% per trade and do not touch it",
        detail:
          "The single most common failure: raising risk after three wins. The setting is not a suggestion.",
      },
      {
        id: "thirty-trades",
        label: "Log 30 live trades with zero manual interference",
        detail:
          "No early closes. No 'helping' the EA. If you cannot resist, your position size is too large.",
      },
      {
        id: "drawdown-test",
        label: "Survive your first losing week without changing a setting",
        detail:
          "You will have one. It is scheduled, statistically. Passing this task is worth more than the profit.",
      },
      {
        id: "first-k",
        label: "Close $1,000 in cumulative realised profit",
        detail: "Screenshot it. This is the receipt that the method is real.",
      },
    ],
    unlock: "The Cash-Out Ritual",
  },
  {
    id: "ithbat",
    index: 2,
    title: "The Second Thousand",
    arabic: "إِثْبَات",
    translit: "Ithbat",
    meaning: "Proof",
    profitTarget: 2000,
    promise: "Do it again — and take real money off the table for the first time.",
    body: "One thousand can be luck. Two thousand, made the same way, with the same settings, is a pattern. This is the rung where you learn the skill nobody teaches: taking money OUT. Most traders can make it. Almost none can withdraw it. An unwithdrawn profit is a loan you made to your broker.",
    params: {
      riskPerTrade: "0.75%",
      maxDailyLoss: "2.5%",
      maxOpenRisk: "2%",
      equityFloor: "-8% from peak, then pause",
    },
    withdrawal: {
      rule: "The Cash-Out Ritual: withdraw 25% of this rung's profit, compound 72.5%, set aside 2.5% as sadaqah.",
      reinvest: 72.5,
      cashOut: 25,
      sadaqah: 2.5,
    },
    discipline: {
      arabicVirtue: "شُكْر",
      virtue: "Shukr — gratitude",
      rule: "Spend the withdrawn portion on something visible — a debt cleared, a gift given, a bill paid. You must physically see the money become life.",
    },
    estWeeks: [5, 11],
    tasks: [
      {
        id: "repeat",
        label: "Reach $2,000 cumulative profit on the same settings",
        detail:
          "Same preset. Same risk logic. If you changed the method, you did not prove the method.",
      },
      {
        id: "first-withdrawal",
        label: "Execute your first withdrawal",
        detail:
          "25% out. Watch it arrive in your bank. This moment rewires how you see the account forever.",
      },
      {
        id: "sadaqah-1",
        label: "Give your first sadaqah from trading profit",
        detail:
          "2.5% off the top. Not a rule of finance — a rule of keeping your head straight about where provision comes from.",
      },
      {
        id: "variance-note",
        label: "Write your variance note",
        detail:
          "Record your worst drawdown so far, in dollars and in percent, and how it felt. You will read this at rung five.",
      },
      {
        id: "second-symbol",
        label: "Add a second correlated-checked symbol",
        detail:
          "Only after the withdrawal clears. Verify correlation below the RISQ threshold before enabling.",
      },
    ],
    unlock: "Compounding Engine + risk step to 1%",
  },
  {
    id: "nizam",
    index: 3,
    title: "The System",
    arabic: "نِظَام",
    translit: "Nizam",
    meaning: "Order",
    profitTarget: 5000,
    promise: "$5,000 realised. You stop trading an account and start running an operation.",
    body: "Below $5,000, you are a person with an EA. Above it, you are an operator with a process. This rung is about infrastructure: redundancy, monitoring, recovery drills, and a written playbook for the day something breaks at 3am. Boring. Worth more than any signal.",
    params: {
      riskPerTrade: "1%",
      maxDailyLoss: "3%",
      maxOpenRisk: "2.5%",
      equityFloor: "-10% from peak, then pause",
    },
    withdrawal: {
      rule: "Withdraw 30% monthly. Compound 67.5%. Sadaqah 2.5%.",
      reinvest: 67.5,
      cashOut: 30,
      sadaqah: 2.5,
    },
    discipline: {
      arabicVirtue: "إِتْقَان",
      virtue: "Itqan — excellence in craft",
      rule: "Monthly review, written, on the same date. Metrics only: expectancy, max drawdown, deviation from preset. No feelings in the review.",
    },
    estWeeks: [10, 22],
    tasks: [
      {
        id: "monitoring",
        label: "Set up failure alerts on the VPS",
        detail:
          "Disconnect, margin level, and abnormal-spread alerts pushed to your phone. Test each one deliberately.",
      },
      {
        id: "recovery-drill",
        label: "Run a full recovery drill",
        detail:
          "Kill the VPS on purpose. Restore terminal, presets and positions from scratch. Time it. Repeat until it takes under 15 minutes.",
      },
      {
        id: "playbook",
        label: "Write the one-page incident playbook",
        detail:
          "What you do on: broker outage, spread blowout, news gap, unexplained loss streak. Decisions made in advance are not panic.",
      },
      {
        id: "auto-withdraw",
        label: "Automate the monthly withdrawal",
        detail:
          "Calendar reminder, fixed date, non-negotiable. Remove your own discretion from the equation.",
      },
      {
        id: "five-k",
        label: "Close $5,000 cumulative realised profit",
        detail: "Cumulative across the whole ladder, withdrawals included.",
      },
    ],
    unlock: "Multi-symbol portfolio mode",
  },
  {
    id: "kifayah",
    index: 4,
    title: "Sufficiency",
    arabic: "كِفَايَة",
    translit: "Kifayah",
    meaning: "Enough",
    profitTarget: 10000,
    promise: "$10,000 realised. One real bill in your life is now paid by the machine.",
    body: "This is the rung people cry on. Not because of the number — because a recurring cost in their life is now covered by a system they built. Rent, tuition, a parent's medication. Pick one obligation and assign it permanently to the account. From here, the account has a job title.",
    params: {
      riskPerTrade: "1%",
      maxDailyLoss: "3%",
      maxOpenRisk: "3%",
      equityFloor: "-10% from peak, then pause",
    },
    withdrawal: {
      rule: "50/50 split: half out as income, half compounded. Sadaqah 2.5% off the top first.",
      reinvest: 47.5,
      cashOut: 50,
      sadaqah: 2.5,
    },
    discipline: {
      arabicVirtue: "قَنَاعَة",
      virtue: "Qana'ah — contentment",
      rule: "Do not raise your lifestyle this rung. The income is assigned to one obligation, not to upgrading your car.",
    },
    estWeeks: [12, 26],
    tasks: [
      {
        id: "assign-bill",
        label: "Assign one recurring obligation to the account",
        detail:
          "Name it in your journal. The account now has a purpose beyond a number going up.",
      },
      {
        id: "buffer",
        label: "Build a 6-month obligation buffer in cash",
        detail:
          "Held outside the broker. The machine can have a bad quarter; the obligation cannot.",
      },
      {
        id: "tax",
        label: "Get your tax and reporting position straight",
        detail:
          "Speak to a qualified accountant in your jurisdiction. Provision you cannot keep is not provision.",
      },
      {
        id: "zakat-calc",
        label: "Calculate zakat on your trading capital",
        detail:
          "Work it out properly for your situation, with your own scholar or a trusted zakat calculator. Record the date you will pay it annually.",
      },
      {
        id: "ten-k",
        label: "Close $10,000 cumulative realised profit",
        detail: "Five figures, taken out, not just displayed on a screen.",
      },
    ],
    unlock: "Prop-firm challenge preset",
  },
  {
    id: "tawsi",
    index: 5,
    title: "Expansion",
    arabic: "تَوْسِيع",
    translit: "Tawsi'",
    meaning: "Widening",
    profitTarget: 25000,
    promise: "$25,000 realised. Stop adding risk — start adding accounts.",
    body: "The amateur scales by increasing lot size. The operator scales by increasing the number of independent, uncorrelated containers running the same conservative rules: a second broker, a funded challenge, a family account under mandate. Same risk percentage, more surfaces. Blow-up risk goes down while capacity goes up.",
    params: {
      riskPerTrade: "1% per account (never aggregated above 2%)",
      maxDailyLoss: "3% per account",
      maxOpenRisk: "3% per account",
      equityFloor: "-10% per account, then pause that account only",
    },
    withdrawal: {
      rule: "50% out, 47.5% compounded, 2.5% sadaqah — per account, independently.",
      reinvest: 47.5,
      cashOut: 50,
      sadaqah: 2.5,
    },
    discipline: {
      arabicVirtue: "تَوَكُّل",
      virtue: "Tawakkul — trust after effort",
      rule: "Re-read the variance note you wrote at rung two. Then confirm out loud that you will not raise risk to speed this up.",
    },
    estWeeks: [16, 34],
    tasks: [
      {
        id: "second-broker",
        label: "Open a second broker — counterparty risk is real risk",
        detail:
          "One broker holding 100% of your capital is a single point of failure regardless of how good your strategy is.",
      },
      {
        id: "prop",
        label: "Pass one funded-account challenge on the RISQ prop preset",
        detail:
          "Tighter drawdown limits, lower risk. Leverage someone else's capital instead of your own nerves.",
      },
      {
        id: "correlation",
        label: "Run the correlation audit across all live accounts",
        detail:
          "Two accounts trading the same setup are one account with double the size. Verify independence.",
      },
      {
        id: "no-raise",
        label: "Formally decline to raise risk percentage",
        detail:
          "Write it in the journal, dated. This is the task that keeps you in the game at rung seven.",
      },
      {
        id: "twentyfive-k",
        label: "Close $25,000 cumulative realised profit",
        detail: "Across all containers, realised and recorded.",
      },
    ],
    unlock: "Portfolio allocation model",
  },
  {
    id: "hifz",
    index: 6,
    title: "Preservation",
    arabic: "حِفْظ",
    translit: "Hifz",
    meaning: "Protection",
    profitTarget: 50000,
    promise: "$50,000 realised. The objective changes from growth to keeping it.",
    body: "There is a point where the biggest threat to your wealth stops being slow growth and starts being one catastrophic decision. This rung deliberately lowers risk. Yes — lowers. Your percentage returns will fall and your dollar returns will keep rising, because the base is bigger. Understanding that sentence is the whole rung.",
    params: {
      riskPerTrade: "0.75% (deliberately reduced)",
      maxDailyLoss: "2%",
      maxOpenRisk: "2%",
      equityFloor: "-8% from peak, then pause and review",
    },
    withdrawal: {
      rule: "60% out into assets outside trading. 37.5% compounded. 2.5% sadaqah.",
      reinvest: 37.5,
      cashOut: 60,
      sadaqah: 2.5,
    },
    discipline: {
      arabicVirtue: "حِكْمَة",
      virtue: "Hikmah — wisdom",
      rule: "Trading is now one asset in a portfolio, not the portfolio. Anything you cannot afford to see halved does not belong in a leveraged account.",
    },
    estWeeks: [20, 44],
    tasks: [
      {
        id: "reduce-risk",
        label: "Reduce risk per trade — on purpose",
        detail:
          "From 1% to 0.75%. If this feels wrong, re-read the rung. Ego is the last drawdown.",
      },
      {
        id: "diversify",
        label: "Move capital into assets outside the broker",
        detail:
          "Shariah-screened equities, physical assets, a business. Speak to a qualified, licensed adviser — this site does not give investment advice.",
      },
      {
        id: "estate",
        label: "Write down what happens to these accounts if you die",
        detail:
          "Access, credentials, instructions, and Islamic inheritance considerations. Uncomfortable and non-optional.",
      },
      {
        id: "annual-zakat",
        label: "Pay zakat on the full year",
        detail: "Calculated properly, paid on the date you fixed at rung four.",
      },
      {
        id: "fifty-k",
        label: "Close $50,000 cumulative realised profit",
        detail: "And still hold the same risk discipline you had at $1,000.",
      },
    ],
    unlock: "Capital preservation model",
  },
  {
    id: "barakah",
    index: 7,
    title: "Barakah",
    arabic: "بَرَكَة",
    translit: "Barakah",
    meaning: "Blessing that multiplies",
    profitTarget: 100000,
    promise: "$100,000 realised. Now it stops being about you.",
    body: "Six figures taken out of the market by a discipline you built. The final rung is not a bigger number — it is the transition from earner to source: someone else eats because of your process. Teach one person the ladder from rung zero. Build something that keeps giving when you are not there to give it.",
    params: {
      riskPerTrade: "0.5–0.75% across a diversified book",
      maxDailyLoss: "2%",
      maxOpenRisk: "2%",
      equityFloor: "-8% from peak, then pause and review",
    },
    withdrawal: {
      rule: "70% out. 25% compounded. 5% sadaqah — raised deliberately.",
      reinvest: 25,
      cashOut: 70,
      sadaqah: 5,
    },
    discipline: {
      arabicVirtue: "إِحْسَان",
      virtue: "Ihsan — excellence and generosity",
      rule: "Provision that stops with you was a wage. Provision that continues past you is barakah.",
    },
    estWeeks: [26, 60],
    tasks: [
      {
        id: "teach",
        label: "Take one person from rung zero to rung one",
        detail:
          "Not a referral link. Actually sit with them through the setup and the boredom.",
      },
      {
        id: "sadaqah-jariyah",
        label: "Fund one sadaqah jariyah — continuous charity",
        detail:
          "A well, a scholarship, a share in something that outlives the giver.",
      },
      {
        id: "audit",
        label: "Commission an independent audit of your records",
        detail:
          "At this size, verified records protect you. Keep them clean and third-party checked.",
      },
      {
        id: "succession",
        label: "Document the entire operation as a handover",
        detail:
          "Presets, brokers, playbook, ladder. Written so a competent stranger could run it.",
      },
      {
        id: "hundred-k",
        label: "Close $100,000 cumulative realised profit",
        detail: "Then keep the same risk settings. That is the whole flex.",
      },
    ],
    unlock: "The RISQ Council",
  },
];

export const TOTAL_TASKS = RUNGS.reduce((sum, r) => sum + r.tasks.length, 0);

/** XP awarded per completed task, and the bonus for clearing a full rung. */
export const XP_PER_TASK = 100;
export const XP_RUNG_BONUS = 500;

export const MAX_XP = TOTAL_TASKS * XP_PER_TASK + RUNGS.length * XP_RUNG_BONUS;

export const RANKS = [
  { at: 0, name: "Unproven", arabic: "مُبْتَدِئ" },
  { at: 600, name: "Committed", arabic: "مُلْتَزِم" },
  { at: 1600, name: "Consistent", arabic: "مُسْتَقِيم" },
  { at: 3000, name: "Operator", arabic: "مُشَغِّل" },
  { at: 4600, name: "Disciplined", arabic: "مُنَظَّم" },
  { at: 6200, name: "Steward", arabic: "أَمِين" },
  { at: 7600, name: "Provider", arabic: "مُعِيل" },
  { at: 8800, name: "Source of Barakah", arabic: "مُبَارَك" },
];

export function rankForXp(xp: number) {
  let current = RANKS[0];
  for (const rank of RANKS) if (xp >= rank.at) current = rank;
  const next = RANKS.find((r) => r.at > xp);
  return { current, next };
}
