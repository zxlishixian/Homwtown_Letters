from __future__ import annotations

from typing import Any


class ExtractTool:
    def merge_results(
        self,
        cache: dict[str, Any],
        place_name: str,
        results: list[dict[str, Any]],
    ) -> dict[str, Any]:
        scene_evidence = cache.get("scene_evidence", {})
        real_web_evidence = cache.get("real_web_evidence", {})
        fallback_geo_hints = cache.get("fallback_geo_hints", {})
        scene_evidence.setdefault(place_name, [])
        real_items = [item for item in results if str(item.get("evidence_type", "")) != "fallback_geo_hint"]
        fallback_items = [item for item in results if str(item.get("evidence_type", "")) == "fallback_geo_hint"]
        scene_evidence[place_name].extend(real_items)
        scene_evidence[place_name] = self._dedupe(scene_evidence[place_name])[:12]
        if real_items:
            real_web = [item for item in real_items if str(item.get("evidence_type", "")) == "real_web_evidence"]
            if real_web:
                real_web_evidence.setdefault(place_name, [])
                real_web_evidence[place_name].extend(real_web)
                real_web_evidence[place_name] = self._dedupe(real_web_evidence[place_name])[:12]
        if fallback_items:
            fallback_geo_hints.setdefault(place_name, [])
            fallback_geo_hints[place_name].extend(fallback_items)
            fallback_geo_hints[place_name] = self._dedupe(fallback_geo_hints[place_name])[:12]
        cache["scene_evidence"] = scene_evidence
        cache["real_web_evidence"] = real_web_evidence
        cache["fallback_geo_hints"] = fallback_geo_hints
        cache["image_evidence"] = self._build_image_refs(scene_evidence)
        cache["query_history"] = (cache.get("query_history", []) + [{"query": r.get("query", ""), "place_name": place_name} for r in results])[-120:]
        return cache

    def _dedupe(self, items: list[dict[str, Any]]) -> list[dict[str, Any]]:
        seen: set[str] = set()
        output: list[dict[str, Any]] = []
        sorted_items = sorted(items, key=lambda item: float(item.get("score", 0.0)), reverse=True)
        for item in sorted_items:
            key = f"{item.get('title','')}|{item.get('url','')}"
            if key in seen:
                continue
            seen.add(key)
            output.append(item)
        return output

    def _build_image_refs(self, scene_evidence: dict[str, list[dict[str, Any]]]) -> list[dict[str, Any]]:
        refs: list[dict[str, Any]] = []
        for place_name, items in scene_evidence.items():
            for item in items[:4]:
                refs.append({
                    "place_name": place_name,
                    "title": item.get("title", ""),
                    "url": item.get("url", ""),
                    "snippet": item.get("snippet", ""),
                    "source_hint": item.get("source_hint", ""),
                })
        return refs[:32]
