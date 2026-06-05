from __future__ import annotations

import asyncio
from datetime import datetime, timezone
from typing import Any

from ..tools.extract_tool import ExtractTool
from ..tools.image_analyze_tool import ImageAnalyzeTool
from ..tools.search_tool import SearchTool
from ..tools.store_tool import StoreTool
from ..services.scene_library_service import SceneLibraryService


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
        self.scene_library_service = SceneLibraryService(store_tool)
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

    async def process_exploration_tasks(self, user_id: str) -> dict[str, Any]:
        exploration_state = self.store_tool.load_exploration_state(user_id)
        tasks = exploration_state.get("active_tasks", [])
        task_index = -1
        task: dict[str, Any] = {}
        for index, item in enumerate(tasks):
            if not isinstance(item, dict):
                continue
            if str(item.get("status", "")).strip() == "pending":
                task_index = index
                task = dict(item)
                break
        if task_index < 0 or not task:
            return {}

        task["attempt_count"] = int(task.get("attempt_count", 0)) + 1
        task["status"] = "running"
        tasks[task_index] = task
        exploration_state["active_tasks"] = tasks
        self.store_tool.save_exploration_state(user_id, exploration_state)

        queries = self._build_exploration_queries(task)
        results: list[dict[str, Any]] = []
        if queries:
            results = await self.search_tool.run_plan(user_id, {
                "trigger": "exploration_task",
                "place_name": str(task.get("target", "")).strip() or "未知地点",
                "queries": queries,
            })
        quality = self._score_results(results)
        status = "empty"
        if quality >= 0.4:
            status = "success"
        elif quality > 0.0:
            status = "weak"

        recent_results = exploration_state.get("recent_results", [])
        recent_results.insert(0, {
            "task_id": str(task.get("id", "")),
            "target": str(task.get("target", "")),
            "type": str(task.get("type", "")),
            "status": status,
            "source": "web",
            "confidence": 0.6,
            "quality": round(quality, 4),
            "result_count": len(results),
            "queries": [str(item.get("query", "")).strip() for item in queries],
            "result": self._summarize_exploration_results(results),
        })
        exploration_state["recent_results"] = recent_results[:20]

        if results:
            world = self.store_tool.load_world_state(user_id)
            profile = dict(world.get("past_self_profile", {}) or {})
            self._boost_recent_place_signal(profile, str(task.get("target", "")).strip(), 0.12)
            world["past_self_profile"] = profile
            self.store_tool.write_world_state(user_id, world)
            self._write_place_node_from_task(user_id, task)
            library = self.store_tool.load_scene_library(user_id)
            visuals = self._visual_elements_from_results(results)
            if visuals:
                library = self.scene_library_service.enrich_scene_visuals(user_id, library, str(task.get("target", "")).strip(), visuals)
                self.store_tool.save_scene_library(user_id, library)

        should_complete = bool(results) or int(task.get("attempt_count", 0)) >= 2
        task["status"] = "completed" if should_complete else "pending"
        tasks[task_index] = task
        exploration_state["active_tasks"] = [
            item for item in tasks
            if not (isinstance(item, dict) and str(item.get("status", "")).strip() == "completed")
        ][:3]
        self.store_tool.save_exploration_state(user_id, exploration_state)
        self.store_tool.append_agent_log(user_id, {
            "event": "exploration_task_complete",
            "task": task,
            "result_count": len(results),
        })
        return {"task": task, "result_count": len(results)}

    def _plan_round(self, user_id: str, world: dict[str, Any], agent_state: dict[str, Any]) -> dict[str, Any]:
        base_profile = world.get("base_profile", {})
        evidence_cache = world.get("evidence_cache", {})
        scene_evidence = evidence_cache.get("scene_evidence", {})
        real_web_evidence = evidence_cache.get("real_web_evidence", {})
        hometown_profile = agent_state.get("hometown_profile", {})
        past_self_profile = world.get("past_self_profile", {}) or {}
        queued_reasons = agent_state.get("queued_reasons", [])
        recent_memory_analysis = agent_state.get("recent_memory_analysis", []) or []
        candidates = self._candidate_places(base_profile, hometown_profile, past_self_profile, evidence_cache, agent_state, recent_memory_analysis)
        focus_scores = [
            self._compute_focus_score(place_name, agent_state, past_self_profile, evidence_cache)
            for place_name in candidates
        ]
        focus_scores.sort(key=lambda item: item["score"], reverse=True)
        focus_place = str(agent_state.get("last_focus_place", "")).strip()
        if focus_scores:
            top_choice = focus_scores[0]
            if focus_place and focus_place != top_choice["place_name"]:
                current_score = next((item for item in focus_scores if item["place_name"] == focus_place), None)
                current_total = float(current_score["score"]) if current_score else 0.0
                top_total = float(top_choice["score"])
                current_total += self._stability_bonus(focus_place, scene_evidence, real_web_evidence)
                if current_total >= top_total - 0.18:
                    focus_place = focus_place
                else:
                    focus_place = str(top_choice["place_name"]).strip()
            else:
                focus_place = str(top_choice["place_name"]).strip()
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
            "candidate_places": [item["place_name"] for item in focus_scores[:8]],
            "focus_scores": focus_scores[:8],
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
        last_place = str(state.get("last_selected_place", "")).strip()
        if place:
            if place == last_place:
                state["selection_streak_count"] = int(state.get("selection_streak_count", 0)) + 1
            else:
                state["last_selected_place"] = place
                state["selection_streak_count"] = 1

    def _candidate_places(
        self,
        base_profile: dict[str, Any],
        hometown_profile: dict[str, Any],
        past_self_profile: dict[str, Any],
        evidence_cache: dict[str, Any],
        agent_state: dict[str, Any],
        recent_memory_analysis: list[dict[str, Any]],
    ) -> list[str]:
        candidates: list[str] = []
        seen: set[str] = set()

        def add(place: str) -> None:
            clean = str(place).strip()
            if not clean or clean in seen:
                return
            seen.add(clean)
            candidates.append(clean)

        add(str(agent_state.get("last_focus_place", "")).strip())
        for item in recent_memory_analysis[:3]:
            if not isinstance(item, dict):
                continue
            for place in item.get("place_candidates", [])[:3]:
                add(str(place))
        for item in past_self_profile.get("recent_place_signals", [])[:6]:
            if isinstance(item, dict):
                add(str(item.get("name", "")))
        for item in past_self_profile.get("emerging_places", [])[:6]:
            if isinstance(item, dict):
                add(str(item.get("name", "")))
        for item in past_self_profile.get("latent_place_affinities", [])[:5]:
            if isinstance(item, dict):
                add(str(item.get("name", "")))
        for item in hometown_profile.get("placesForDailyScenes", [])[:8]:
            if isinstance(item, dict):
                add(str(item.get("name", "")))
        for place in list((evidence_cache.get("scene_evidence", {}) or {}).keys())[:8]:
            add(str(place))
        add(str(base_profile.get("hometown_name", "")).strip() or "故乡日常")
        specific_places = [place for place in candidates if not self._is_broad_geo_name(place, {"hometown_profile": hometown_profile})]
        if specific_places:
            return specific_places
        return candidates

    def _compute_focus_score(
        self,
        place_name: str,
        state: dict[str, Any],
        profile: dict[str, Any],
        cache: dict[str, Any],
    ) -> dict[str, Any]:
        recent_score = self._score_from_profile_list(place_name, profile.get("recent_place_signals", []))
        emerging_score = self._score_from_profile_list(place_name, profile.get("emerging_places", []))
        latent_score = self._score_from_profile_list(place_name, profile.get("latent_place_affinities", []))
        scene_count = len((cache.get("scene_evidence", {}) or {}).get(place_name, []) or [])
        real_count = len((cache.get("real_web_evidence", {}) or {}).get(place_name, []) or [])
        evidence_gap_score = self._evidence_gap_score(scene_count, real_count)
        recent_memory_boost = min(0.16, recent_score * 0.10 + emerging_score * 0.08)
        latent_affinity_score = min(0.22, latent_score * 0.22)
        neglect_bonus = self._neglect_bonus(place_name, state)
        broad_geo_penalty = 0.18 if self._is_broad_geo_name(place_name, state) else 0.0
        streak_penalty = self._selection_streak_penalty(place_name, state)
        score = evidence_gap_score + recent_memory_boost + latent_affinity_score + neglect_bonus - broad_geo_penalty - streak_penalty
        return {
            "place_name": place_name,
            "score": round(score, 4),
            "evidence_gap_score": round(evidence_gap_score, 4),
            "recent_memory_boost": round(recent_memory_boost, 4),
            "latent_affinity_score": round(latent_affinity_score, 4),
            "neglect_bonus": round(neglect_bonus, 4),
            "broad_geo_penalty": round(broad_geo_penalty, 4),
            "selection_streak_penalty": round(streak_penalty, 4),
            "scene_count": scene_count,
            "real_web_count": real_count,
        }

    def _score_from_profile_list(self, place_name: str, items: list[dict[str, Any]]) -> float:
        place_token = self._place_token(place_name)
        best = 0.0
        for item in items:
            if not isinstance(item, dict):
                continue
            name = str(item.get("name", "")).strip()
            if not name:
                continue
            if name == place_name or self._place_token(name) == place_token:
                best = max(best, float(item.get("score", 0.0)))
        return best

    def _evidence_gap_score(self, scene_count: int, real_count: int) -> float:
        total = scene_count + real_count
        if total <= 0:
            return 0.18
        if total <= 2:
            return 0.12
        if total <= 4:
            return 0.07
        if total <= 6:
            return 0.03
        return 0.0

    def _neglect_bonus(self, place_name: str, state: dict[str, Any]) -> float:
        counts = state.get("topic_cooldowns", {}) or {}
        seen_count = int(counts.get(place_name, 0))
        if seen_count <= 0:
            return 0.07
        if seen_count == 1:
            return 0.04
        if seen_count == 2:
            return 0.02
        return 0.0

    def _stability_bonus(
        self,
        place_name: str,
        scene_evidence: dict[str, list[dict[str, Any]]],
        real_web_evidence: dict[str, list[dict[str, Any]]],
    ) -> float:
        scene_count = len(scene_evidence.get(place_name, []) or [])
        real_count = len(real_web_evidence.get(place_name, []) or [])
        if scene_count + real_count < 4:
            return 0.14
        return 0.06

    def _selection_streak_penalty(self, place_name: str, state: dict[str, Any]) -> float:
        last_place = str(state.get("last_selected_place", "")).strip()
        streak_count = int(state.get("selection_streak_count", 0))
        if not place_name or place_name != last_place:
            return 0.0
        if streak_count >= 3:
            return 0.08
        if streak_count >= 2:
            return 0.04
        return 0.0

    def _is_broad_geo_name(self, place_name: str, state: dict[str, Any]) -> bool:
        clean = str(place_name).strip()
        if not clean:
            return False
        lower = clean.lower()
        hometown = state.get("hometown_profile", {}) or {}
        broad_names = {
            str(hometown.get("province", "")).strip(),
            str(hometown.get("city", "")).strip(),
            str(hometown.get("county", "")).strip(),
            str(hometown.get("hometownName", "")).strip(),
        }
        if clean in broad_names:
            return True
        if lower.endswith((" city", " county", " province")):
            return True
        return clean.endswith(("省", "市", "区", "县")) and len(clean) <= 4

    def _strip_suffix(self, text: str) -> str:
        value = text.strip()
        for suffix in ["省", "市", "区", "县", "州", "地区"]:
            if value.endswith(suffix):
                value = value[: -len(suffix)]
                break
        return value.strip()

    def _clean_query(self, query: str) -> str:
        return " ".join([token for token in query.split() if token]).strip()

    def _place_token(self, place: str) -> str:
        token = str(place).strip().lower().replace(" ", "")
        for suffix in ["省", "市", "区", "县", "镇", "街道"]:
            if token.endswith(suffix):
                token = token[: -len(suffix)]
        return token

    def _build_exploration_queries(self, task: dict[str, Any]) -> list[dict[str, Any]]:
        target = str(task.get("target", "")).strip()
        task_type = str(task.get("type", "")).strip()
        if not target or task_type not in {"verify_place", "enrich_scene"}:
            return []
        if task_type == "verify_place":
            texts = [f"{target} 资兴", f"资兴 {target}", f"{target} 地点"]
        else:
            texts = [f"{target} 场景 细节", f"{target} 附近 有什么"]
        return [{
            "query": text,
            "source_hint": "broad_web",
            "scope": "exploration",
            "place_name": target,
            "geo_guard_terms": [target],
        } for text in texts]

    def _summarize_exploration_results(self, results: list[dict[str, Any]]) -> str:
        snippets: list[str] = []
        for item in results[:3]:
            if not isinstance(item, dict):
                continue
            text = str(item.get("snippet", "") or item.get("summary", "") or item.get("title", "")).strip()
            if text:
                snippets.append(text[:80])
        return " / ".join(snippets)

    def _score_results(self, results: list[dict[str, Any]]) -> float:
        if not results:
            return 0.0
        score = 0.0
        for item in results:
            if not isinstance(item, dict):
                continue
            text = str(item.get("content", "") or item.get("snippet", "") or item.get("summary", "") or "")
            if len(text) > 30:
                score += 0.3
            if any(token in text for token in ["桥", "湖", "街", "风", "水"]):
                score += 0.3
        return min(score, 1.0)

    def _boost_recent_place_signal(self, profile: dict[str, Any], place_name: str, boost: float) -> None:
        if not place_name:
            return
        items = list(profile.get("recent_place_signals", []) or [])
        place_token = self._place_token(place_name)
        for item in items:
            if not isinstance(item, dict):
                continue
            name = str(item.get("name", "")).strip()
            if not name:
                continue
            if name == place_name or self._place_token(name) == place_token:
                item["score"] = round(float(item.get("score", 0.0)) + boost, 4)
                item["support_count"] = int(item.get("support_count", 0)) + 1
                profile["recent_place_signals"] = items[:8]
                return
        items.insert(0, {
            "name": place_name,
            "score": round(boost, 4),
            "first_seen_day": 0,
            "last_seen_day": 0,
            "support_count": 1,
        })
        profile["recent_place_signals"] = items[:8]

    def _visual_elements_from_results(self, results: list[dict[str, Any]]) -> list[str]:
        visual_map = {
            "护栏": "护栏",
            "桥": "桥",
            "吊桥": "吊桥",
            "桥索": "桥索",
            "水面": "水面",
            "湖面": "水面",
            "风": "风",
            "大坝": "大坝",
            "校门": "校门",
            "小店": "小店",
            "招牌": "招牌",
            "摊位": "摊位",
            "街道": "街道",
            "小潭": "小潭",
            "小路": "小路",
            "树影": "树影",
        }
        found: list[str] = []
        for item in results[:6]:
            if not isinstance(item, dict):
                continue
            haystack = " ".join([
                str(item.get("title", "")),
                str(item.get("snippet", "")),
                str(item.get("summary", "")),
            ])
            for token, label in visual_map.items():
                if token in haystack and label not in found:
                    found.append(label)
        return found[:6]

    def _write_place_node_from_task(self, user_id: str, task: dict[str, Any]) -> None:
        target = str(task.get("target", "")).strip()
        if not target:
            return
        world = self.store_tool.load_world_model(user_id)
        place_nodes = world.get("place_nodes", [])
        existing_index = -1
        for index, node in enumerate(place_nodes):
            if not isinstance(node, dict):
                continue
            if str(node.get("name", "")).strip() == target:
                existing_index = index
                break
        source_event_id = str(task.get("source_event_id", "")).strip()
        event_ref = self._world_event_ref(user_id, source_event_id)
        priority_boost = 0.2 if str(event_ref.get("type", "")).strip() == "unknown_place_event" else 0.0
        now = datetime.now(timezone.utc).isoformat()
        if existing_index < 0:
            if len(place_nodes) >= 50:
                return
            place_nodes.append({
                "name": target,
                "aliases": self._initial_aliases_for_place(target),
                "status": "candidate",
                "confidence": 0.4 if str(task.get("type", "")).strip() == "verify_place" else 0.05,
                "player_priority": min(1.0, 0.8 + priority_boost if priority_boost > 0.0 else 0.2),
                "source_refs": [ref for ref in [source_event_id, str(event_ref.get("payload", {}).get("letter_id", "")).strip()] if ref],
                "last_updated": now,
            })
        else:
            node = dict(place_nodes[existing_index])
            base_confidence = float(node.get("confidence", 0.0) or 0.0)
            if str(task.get("type", "")).strip() == "verify_place":
                node["confidence"] = min(1.0, base_confidence + 0.1)
            else:
                node["confidence"] = min(1.0, base_confidence + 0.05)
            node["player_priority"] = min(1.0, float(node.get("player_priority", 0.0) or 0.0) + priority_boost)
            refs = [str(x).strip() for x in node.get("source_refs", []) if str(x).strip()]
            for ref in [source_event_id, str(event_ref.get("payload", {}).get("letter_id", "")).strip()]:
                if ref and ref not in refs:
                    refs.append(ref)
            node["source_refs"] = refs[:12]
            aliases = [str(x).strip() for x in node.get("aliases", []) if str(x).strip()]
            for alias in self._initial_aliases_for_place(target):
                if alias and alias not in aliases:
                    aliases.append(alias)
            node["aliases"] = aliases[:8]
            node["last_updated"] = now
            place_nodes[existing_index] = node
        world["place_nodes"] = place_nodes[:50]
        meta = world.get("meta", {})
        if not isinstance(meta, dict):
            meta = {}
        meta["version"] = "phase_b_v1"
        world["meta"] = meta
        self.store_tool.save_world_model(user_id, world)

    def _world_event_ref(self, user_id: str, event_id: str) -> dict[str, Any]:
        if not event_id:
            return {}
        for event in self.store_tool.load_world_events(user_id):
            if not isinstance(event, dict):
                continue
            if str(event.get("id", "")).strip() == event_id:
                return event
        return {}

    def _initial_aliases_for_place(self, target: str) -> list[str]:
        aliases: list[str] = []
        clean = str(target).strip()
        if not clean:
            return aliases
        aliases.append(clean)
        shorthand = clean
        for suffix in ["南段", "北段", "东段", "西段"]:
            shorthand = shorthand.replace(suffix, "")
        if shorthand and shorthand not in aliases:
            aliases.append(shorthand)
        if "东江吊桥" in clean and "吊桥" not in aliases:
            aliases.append("吊桥")
        return aliases[:6]
