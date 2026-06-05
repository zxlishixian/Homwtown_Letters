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
        recent_place_scores: dict[str, float] = {}
        recent_place_meta: dict[str, dict[str, Any]] = {}
        emerging_place_scores: dict[str, float] = {}
        emerging_place_meta: dict[str, dict[str, Any]] = {}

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

            normalized_places = self._normalized_places(
                self._merge_place_inputs(
                    analysis.get("place_candidates", []),
                    item.get("location_hint", ""),
                ),
                hometown_profile,
            )
            self._accumulate(place_scores, normalized_places, mature_weight)
            self._accumulate(sensory_scores, self._as_list(analysis.get("sensory", [])), mature_weight * soft_bias)
            self._accumulate(emotion_scores, self._as_list(analysis.get("emotion", [])), mature_weight * soft_bias)
            self._accumulate(disposition_scores, self._as_list(analysis.get("narrative_tone", [])), mature_weight * soft_bias)
            self._accumulate(identity_scores, self._as_list(analysis.get("identity_signals", [])), mature_weight)
            self._accumulate(attention_scores, self._as_list(analysis.get("visual_clues", [])), mature_weight)
            self._accumulate(object_scores, self._as_list(analysis.get("objects", [])), mature_weight * 0.8)
            self._accumulate(scene_type_scores, [str(analysis.get("scene_type", "")).strip()], mature_weight)
            self._accumulate_place_state(
                recent_place_scores,
                recent_place_meta,
                normalized_places,
                recent_weight,
                day_recorded,
            )
            emerging_weight = max(recent_weight * 0.45, mature_weight * 0.55)
            self._accumulate_place_state(
                emerging_place_scores,
                emerging_place_meta,
                normalized_places,
                emerging_weight,
                day_recorded,
            )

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
        strong_places = self._strong_place_names(profile.get("latent_place_affinities", []))
        profile["recent_place_signals"] = self._top_place_state(recent_place_scores, recent_place_meta, 8)
        profile["emerging_places"] = self._top_place_state(
            emerging_place_scores,
            emerging_place_meta,
            12,
            strong_places,
            0.15,
        )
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
            "recent_place_signals": [],
            "emerging_places": [],
            "summary": "过去的我还没有明显成形，更多只是一些松散但温柔的故乡印象。",
            "profile_version": "backend_profile_v2",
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

    def _accumulate_place_state(
        self,
        score_store: dict[str, float],
        meta_store: dict[str, dict[str, Any]],
        places: list[str],
        weight: float,
        day_recorded: int,
    ) -> None:
        for place in places:
            key = str(place).strip()
            if not key:
                continue
            score_store[key] = float(score_store.get(key, 0.0)) + weight
            meta = meta_store.setdefault(key, {
                "first_seen_day": day_recorded,
                "last_seen_day": day_recorded,
                "support_count": 0,
            })
            meta["first_seen_day"] = min(int(meta.get("first_seen_day", day_recorded)), day_recorded)
            meta["last_seen_day"] = max(int(meta.get("last_seen_day", day_recorded)), day_recorded)
            meta["support_count"] = int(meta.get("support_count", 0)) + 1

    def _top_items(self, store: dict[str, float], limit: int) -> list[dict[str, Any]]:
        items = [{"name": name, "score": score} for name, score in store.items() if str(name).strip()]
        items.sort(key=lambda x: x["score"], reverse=True)
        return items[:limit]

    def _top_place_state(
        self,
        score_store: dict[str, float],
        meta_store: dict[str, dict[str, Any]],
        limit: int,
        exclude_names: set[str] | None = None,
        min_score: float = 0.0,
    ) -> list[dict[str, Any]]:
        exclude_names = exclude_names or set()
        items: list[dict[str, Any]] = []
        for name, score in score_store.items():
            clean_name = str(name).strip()
            if (
                not clean_name
                or clean_name in exclude_names
                or self._place_token(clean_name) in exclude_names
                or float(score) < min_score
            ):
                continue
            meta = meta_store.get(clean_name, {})
            items.append({
                "name": clean_name,
                "score": round(float(score), 4),
                "first_seen_day": int(meta.get("first_seen_day", 0)),
                "last_seen_day": int(meta.get("last_seen_day", 0)),
                "support_count": int(meta.get("support_count", 0)),
            })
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

    def _normalized_places(self, value: Any, hometown_profile: dict[str, Any]) -> list[str]:
        raw_places = self._as_list(value)
        result: list[str] = []
        seen: set[str] = set()
        for raw in raw_places:
            normalized = self._normalize_place_name(raw, hometown_profile)
            if not normalized:
                continue
            token = self._place_token(normalized)
            if token in seen:
                continue
            seen.add(token)
            result.append(normalized)
        return result

    def _merge_place_inputs(self, candidates: Any, location_hint: Any) -> list[str]:
        merged = self._as_list(candidates)
        hint = str(location_hint).strip()
        if hint and hint not in merged:
            merged.insert(0, hint)
        return merged

    def _normalize_place_name(self, place: str, hometown_profile: dict[str, Any]) -> str:
        text = str(place).strip()
        if not text:
            return ""
        lower = text.lower()
        county = str(hometown_profile.get("county", "")).strip()
        city = str(hometown_profile.get("city", "")).strip()
        hometown_name = str(hometown_profile.get("hometownName", "")).strip()
        if "dongjiang" in lower and "lake" in lower:
            return "东江湖"
        if "zixing" in lower:
            return county or hometown_name or city or "资兴市"
        if "liyujiang" in lower:
            return "鲤鱼江大桥"
        if lower in {"shoufo temple", "shoufo temple资兴市"}:
            return "寿佛寺"
        aliases = {
            "东江大坝": "大坝",
            "东江湖大坝": "大坝",
            "资兴": county or hometown_name or "资兴市",
            "资兴市": county or hometown_name or "资兴市",
            "郴州市": city or "郴州市",
            "湖南省": str(hometown_profile.get("province", "")).strip() or "湖南省",
        }
        if text in aliases:
            return aliases[text]
        cleaned = text.replace("（", "(").replace("）", ")")
        for suffix in ["风景区", "景区", "旅游区"]:
            if cleaned.endswith(suffix) and len(cleaned) > len(suffix) + 1:
                cleaned = cleaned[: -len(suffix)]
                break
        return cleaned.strip()

    def _place_token(self, place: str) -> str:
        token = str(place).strip().lower().replace(" ", "")
        for suffix in ["省", "市", "区", "县", "镇", "街道"]:
            if token.endswith(suffix):
                token = token[: -len(suffix)]
        return token

    def _strong_place_names(self, items: list[dict[str, Any]]) -> set[str]:
        strong: set[str] = set()
        for item in items[:5]:
            name = str(item.get("name", "")).strip()
            score = float(item.get("score", 0.0))
            if not name:
                continue
            if score >= 0.35:
                strong.add(name)
                strong.add(self._place_token(name))
        return strong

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
