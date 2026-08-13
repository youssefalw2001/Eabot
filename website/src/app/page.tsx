import { Hero } from "@/components/hero/Hero";
import { Manifesto } from "@/components/sections/Manifesto";
import { Engine } from "@/components/sections/Engine";
import { Evidence } from "@/components/sections/Evidence";
import { LadderPreview } from "@/components/sections/LadderPreview";
import { Simulator } from "@/components/sections/Simulator";
import { Pricing } from "@/components/sections/Pricing";
import { Sadaqah } from "@/components/sections/Sadaqah";
import { Faq } from "@/components/sections/Faq";

export default function Home() {
  return (
    <>
      <Hero />
      <Manifesto />
      <Engine />
      <Evidence />
      <LadderPreview />
      <Simulator />
      <Sadaqah />
      <Pricing />
      <Faq />
    </>
  );
}
