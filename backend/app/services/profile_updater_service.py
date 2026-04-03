from __future__ import annotations

from typing import Any


class ProfileUpdaterService:
    def build_profile(
        self,
        memories: list[dict[str, Any]],
        current_day: int,
        hometown_profile: dict[str, Any] | None = None,
    ) -> dict[str, Any]:
        hometown_profile = hometown_profile or {}
        profile = self._empty_profile(current_day)
        profile["memory_count"] = len(memories)
        if not memories:
            return profile

        place_scores: dict[str, float] = {}
        sensory_scores: dict[str, float] = {}
        emotion_scores: dict[str, float] = {}
        attention_scores: dict[str, float] = {}
        disposition_scores: dict[str, float] = {}
        identity_scores: dict[str, float] = {}
        object_scores: dict[str, float] = {}
        scene_type_scores: dict[str, float] = {}
        motif_scores: dict[str, float] = {}
        recent_scores: dict[str, float] = {}

        for item in memories:
            analysis = item.get("analysis") or item.get("analysis_result") or {}
            if not analysis:
                continue
            day_recorded = int(item.get("day_recorded", current_day))
            age = max(0, current_day - day_recorded)
            maturity = self._maturity_weight(age)
            recent_shadow = self._recent_shadow_weight(age)
            base_weight = max(0.05, min(1.0, float(analysis.get("memory_weight", 0.25))))
            explicitness = max(0.0, min(1.0, float(analysis.get("explicitness", 0.4))))
            soft_bias = 1.0 - explicitness * 0.28
            mature_weight = base_weight * maturity
            recent_weight = base_weight * recent_shadow

            if mature_weight >= 0.18:
                profile["mature_memory_count"] += 1

            self._accumulate(place_scores, self._as_list(analysis.get("place_candidates", [])), mature_weight)
            self._accumulate(sensory_scores, self._as_list(analysis.get("sensory", [])), mature_weight * soft_bias)
            self._accumulate(emotion_scores, self._as_list(analysis.get("emotion", [])), mature_weight * soft_bias)
            self._accumulate(disposition_scores, self._as_list(analysis.get("narrative_tone", [])), mature_weight * soft_bias)
            self._accumulate(identity_scores, self._as_list(analysis.get("identity_signals", [])), mature_weight)
            self._accumulate(attention_scores, self._as_list(analysis.get("visual_clues", [])), mature_weight)
            self._accumulate(object_scores, self._as_list(analysis.get("objects", [])), mature_weight * 0.8)
            self._accumulate(scene_type_scores, [str(analysis.get("scene_type", "")).strip()], mature_weight)

            motifs = (
                self._as_list(analysis.get("objects", []))
                + self._as_list(analysis.get("visual_clues", []))
                + self._as_list(analysis.get("identity_signals", []))
            )
            self._accumulate(motif_scores, motifs, mature_weight)
            self._accumulate(recent_scores, motifs, recent_weight)

        recurring_objects = self._top_items(object_scores, 6)
        profile["latent_place_affinities"] = self._top_items(place_scores, 5)
        profile["sensory_biases"] = self._top_items(sensory_scores, 5)
        profile["emotional_tones"] = self._top_items(emotion_scores, 5)
        profile["recurring_motifs"] = self._top_items(motif_scores, 8)
        profile["scene_attention"] = self._merge_focus_lists(self._top_items(attention_scores, 6), recurring_objects)
        profile["narrative_disposition"] = self._top_items(disposition_scores, 4)
        profile["identity_signals"] = self._top_items(identity_scores, 5)
        profile["recent_memory_signals"] = self._top_items(recent_scores, 4)
        profile["scene_type_biases"] = self._top_items(scene_type_scores, 4)
        profile["recurring_objects"] = recurring_objects
        profile["emerging_themes"] = profile["recent_memory_signals"]
        profile["summary"] = self._build_summary(profile, hometown_profile)
        return profile

    def _empty_profile(self, current_day: int) -> dict[str, Any]:
        return {
            "generated_day": current_day,
            "memory_count": 0,
            "mature_memory_count": 0,
            "latent_place_affinities": [],
            "sensory_biases": [],
            "emotional_tones": [],
            "time_biases": [],
            "recurring_motifs": [],
            "scene_attention": [],
            "narrative_disposition": [],
            "identity_signals": [],
            "recent_memory_signals": [],
            "scene_type_biases": [],
            "recurring_objects": [],
            "emerging_themes": [],
            "summary": "过去的我还没有明显成形，更多只是一些松散但温柔的故乡印象。",
            "profile_version": "backend_profile_v1",
        }

    def _maturity_weight(self, age: int) -> float:
        if age <= 0:
            return 0.05
        if age == 1:
            return 0.12
        if age == 2:
            return 0.22
        if age == 3:
            return 0.35
        if age == 4:
            return 0.50
        if age == 5:
            return 0.62
        return 0.78

    def _recent_shadow_weight(self, age: int) -> float:
        if age <= 0:
            return 0.92
        if age == 1:
            return 0.76
        if age == 2:
            return 0.56
        if age == 3:
            return 0.38
        return 0.18

    def _accumulate(self, store: dict[str, float], items: list[str], weight: float) -> None:
        for item in items:
            key = str(item).strip()
            if not key:
                continue
            store[key] = float(store.get(key, 0.0)) + weight

    def _top_items(self, store: dict[str, float], limit: int) -> list[dict[str, Any]]:
        items = [{"name": name, "score": score} for name, score in store.items() if str(name).strip()]
        items.sort(key=lambda x: x["score"], reverse=True)
        return items[:limit]

    def _merge_focus_lists(self, primary: list[dict[str, Any]], secondary: list[dict[str, Any]]) -> list[dict[str, Any]]:
        merged: list[dict[str, Any]] = []
        seen: set[str] = set()
        for item in primary + secondary:
            name = str(item.get("name", "")).strip()
            if not name or name in seen:
                continue
            seen.add(name)
            merged.append(item)
        return merged[:6]

    def _as_list(self, value: Any) -> list[str]:
        if isinstance(value, list):
            result: list[str] = []
            for item in value:
                text = str(item).strip()
                if text and text not in result:
                    result.append(text)
            return result
        if isinstance(value, str):
            return [x.strip() for x in value.split(",") if x.strip()]
        return []

    def _names_only(self, items: list[dict[str, Any]] | list[str]) -> list[str]:
        names: list[str] = []
        for item in items:
            if isinstance(item, dict):
                name = str(item.get("name", "")).strip()
            else:
                name = str(item).strip()
            if name:
                names.append(name)
        return names

    def _build_summary(self, profile: dict[str, Any], hometown_profile: dict[str, Any]) -> str:
        hometown_name = str(hometown_profile.get("hometownName", "故乡"))
        place_names = self._names_only(profile.get("latent_place_affinities", []))
        tones = self._names_only(profile.get("emotional_tones", []))
        senses = self._names_only(profile.get("sensory_biases", []))
        attention = self._names_only(profile.get("scene_attention", []))
        identity = self._names_only(profile.get("identity_signals", []))
        return (
            f"{hometown_name}里的过去的我，慢慢被"
            f"{'、'.join(place_names) if place_names else '熟悉的日常角落'}这些地方、"
            f"{'、'.join(tones) if tones else '轻松安静的情绪'}这些情绪、"
            f"{'、'.join(senses) if senses else '缓慢的生活气息'}这些感官，以及"
            f"{'、'.join(identity) if identity else '关于家与成长的微小信号'}这些身份线索塑形；"
            f"写到日常时，更容易先注意{'、'.join(attention) if attention else '小地方里的真实细节'}。"
        )
