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
            "scene_anchor": str(selected_scene.get("scene_anchor", "")).strip(),
            "scene_type": str(selected_scene.get("scene_type", "")).strip(),
            "primary_place": str(selected_scene.get("primary_place", "")).strip(),
            "secondary_places": selected_scene.get("secondary_places", []) or [],
            "summary": str(selected_scene.get("summary", "")).strip(),
            "visual_elements": self._filter_scene_visual_elements(
                selected_scene.get("visual_elements", []) or [],
                str(selected_scene.get("scene_anchor", "")).strip(),
                str(selected_scene.get("scene_type", "")).strip(),
            ),
            "sensory": selected_scene.get("sensory", []) or [],
            "time_hint": selected_scene.get("time_hint", {}) or {},
            "maturity": float(selected_scene.get("maturity", 0.0) or 0.0),
            "allowed_visuals": self._scene_boundary_rules(
                str(selected_scene.get("scene_anchor", "")).strip(),
                str(selected_scene.get("scene_type", "")).strip(),
            ).get("allowed_visuals", []),
            "blocked_visuals": self._scene_boundary_rules(
                str(selected_scene.get("scene_anchor", "")).strip(),
                str(selected_scene.get("scene_type", "")).strip(),
            ).get("blocked_visuals", []),
        }
        filtered_current_scene = self._filter_evidence_items_for_scene(
            retrieval.get("current_scene_evidence", []),
            scene_context,
        )
        filtered_nearby_scene = self._filter_evidence_items_for_scene(
            retrieval.get("nearby_scene_evidence", []),
            scene_context,
        )
        filtered_image_evidence = self._filter_evidence_items_for_scene(
            retrieval.get("image_evidence", []),
            scene_context,
        )
        return {
            "text_context": {
                "current_place": current_place,
                "current_day": current_day,
                "daily_state": daily_state or {},
                "player_letters": player_letters or [],
                "recent_memory_analysis": recent_memory_analysis or [],
                "past_self_profile": past_self_profile or {},
                "base_profile": base_profile or {},
                "current_scene_evidence": filtered_current_scene,
                "nearby_scene_evidence": filtered_nearby_scene,
                "scene_context": scene_context,
            },
            "image_context": {
                "current_place": current_place,
                "image_memory_refs": image_memory_refs or [],
                "image_evidence": filtered_image_evidence,
                "image_strategy": fusion.get("image_strategy", {
                    "player_image_weight": 0.0,
                    "hometown_image_evidence_weight": 0.0,
                    "hometown_text_evidence_weight": 0.0,
                    "text_weight": 1.0,
                    "mode": "empty",
                }),
                "base_profile": base_profile or {},
                "current_scene_evidence": filtered_current_scene,
                "scene_context": scene_context,
            },
            "prompt_context": fusion.get("prompt_context", {
                "memory_decides_what": [],
                "profile_decides_how": "",
                "evidence_decides_realism": [],
            }),
            "selected_scene": scene_context,
        }

    def _scene_boundary_rules(self, scene_anchor: str, scene_type: str) -> dict[str, list[str]]:
        anchor = str(scene_anchor).strip()
        if "东江湖大坝" in anchor:
            return {
                "allowed_visuals": ["大坝", "护栏", "水面", "水面反光", "堤岸道路", "摩托车", "湖边", "路边"],
                "blocked_visuals": ["吊桥", "桥索", "校门", "放学孩子", "小潭", "兴隆街小店", "小店", "零食摊", "招牌"],
            }
        if "东江吊桥" in anchor:
            return {
                "allowed_visuals": ["吊桥", "桥索", "桥边栏杆", "护栏", "水面", "风", "吊桥步道", "桥", "路边"],
                "blocked_visuals": ["大坝", "校门", "小潭", "放学孩子", "兴隆街小店", "小店", "零食摊", "招牌"],
            }
        if "兴宁完小校门口" in anchor:
            return {
                "allowed_visuals": ["校门", "小店", "招牌", "放学孩子", "街道", "小卖部", "门口等待的家长", "围墙"],
                "blocked_visuals": ["湖水", "水面反光", "大坝", "吊桥", "桥索", "小潭", "护栏", "堤岸", "水面", "湖边"],
            }
        if "兴隆街小店段" in anchor:
            return {
                "allowed_visuals": ["小店", "零食摊", "招牌", "街道", "行人", "孩子", "路边摊", "摊位"],
                "blocked_visuals": ["大坝", "吊桥", "桥索", "湖水", "小潭", "护栏", "堤岸", "水面", "校门"],
            }
        if "寒溪小潭" in anchor:
            return {
                "allowed_visuals": ["小潭", "树影", "小路", "水边石头", "草边", "玩水的人", "水边"],
                "blocked_visuals": ["大坝", "吊桥", "校门", "小店街", "护栏大堤", "湖面远景", "护栏", "堤岸", "校门", "小店"],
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

    def _filter_scene_visual_elements(self, visuals: list[Any], scene_anchor: str, scene_type: str) -> list[str]:
        rules = self._scene_boundary_rules(scene_anchor, scene_type)
        allowed = set(rules.get("allowed_visuals", []))
        blocked = set(rules.get("blocked_visuals", []))
        result: list[str] = []
        for item in visuals:
            text = str(item).strip()
            if not text:
                continue
            if text in blocked:
                continue
            if allowed and text not in allowed:
                continue
            if text not in result:
                result.append(text)
        return result[:10]

    def _filter_evidence_items_for_scene(self, items: list[dict[str, Any]], scene_context: dict[str, Any]) -> list[dict[str, Any]]:
        rules = self._scene_boundary_rules(
            str(scene_context.get("scene_anchor", "")).strip(),
            str(scene_context.get("scene_type", "")).strip(),
        )
        allowed = rules.get("allowed_visuals", [])
        blocked = rules.get("blocked_visuals", [])
        result: list[dict[str, Any]] = []
        for item in items:
            if not isinstance(item, dict):
                continue
            haystack = " ".join([
                str(item.get("title", "")),
                str(item.get("snippet", "")),
                str(item.get("summary", "")),
            ])
            if any(token and token in haystack for token in blocked):
                if not any(token and token in haystack for token in allowed):
                    continue
            result.append(item)
        return result[:8]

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
