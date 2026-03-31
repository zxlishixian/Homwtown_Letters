"use client";

import { useEffect, useState } from "react";
import { postJson } from "@/lib/api";
import { ModelSettings } from "@/types";
import { SectionTitle } from "@/components/SectionTitle";
import { StatusPill } from "@/components/StatusPill";

type ConnectionStatus = {
  tone: "neutral" | "success" | "warning" | "error";
  message: string;
};

const emptyStatus: ConnectionStatus = { tone: "neutral", message: "尚未测试" };

export function SettingsClient() {
  const [settings, setSettings] = useState<ModelSettings | null>(null);
  const [textStatus, setTextStatus] = useState<ConnectionStatus>(emptyStatus);
  const [imageStatus, setImageStatus] = useState<ConnectionStatus>(emptyStatus);
  const [saving, setSaving] = useState(false);
  const [message, setMessage] = useState("");

  useEffect(() => {
    fetch("/api/settings")
      .then((res) => res.json())
      .then((json) => {
        if (json.ok) setSettings(json.data);
      });
  }, []);

  function patch(path: "textModel" | "imageModel", key: string, value: string) {
    if (!settings) return;
    setSettings({
      ...settings,
      [path]: {
        ...settings[path],
        [key]: key === "temperature" || key === "maxTokens" ? Number(value) : value,
      },
    });
  }

  async function save() {
    if (!settings) return;
    setSaving(true);
    setMessage("");
    const result = await postJson<ModelSettings>("/api/settings", settings);
    if (result.ok && result.data) {
      setSettings(result.data);
      setMessage("设置已保存，并会立刻用于后续请求。");
    } else {
      setMessage(result.error || "保存失败。");
    }
    setSaving(false);
  }

  async function reset() {
    const result = await postJson<ModelSettings>("/api/settings", { reset: true });
    if (result.ok && result.data) {
      setSettings(result.data);
      setMessage("已恢复默认设置。");
      setTextStatus(emptyStatus);
      setImageStatus(emptyStatus);
    }
  }

  async function test(target: "text" | "image") {
    if (!settings) return;
    const result = await postJson<{ status: string }>(`/api/settings/test-${target}`, {
      settings: target === "text" ? settings.textModel : settings.imageModel,
    });
    if (target === "text") {
      setTextStatus(
        result.ok ? { tone: "success", message: "文本模型连接成功" } : { tone: "error", message: result.error || "连接失败" },
      );
    } else {
      setImageStatus(
        result.ok ? { tone: "success", message: "图像模型连接成功" } : { tone: "error", message: result.error || "连接失败" },
      );
    }
  }

  if (!settings) {
    return <div className="paper-panel rounded-[28px] p-8 text-sm text-dusk-600">正在读取模型设置……</div>;
  }

  return (
    <div className="space-y-6">
      <section className="paper-panel rounded-[30px] p-6">
        <SectionTitle
          eyebrow="Runtime Settings"
          title="运行时双模型设置"
          description="这里的设置会保存到本地后端文件中。保存后立即生效，不需要手动修改 `.env`，也不需要重启应用。"
        />
        <div className="flex flex-wrap items-center gap-3">
          <StatusPill tone="success">当前请求使用已保存运行时设置</StatusPill>
          <p className="text-sm text-dusk-600">最后更新时间：{new Date(settings.updatedAt).toLocaleString("zh-CN")}</p>
        </div>
      </section>

      <section className="grid gap-6 xl:grid-cols-2">
        <div className="paper-panel rounded-[30px] p-6">
          <div className="flex items-center justify-between">
            <SectionTitle eyebrow="Text Model" title="文本模型" description="负责生成故乡档案、每日场景、明信片标题与正文。" />
            <StatusPill tone={textStatus.tone}>{textStatus.message}</StatusPill>
          </div>
          <div className="grid gap-4">
            {[
              ["provider", "Provider Label"],
              ["baseUrl", "Base URL"],
              ["apiKey", "API Key"],
              ["model", "Model Name"],
              ["temperature", "Temperature"],
              ["maxTokens", "Max Tokens"],
              ["extraHeaders", "Extra Headers JSON"],
            ].map(([key, label]) => (
              <label key={key} className="grid gap-2 text-sm text-dusk-700">
                <span>{label}</span>
                <input
                  type={key === "apiKey" ? "password" : "text"}
                  value={String(settings.textModel[key as keyof typeof settings.textModel] ?? "")}
                  onChange={(event) => patch("textModel", key, event.target.value)}
                  className="rounded-2xl border border-dusk-200 bg-white/75 px-4 py-3 outline-none"
                />
              </label>
            ))}
          </div>
          <div className="mt-5 flex flex-wrap gap-3">
            <button type="button" onClick={save} disabled={saving} className="rounded-full bg-dusk-700 px-5 py-3 text-sm text-amber-50">
              {saving ? "保存中…" : "保存"}
            </button>
            <button type="button" onClick={() => test("text")} className="rounded-full bg-white/70 px-5 py-3 text-sm text-dusk-700">
              测试连接
            </button>
            <button type="button" onClick={reset} className="rounded-full bg-amber-100 px-5 py-3 text-sm text-dusk-700">
              重置默认
            </button>
          </div>
        </div>

        <div className="paper-panel rounded-[30px] p-6">
          <div className="flex items-center justify-between">
            <SectionTitle eyebrow="Image Model" title="图像模型" description="负责把场景提示词生成成明信片插图，失败时会优雅回退。" />
            <StatusPill tone={imageStatus.tone}>{imageStatus.message}</StatusPill>
          </div>
          <div className="grid gap-4">
            {[
              ["provider", "Provider Label"],
              ["baseUrl", "Base URL"],
              ["apiKey", "API Key"],
              ["model", "Model Name"],
              ["imageSize", "Image Size"],
              ["quality", "Quality"],
              ["style", "Style"],
            ].map(([key, label]) => (
              <label key={key} className="grid gap-2 text-sm text-dusk-700">
                <span>{label}</span>
                <input
                  type={key === "apiKey" ? "password" : "text"}
                  value={String(settings.imageModel[key as keyof typeof settings.imageModel] ?? "")}
                  onChange={(event) => patch("imageModel", key, event.target.value)}
                  className="rounded-2xl border border-dusk-200 bg-white/75 px-4 py-3 outline-none"
                />
              </label>
            ))}
          </div>
          <div className="mt-5 flex flex-wrap gap-3">
            <button type="button" onClick={save} disabled={saving} className="rounded-full bg-dusk-700 px-5 py-3 text-sm text-amber-50">
              {saving ? "保存中…" : "保存"}
            </button>
            <button type="button" onClick={() => test("image")} className="rounded-full bg-white/70 px-5 py-3 text-sm text-dusk-700">
              测试连接
            </button>
            <button type="button" onClick={reset} className="rounded-full bg-amber-100 px-5 py-3 text-sm text-dusk-700">
              重置默认
            </button>
          </div>
        </div>
      </section>

      {message ? <div className="paper-panel rounded-[24px] p-4 text-sm text-dusk-700">{message}</div> : null}
    </div>
  );
}
