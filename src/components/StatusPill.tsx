import type { ReactNode } from "react";

export function StatusPill({
  tone = "neutral",
  children,
}: {
  tone?: "neutral" | "success" | "warning" | "error";
  children: ReactNode;
}) {
  const toneClass = {
    neutral: "bg-white/70 text-dusk-700",
    success: "bg-emerald-100 text-emerald-700",
    warning: "bg-amber-100 text-amber-700",
    error: "bg-rose-100 text-rose-700",
  }[tone];

  return <span className={`rounded-full px-3 py-1 text-xs ${toneClass}`}>{children}</span>;
}
