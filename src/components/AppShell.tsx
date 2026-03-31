"use client";

import type { ReactNode } from "react";
import Link from "next/link";
import { usePathname } from "next/navigation";

const navItems = [
  { href: "/", label: "启程" },
  { href: "/game", label: "窗与信箱" },
  { href: "/postcards", label: "明信片集" },
  { href: "/memory", label: "故乡记忆" },
  { href: "/settings", label: "设置" },
];

export function AppShell({ children }: { children: ReactNode }) {
  const pathname = usePathname();

  return (
    <div className="mx-auto min-h-screen max-w-7xl px-4 py-6 text-dusk-800 sm:px-6 lg:px-8">
      <header className="paper-panel grain mb-6 rounded-[28px] px-5 py-5 sm:px-8">
        <div className="flex flex-col gap-4 lg:flex-row lg:items-end lg:justify-between">
          <div>
            <p className="font-serifCn text-sm uppercase tracking-[0.32em] text-dusk-500">Hometown Letters</p>
            <h1 className="mt-2 font-serifCn text-3xl text-dusk-800 sm:text-4xl">故乡来信</h1>
            <p className="mt-2 max-w-2xl text-sm leading-6 text-dusk-600">
              有些人离开了故乡，有些日子还留在那里。你隔着窗看见年少的自己，ta 会把小城里的风和晚灯寄回来。
            </p>
          </div>
          <nav className="flex flex-wrap gap-2">
            {navItems.map((item) => {
              const active = pathname === item.href;
              return (
                <Link
                  key={item.href}
                  href={item.href}
                  className={`rounded-full px-4 py-2 text-sm transition ${
                    active
                      ? "bg-dusk-700 text-amber-50 shadow-soft"
                      : "bg-white/60 text-dusk-700 hover:bg-white/80"
                  }`}
                >
                  {item.label}
                </Link>
              );
            })}
          </nav>
        </div>
      </header>
      <main>{children}</main>
    </div>
  );
}
