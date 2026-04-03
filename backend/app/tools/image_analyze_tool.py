from __future__ import annotations

from pathlib import Path
from typing import Any


class ImageAnalyzeTool:
    def analyze_refs(self, image_memory_refs: list[dict[str, Any]]) -> list[dict[str, Any]]:
        analyses: list[dict[str, Any]] = []
        for item in image_memory_refs[:6]:
            path = str(item.get("path", "")).strip()
            if not path:
                continue
            stem = Path(path).stem
            summary = str(item.get("summary", "")).strip()
            visual = [str(x).strip() for x in item.get("visual_clues", []) if str(x).strip()]
            places = [str(x).strip() for x in item.get("place_candidates", []) if str(x).strip()]
            analyses.append({
                "path": path,
                "summary": summary or stem,
                "visual_clues": visual or [stem],
                "place_candidates": places,
                "weight": 0.85,
            })
        return analyses
