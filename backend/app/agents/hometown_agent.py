from __future__ import annotations

import asyncio
from datetime import datetime, timezone
from typing import Any

from ..tools.extract_tool import ExtractTool
from ..tools.image_analyze_tool import ImageAnalyzeTool
from ..tools.search_tool import SearchTool
from ..tools.store_tool import StoreTool


class HometownAgent:
    def __init__(
        self,
        store_tool: StoreTool,
        search_tool: SearchTool,
        extract_tool: ExtractTool,
        image_analyze_tool: ImageAnalyzeTool,
    ) -> None:
        self.store_tool = store_tool
        self.search_tool = search_tool
        self.extract_tool = extract_tool
        self.image_analyze_tool = image_analyze_tool
        self._wake = asyncio.Event()
        self._users: set[str] = set()
        self._running = False

    def notify_bootstrap(self, user_id: str, hometown_input: dict[str, Any], hometown_profile: dict[str, Any]) -> None:
        state = self.store_tool.load_agent_state(user_id)
        state["hometown_input"] = hometown_input
        state["hometown_profile"] = hometown_profile
        self._enqueue_reason(state, "bootstrap")
        self.store_tool.save_agent_state(user_id, state)
        self._users.add(user_id)
        self._wake.set()

    def notify_memory(
        self,
        user_id: str,
        memory: dict[str, Any],
        analysis: dict[str, Any],
        hometown_profile: dict[str, Any],
        current_day: int,
        text_settings: dict[str, Any] | None = None,
    ) -> None:
        state = self.store_tool.load_agent_state(user_id)
        state["hometown_profile"] = hometown_profile
        state["current_day"] = current_day
        state["last_text_settings"] = text_settings or state.get("last_text_settings", {})
        state["last_memory"] = {"memory": memory, "analysis": analysis}
        self._enqueue_reason(state, "memory")
        self.store_tool.save_agent_state(user_id, state)
        self._users.add(user_id)
        self._wake.set()

    def notify_context(
        self,
        user_id: str,
        current_place: str,
        image_memory_refs: list[dict[str, Any]],
        recent_memory_analysis: list[dict[str, Any]],
    ) -> None:
        state = self.store_tool.load_agent_state(user_id)
        state["last_focus_place"] = current_place
        state["recent_memory_analysis"] = recent_memory_analysis
        state["player_image_refs"] = image_memory_refs
        self._enqueue_reason(state, "context")
        self.store_tool.save_agent_state(user_id, state)
        self._users.add(user_id)
        self._wake.set()

    async def run_forever(self) -> None:
        if self._running:
            return
        self._running = True
        while True:
            if not self._users:
                self._wake.clear()
                await self._wake.wait()
            for user_id in list(self._users):
                await self.step_user(user_id)
            await asyncio.sleep(1.2)

    async def step_user(self, user_id: str) -> None:
        agent_state = self.store_tool.load_agent_state(user_id)
        world = self.store_tool.load_world_state(user_id)
        plan = self._plan_round(user_id, world, agent_state)
        if not plan.get("queries"):
            return
        self.store_tool.append_agent_log(user_id, {
            "event": "agent_plan",
            "plan": plan,
        })
        results = await self.search_tool.run_plan(user_id, plan)
        cache = world.get("evidence_cache", {"base_profile": {}, "scene_evidence": {}, "image_evidence": [], "query_history": []})
        place_name = str(plan.get("place_name", "")).strip() or "故乡日常"
        cache = self.extract_tool.merge_results(cache, place_name, results)
        player_images = self.image_analyze_tool.analyze_refs(agent_state.get("player_image_refs", []))
        if player_images:
            cache.setdefault("player_shaped_bias", {})
            cache["player_shaped_bias"]["image_bias"] = player_images
        world["evidence_cache"] = cache
        self.store_tool.write_world_state(user_id, world)
        agent_state["last_plan"] = plan
        agent_state["last_run_at"] = datetime.now(timezone.utc).isoformat()
        agent_state["round_count"] = int(agent_state.get("round_count", 0)) + 1
        self._mark_cooldowns(agent_state, plan)
        self._consume_reason(agent_state, str(plan.get("trigger_reason", "")))
        self.store_tool.save_agent_state(user_id, agent_state)
        self.store_tool.append_agent_log(user_id, {
            "event": "agent_step_complete",
            "place_name": place_name,
            "result_count": len(results),
        })

    def _plan_round(self, user_id: str, world: dict[str, Any], agent_state: dict[str, Any]) -> dict[str, Any]:
        base_profile = world.get("base_profile", {})
        evidence_cache = world.get("evidence_cache", {})
        scene_evidence = evidence_cache.get("scene_evidence", {})
        hometown_profile = agent_state.get("hometown_profile", {})
        queued_reasons = agent_state.get("queued_reasons", [])
        recent_memory_analysis = agent_state.get("recent_memory_analysis", []) or []

        focus_place = str(agent_state.get("last_focus_place", "")).strip()
        if not focus_place:
            if recent_memory_analysis:
                focus_place = str((recent_memory_analysis[0] or {}).get("place_candidates", [""])) if isinstance(recent_memory_analysis[0], dict) else ""
            if isinstance(focus_place, list):
                focus_place = str(focus_place[0] if focus_place else "")
        if not focus_place:
            for item in hometown_profile.get("placesForDailyScenes", []):
                if isinstance(item, dict):
                    place_name = str(item.get("name", "")).strip()
                    if place_name and len(scene_evidence.get(place_name, [])) < 3:
                        focus_place = place_name
                        break
        if not focus_place:
            focus_place = str(base_profile.get("hometown_name", "")).strip() or "故乡日常"

        gap = self._diagnose_gap(focus_place, scene_evidence.get(focus_place, []), agent_state)
        queries = self._build_agent_queries(agent_state, base_profile, hometown_profile, focus_place, gap)
        return {
            "user_id": user_id,
            "trigger": "agent_loop",
            "trigger_reason": queued_reasons[0] if queued_reasons else "background",
            "gap": gap,
            "place_name": focus_place,
            "queries": queries[:6],
        }

    def _diagnose_gap(self, place_name: str, current_scene_evidence: list[dict[str, Any]], agent_state: dict[str, Any]) -> dict[str, Any]:
        player_images = agent_state.get("player_image_refs", [])
        if not current_scene_evidence:
            return {"kind": "missing_place_reality", "goal": f"补足{place_name}的基础真实感"}
        if len(current_scene_evidence) < 3:
            return {"kind": "thin_scene_detail", "goal": f"补足{place_name}的生活细节和视觉证据"}
        if player_images:
            return {"kind": "player_image_alignment", "goal": f"让{place_name}更接近玩家记得的画面"}
        return {"kind": "slow_refine", "goal": f"继续细化{place_name}的县城生活纹理"}

    def _build_agent_queries(
        self,
        agent_state: dict[str, Any],
        base_profile: dict[str, Any],
        hometown_profile: dict[str, Any],
        place_name: str,
        gap: dict[str, Any],
    ) -> list[dict[str, Any]]:
        county = self._strip_suffix(str(base_profile.get("county", "") or hometown_profile.get("county", "")))
        city = self._strip_suffix(str(base_profile.get("city", "") or hometown_profile.get("city", "")))
        province = self._strip_suffix(str(base_profile.get("province", "") or hometown_profile.get("province", "")))
        hometown_name = str(base_profile.get("hometown_name", "") or hometown_profile.get("hometownName", "")).strip()
        geo_guard_terms = [item for item in [province, city, county, hometown_name, place_name] if item]
        if "东江湖" in place_name or any("东江湖" in str(item.get("name", "")) for item in hometown_profile.get("placesForDailyScenes", [])):
            if "东江湖" not in geo_guard_terms:
                geo_guard_terms.append("东江湖")
        aliases = [place_name, f"{county} {place_name}".strip(), f"{city} {place_name}".strip()]
        if "湖" in place_name:
            aliases.extend([f"{county} 湖边".strip(), "东江湖"])
        if "街" in place_name:
            aliases.extend([f"{county} 老街".strip(), f"{county} 县城".strip()])
        aliases = [self._clean_query(x) for x in aliases if self._clean_query(x)]
        aliases = list(dict.fromkeys(aliases))

        gap_kind = gap.get("kind", "slow_refine")
        templates: list[str] = []
        for alias in aliases[:4]:
            templates.append(alias)
            if gap_kind == "missing_place_reality":
                templates.extend([f"{alias} 街景", f"{alias} 县城", f"{alias} 地方"])
            elif gap_kind == "thin_scene_detail":
                templates.extend([f"{alias} 小店 路口", f"{alias} 日常", f"{alias} 树影 护栏"])
            elif gap_kind == "player_image_alignment":
                templates.extend([f"{alias} 湖边 护栏 小船", f"{alias} 店铺 电线杆", f"{alias} 颜色 光线"])
            else:
                templates.extend([f"{alias} 街口", f"{alias} 生活 气息"])
        queries = []
        for text in list(dict.fromkeys([self._clean_query(x) for x in templates if self._clean_query(x)]))[:6]:
            queries.append({
                "query": text,
                "source_hint": "broad_web",
                "scope": "agent",
                "place_name": place_name,
                "geo_guard_terms": geo_guard_terms,
            })
        return queries

    def _enqueue_reason(self, state: dict[str, Any], reason: str) -> None:
        queued = state.get("queued_reasons", [])
        if reason not in queued:
            queued.append(reason)
        state["queued_reasons"] = queued[-12:]

    def _consume_reason(self, state: dict[str, Any], reason: str) -> None:
        queued = state.get("queued_reasons", [])
        if reason in queued:
            queued.remove(reason)
        state["queued_reasons"] = queued

    def _mark_cooldowns(self, state: dict[str, Any], plan: dict[str, Any]) -> None:
        cooldowns = state.get("topic_cooldowns", {})
        place = str(plan.get("place_name", "")).strip()
        if place:
            cooldowns[place] = int(cooldowns.get(place, 0)) + 1
        state["topic_cooldowns"] = cooldowns

    def _strip_suffix(self, text: str) -> str:
        value = text.strip()
        for suffix in ["省", "市", "区", "县", "州", "地区"]:
            if value.endswith(suffix):
                value = value[: -len(suffix)]
                break
        return value.strip()

    def _clean_query(self, query: str) -> str:
        return " ".join([token for token in query.split() if token]).strip()
