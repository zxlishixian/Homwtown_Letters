"use client";

import { useEffect, useState } from "react";
import { PlayerProfile } from "@/types";
import { SectionTitle } from "@/components/SectionTitle";

export function MemoryClient() {
  const [player, setPlayer] = useState<PlayerProfile | null>(null);

  useEffect(() => {
    fetch("/api/game/init", { method: "GET" })
      .then((res) => res.json())
      .then((json) => {
        if (json.ok) setPlayer(json.data);
      });
  }, []);

  if (!player) {
    return <div className="paper-panel rounded-[28px] p-8 text-sm text-dusk-600">先完成启程，故乡记忆才会在这里慢慢显影。</div>;
  }

  const profile = player.hometownProfile;

  return (
    <div className="space-y-6">
      <section className="paper-panel rounded-[30px] p-6">
        <SectionTitle eyebrow="Memory" title={profile.hometownName} description={profile.shortDescription} />
        <div className="grid gap-5 lg:grid-cols-2">
          <div>
            <p className="text-sm text-dusk-500">已解锁地点</p>
            <div className="mt-3 flex flex-wrap gap-2">
              {player.unlockedPlaces.map((place) => (
                <span key={place} className="rounded-full bg-dusk-100 px-3 py-1 text-sm text-dusk-700">
                  {place}
                </span>
              ))}
            </div>
          </div>
          <div>
            <p className="text-sm text-dusk-500">记忆标签</p>
            <div className="mt-3 flex flex-wrap gap-2">
              {profile.memoryTags.map((tag) => (
                <span key={tag} className="rounded-full bg-lake-100 px-3 py-1 text-sm text-lake-700">
                  {tag}
                </span>
              ))}
            </div>
          </div>
        </div>
      </section>

      <section className="grid gap-5 lg:grid-cols-2">
        <div className="paper-panel rounded-[28px] p-6">
          <p className="text-sm text-dusk-500">地方文化与气味</p>
          <ul className="mt-4 space-y-3 text-sm leading-7 text-dusk-700">
            {profile.localCulture.map((item) => (
              <li key={item}>{item}</li>
            ))}
          </ul>
        </div>
        <div className="paper-panel rounded-[28px] p-6">
          <p className="text-sm text-dusk-500">方言与主题</p>
          <div className="mt-4 flex flex-wrap gap-2">
            {profile.dialectHints.map((item) => (
              <span key={item} className="rounded-full bg-white/70 px-3 py-1 text-sm text-dusk-700">
                {item}
              </span>
            ))}
          </div>
          <div className="mt-5 flex flex-wrap gap-2">
            {profile.postcardThemes.map((item) => (
              <span key={item} className="rounded-full bg-dusk-100 px-3 py-1 text-sm text-dusk-700">
                {item}
              </span>
            ))}
          </div>
        </div>
      </section>
    </div>
  );
}
