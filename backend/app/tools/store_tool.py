from __future__ import annotations

from typing import Any

from ..services.evidence_cache_store import EvidenceCacheStore
from ..services.evidence_retrieval_service import EvidenceRetrievalService


class StoreTool:
    def __init__(self, store: EvidenceCacheStore) -> None:
        self.store = store
        self._retrieval_service = EvidenceRetrievalService(store)

    def load_agent_state(self, user_id: str) -> dict[str, Any]:
        return self.store.load_json(
            user_id,
            "agent_state",
            {
                "queued_reasons": [],
                "last_plan": {},
                "last_run_at": "",
                "topic_cooldowns": {},
                "round_count": 0,
                "last_text_settings": {},
                "last_focus_place": "",
            },
        )

    def save_agent_state(self, user_id: str, state: dict[str, Any]) -> None:
        self.store.save_json(user_id, "agent_state", state)

    def load_world_state(self, user_id: str) -> dict[str, Any]:
        profile_timeline = self.store.load_json(user_id, "profile_timeline", [])
        past_self_profile = self.store.load_json(user_id, "past_self_profile", {})
        if not past_self_profile and profile_timeline:
            past_self_profile = profile_timeline[-1].get("profile", {})
        if isinstance(past_self_profile, dict):
            past_self_profile.setdefault("recent_place_signals", [])
            past_self_profile.setdefault("emerging_places", [])
        return {
            "base_profile": self.store.load_json(user_id, "hometown_base_profile", {}),
            "evidence_cache": self.store.load_json(user_id, "evidence_cache", {"base_profile": {}, "scene_evidence": {}, "real_web_evidence": {}, "fallback_geo_hints": {}, "image_evidence": [], "query_history": []}),
            "memory_ledger": self.store.load_json(user_id, "memory_ledger", []),
            "past_self_profile": past_self_profile,
            "profile_timeline": profile_timeline,
        }

    def write_world_state(self, user_id: str, world: dict[str, Any]) -> None:
        if "evidence_cache" in world:
            self.store.save_json(user_id, "evidence_cache", self._retrieval_service.sanitize_cache(world["evidence_cache"]))
        if "past_self_profile" in world and isinstance(world["past_self_profile"], dict) and world["past_self_profile"]:
            self.store.save_json(user_id, "past_self_profile", world["past_self_profile"])

    def load_scene_library(self, user_id: str) -> dict[str, Any]:
        return self.store.load_json(
            user_id,
            "scene_library",
            {
                "version": "scene_library_v1",
                "updated_at": "",
                "scenes": [],
            },
        )

    def save_scene_library(self, user_id: str, data: dict[str, Any]) -> None:
        self.store.save_json(user_id, "scene_library", data)

    def load_world_events(self, user_id: str) -> list[dict[str, Any]]:
        return self.store.load_json(user_id, "world_events", [])

    def save_world_events(self, user_id: str, data: list[dict[str, Any]]) -> None:
        self.store.save_json(user_id, "world_events", data)

    def load_exploration_state(self, user_id: str) -> dict[str, Any]:
        return self.store.load_json(
            user_id,
            "exploration_state",
            {
                "unknown_place_candidates": [],
                "active_tasks": [],
                "recent_results": [],
            },
        )

    def save_exploration_state(self, user_id: str, data: dict[str, Any]) -> None:
        self.store.save_json(user_id, "exploration_state", data)

    def load_world_model(self, user_id: str) -> dict[str, Any]:
        return self.store.load_json(
            user_id,
            "world_model",
            {
                "place_nodes": [],
                "scene_nodes": [],
                "meta": {"version": "phase_b_v1"},
            },
        )

    def save_world_model(self, user_id: str, data: dict[str, Any]) -> None:
        self.store.save_json(user_id, "world_model", data)

    def append_agent_log(self, user_id: str, entry: dict[str, Any]) -> None:
        self.store.append_log(user_id, "agent_log", entry)
