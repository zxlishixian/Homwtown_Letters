from __future__ import annotations

import hashlib
import random
from datetime import datetime, timezone
from typing import Any

from ..tools.store_tool import StoreTool


SCENE_TYPE_ENUM = [
    "street_after_school",
    "street_food",
    "school_gate",
    "lakeside",
    "lakeside_dam",
    "bridge_roadside",
    "path_to_pond",
    "residential_alley",
    "market",
]


class SceneLibraryService:
    def __init__(self, store_tool: StoreTool) -> None:
        self.store_tool = store_tool

    def empty_library(self) -> dict[str, Any]:
        return {
            "version": "scene_library_v1",
            "updated_at": "",
            "scenes": [],
        }

    def update_from_memory(
        self,
        user_id: str,
        memory: dict[str, Any],
        analysis: dict[str, Any],
        evidence_cache: dict[str, Any],
        profile: dict[str, Any],
        current_day: int,
        hometown_profile: dict[str, Any] | None = None,
    ) -> dict[str, Any]:
        library = self.store_tool.load_scene_library(user_id)
        library = self._repair_library_aliases(library)
        candidate = self._build_scene_candidate(memory, analysis, evidence_cache, profile, current_day, hometown_profile or {})
        if not candidate:
            return library

        scenes = list(library.get("scenes", []))
        scene_index = self._find_scene_index(scenes, candidate)
        if scene_index >= 0:
            scenes[scene_index] = self._merge_scene(scenes[scene_index], candidate)
        else:
            scenes.append(candidate)
        scenes = scenes[:24]
        library["scenes"] = scenes
        library["updated_at"] = datetime.now(timezone.utc).isoformat()
        self.store_tool.save_scene_library(user_id, library)
        return library

    def rebuild_from_ledger(
        self,
        user_id: str,
        memory_ledger: list[dict[str, Any]],
        evidence_cache: dict[str, Any],
        profile: dict[str, Any],
        hometown_profile: dict[str, Any] | None = None,
    ) -> dict[str, Any]:
        library = self.empty_library()
        scenes: list[dict[str, Any]] = []
        hometown_profile = hometown_profile or {}
        for entry in memory_ledger:
            if not isinstance(entry, dict):
                continue
            memory = {
                "id": entry.get("memory_id", ""),
                "text": entry.get("text", ""),
                "day_recorded": entry.get("day_recorded", 0),
            }
            analysis = entry.get("analysis", {})
            candidate = self._build_scene_candidate(
                memory,
                analysis if isinstance(analysis, dict) else {},
                evidence_cache,
                profile,
                int(entry.get("day_recorded", 0) or 0),
                hometown_profile,
            )
            if not candidate:
                continue
            scene_index = self._find_scene_index(scenes, candidate)
            if scene_index >= 0:
                scenes[scene_index] = self._merge_scene(scenes[scene_index], candidate)
            else:
                scenes.append(candidate)
        scenes.sort(key=lambda item: (float(item.get("maturity", 0.0)), int(item.get("support_count", 0))), reverse=True)
        library["scenes"] = scenes[:24]
        library = self._repair_library_aliases(library)
        library["updated_at"] = datetime.now(timezone.utc).isoformat()
        self.store_tool.save_scene_library(user_id, library)
        return library

    def select_scene(
        self,
        library: dict[str, Any],
        current_day: int,
        recent_memory_analysis: list[dict[str, Any]],
        current_place: str = "",
        pending_intent: dict[str, Any] | None = None,
        letter_signals: list[dict[str, Any]] | None = None,
    ) -> dict[str, Any]:
        scenes = [scene for scene in library.get("scenes", []) if isinstance(scene, dict)]
        if not scenes:
            scenes = []

        pending_intent = pending_intent or {}
        letter_signals = letter_signals or []
        intent_target = self._intent_target(pending_intent, letter_signals)
        intent_token = self._place_token(intent_target) if intent_target else ""
        is_new_place = bool(pending_intent.get("is_new_place", False)) or self._signal_is_new_place(intent_target, letter_signals)
        if intent_target and is_new_place and not self._library_has_intent_match(scenes, intent_target, intent_token):
            fallback_scene = self._intent_fallback_scene(intent_target)
            if fallback_scene:
                scenes.append(fallback_scene)

        scored: list[dict[str, Any]] = []
        memory_places = self._recent_memory_places(recent_memory_analysis)
        for scene in scenes:
            maturity = float(scene.get("maturity", 0.0))
            if maturity <= 0.0:
                continue
            score = random.uniform(0.25, 0.65)
            score += min(0.22, maturity * 0.25)
            if self._scene_matches_memory(scene, memory_places):
                score += 0.18
            if current_place and self._scene_matches_place(scene, current_place):
                score += 0.08
            intent_bias = self._scene_intent_bias(scene, intent_target, intent_token)
            score += intent_bias
            cooldown_penalty = self._scene_cooldown_penalty(scene, current_day)
            score -= cooldown_penalty
            scored.append({
                "scene": scene,
                "score": round(score, 4),
                "cooldown_penalty": round(cooldown_penalty, 4),
                "intent_bias": round(intent_bias, 4),
            })

        if not scored:
            return {}
        scored.sort(key=lambda item: item["score"], reverse=True)
        top_pool = scored[: min(5, len(scored))]
        selected = random.choice(top_pool)
        scene = dict(selected["scene"])
        scene["_selection_score"] = selected["score"]
        scene["_cooldown_penalty"] = selected["cooldown_penalty"]
        scene["_intent_bias"] = selected["intent_bias"]
        return scene

    def enrich_scene_visuals(
        self,
        user_id: str,
        library: dict[str, Any],
        target: str,
        visual_elements: list[str],
    ) -> dict[str, Any]:
        library = self._repair_library_aliases(library)
        if not target or not visual_elements:
            return library
        scenes = list(library.get("scenes", []))
        target_token = self._place_token(target)
        changed = False
        for index, scene in enumerate(scenes):
            if not isinstance(scene, dict):
                continue
            places = [
                str(scene.get("scene_anchor", "")).strip(),
                str(scene.get("primary_place", "")).strip(),
                *[str(x).strip() for x in scene.get("secondary_places", [])],
            ]
            if not any(place and (place == target or self._place_token(place) == target_token or target in place or place in target) for place in places):
                continue
            existing = [str(x).strip() for x in scene.get("visual_elements", []) if str(x).strip()]
            filtered_visuals = self._filter_visual_elements_for_anchor(
                visual_elements,
                str(scene.get("scene_anchor", "")).strip(),
                str(scene.get("scene_type", "")).strip(),
                "",
            )
            for item in filtered_visuals:
                clean = str(item).strip()
                if clean and clean not in existing:
                    existing.append(clean)
            scene["visual_elements"] = existing[:10]
            if len(scene["visual_elements"]) >= 5:
                try:
                    maturity = float(scene.get("maturity", 0.0))
                    scene["maturity"] = min(1.0, maturity + 0.08)
                except Exception:
                    scene["maturity"] = 0.2
            self._sync_scene_node(
                user_id,
                str(scene.get("scene_anchor", "")).strip(),
                str(scene.get("scene_type", "")).strip(),
                str(scene.get("summary", "")).strip(),
                [str(x).strip() for x in scene.get("visual_elements", []) if str(x).strip()],
                [str(scene.get("primary_place", "")).strip()] + [str(x).strip() for x in scene.get("secondary_places", []) if str(x).strip()],
                float(scene.get("maturity", 0.0) or 0.0),
            )
            scenes[index] = scene
            changed = True
        if changed:
            library["scenes"] = scenes
            library["updated_at"] = datetime.now(timezone.utc).isoformat()
        return library

    def _sync_scene_node(
        self,
        user_id: str,
        scene_anchor: str,
        scene_type: str,
        summary: str,
        visual_elements: list[str],
        related_places: list[str],
        maturity: float,
    ) -> None:
        if not scene_anchor:
            return
        world = self.store_tool.load_world_model(user_id)
        scene_nodes = world.get("scene_nodes", [])
        existing_index = -1
        for index, node in enumerate(scene_nodes):
            if not isinstance(node, dict):
                continue
            if str(node.get("scene_anchor", "")).strip() == scene_anchor:
                existing_index = index
                break
        now = datetime.now(timezone.utc).isoformat()
        if existing_index < 0:
            if len(scene_nodes) >= 80:
                return
            scene_nodes.append({
                "scene_anchor": scene_anchor,
                "scene_type": scene_type,
                "summary": summary,
                "maturity": maturity,
                "related_places": list(dict.fromkeys([place for place in related_places if place])),
                "visual_elements": visual_elements[:10],
                "last_updated": now,
            })
        else:
            node = dict(scene_nodes[existing_index])
            existing_visuals = [str(x).strip() for x in node.get("visual_elements", []) if str(x).strip()]
            for item in visual_elements:
                if item and item not in existing_visuals:
                    existing_visuals.append(item)
            node["visual_elements"] = existing_visuals[:10]
            node["maturity"] = max(float(node.get("maturity", 0.0) or 0.0), maturity)
            existing_places = [str(x).strip() for x in node.get("related_places", []) if str(x).strip()]
            for place in related_places:
                if place and place not in existing_places:
                    existing_places.append(place)
            node["related_places"] = existing_places[:8]
            node["last_updated"] = now
            scene_nodes[existing_index] = node
        world["scene_nodes"] = scene_nodes[:80]
        meta = world.get("meta", {})
        if not isinstance(meta, dict):
            meta = {}
        meta["version"] = "phase_b_v1"
        world["meta"] = meta
        self.store_tool.save_world_model(user_id, world)

    def _intent_target(self, pending_intent: dict[str, Any], letter_signals: list[dict[str, Any]]) -> str:
        if isinstance(pending_intent, dict) and str(pending_intent.get("status", "")).strip() == "pending":
            target = str(pending_intent.get("target", "")).strip()
            if target:
                return target
        for signal in letter_signals[:3]:
            if not isinstance(signal, dict):
                continue
            if str(signal.get("status", "")).strip() not in {"active", "pending", ""}:
                continue
            places = signal.get("places", [])
            if isinstance(places, list):
                for place in places:
                    target = str(place).strip()
                    if target:
                        return target
        return ""

    def _signal_is_new_place(self, intent_target: str, letter_signals: list[dict[str, Any]]) -> bool:
        if not intent_target:
            return False
        for signal in letter_signals[:3]:
            if not isinstance(signal, dict):
                continue
            places = signal.get("places", [])
            if not isinstance(places, list):
                continue
            if intent_target in [str(x).strip() for x in places]:
                return bool(signal.get("is_new_place", False))
        return False

    def _library_has_intent_match(self, scenes: list[dict[str, Any]], intent_target: str, intent_token: str) -> bool:
        for scene in scenes:
            anchor = str(scene.get("scene_anchor", "")).strip()
            primary_place = str(scene.get("primary_place", "")).strip()
            secondary_places = [str(x).strip() for x in scene.get("secondary_places", [])]
            for place in [anchor, primary_place] + secondary_places:
                if not place:
                    continue
                if place == intent_target:
                    return True
                if intent_target in place or place in intent_target:
                    return True
                if self._place_token(place) == intent_token:
                    return True
        return False

    def _scene_intent_bias(self, scene: dict[str, Any], intent_target: str, intent_token: str) -> float:
        if not intent_target:
            return 0.0
        anchor = str(scene.get("scene_anchor", "")).strip()
        primary_place = str(scene.get("primary_place", "")).strip()
        secondary_places = [str(x).strip() for x in scene.get("secondary_places", [])]
        places = [anchor, primary_place] + secondary_places
        scene_type = str(scene.get("scene_type", "")).strip()
        if any(intent_target == item for item in places if item):
            return 0.34
        if any(intent_target in item or item in intent_target for item in places if item):
            return 0.26
        if any(self._place_token(item) == intent_token for item in places if item):
            return 0.24
        if scene_type == self._scene_type_for_target(intent_target):
            return 0.1
        return 0.0

    def _intent_fallback_scene(self, intent_target: str) -> dict[str, Any]:
        scene_type = self._scene_type_for_target(intent_target)
        visuals = self._fallback_visuals(intent_target, scene_type, self._fallback_visuals_for_target(intent_target, scene_type))
        sensory = self._fallback_sensory_for_target(intent_target, scene_type)
        scene_anchor = intent_target
        summary = self._fallback_summary(intent_target, scene_type, visuals, sensory)
        return {
            "id": self._build_scene_id(intent_target, scene_type, visuals),
            "scene_anchor": scene_anchor,
            "scene_signature": self._build_scene_signature(scene_anchor, scene_type, visuals),
            "name": self._build_name(scene_type, intent_target, []),
            "scene_type": scene_type,
            "primary_place": intent_target,
            "secondary_places": [],
            "summary": summary,
            "visual_elements": visuals[:6],
            "sensory": sensory,
            "time_hint": {"time_of_day": "", "season": "", "weather": ""},
            "source_memories": [],
            "source_evidence": [],
            "support_count": 1,
            "maturity": 0.1,
            "last_visited_day": 0,
            "is_generated": True,
        }

    def _scene_type_for_target(self, target: str) -> str:
        text = str(target).strip()
        if "吊桥" in text or "桥" in text:
            return "bridge_roadside"
        if "大坝" in text or "坝" in text:
            return "lakeside_dam"
        if "校门" in text:
            return "school_gate"
        if "小潭" in text or "寒溪" in text:
            return "path_to_pond"
        if "街" in text or "小店" in text:
            return "street_food"
        if "湖" in text or "水" in text:
            return "lakeside"
        return "generic"

    def _anchor_visual(self, target: str, scene_type: str) -> str:
        if scene_type == "bridge_roadside":
            return "桥"
        if scene_type == "lakeside_dam":
            return "大坝"
        if scene_type == "school_gate":
            return "校门"
        if scene_type == "path_to_pond":
            return "小潭"
        if scene_type == "street_food":
            return "小店"
        if scene_type == "lakeside":
            return "湖边"
        return target

    def _fallback_visuals_for_target(self, target: str, scene_type: str) -> list[str]:
        if scene_type == "bridge_roadside":
            if "吊桥" in target:
                return ["吊桥", "桥索", "水面", "风"]
            return ["桥", "路边", "风"]
        if scene_type == "lakeside_dam":
            return ["大坝", "护栏", "水面", "风"]
        if scene_type == "school_gate":
            return ["校门", "街道", "围墙", "人流"]
        if scene_type == "path_to_pond":
            return ["小潭", "小路", "树影", "水边"]
        if scene_type == "street_food":
            return ["小店", "招牌", "街道", "摊位"]
        if scene_type == "lakeside":
            return ["湖边", "水面", "风"]
        if scene_type == "generic":
            return ["路边", "风", self._anchor_visual(target, scene_type)]
        return [self._anchor_visual(target, scene_type), "路边", "风"]

    def _fallback_sensory_for_target(self, target: str, scene_type: str) -> list[str]:
        if scene_type in {"bridge_roadside", "lakeside_dam", "lakeside"}:
            return ["风大", "水声"]
        if scene_type == "path_to_pond":
            return ["水很凉", "安静"]
        if scene_type in {"street_food", "market"}:
            return ["热闹", "食物气味"]
        if scene_type in {"school_gate", "street_after_school"}:
            return ["放学人声", "热闹"]
        return []

    def _fallback_summary(self, target: str, scene_type: str, visuals: list[str], sensory: list[str]) -> str:
        if scene_type == "bridge_roadside" and "吊桥" in target:
            return "在吊桥边的一个生活片段里，吊桥、桥索、水面和风构成主要画面。"
        if scene_type == "generic":
            return "在这个新地点的一个生活片段里，路边、风和周围局部空间构成主要画面。"
        return self._build_summary(scene_type, target, [], visuals, sensory)

    def _build_scene_candidate(
        self,
        memory: dict[str, Any],
        analysis: dict[str, Any],
        evidence_cache: dict[str, Any],
        profile: dict[str, Any],
        current_day: int,
        hometown_profile: dict[str, Any],
    ) -> dict[str, Any]:
        place_candidates = self._normalize_places(analysis.get("place_candidates", []), hometown_profile)
        primary_place = self._select_primary_place(place_candidates, hometown_profile)
        if not primary_place:
            return {}

        secondary_places = [place for place in place_candidates if place != primary_place][:4]
        visual_elements = self._normalize_terms(
            analysis.get("visual_clues", []),
            extra=self._as_list(analysis.get("objects", [])) + self._as_list(analysis.get("scene_keywords", [])),
            limit=8,
            term_kind="visual",
        )
        sensory = self._normalize_terms(
            analysis.get("sensory", []),
            extra=self._as_list(analysis.get("emotion", [])),
            limit=6,
            term_kind="sensory",
        )
        clues = visual_elements + sensory + self._as_list(analysis.get("scene_keywords", []))
        scene_type = self._detect_scene_type(clues, analysis, memory)
        if scene_type not in SCENE_TYPE_ENUM:
            scene_type = "residential_alley"
        primary_place, secondary_places = self._refine_scene_places(primary_place, secondary_places, scene_type)

        visual_elements = self._fallback_visuals(primary_place, scene_type, visual_elements)
        visual_elements = self._filter_non_spatial_visuals(visual_elements, scene_type)
        sensory = self._filter_non_spatial_sensory(sensory)
        if not self._is_scene_candidate_viable(memory, scene_type, visual_elements):
            return {}
        scene_anchor = self._build_scene_anchor(
            primary_place,
            secondary_places,
            scene_type,
            visual_elements,
            self._as_list(analysis.get("scene_keywords", [])),
            str(memory.get("text", "")),
        )
        visual_elements = self._filter_visual_elements_for_anchor(
            visual_elements,
            scene_anchor,
            scene_type,
            str(memory.get("text", "")),
        )
        visual_elements = self._filter_non_spatial_visuals(visual_elements, scene_type)
        sensory = self._filter_non_spatial_sensory(sensory)
        if not self._is_scene_candidate_viable(memory, scene_type, visual_elements):
            return {}
        source_evidence = self._collect_source_evidence(primary_place, secondary_places, evidence_cache)
        maturity = 0.25 + (0.08 if source_evidence else 0.0)
        summary = self._build_summary(scene_type, primary_place, secondary_places, visual_elements, sensory)
        name = self._build_name(scene_type, primary_place, secondary_places)
        time_hint = self._build_time_hint(memory, analysis)
        memory_id = str(memory.get("id", "")).strip()
        scene_id = self._build_scene_id(primary_place, scene_type, visual_elements)
        scene_signature = self._build_scene_signature(scene_anchor, scene_type, visual_elements)
        return {
            "id": scene_id,
            "scene_anchor": scene_anchor,
            "scene_signature": scene_signature,
            "name": name,
            "scene_type": scene_type,
            "primary_place": primary_place,
            "secondary_places": secondary_places,
            "summary": summary,
            "visual_elements": visual_elements,
            "sensory": sensory,
            "time_hint": time_hint,
            "source_memories": [memory_id] if memory_id else [],
            "source_evidence": source_evidence,
            "support_count": 1,
            "maturity": round(min(1.0, maturity), 4),
            "last_visited_day": 0,
        }

    def _find_scene_index(self, scenes: list[dict[str, Any]], candidate: dict[str, Any]) -> int:
        candidate_signature = str(candidate.get("scene_signature", "")).strip()
        candidate_anchor = str(candidate.get("scene_anchor", "")).strip()
        candidate_visuals = set(candidate.get("visual_elements", []))
        for index, scene in enumerate(scenes):
            scene_signature = str(scene.get("scene_signature", "")).strip()
            if candidate_signature != "" and candidate_signature == scene_signature:
                return index
            if str(scene.get("scene_anchor", "")).strip() != candidate_anchor:
                continue
            if str(scene.get("scene_type", "")).strip() != str(candidate.get("scene_type", "")).strip():
                continue
            overlap = candidate_visuals.intersection(set(scene.get("visual_elements", [])))
            overlap_count = len(overlap)
            if overlap_count >= 2:
                return index
        return -1

    def _merge_scene(self, existing: dict[str, Any], candidate: dict[str, Any]) -> dict[str, Any]:
        merged = dict(existing)
        merged["scene_anchor"] = str(existing.get("scene_anchor", "")).strip() or str(candidate.get("scene_anchor", "")).strip()
        merged["secondary_places"] = self._merge_unique(existing.get("secondary_places", []), candidate.get("secondary_places", []), 5)
        merged["visual_elements"] = self._merge_unique(existing.get("visual_elements", []), candidate.get("visual_elements", []), 10)
        merged["sensory"] = self._merge_unique(existing.get("sensory", []), candidate.get("sensory", []), 8)
        merged["source_memories"] = self._merge_unique(existing.get("source_memories", []), candidate.get("source_memories", []), 24)
        merged["source_evidence"] = self._merge_evidence(existing.get("source_evidence", []), candidate.get("source_evidence", []), 6)
        merged["support_count"] = int(existing.get("support_count", 0)) + 1
        evidence_bonus = 0.08 if candidate.get("source_evidence") else 0.0
        merged["maturity"] = round(min(1.0, float(existing.get("maturity", 0.25)) + 0.12 + evidence_bonus), 4)
        merged["summary"] = self._build_summary(
            str(merged.get("scene_type", "")),
            str(merged.get("primary_place", "")),
            merged.get("secondary_places", []),
            merged.get("visual_elements", []),
            merged.get("sensory", []),
        )
        merged["scene_signature"] = self._build_scene_signature(
            str(merged.get("scene_anchor", "")).strip() or str(merged.get("primary_place", "")),
            str(merged.get("scene_type", "")),
            merged.get("visual_elements", []),
        )
        return merged

    def _detect_scene_type(self, clues: list[str], analysis: dict[str, Any], memory: dict[str, Any]) -> str:
        joined = " ".join(clues + [str(memory.get("text", ""))])
        if "公园" in joined and any(token in joined for token in ["湖", "水", "划船", "船"]):
            return "lakeside"
        if ("校门" in joined or "学校" in joined or "小学" in joined) and ("放学" in joined or "小学生" in joined):
            return "street_after_school"
        if "烈士塔" in joined or "塔" in joined or "台阶" in joined:
            return "residential_alley"
        if "市场" in joined or "集市" in joined:
            return "market"
        if "小店" in joined or "摊位" in joined or "零食摊" in joined:
            return "street_food"
        if "校门" in joined or "学校" in joined or "小学" in joined:
            return "school_gate"
        if "大坝" in joined or "坝" in joined:
            return "lakeside_dam"
        if "桥" in joined or "护栏" in joined:
            return "bridge_roadside"
        if "小潭" in joined or "玩水" in joined or "游泳" in joined:
            return "path_to_pond"
        if "湖" in joined or "水" in joined or "湖边" in joined or "水面" in joined:
            return "lakeside"
        return "residential_alley"

    def _build_scene_id(self, primary_place: str, scene_type: str, visual_elements: list[str]) -> str:
        core_visual = sorted([item for item in visual_elements[:3] if str(item).strip()])
        key = primary_place + scene_type + "|".join(core_visual)
        return "scene_" + hashlib.sha1(key.encode("utf-8")).hexdigest()[:12]

    def _build_scene_signature(self, scene_anchor: str, scene_type: str, visual_elements: list[str]) -> str:
        core_visual = self._canonical_scene_visuals(scene_type, visual_elements)[:2]
        return "|".join([scene_anchor, scene_type] + core_visual)

    def _build_name(self, scene_type: str, primary_place: str, secondary_places: list[str]) -> str:
        if scene_type == "street_after_school":
            return f"{primary_place}放学后的小店街"
        if scene_type == "street_food":
            return f"{primary_place}附近的小店街"
        if scene_type == "school_gate":
            return f"{primary_place}门口"
        if scene_type == "lakeside_dam":
            return f"{primary_place}的大坝边"
        if scene_type == "bridge_roadside":
            return f"{primary_place}路边和桥"
        if scene_type == "path_to_pond":
            target = secondary_places[0] if secondary_places else primary_place
            return f"去{target}路上的小潭"
        if scene_type == "market":
            return f"{primary_place}的集市"
        if scene_type == "lakeside":
            return f"{primary_place}湖边"
        return f"{primary_place}附近的街巷日常"

    def _build_summary(
        self,
        scene_type: str,
        primary_place: str,
        secondary_places: list[str],
        visual_elements: list[str],
        sensory: list[str],
    ) -> str:
        details = "、".join(visual_elements[:4]) if visual_elements else primary_place
        mood = "、".join(sensory[:3]) if sensory else "熟悉的生活气息"
        if scene_type == "street_after_school":
            return f"放学后的{primary_place}一带，{details}挤在路边，空气里带着{mood}。"
        if scene_type == "street_food":
            return f"{primary_place}附近的小店街里，{details}把街道挤得很满，周围是{mood}。"
        if scene_type == "school_gate":
            return f"{primary_place}门口的日常里，{details}最容易被看见，周围带着{mood}。"
        if scene_type == "lakeside_dam":
            return f"{primary_place}的大坝边，{details}和水面一起出现，空气里带着{mood}。"
        if scene_type == "bridge_roadside":
            return f"{primary_place}一带的路边和桥旁，{details}构成了能被记住的县城一角，周围是{mood}。"
        if scene_type == "path_to_pond":
            return f"去{primary_place}路上的小潭边，{details}让这个瞬间显得具体，周围是{mood}。"
        if scene_type == "market":
            return f"{primary_place}的集市里，{details}和人声混在一起，周围是{mood}。"
        if scene_type == "lakeside":
            return f"{primary_place}湖边的这个瞬间里，{details}一起构成了家乡的水边日常，空气里带着{mood}。"
        return f"{primary_place}附近的生活片段里，{details}最先进入视线，周围带着{mood}。"

    def _build_time_hint(self, memory: dict[str, Any], analysis: dict[str, Any]) -> dict[str, str]:
        text = str(memory.get("text", ""))
        summary = str(analysis.get("summary", ""))
        combined = f"{text} {summary}"
        time_of_day = ""
        if any(token in combined for token in ["下午", "放学", "傍晚", "黄昏"]):
            time_of_day = "afternoon"
        elif any(token in combined for token in ["早上", "清晨", "上午"]):
            time_of_day = "morning"
        elif any(token in combined for token in ["晚上", "夜里", "夜色"]):
            time_of_day = "night"
        season = ""
        if "夏" in combined:
            season = "summer"
        elif "冬" in combined:
            season = "winter"
        elif "秋" in combined:
            season = "autumn"
        elif "春" in combined:
            season = "spring"
        weather = ""
        if "雨" in combined:
            weather = "rainy"
        elif "风" in combined:
            weather = "windy"
        return {
            "time_of_day": time_of_day,
            "season": season,
            "weather": weather,
        }

    def _collect_source_evidence(
        self,
        primary_place: str,
        secondary_places: list[str],
        evidence_cache: dict[str, Any],
    ) -> list[dict[str, Any]]:
        items: list[dict[str, Any]] = []
        real_web = evidence_cache.get("real_web_evidence", {}) or {}
        for place in [primary_place] + secondary_places:
            for item in real_web.get(place, [])[:2]:
                items.append({
                    "type": str(item.get("evidence_type", "real_web_evidence")),
                    "place": place,
                    "ref": str(item.get("title", "")).strip() or str(item.get("url", "")).strip(),
                    "snippet": str(item.get("snippet", "")).strip(),
                })
        return self._merge_evidence([], items, 4)

    def _select_primary_place(self, places: list[str], hometown_profile: dict[str, Any]) -> str:
        broad_names = {
            str(hometown_profile.get("province", "")).strip(),
            str(hometown_profile.get("city", "")).strip(),
            str(hometown_profile.get("county", "")).strip(),
            str(hometown_profile.get("hometownName", "")).strip(),
            "资兴市",
            "郴州市",
            "湖南省",
        }
        for place in places:
            if place and place not in broad_names and not self._is_broad_geo_name(place):
                return place
        return places[0] if places else ""

    def _normalize_places(self, values: Any, hometown_profile: dict[str, Any]) -> list[str]:
        result: list[str] = []
        seen: set[str] = set()
        for raw in self._as_list(values):
            normalized = self._normalize_place(raw, hometown_profile)
            if not normalized:
                continue
            token = self._place_token(normalized)
            if token in seen:
                continue
            seen.add(token)
            result.append(normalized)
        return result

    def _normalize_place(self, value: str, hometown_profile: dict[str, Any]) -> str:
        text = str(value).strip()
        if not text:
            return ""
        if text.startswith("/") or ".jpeg" in text.lower() or ".jpg" in text.lower() or ".png" in text.lower():
            return ""
        lower = text.lower()
        aliases = {
            "xingning primary school": "兴宁完小",
            "elementary school in zixing city": "兴宁完小",
            "xingning": "兴宁",
            "hanxi": "寒溪",
            "small pond": "小潭",
            "shoufo temple": "寿佛寺",
            "shoufo temple资兴市": "寿佛寺",
            "martyrs' tower": "烈士塔",
            "martyrs tower": "烈士塔",
            "xingning martyrs' tower": "兴宁烈士塔",
            "xingning martyrs tower": "兴宁烈士塔",
            "dongjiang lake": "东江湖",
            "dongjiang lake dam": "大坝",
            "liyujiang bridge": "鲤鱼江大桥",
            "zixing city": str(hometown_profile.get("county", "")).strip() or "资兴市",
        }
        if lower in aliases:
            return aliases[lower]
        if lower.endswith(" primary school"):
            return text.replace("Primary School", "完小").replace("primary school", "完小").strip()
        if "martyrs" in lower and "tower" in lower:
            return "兴宁烈士塔"
        return text

    def _replace_known_place_aliases(self, text: str) -> str:
        value = str(text).strip()
        if not value:
            return ""
        replacements = {
            "Shoufo Temple": "寿佛寺",
            "shoufo temple": "寿佛寺",
        }
        for source, target in replacements.items():
            value = value.replace(source, target)
        return value

    def _repair_library_aliases(self, library: dict[str, Any]) -> dict[str, Any]:
        scenes = [dict(scene) for scene in library.get("scenes", []) if isinstance(scene, dict)]
        if not scenes:
            return library
        repaired: list[dict[str, Any]] = []
        for scene in scenes:
            scene["scene_anchor"] = self._normalize_place(str(scene.get("scene_anchor", "")).strip(), {}) or str(scene.get("scene_anchor", "")).strip()
            scene["primary_place"] = self._normalize_place(str(scene.get("primary_place", "")).strip(), {}) or str(scene.get("primary_place", "")).strip()
            scene["secondary_places"] = self._normalize_places(scene.get("secondary_places", []), {})
            scene["name"] = self._replace_known_place_aliases(str(scene.get("name", "")).strip())
            scene["summary"] = self._replace_known_place_aliases(str(scene.get("summary", "")).strip())
            scene["scene_signature"] = self._build_scene_signature(
                str(scene.get("scene_anchor", "")).strip() or str(scene.get("primary_place", "")).strip(),
                str(scene.get("scene_type", "")).strip(),
                [str(x).strip() for x in scene.get("visual_elements", []) if str(x).strip()],
            )
            scene["id"] = self._build_scene_id(
                str(scene.get("scene_anchor", "")).strip() or str(scene.get("primary_place", "")).strip(),
                str(scene.get("scene_type", "")).strip(),
                [str(x).strip() for x in scene.get("visual_elements", []) if str(x).strip()],
            )
            merged_index = self._find_scene_index(repaired, scene)
            if merged_index >= 0:
                repaired[merged_index] = self._merge_scene(repaired[merged_index], scene)
            else:
                repaired.append(scene)
        library["scenes"] = repaired[:24]
        return library

    def _normalize_terms(self, values: Any, extra: list[str] | None = None, limit: int = 8, term_kind: str = "visual") -> list[str]:
        result: list[str] = []
        for raw in self._as_list(values) + (extra or []):
            text = self._normalize_term(raw, term_kind)
            if text and text not in result:
                result.append(text)
            if len(result) >= limit:
                break
        return result

    def _normalize_term(self, value: str, term_kind: str = "visual") -> str:
        text = str(value).strip()
        if not text or text.startswith("/") or len(text) > 40:
            return ""
        lower = text.lower()
        if "/" in text or ".jpeg" in lower or ".jpg" in lower or ".png" in lower:
            return ""
        if term_kind == "visual":
            if lower in {"steps", "view", "tower", "martyrs tower", "martyrs' tower", "visual", "scene", "thing", "school desk", "friendship"}:
                return ""
        if term_kind == "sensory":
            if lower in {"visual", "auditory", "nostalgia", "curiosity"}:
                return ""
        aliases = {
            "xingning primary school": "兴宁完小",
            "elementary school in zixing city": "兴宁完小",
            "dongjiang lake": "东江湖",
            "small shops": "小店",
            "snack stalls": "零食摊",
            "small pond": "小潭",
            "large body of water": "湖水",
            "bright water": "水面反光",
            "lakeside": "湖边",
            "street": "街道",
            "school gate": "校门",
            "cool water": "水很凉",
            "railing": "护栏",
            "motorcycle": "摩托车",
            "shops": "小店",
            "sunlight": "阳光",
            "windy": "风大",
            "wind": "风大",
            "reflection": "水面反光",
            "pond": "小潭",
            "father": "爸爸",
            "childhood": "童年",
            "swimming lesson": "学游泳",
            "calm": "安静",
            "view": "俯瞰",
            "steps": "台阶",
        }
        if lower in aliases:
            return aliases[lower]
        if term_kind == "visual" and self._looks_like_ascii_fragment(text):
            return ""
        if term_kind == "sensory" and self._looks_like_ascii_fragment(text):
            return ""
        if text in {"店铺招牌"}:
            return "招牌"
        if text in {"食物摊位"}:
            return "摊位"
        if text in {"小学生"}:
            return "放学孩子"
        if text in {"俯瞰整个小镇"}:
            return "俯瞰小镇"
        if text in {"视觉", "听觉"} and term_kind == "sensory":
            return ""
        return text

    def _fallback_visuals(self, primary_place: str, scene_type: str, visuals: list[str]) -> list[str]:
        defaults = {
            "street_after_school": ["校门", "小店", "招牌", "街道"],
            "street_food": ["小店", "摊位", "招牌", "街道"],
            "school_gate": ["校门", "围墙", "街道"],
            "lakeside": ["湖边", "护栏", "水面"],
            "lakeside_dam": ["大坝", "护栏", "水面"],
            "bridge_roadside": ["桥", "路边", "护栏"],
            "path_to_pond": ["小路", "水边", "树影"],
            "residential_alley": ["街巷", "路边", "屋檐"],
            "market": ["摊位", "人群", "招牌"],
        }
        merged: list[str] = []
        for item in visuals + defaults.get(scene_type, [primary_place]):
            text = str(item).strip()
            if not text or text in merged:
                continue
            merged.append(text)
            if len(merged) >= 8:
                break
        return merged[:8]

    def _filter_non_spatial_visuals(self, visual_elements: list[str], scene_type: str) -> list[str]:
        blocked_exact = {
            "豆腐", "辣椒", "啰鸡", "资兴方言", "方言", "俗语", "文化", "传统菜肴",
            "童年", "回忆", "故乡", "回家", "玩具", "食物", "豆腐炒啰鸡",
            "怀旧", "好奇", "期待", "curiosity", "nostalgia", "friendship",
            "childhood", "father", "爸爸", "学游泳",
        }
        blocked_contains = ["方言", "俗语", "记忆", "回家", "童年", "怀旧", "情绪", "故事"]
        allowed_by_type = {
            "street_after_school": {"校门", "小店", "招牌", "街道", "放学孩子", "摊位", "零食摊", "围墙"},
            "street_food": {"小店", "零食摊", "摊位", "招牌", "街道", "放学孩子"},
            "school_gate": {"校门", "围墙", "街道", "放学孩子", "小店", "招牌"},
            "lakeside": {"湖边", "湖水", "水面", "水面反光", "护栏", "步道", "堤岸", "小船", "树影", "阳光", "风大"},
            "lakeside_dam": {"大坝", "护栏", "湖水", "水面", "水面反光", "摩托车", "湖边", "风大", "阳光"},
            "bridge_roadside": {"桥", "护栏", "路边", "湖边", "湖水", "风大", "电线杆", "电线"},
            "path_to_pond": {"小潭", "小路", "树影", "水边", "台阶", "坡道"},
            "residential_alley": {"街巷", "路边", "屋檐", "台阶", "俯瞰小镇", "墙面", "转角"},
            "market": {"摊位", "人群", "招牌", "街道", "棚子", "篮子"},
        }
        result: list[str] = []
        for value in visual_elements:
            text = str(value).strip()
            if not text:
                continue
            if text in blocked_exact:
                continue
            if any(token in text for token in blocked_contains):
                continue
            if scene_type in allowed_by_type and text not in allowed_by_type[scene_type]:
                continue
            if text not in result:
                result.append(text)
        return result[:10]

    def _filter_non_spatial_sensory(self, sensory: list[str]) -> list[str]:
        blocked_exact = {
            "怀旧", "好奇", "期待", "nostalgia", "curiosity", "visual", "auditory",
            "回忆感", "情绪复杂", "童年", "回家",
        }
        result: list[str] = []
        for value in sensory:
            text = str(value).strip()
            if not text:
                continue
            if text in blocked_exact:
                continue
            if text not in {"热闹", "风大", "水很凉", "食物气味", "放学人声", "安静", "潮湿", "闷热", "清亮"}:
                continue
            if text not in result:
                result.append(text)
        return result[:6]

    def _merge_unique(self, left: list[Any], right: list[Any], limit: int) -> list[Any]:
        result: list[Any] = []
        for item in list(left) + list(right):
            if item in result:
                continue
            result.append(item)
            if len(result) >= limit:
                break
        return result

    def _merge_evidence(self, left: list[dict[str, Any]], right: list[dict[str, Any]], limit: int) -> list[dict[str, Any]]:
        result: list[dict[str, Any]] = []
        seen: set[str] = set()
        for item in left + right:
            key = f"{item.get('type','')}|{item.get('place','')}|{item.get('ref','')}"
            if key in seen:
                continue
            seen.add(key)
            result.append(item)
            if len(result) >= limit:
                break
        return result

    def _as_list(self, value: Any) -> list[str]:
        if isinstance(value, list):
            return [str(item).strip() for item in value if str(item).strip()]
        if isinstance(value, str):
            return [item.strip() for item in value.split(",") if item.strip()]
        return []

    def _place_token(self, place: str) -> str:
        token = str(place).strip().lower().replace(" ", "")
        for suffix in ["省", "市", "区", "县", "镇", "街道"]:
            if token.endswith(suffix):
                token = token[: -len(suffix)]
        return token

    def _is_broad_geo_name(self, place: str) -> bool:
        clean = str(place).strip()
        if not clean:
            return True
        lower = clean.lower()
        if lower.endswith((" city", " county", " province")):
            return True
        return clean.endswith(("省", "市", "区", "县")) and len(clean) <= 4

    def _refine_scene_places(self, primary_place: str, secondary_places: list[str], scene_type: str) -> tuple[str, list[str]]:
        if scene_type == "path_to_pond":
            for place in secondary_places:
                if any(token in place for token in ["溪", "潭"]):
                    new_primary = place
                    new_secondary = [primary_place] + [item for item in secondary_places if item != place]
                    return new_primary, new_secondary[:4]
        return primary_place, secondary_places

    def _build_scene_anchor(
        self,
        primary_place: str,
        secondary_places: list[str],
        scene_type: str,
        visual_elements: list[str],
        scene_keywords: list[str],
        memory_text: str,
    ) -> str:
        joined = "%s %s %s" % (memory_text, " ".join(visual_elements), " ".join(scene_keywords))
        if scene_type == "lakeside_dam":
            return "东江湖大坝" if "东江湖" in primary_place or "大坝" in joined else "%s大坝边" % primary_place
        if scene_type == "bridge_roadside":
            if "吊桥" in joined:
                return "东江吊桥"
            if "桥" in joined:
                return "%s桥边" % primary_place.replace("路边和桥", "")
            return "%s路边" % primary_place
        if scene_type == "street_after_school":
            if "校门" in joined:
                return "%s校门外" % primary_place
            return "%s放学街段" % primary_place
        if scene_type == "school_gate":
            return "%s校门口" % primary_place
        if scene_type == "street_food":
            if secondary_places:
                for place in secondary_places:
                    if any(token in place for token in ["街", "路", "巷"]):
                        return "%s小店段" % place
            return "%s小店段" % primary_place
        if scene_type == "path_to_pond":
            if primary_place.endswith("溪"):
                return "%s小潭" % primary_place
            return "%s小潭" % (secondary_places[0] if secondary_places else primary_place)
        if scene_type == "market":
            return "%s集市口" % primary_place
        if scene_type == "residential_alley":
            if "台阶" in joined:
                return "%s台阶口" % primary_place
            return "%s街巷口" % primary_place
        if scene_type == "lakeside":
            if "吊桥" in joined:
                return "东江吊桥边"
            if "堤岸" in joined:
                return "%s沿湖堤岸" % primary_place
            return "%s湖边" % primary_place
        return primary_place

    def _filter_visual_elements_for_anchor(
        self,
        visual_elements: list[str],
        scene_anchor: str,
        scene_type: str,
        memory_text: str,
    ) -> list[str]:
        anchor_text = "%s %s" % (scene_anchor, memory_text)
        boundary = self._scene_boundary_rules(scene_anchor, scene_type)
        allowed = set(boundary.get("allowed_visuals", []))
        blocked = set(boundary.get("blocked_visuals", []))
        blocked_by_type = {
            "lakeside_dam": {"豆腐", "辣椒", "资兴方言", "吊桥", "校门", "小潭"},
            "bridge_roadside": {"豆腐", "辣椒", "资兴方言", "校门", "小潭"},
            "street_food": {"大坝", "吊桥", "小潭"},
            "school_gate": {"大坝", "吊桥", "小潭"},
            "path_to_pond": {"大坝", "吊桥", "校门", "小店"},
            "residential_alley": {"大坝", "吊桥", "小潭"},
        }
        result: list[str] = []
        for value in visual_elements:
            text = str(value).strip()
            if not text:
                continue
            if text in blocked:
                continue
            if allowed and text not in allowed:
                continue
            if text in blocked_by_type.get(scene_type, set()):
                continue
            if scene_type in {"lakeside", "lakeside_dam", "bridge_roadside"} and text in {"校门", "围墙", "小潭"}:
                continue
            if scene_type in {"street_food", "school_gate"} and text in {"湖水", "水面", "水面反光", "湖边"} and "湖" not in anchor_text:
                continue
            if scene_type == "path_to_pond" and text in {"湖水", "护栏", "大坝", "吊桥"}:
                continue
            if text not in result:
                result.append(text)
        return result[:10]

    def _scene_boundary_rules(self, scene_anchor: str, scene_type: str) -> dict[str, list[str]]:
        anchor = str(scene_anchor).strip()
        if "东江湖大坝" in anchor:
            return {
                "allowed_visuals": ["大坝", "护栏", "水面", "水面反光", "堤岸道路", "摩托车", "湖边", "路边", "阳光", "风大"],
                "blocked_visuals": ["吊桥", "桥索", "校门", "放学孩子", "小潭", "兴隆街小店", "小店", "零食摊", "招牌"],
            }
        if "东江吊桥" in anchor:
            return {
                "allowed_visuals": ["吊桥", "桥索", "桥边栏杆", "护栏", "水面", "风", "风大", "吊桥步道", "路边", "桥", "桥头"],
                "blocked_visuals": ["大坝", "校门", "小潭", "放学孩子", "兴隆街小店", "小店", "零食摊", "招牌"],
            }
        if "兴宁完小校门口" in anchor:
            return {
                "allowed_visuals": ["校门", "小店", "招牌", "放学孩子", "街道", "小卖部", "门口等待的家长", "围墙", "零食摊"],
                "blocked_visuals": ["湖水", "水面反光", "大坝", "吊桥", "桥索", "小潭", "护栏", "堤岸", "水面", "湖边"],
            }
        if "兴隆街小店段" in anchor:
            return {
                "allowed_visuals": ["小店", "零食摊", "招牌", "街道", "行人", "孩子", "路边摊", "摊位", "放学孩子"],
                "blocked_visuals": ["大坝", "吊桥", "桥索", "湖水", "小潭", "护栏", "堤岸", "水面", "校门"],
            }
        if "寒溪小潭" in anchor:
            return {
                "allowed_visuals": ["小潭", "树影", "小路", "水边石头", "草边", "玩水的人", "水边", "坡道"],
                "blocked_visuals": ["大坝", "吊桥", "校门", "小店街", "护栏大堤", "湖面远景", "护栏", "堤岸", "校门", "小店", "招牌"],
            }
        if scene_type == "lakeside_dam":
            return {
                "allowed_visuals": ["大坝", "护栏", "水面", "水面反光", "堤岸道路", "摩托车", "湖边", "路边"],
                "blocked_visuals": ["吊桥", "桥索", "校门", "放学孩子", "小潭"],
            }
        if scene_type == "bridge_roadside":
            return {
                "allowed_visuals": ["吊桥", "桥索", "桥边栏杆", "护栏", "水面", "风", "吊桥步道", "桥", "路边"],
                "blocked_visuals": ["大坝", "校门", "小潭", "放学孩子", "小店", "招牌"],
            }
        if scene_type == "school_gate":
            return {
                "allowed_visuals": ["校门", "小店", "招牌", "放学孩子", "街道", "小卖部", "围墙"],
                "blocked_visuals": ["湖水", "水面反光", "大坝", "吊桥", "桥索", "小潭", "护栏", "堤岸", "水面"],
            }
        if scene_type == "street_food":
            return {
                "allowed_visuals": ["小店", "零食摊", "招牌", "街道", "行人", "孩子", "路边摊", "摊位"],
                "blocked_visuals": ["大坝", "吊桥", "桥索", "湖水", "小潭", "护栏", "堤岸", "水面"],
            }
        if scene_type == "path_to_pond":
            return {
                "allowed_visuals": ["小潭", "树影", "小路", "水边石头", "草边", "玩水的人", "水边"],
                "blocked_visuals": ["大坝", "吊桥", "校门", "小店街", "护栏大堤", "湖面远景", "护栏", "堤岸", "校门", "小店"],
            }
        return {"allowed_visuals": [], "blocked_visuals": []}

    def _is_scene_candidate_viable(self, memory: dict[str, Any], scene_type: str, visual_elements: list[str]) -> bool:
        text = str(memory.get("text", ""))
        joined = "%s %s" % (text, " ".join(visual_elements))
        if scene_type == "street_after_school":
            return any(token in joined for token in ["放学", "校门", "小店", "街", "摊"])
        if scene_type == "street_food":
            return any(token in joined for token in ["小店", "摊", "零食", "招牌", "街"])
        if scene_type == "school_gate":
            return any(token in joined for token in ["校门", "门口", "小学", "学校", "街"])
        if scene_type == "lakeside":
            return any(token in joined for token in ["湖", "水", "湖边", "护栏", "划船", "船", "公园"])
        if scene_type == "lakeside_dam":
            return any(token in joined for token in ["大坝", "坝", "湖", "水面"])
        if scene_type == "bridge_roadside":
            return any(token in joined for token in ["桥", "护栏", "路边"])
        if scene_type == "path_to_pond":
            return any(token in joined for token in ["小潭", "玩水", "游泳", "水很凉", "小路"])
        if scene_type == "market":
            return any(token in joined for token in ["集市", "市场", "摊位", "人群"])
        if scene_type == "residential_alley":
            return len(visual_elements) >= 1 and any(token in joined for token in ["街", "巷", "路", "台阶", "塔", "小镇"])
        return bool(visual_elements)

    def _canonical_scene_visuals(self, scene_type: str, visual_elements: list[str]) -> list[str]:
        values = [str(item).strip() for item in visual_elements if str(item).strip()]
        priorities = {
            "street_after_school": ["校门", "放学孩子", "小店", "摊位", "招牌", "街道"],
            "street_food": ["小店", "摊位", "招牌", "街道", "零食摊"],
            "school_gate": ["校门", "街道", "围墙", "放学孩子"],
            "lakeside": ["湖边", "水面反光", "湖水", "护栏"],
            "lakeside_dam": ["大坝", "护栏", "水面反光", "湖水"],
            "bridge_roadside": ["桥", "护栏", "路边", "湖边"],
            "path_to_pond": ["小潭", "小路", "树影", "水很凉"],
            "residential_alley": ["街巷", "路边", "台阶", "俯瞰小镇"],
            "market": ["摊位", "人群", "招牌", "街道"],
        }
        result: list[str] = []
        for preferred in priorities.get(scene_type, []):
            if preferred in values and preferred not in result:
                result.append(preferred)
        for value in values:
            if value not in result:
                result.append(value)
        return result

    def _looks_like_ascii_fragment(self, text: str) -> bool:
        stripped = str(text).strip()
        if not stripped:
            return False
        ascii_chars = sum(1 for ch in stripped if ord(ch) < 128)
        return ascii_chars >= max(4, int(len(stripped) * 0.8))

    def _recent_memory_places(self, recent_memory_analysis: list[dict[str, Any]]) -> set[str]:
        places: set[str] = set()
        for item in recent_memory_analysis[:4]:
            if not isinstance(item, dict):
                continue
            for place in self._as_list(item.get("place_candidates", [])):
                normalized = self._normalize_place(place, {})
                if normalized:
                    places.add(normalized)
                    places.add(self._place_token(normalized))
        return places

    def _scene_matches_memory(self, scene: dict[str, Any], memory_places: set[str]) -> bool:
        candidates = [str(scene.get("primary_place", "")).strip()] + [str(x).strip() for x in scene.get("secondary_places", [])]
        for place in candidates:
            if not place:
                continue
            if place in memory_places or self._place_token(place) in memory_places:
                return True
        return False

    def _scene_matches_place(self, scene: dict[str, Any], current_place: str) -> bool:
        token = self._place_token(current_place)
        places = [str(scene.get("primary_place", "")).strip()] + [str(x).strip() for x in scene.get("secondary_places", [])]
        return any(self._place_token(place) == token for place in places if place)

    def _scene_cooldown_penalty(self, scene: dict[str, Any], current_day: int) -> float:
        last_visited_day = int(scene.get("last_visited_day", 0) or 0)
        if last_visited_day <= 0:
            return 0.0
        delta = max(0, current_day - last_visited_day)
        if delta <= 1:
            return 0.24
        if delta == 2:
            return 0.12
        if delta == 3:
            return 0.06
        return 0.0
