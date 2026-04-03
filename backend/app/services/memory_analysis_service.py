from __future__ import annotations

from typing import Any

import httpx


class MemoryAnalysisService:
    async def analyze(
        self,
        memory: dict[str, Any],
        hometown_profile: dict[str, Any],
        current_profile: dict[str, Any],
        text_settings: dict[str, Any],
    ) -> dict[str, Any]:
        if text_settings.get("apiKey") and text_settings.get("baseUrl") and text_settings.get("model"):
            result = await self._analyze_with_llm(memory, hometown_profile, current_profile, text_settings)
            if result:
                return result
        return self._fallback(memory, hometown_profile)

    async def _analyze_with_llm(
        self,
        memory: dict[str, Any],
        hometown_profile: dict[str, Any],
        current_profile: dict[str, Any],
        settings: dict[str, Any],
    ) -> dict[str, Any] | None:
        prompt = self._prompt(memory, hometown_profile, current_profile)
        url = str(settings["baseUrl"]).rstrip("/") + "/chat/completions"
        body = {
            "model": settings["model"],
            "temperature": 0.2,
            "max_tokens": 900,
            "response_format": {"type": "json_object"},
            "messages": [
                {"role": "system", "content": "你擅长做故乡记忆理解。只输出合法 JSON。"},
                {"role": "user", "content": prompt},
            ],
        }
        headers = {
            "Content-Type": "application/json",
            "Authorization": f"Bearer {settings['apiKey']}",
        }
        async with httpx.AsyncClient(timeout=60.0) as client:
            resp = await client.post(url, headers=headers, json=body)
            if resp.status_code < 200 or resp.status_code >= 300:
                return None
            data = resp.json()
        content = (((data.get("choices") or [{}])[0].get("message") or {}).get("content") or "").strip()
        if content.startswith("```"):
            content = content.split("\n", 1)[-1].rsplit("```", 1)[0].strip()
        try:
            parsed = httpx.Response(200, text=content).json()
        except Exception:
            import json
            try:
                parsed = json.loads(content)
            except Exception:
                return None
        return self._normalize(parsed, memory)

    def _prompt(self, memory: dict[str, Any], hometown_profile: dict[str, Any], current_profile: dict[str, Any]) -> str:
        return (
            "请分析这条玩家记忆，并输出 JSON。\n"
            f"故乡：{hometown_profile.get('hometownName', '故乡')}\n"
            f"当前长期画像：{current_profile.get('summary', '还没有明显成形')}\n"
            f"记忆文本：{memory.get('text', '')}\n"
            f"图片路径：{memory.get('image_memory', memory.get('optional_image', ''))}\n"
            "输出字段：summary, scene_type, sensory, emotion, narrative_tone, objects, people, "
            "place_candidates, identity_signals, visual_clues, memory_weight, explicitness, "
            "scene_keywords, search_queries, short_term_effect, long_term_effect。\n"
            "要求：不要复述原文，要提炼成可用于长期塑形和真实资料搜索的结果。"
        )

    def _normalize(self, parsed: dict[str, Any], memory: dict[str, Any]) -> dict[str, Any]:
        return {
            "summary": str(parsed.get("summary", "")).strip() or str(memory.get("text", "")).strip()[:48],
            "scene_type": str(parsed.get("scene_type", "daily_scene")).strip(),
            "sensory": self._as_list(parsed.get("sensory", [])),
            "emotion": self._as_list(parsed.get("emotion", [])),
            "narrative_tone": self._as_list(parsed.get("narrative_tone", [])),
            "objects": self._as_list(parsed.get("objects", [])),
            "people": self._as_list(parsed.get("people", [])),
            "place_candidates": self._as_list(parsed.get("place_candidates", [])),
            "identity_signals": self._as_list(parsed.get("identity_signals", [])),
            "visual_clues": self._as_list(parsed.get("visual_clues", [])),
            "memory_weight": self._parse_weight(parsed.get("memory_weight", 0.28), 0.28),
            "explicitness": self._parse_weight(parsed.get("explicitness", 0.34), 0.34, 0.0),
            "scene_keywords": self._as_list(parsed.get("scene_keywords", [])),
            "search_queries": self._as_list(parsed.get("search_queries", [])),
            "short_term_effect": parsed.get("short_term_effect", {}),
            "long_term_effect": parsed.get("long_term_effect", {}),
        }

    def _fallback(self, memory: dict[str, Any], hometown_profile: dict[str, Any]) -> dict[str, Any]:
        text = str(memory.get("text", "")).strip()
        place_candidates = []
        for item in hometown_profile.get("placesForDailyScenes", []):
            name = str(item.get("name", ""))
            if name and name in text:
                place_candidates.append(name)
        return {
            "summary": text[:48],
            "scene_type": "daily_scene",
            "sensory": [],
            "emotion": [],
            "narrative_tone": ["平静"],
            "objects": [],
            "people": [],
            "place_candidates": place_candidates,
            "identity_signals": [],
            "visual_clues": [],
            "memory_weight": 0.22,
            "explicitness": 0.4,
            "scene_keywords": place_candidates,
            "search_queries": place_candidates,
            "short_term_effect": {"scene_bias": place_candidates[:2]},
            "long_term_effect": {"identity_bias": []},
        }

    def _as_list(self, value: Any) -> list[str]:
        if isinstance(value, list):
            result = []
            for item in value:
                text = str(item).strip()
                if text and text not in result:
                    result.append(text)
            return result
        if isinstance(value, str):
            parts = [x.strip() for x in value.split(",")]
            return [x for x in parts if x]
        return []

    def _parse_weight(self, value: Any, default: float, lower_bound: float = 0.05) -> float:
        if isinstance(value, (int, float)):
            return max(lower_bound, min(1.0, float(value)))
        text = str(value).strip().lower()
        if text in {"low", "weak", "small"}:
            return max(lower_bound, 0.18)
        if text in {"medium", "moderate", "mid"}:
            return max(lower_bound, 0.35)
        if text in {"high", "strong", "large"}:
            return max(lower_bound, 0.62)
        try:
            return max(lower_bound, min(1.0, float(text)))
        except Exception:
            return max(lower_bound, min(1.0, default))
