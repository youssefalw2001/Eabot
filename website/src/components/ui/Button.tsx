"use client";

import Link from "next/link";
import type { ComponentProps, ReactNode } from "react";
import { Magnetic } from "./Motion";
import { cn } from "@/lib/utils";

type Variant = "gold" | "ghost" | "quiet";

const base =
  "group/btn relative inline-flex items-center justify-center gap-2.5 overflow-hidden rounded-full font-mono text-[11px] tracking-[0.2em] uppercase transition-colors duration-500 select-none";

const sizes = {
  md: "h-12 px-7",
  lg: "h-14 px-9 text-xs",
};

const variants: Record<Variant, string> = {
  gold: "bg-gold text-void hover:text-void",
  ghost: "border border-gold/35 text-gold hover:text-void",
  quiet: "border border-bone/15 text-bone-dim hover:text-bone",
};

function Inner({
  children,
  variant,
  arrow,
}: {
  children: ReactNode;
  variant: Variant;
  arrow: boolean;
}) {
  return (
    <>
      {/* hover wipe */}
      {variant === "ghost" && (
        <span className="absolute inset-0 -z-0 translate-y-full bg-gold transition-transform duration-[600ms] ease-[cubic-bezier(0.16,1,0.3,1)] group-hover/btn:translate-y-0" />
      )}
      {variant === "quiet" && (
        <span className="absolute inset-0 -z-0 translate-y-full bg-bone/10 transition-transform duration-[600ms] ease-[cubic-bezier(0.16,1,0.3,1)] group-hover/btn:translate-y-0" />
      )}
      {/* specular sweep on the gold button */}
      {variant === "gold" && (
        <span className="pointer-events-none absolute inset-0 -translate-x-full bg-gradient-to-r from-transparent via-white/55 to-transparent transition-transform duration-[900ms] ease-out group-hover/btn:translate-x-full" />
      )}
      <span className="relative z-10 flex items-center gap-2.5 whitespace-nowrap">
        {children}
        {arrow && (
          <span className="relative block h-3 w-3 overflow-hidden">
            <svg
              viewBox="0 0 12 12"
              className="absolute inset-0 h-3 w-3 transition-transform duration-500 ease-[cubic-bezier(0.16,1,0.3,1)] group-hover/btn:translate-x-4 group-hover/btn:-translate-y-4"
              fill="none"
              stroke="currentColor"
              strokeWidth="1.4"
            >
              <path d="M2 10 L10 2 M4.5 2 H10 V7.5" />
            </svg>
            <svg
              viewBox="0 0 12 12"
              className="absolute inset-0 h-3 w-3 -translate-x-4 translate-y-4 transition-transform duration-500 ease-[cubic-bezier(0.16,1,0.3,1)] group-hover/btn:translate-x-0 group-hover/btn:translate-y-0"
              fill="none"
              stroke="currentColor"
              strokeWidth="1.4"
            >
              <path d="M2 10 L10 2 M4.5 2 H10 V7.5" />
            </svg>
          </span>
        )}
      </span>
    </>
  );
}

export function ButtonLink({
  href,
  children,
  variant = "gold",
  size = "md",
  arrow = true,
  magnetic = true,
  className,
  cursor,
  ...rest
}: {
  href: string;
  children: ReactNode;
  variant?: Variant;
  size?: keyof typeof sizes;
  arrow?: boolean;
  magnetic?: boolean;
  className?: string;
  cursor?: string;
} & Omit<ComponentProps<typeof Link>, "href" | "className" | "children">) {
  const el = (
    <Link
      href={href}
      data-cursor={cursor}
      className={cn(base, sizes[size], variants[variant], className)}
      {...rest}
    >
      <Inner variant={variant} arrow={arrow}>
        {children}
      </Inner>
    </Link>
  );
  return magnetic ? <Magnetic strength={0.22}>{el}</Magnetic> : el;
}

export function Button({
  children,
  variant = "gold",
  size = "md",
  arrow = false,
  className,
  cursor,
  ...rest
}: {
  children: ReactNode;
  variant?: Variant;
  size?: keyof typeof sizes;
  arrow?: boolean;
  cursor?: string;
} & ComponentProps<"button">) {
  return (
    <button
      data-cursor={cursor}
      className={cn(base, sizes[size], variants[variant], className)}
      {...rest}
    >
      <Inner variant={variant} arrow={arrow}>
        {children}
      </Inner>
    </button>
  );
}
