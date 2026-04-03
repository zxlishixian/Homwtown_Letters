from __future__ import annotations

import json
from datetime import datetime, timezone
from pathlib import Path
from typing import Any


class EvidenceCacheStore:
    def __init__(self, root: Path | None = None) -> None:
        self.root = root or Path(__file__).resolve().parents[2] / "runtime" / "users"
        self.root.mkdir(parents=True, exist_ok=True)

    def user_dir(self, user_id: str) -> Path:
        path = self.root / user_id
        path.mkdir(parents=True, exist_ok=True)
        return path

    def _json_path(self, user_id: str, name: str) -> Path:
        return self.user_dir(user_id) / f"{name}.json"

    def load_json(self, user_id: str, name: str, default: Any) -> Any:
        path = self._json_path(user_id, name)
        if not path.exists():
            return default
        try:
            return json.loads(path.read_text(encoding="utf-8"))
        except Exception:
            return default

    def save_json(self, user_id: str, name: str, data: Any) -> None:
        path = self._json_path(user_id, name)
        path.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")

    def append_log(self, user_id: str, name: str, entry: dict[str, Any]) -> None:
        path = self.user_dir(user_id) / f"{name}.jsonl"
        payload = {
            "timestamp": datetime.now(timezone.utc).isoformat(),
            **entry,
        }
        with path.open("a", encoding="utf-8") as fp:
            fp.write(json.dumps(payload, ensure_ascii=False) + "\n")

    def read_log(self, user_id: str, name: str, limit: int = 100) -> list[dict[str, Any]]:
        path = self.user_dir(user_id) / f"{name}.jsonl"
        if not path.exists():
            return []
        lines = path.read_text(encoding="utf-8").splitlines()[-limit:]
        result: list[dict[str, Any]] = []
        for line in lines:
            try:
                result.append(json.loads(line))
            except Exception:
                continue
        return result

    def snapshot_profile(self, user_id: str, profile: dict[str, Any], reason: str) -> None:
        timeline = self.load_json(user_id, "profile_timeline", [])
        timeline.append({
            "timestamp": datetime.now(timezone.utc).isoformat(),
            "reason": reason,
            "profile": profile,
        })
        self.save_json(user_id, "profile_timeline", timeline[-120:])

    def compare_latest_profile_snapshots(self, user_id: str) -> dict[str, Any]:
        timeline = self.load_json(user_id, "profile_timeline", [])
        if len(timeline) < 2:
            return {"added": [], "removed": [], "changed": []}
        before = timeline[-2].get("profile", {})
        after = timeline[-1].get("profile", {})
        keys = [
            "latent_place_affinities",
            "sensory_biases",
            "emotional_tones",
            "scene_attention",
            "identity_signals",
            "recent_memory_signals",
        ]
        changed: list[dict[str, Any]] = []
        for key in keys:
            if before.get(key) != after.get(key):
                changed.append({"field": key, "before": before.get(key, []), "after": after.get(key, [])})
        return {"changed": changed}
