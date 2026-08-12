import type { Metadata } from "next";
import { LadderApp } from "@/components/ladder/LadderApp";

export const metadata: Metadata = {
  title: "The Ladder",
  description:
    "Eight rungs from your first $1,000 withdrawn to your hundredth. Each rung carries a hard risk ceiling, a withdrawal rule and one discipline to master. Free, no signup, saved in your own browser.",
};

export default function LadderPage() {
  return <LadderApp />;
}
