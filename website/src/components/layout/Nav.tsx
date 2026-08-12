"use client";

import Link from "next/link";
import { AnimatePresence, motion } from "motion/react";
import { useEffect, useState } from "react";
import { ButtonLink } from "@/components/ui/Button";
import { StarSeal, Wordmark } from "@/components/ui/Seal";
import { BRAND, NAV } from "@/content/site";
import { cn } from "@/lib/utils";

const EASE = [0.16, 1, 0.3, 1] as const;

export function Nav() {
  const [scrolled, setScrolled] = useState(false);
  const [open, setOpen] = useState(false);

  useEffect(() => {
    const onScroll = () => setScrolled(window.scrollY > 40);
    onScroll();
    window.addEventListener("scroll", onScroll, { passive: true });
    return () => window.removeEventListener("scroll", onScroll);
  }, []);

  useEffect(() => {
    document.body.style.overflow = open ? "hidden" : "";
    return () => {
      document.body.style.overflow = "";
    };
  }, [open]);

  return (
    <>
      <header
        className={cn(
          "fixed inset-x-0 top-0 z-[9990] transition-all duration-700",
          scrolled
            ? "border-b border-bone/8 bg-void/72 py-3 backdrop-blur-xl"
            : "border-b border-transparent py-6",
        )}
      >
        <div className="container-risq flex items-center justify-between gap-6">
          <Link
            href="/"
            aria-label={`${BRAND.name} home`}
            data-cursor="Home"
            className="shrink-0"
          >
            <Wordmark />
          </Link>

          <nav className="hidden items-center gap-9 lg:flex">
            {NAV.map((item, i) => (
              <Link
                key={item.href}
                href={item.href}
                className="group relative flex items-baseline gap-1.5 font-mono text-[11px] tracking-[0.18em] text-bone-dim uppercase transition-colors duration-300 hover:text-bone"
              >
                <span className="text-[8px] text-gold/60">
                  0{i + 1}
                </span>
                <span className="relative">
                  {item.label}
                  <span className="absolute -bottom-1 left-0 h-px w-full origin-left scale-x-0 bg-gold transition-transform duration-500 ease-[cubic-bezier(0.16,1,0.3,1)] group-hover:scale-x-100" />
                </span>
              </Link>
            ))}
          </nav>

          <div className="flex items-center gap-3">
            <ButtonLink
              href="/ladder"
              variant="ghost"
              size="md"
              arrow={false}
              className="hidden sm:inline-flex"
              cursor="Open"
            >
              Open Tracker
            </ButtonLink>

            <button
              type="button"
              onClick={() => setOpen(true)}
              aria-label="Open menu"
              data-cursor="Menu"
              className="flex h-11 w-11 shrink-0 items-center justify-center rounded-full border border-bone/12 transition-colors hover:border-gold/50 lg:hidden"
            >
              <span className="flex flex-col gap-[5px]">
                <span className="block h-px w-4 bg-bone" />
                <span className="block h-px w-4 bg-bone" />
              </span>
            </button>
          </div>
        </div>
      </header>

      {/* --- Mobile / overlay menu ---------------------------------------- */}
      <AnimatePresence>
        {open && (
          <motion.div
            className="fixed inset-0 z-[9995] flex flex-col bg-void"
            initial={{ clipPath: "inset(0% 0% 100% 0%)" }}
            animate={{ clipPath: "inset(0% 0% 0% 0%)" }}
            exit={{ clipPath: "inset(0% 0% 100% 0%)" }}
            transition={{ duration: 0.8, ease: EASE }}
          >
            <div className="container-risq flex items-center justify-between py-6">
              <Wordmark />
              <button
                type="button"
                onClick={() => setOpen(false)}
                aria-label="Close menu"
                className="flex h-11 w-11 items-center justify-center rounded-full border border-bone/12 transition-colors hover:border-gold/50"
              >
                <svg
                  viewBox="0 0 16 16"
                  className="h-4 w-4"
                  fill="none"
                  stroke="currentColor"
                  strokeWidth="1.2"
                >
                  <path d="M2 2 L14 14 M14 2 L2 14" />
                </svg>
              </button>
            </div>

            <div className="container-risq relative flex flex-1 flex-col justify-center">
              <StarSeal className="pointer-events-none absolute -right-20 bottom-0 h-80 w-80 text-gold/10" />
              <nav className="relative flex flex-col gap-1">
                {[...NAV, { label: "Open the Tracker", href: "/ladder" }].map(
                  (item, i) => (
                    <div key={item.href} className="overflow-hidden">
                      <motion.div
                        initial={{ y: "100%", opacity: 0 }}
                        animate={{ y: 0, opacity: 1 }}
                        transition={{
                          delay: 0.18 + i * 0.07,
                          duration: 0.85,
                          ease: EASE,
                        }}
                      >
                        <Link
                          href={item.href}
                          onClick={() => setOpen(false)}
                          className="group flex items-baseline gap-4 py-1"
                        >
                          <span className="font-mono text-[10px] text-gold/60">
                            0{i + 1}
                          </span>
                          <span className="font-display text-[clamp(2.4rem,10vw,4.5rem)] leading-[1.02] text-bone transition-colors duration-300 group-hover:text-gold">
                            {item.label}
                          </span>
                        </Link>
                      </motion.div>
                    </div>
                  ),
                )}
              </nav>
            </div>

            <div className="container-risq flex items-center justify-between border-t border-bone/8 py-6 font-mono text-[10px] tracking-[0.2em] text-bone-faint uppercase">
              <span className="font-arabic text-lg text-gold/70">
                {BRAND.arabic}
              </span>
              <span>{BRAND.email}</span>
            </div>
          </motion.div>
        )}
      </AnimatePresence>
    </>
  );
}
