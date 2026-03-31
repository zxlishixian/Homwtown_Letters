import { promises as fs } from "fs";
import path from "path";

const RUNTIME_DIR = path.join(process.cwd(), "data", "runtime");

async function ensureRuntimeDir() {
  await fs.mkdir(RUNTIME_DIR, { recursive: true });
}

export async function readJsonFile<T>(filename: string, fallback: T): Promise<T> {
  await ensureRuntimeDir();
  const fullPath = path.join(RUNTIME_DIR, filename);

  try {
    const raw = await fs.readFile(fullPath, "utf8");
    return JSON.parse(raw) as T;
  } catch {
    return fallback;
  }
}

export async function writeJsonFile<T>(filename: string, data: T): Promise<void> {
  await ensureRuntimeDir();
  const fullPath = path.join(RUNTIME_DIR, filename);
  await fs.writeFile(fullPath, JSON.stringify(data, null, 2), "utf8");
}
