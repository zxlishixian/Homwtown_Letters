from __future__ import annotations

from typing import Any

from .evidence_cache_store import EvidenceCacheStore
from .evidence_retrieval_service import EvidenceRetrievalService


class HometownBootstrapService:
    def __init__(self, store: EvidenceCacheStore, retrieval_service: EvidenceRetrievalService) -> None:
        self.store = store
        self.retrieval_service = retrieval_service

    async def bootstrap(
        self,
        user_id: str,
        hometown_input: dict[str, Any],
        hometown_profile: dict[str, Any],
    ) -> dict[str, Any]:
        cache = self.retrieval_service.seed_cache(user_id, hometown_input, hometown_profile)
        base_profile = {
            "hometown_name": hometown_profile.get("hometownName", ""),
            "province": hometown_input.get("province", ""),
            "city": hometown_input.get("city", ""),
            "county": hometown_input.get("county", ""),
            "landmarks": hometown_profile.get("landmarks", []),
            "atmosphere": hometown_profile.get("atmosphereKeywords", []),
            "places": [item.get("name", "") for item in hometown_profile.get("placesForDailyScenes", []) if isinstance(item, dict)],
            "evidence_count": sum(len(v) for v in cache.get("scene_evidence", {}).values()),
        }
        self.store.save_json(user_id, "hometown_base_profile", base_profile)
        return base_profile
