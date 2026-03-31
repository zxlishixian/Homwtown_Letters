"use client";

import { useEffect, useState } from "react";
import { useRouter } from "next/navigation";
import { DEFAULT_HOMETOWN_INPUT } from "@/data/seed";
import { postJson } from "@/lib/api";
import { HometownInput, HometownProfile, PlayerProfile, ResolvedHometownContext } from "@/types";
import { SectionTitle } from "@/components/SectionTitle";
import { HometownPreviewCard } from "@/components/HometownPreviewCard";

export default function HomePage() {
  const router = useRouter();
  const [input, setInput] = useState<HometownInput>(DEFAULT_HOMETOWN_INPUT);
  const [context, setContext] = useState<ResolvedHometownContext | null>(null);
  const [profile, setProfile] = useState<HometownProfile | null>(null);
  const [loading, setLoading] = useState(false);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState("");

  useEffect(() => {
    fetch("/api/game/init", { method: "GET" })
      .then((res) => res.json())
      .then((json) => {
        if (json.ok && json.data) {
          const player = json.data as PlayerProfile;
          if (player.hometownProfile) {
            setProfile(player.hometownProfile);
            setInput(player.hometownInput);
          }
        }
      });
  }, []);

  async function generateProfile() {
    setLoading(true);
    setError("");
    const resolved = await postJson<ResolvedHometownContext>("/api/hometown/resolve", input);
    if (!resolved.ok || !resolved.data) {
      setError(resolved.error || "故乡解析失败。");
      setLoading(false);
      return;
    }
    setContext(resolved.data);

    const generated = await postJson<HometownProfile>("/api/text/generate-profile", {
      input,
      context: resolved.data,
    });
    if (!generated.ok || !generated.data) {
      setError(generated.error || "故乡档案生成失败。");
      setLoading(false);
      return;
    }
    setProfile(generated.data);
    setLoading(false);
  }

  async function enterGame() {
    if (!profile) return;
    setSaving(true);
    setError("");
    const result = await postJson<PlayerProfile>("/api/game/init", {
      hometownInput: input,
      hometownProfile: profile,
    });
    if (!result.ok) {
      setError(result.error || "进入游戏失败。");
      setSaving(false);
      return;
    }
    router.push("/game");
  }

  return (
    <div className="space-y-6">
      <section className="paper-panel rounded-[30px] p-6 sm:p-8">
        <SectionTitle
          eyebrow="Onboarding"
          title="把故乡重新写回来"
          description="先告诉系统故乡在哪里。后端会先解析地方线索，再由文本模型生成结构化故乡档案，确认后进入游戏。"
        />

        <div className="grid gap-6 xl:grid-cols-[0.95fr_1.05fr]">
          <div className="space-y-4">
            <label className="grid gap-2 text-sm text-dusk-700">
              <span>省份</span>
              <input
                value={input.province}
                onChange={(event) => setInput((prev) => ({ ...prev, province: event.target.value }))}
                className="rounded-2xl border border-dusk-200 bg-white/75 px-4 py-3 outline-none"
              />
            </label>
            <label className="grid gap-2 text-sm text-dusk-700">
              <span>城市</span>
              <input
                value={input.city}
                onChange={(event) => setInput((prev) => ({ ...prev, city: event.target.value }))}
                className="rounded-2xl border border-dusk-200 bg-white/75 px-4 py-3 outline-none"
              />
            </label>
            <label className="grid gap-2 text-sm text-dusk-700">
              <span>区县 / 区域</span>
              <input
                value={input.county}
                onChange={(event) => setInput((prev) => ({ ...prev, county: event.target.value }))}
                className="rounded-2xl border border-dusk-200 bg-white/75 px-4 py-3 outline-none"
              />
            </label>

            <div className="flex flex-wrap gap-3">
              <button
                type="button"
                onClick={generateProfile}
                disabled={loading}
                className="rounded-full bg-dusk-700 px-6 py-3 text-sm text-amber-50"
              >
                {loading ? "正在生成故乡档案…" : "生成故乡设定"}
              </button>
              <button
                type="button"
                onClick={enterGame}
                disabled={!profile || saving}
                className="rounded-full bg-lake-700 px-6 py-3 text-sm text-white disabled:cursor-not-allowed disabled:opacity-60"
              >
                {saving ? "正在进入…" : "确认并进入游戏"}
              </button>
            </div>

            {context ? (
              <div className="rounded-[24px] bg-white/55 p-4 text-sm leading-7 text-dusk-700">
                <p className="font-medium text-dusk-800">后端已解析到的故乡线索</p>
                <p className="mt-2">地理气质：{context.geographicIdentity}</p>
                <p>地标：{context.landmarks.join("、")}</p>
                <p>文化关键词：{context.cultureKeywords.join("、")}</p>
                <p>氛围：{context.atmosphereStyle.join("、")}</p>
              </div>
            ) : null}

            {error ? <p className="text-sm text-rose-700">{error}</p> : null}
          </div>

          <div>
            {profile ? (
              <HometownPreviewCard profile={profile} />
            ) : (
              <div className="paper-panel rounded-[28px] p-6 text-sm leading-7 text-dusk-600">
                这里会出现故乡档案预览。默认内置了“湖南省 / 郴州市 / 资兴市”的丰富种子内容，即使模型暂时不可用，也能直接体验。
              </div>
            )}
          </div>
        </div>
      </section>
    </div>
  );
}
