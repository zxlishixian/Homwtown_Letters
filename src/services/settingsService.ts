import { getDefaultSettings } from "@/lib/defaults";
import { readJsonFile, writeJsonFile } from "@/lib/storage";
import { ModelSettings } from "@/types";

const SETTINGS_FILE = "settings.json";

function mergeSettings(defaults: ModelSettings, saved?: Partial<ModelSettings>): ModelSettings {
  return {
    textModel: {
      ...defaults.textModel,
      ...(saved?.textModel || {}),
    },
    imageModel: {
      ...defaults.imageModel,
      ...(saved?.imageModel || {}),
    },
    updatedAt: saved?.updatedAt || defaults.updatedAt,
  };
}

export async function getSettings() {
  const defaults = getDefaultSettings();
  const saved = await readJsonFile<Partial<ModelSettings>>(SETTINGS_FILE, defaults);
  return mergeSettings(defaults, saved);
}

export async function saveSettings(settings: ModelSettings) {
  const merged = mergeSettings(getDefaultSettings(), {
    ...settings,
    updatedAt: new Date().toISOString(),
  });
  await writeJsonFile(SETTINGS_FILE, merged);
  return merged;
}

export async function resetSettings() {
  const defaults = getDefaultSettings();
  await writeJsonFile(SETTINGS_FILE, defaults);
  return defaults;
}
