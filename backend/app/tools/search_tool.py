from __future__ import annotations

from typing import Any

from ..services.evidence_retrieval_service import EvidenceRetrievalService


class SearchTool:
    def __init__(self, retrieval_service: EvidenceRetrievalService) -> None:
        self.retrieval_service = retrieval_service

    async def run_plan(self, user_id: str, plan: dict[str, Any]) -> list[dict[str, Any]]:
        queries = plan.get("queries", [])
        trigger = str(plan.get("trigger", "agent"))
        if not isinstance(queries, list) or not queries:
            return []
        return await self.retrieval_service._run_queries(user_id, queries, trigger=trigger)

