from __future__ import annotations

from typing import Any


class EvidenceFusionService:
    def fuse(
        self,
        base_profile: dict[str, Any],
        cache: dict[str, Any],
        past_self_profile: dict[str, Any],
        image_memory_refs: list[dict[str, Any]],
        recent_memory_analysis: list[dict[str, Any]],
        current_place: str,
    ) -> dict[str, Any]:
        current_scene = cache.get("scene_evidence", {}).get(current_place, [])
        player_shaped_bias = {
            "identity": past_self_profile.get("identity_signals", []),
            "sensory": past_self_profile.get("sensory_biases", []),
            "recent": past_self_profile.get("recent_memory_signals", []),
        }
        image_strategy = self._image_strategy(image_memory_refs)
        prompt_context = {
            "memory_decides_what": [x.get("summary", "") for x in recent_memory_analysis[:3]],
            "profile_decides_how": past_self_profile.get("summary", ""),
            "evidence_decides_realism": [item.get("snippet", "") for item in current_scene[:4]],
        }
        return {
            "base_profile": base_profile,
            "current_scene_evidence": current_scene[:8],
            "player_shaped_bias": player_shaped_bias,
            "image_strategy": image_strategy,
            "prompt_context": prompt_context,
        }

    def build_generation_context(
        self,
        base_profile: dict[str, Any],
        retrieval: dict[str, Any],
        fusion: dict[str, Any],
        past_self_profile: dict[str, Any],
        selected_scene: dict[str, Any],
        current_place: str,
        current_day: int,
        daily_state: dict[str, Any],
        player_letters: list[dict[str, Any]],
        image_memory_refs: list[dict[str, Any]],
        recent_memory_analysis: list[dict[str, Any]],
    ) -> dict[str, Any]:
        scene_context = {
            "id": str(selected_scene.get("id", "")).strip(),
            "name": str(selected_scene.get("name", "")).strip(),
            "scene_type": str(selected_scene.get("scene_type", "")).strip(),
            "primary_place": str(selected_scene.get("primary_place", "")).strip(),
            "secondary_places": selected_scene.get("secondary_places", []) or [],
            "summary": str(selected_scene.get("summary", "")).strip(),
            "visual_elements": selected_scene.get("visual_elements", []) or [],
            "sensory": selected_scene.get("sensory", []) or [],
            "time_hint": selected_scene.get("time_hint", {}) or {},
            "maturity": float(selected_scene.get("maturity", 0.0) or 0.0),
        }
        return {
            "text_context": {
                "current_place": current_place,
                "current_day": current_day,
                "daily_state": daily_state or {},
                "player_letters": player_letters or [],
                "recent_memory_analysis": recent_memory_analysis or [],
                "past_self_profile": past_self_profile or {},
                "base_profile": base_profile or {},
                "current_scene_evidence": retrieval.get("current_scene_evidence", []),
                "nearby_scene_evidence": retrieval.get("nearby_scene_evidence", []),
                "scene_context": scene_context,
            },
            "image_context": {
                "current_place": current_place,
                "image_memory_refs": image_memory_refs or [],
                "image_evidence": retrieval.get("image_evidence", []),
                "image_strategy": fusion.get("image_strategy", {
                    "player_image_weight": 0.0,
                    "hometown_image_evidence_weight": 0.0,
                    "hometown_text_evidence_weight": 0.0,
                    "text_weight": 1.0,
                    "mode": "empty",
                }),
                "base_profile": base_profile or {},
                "current_scene_evidence": retrieval.get("current_scene_evidence", []),
                "scene_context": scene_context,
            },
            "prompt_context": fusion.get("prompt_context", {
                "memory_decides_what": [],
                "profile_decides_how": "",
                "evidence_decides_realism": [],
            }),
            "selected_scene": scene_context,
        }

    def _image_strategy(self, image_memory_refs: list[dict[str, Any]]) -> dict[str, Any]:
        if image_memory_refs:
            return {
                "player_image_weight": 0.40,
                "hometown_image_evidence_weight": 0.35,
                "hometown_text_evidence_weight": 0.15,
                "text_weight": 0.10,
                "mode": "player_image_priority",
            }
        return {
            "player_image_weight": 0.0,
            "hometown_image_evidence_weight": 0.50,
            "hometown_text_evidence_weight": 0.30,
            "text_weight": 0.20,
            "mode": "evidence_first",
        }
