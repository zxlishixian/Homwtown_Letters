from __future__ import annotations

import asyncio
import html
import json
import re
from typing import Any
from urllib.parse import quote, urlparse

import httpx

from .evidence_cache_store import EvidenceCacheStore


SOURCE_PLANS = {
    "base_broad": [
        ("broad_web", None),
        ("community", None),
        ("local_life", None),
        ("xiaohongshu", "site:xiaohongshu.com"),
    ],
    "life_scene": [
        ("broad_web", None),
        ("community", None),
        ("travel_blog", "site:mafengwo.cn OR site:ctrip.com"),
        ("self_media", "site:weixin.qq.com OR site:sohu.com"),
    ],
    "visual_detail": [
        ("broad_web", None),
        ("xiaohongshu", "site:xiaohongshu.com"),
        ("travel_blog", "site:mafengwo.cn OR site:ctrip.com"),
    ],
    "incremental": [
        ("broad_web", None),
        ("community", None),
        ("xiaohongshu", "site:xiaohongshu.com"),
        ("travel_blog", "site:mafengwo.cn OR site:ctrip.com"),
    ],
}

DOMAIN_SOURCE_MAP = {
    "xiaohongshu.com": "xiaohongshu",
    "mafengwo.cn": "travel_blog",
    "ctrip.com": "travel_blog",
    "douban.com": "forum",
    "tieba.baidu.com": "forum",
    "weixin.qq.com": "self_media",
    "sohu.com": "self_media",
    "zhihu.com": "community",
    "bilibili.com": "community",
    "163.com": "self_media",
    "qq.com": "self_media",
}

SEARCH_SOURCE_ORDER = [
    "baidu_html",
    "duckduckgo_html",
]


class EvidenceRetrievalService:
    def __init__(self, store: EvidenceCacheStore) -> None:
        self.store = store

    def seed_cache(self, user_id: str, hometown_input: dict[str, Any], hometown_profile: dict[str, Any]) -> dict[str, Any]:
        grouped: dict[str, list[dict[str, Any]]] = {}
        self._merge_seed_scene_evidence(grouped, hometown_profile)
        base_profile = {
            "hometown_name": hometown_profile.get("hometownName", ""),
            "province": hometown_input.get("province", ""),
            "city": hometown_input.get("city", ""),
            "county": hometown_input.get("county", ""),
            "generated_from": "seed",
            "base_queries": [],
        }
        cache = {
            "base_profile": base_profile,
            "scene_evidence": grouped,
            "real_web_evidence": {},
            "fallback_geo_hints": {},
            "image_evidence": self._build_image_refs(grouped),
            "query_history": [],
        }
        self.store.save_json(user_id, "hometown_base_profile", base_profile)
        self.store.save_json(user_id, "evidence_cache", cache)
        return cache

    async def bootstrap(self, user_id: str, hometown_input: dict[str, Any], hometown_profile: dict[str, Any]) -> dict[str, Any]:
        place_names = [
            hometown_profile.get("hometownName", ""),
            *[str(item.get("name", "")) for item in hometown_profile.get("placesForDailyScenes", []) if isinstance(item, dict)],
        ]
        queries = self._build_base_queries(hometown_input, hometown_profile, [p for p in place_names if p])
        results = await self._run_queries(user_id, queries, trigger="bootstrap")
        grouped = self._group_scene_evidence(results)
        self._merge_seed_scene_evidence(grouped, hometown_profile)
        existing = self.store.load_json(user_id, "evidence_cache", self.seed_cache(user_id, hometown_input, hometown_profile))
        existing = self._sanitize_cache(existing)
        cache = {
            "base_profile": {
                "hometown_name": hometown_profile.get("hometownName", ""),
                "province": hometown_input.get("province", ""),
                "city": hometown_input.get("city", ""),
                "county": hometown_input.get("county", ""),
                "generated_from": "bootstrap",
                "base_queries": queries,
            },
            "scene_evidence": existing.get("scene_evidence", {}),
            "real_web_evidence": existing.get("real_web_evidence", {}),
            "fallback_geo_hints": existing.get("fallback_geo_hints", {}),
            "image_evidence": existing.get("image_evidence", []),
            "query_history": (existing.get("query_history", []) + queries)[-80:],
        }
        cache = self._merge_results_into_cache(cache, grouped)
        cache["image_evidence"] = self._build_image_refs(cache["scene_evidence"])
        self.store.save_json(user_id, "hometown_base_profile", cache["base_profile"])
        self.store.save_json(user_id, "evidence_cache", cache)
        return cache

    async def incremental_refresh(
        self,
        user_id: str,
        hometown_profile: dict[str, Any],
        memory_analysis: dict[str, Any] | None = None,
        trigger: str = "incremental",
    ) -> dict[str, Any]:
        cache = self.store.load_json(user_id, "evidence_cache", {"base_profile": {}, "scene_evidence": {}, "real_web_evidence": {}, "fallback_geo_hints": {}, "image_evidence": [], "query_history": []})
        cache = self._sanitize_cache(cache)
        queries = self._build_incremental_queries(hometown_profile, memory_analysis or {})
        if queries:
            results = await self._run_queries(user_id, queries, trigger=trigger)
            cache.setdefault("real_web_evidence", {})
            cache.setdefault("fallback_geo_hints", {})
            scene_evidence = cache.get("scene_evidence", {})
            cache = self._merge_results_into_cache(cache, self._group_scene_evidence(results))
            self._merge_memory_seed_evidence(scene_evidence, memory_analysis or {})
            cache["scene_evidence"] = scene_evidence
            cache["image_evidence"] = self._build_image_refs(scene_evidence)
            cache["query_history"] = (cache.get("query_history", []) + queries)[-80:]
            self.store.save_json(user_id, "evidence_cache", cache)
        return cache

    async def build_fusion_context(
        self,
        user_id: str,
        current_place: str,
        hometown_profile: dict[str, Any],
        image_memory_refs: list[dict[str, Any]],
        recent_memory_analysis: list[dict[str, Any]],
    ) -> dict[str, Any]:
        cache = self.store.load_json(user_id, "evidence_cache", {"base_profile": {}, "scene_evidence": {}, "real_web_evidence": {}, "fallback_geo_hints": {}, "image_evidence": [], "query_history": []})
        cache = self._sanitize_cache(cache)
        if not cache.get("scene_evidence"):
            cache = await self.bootstrap(user_id, {
                "province": hometown_profile.get("province", ""),
                "city": hometown_profile.get("city", ""),
                "county": hometown_profile.get("county", ""),
            }, hometown_profile)
        current_scene = cache.get("scene_evidence", {}).get(current_place, [])
        nearby = [
            item for key, items in cache.get("scene_evidence", {}).items()
            if key != current_place for item in items[:2]
        ][:6]
        return {
            "base_profile": cache.get("base_profile", {}),
            "current_scene_evidence": current_scene[:8],
            "nearby_scene_evidence": nearby,
            "image_evidence": cache.get("image_evidence", [])[:8],
            "player_image_refs": image_memory_refs[:4],
            "recent_memory_analysis": recent_memory_analysis[:4],
            "query_history": cache.get("query_history", [])[-20:],
        }

    def _build_base_queries(
        self,
        hometown_input: dict[str, Any],
        hometown_profile: dict[str, Any],
        place_names: list[str],
    ) -> list[dict[str, str]]:
        geo = self._geo_tokens(hometown_input)
        queries: list[dict[str, str]] = []
        seen: set[str] = set()
        for place in place_names[:8]:
            aliases = self._place_aliases(place, geo)
            for alias in aliases:
                for template, scope in self._bootstrap_templates(alias, place, hometown_profile):
                    for source_name, site_expr in SOURCE_PLANS[scope]:
                        query = self._clean_query(template if not site_expr else f"{template} {site_expr}")
                        if not query or query in seen:
                            continue
                        seen.add(query)
                        queries.append({
                            "query": query,
                            "source_hint": source_name,
                            "scope": scope,
                            "place_name": place,
                            "geo_guard_terms": self._geo_guard_terms(hometown_input, hometown_profile, place),
                        })
        return queries[:48]

    def _build_incremental_queries(self, hometown_profile: dict[str, Any], memory_analysis: dict[str, Any]) -> list[dict[str, str]]:
        geo = self._geo_tokens(hometown_profile)
        place_candidates = [str(x) for x in memory_analysis.get("place_candidates", []) if str(x).strip()]
        objects = [str(x) for x in memory_analysis.get("objects", []) if str(x).strip()]
        visual = [str(x) for x in memory_analysis.get("visual_clues", []) if str(x).strip()]
        scene_keywords = [str(x) for x in memory_analysis.get("scene_keywords", []) if str(x).strip()]
        query_seed = place_candidates[:3] + objects[:2] + visual[:2] + scene_keywords[:2]
        queries: list[dict[str, str]] = []
        seen: set[str] = set()
        focus_place = place_candidates[0] if place_candidates else ""
        for token in query_seed:
            token = token.strip()
            if not token:
                continue
            templates = [
                self._clean_query(f"{geo['county_city']} {token}"),
                self._clean_query(f"{geo['county_city']} {token} 街景"),
                self._clean_query(f"{geo['county_city']} {token} 小店 路口"),
                self._clean_query(f"{geo['city_short']} {token}"),
                self._clean_query(f"{token} 场景"),
            ]
            for template in templates:
                if not template:
                    continue
                for source_name, site_expr in SOURCE_PLANS["incremental"]:
                    query = self._clean_query(template if not site_expr else f"{template} {site_expr}")
                    if not query or query in seen:
                        continue
                    seen.add(query)
                    queries.append({
                        "query": query,
                        "source_hint": source_name,
                        "scope": "incremental",
                        "place_name": focus_place or token,
                        "geo_guard_terms": self._geo_guard_terms(hometown_profile, hometown_profile, focus_place or token),
                    })
        return queries[:24]

    async def _run_queries(self, user_id: str, queries: list[dict[str, str]], trigger: str) -> list[dict[str, Any]]:
        async with httpx.AsyncClient(timeout=12.0, follow_redirects=True) as client:
            tasks = [self._search_web_sources(client, q, trigger) for q in queries]
            results = await asyncio.gather(*tasks, return_exceptions=True)
        flattened: list[dict[str, Any]] = []
        for query, result in zip(queries, results):
            if isinstance(result, Exception):
                fallback_meta = await self._fallback_evidence_for_query(query, trigger)
                flattened.extend(fallback_meta["accepted"])
                self.store.append_log(user_id, "search_log", {
                    "trigger": trigger,
                    "query": query["query"],
                    "source_name": "unresolved",
                    "source_hint": query["source_hint"],
                    "status": "failed",
                    "error_type": type(result).__name__,
                    "error_message": str(result),
                    "raw_web_count": 0,
                    "accepted_web_count": 0,
                    "fallback_candidate_count": fallback_meta["candidate_count"],
                    "fallback_accepted_count": fallback_meta["accepted_count"],
                    "final_real_evidence_count": 0,
                    "final_fallback_count": len(fallback_meta["accepted"]),
                    "final_effective_count": len(fallback_meta["accepted"]),
                })
                continue
            web_items = result.get("items", [])
            raw_web_count = int(result.get("raw_count", 0))
            accepted_web_count = int(result.get("accepted_count", len(web_items)))
            flattened.extend(web_items)
            fallback_meta = {"accepted": [], "candidate_count": 0, "accepted_count": 0}
            if not web_items:
                fallback_meta = await self._fallback_evidence_for_query(query, trigger)
                flattened.extend(fallback_meta["accepted"])
            self.store.append_log(user_id, "search_log", {
                "trigger": trigger,
                "query": query["query"],
                "source_name": result.get("source_name", "unknown"),
                "source_hint": query["source_hint"],
                "status": result.get("status", "ok"),
                "error_type": result.get("error_type", ""),
                "error_message": result.get("error_message", ""),
                "raw_web_count": raw_web_count,
                "accepted_web_count": accepted_web_count,
                "fallback_candidate_count": fallback_meta["candidate_count"],
                "fallback_accepted_count": fallback_meta["accepted_count"],
                "final_real_evidence_count": len(web_items),
                "final_fallback_count": len(fallback_meta["accepted"]),
                "final_effective_count": len(web_items) + len(fallback_meta["accepted"]),
            })
        return self._dedupe_results(flattened)

    async def _search_web_sources(self, client: httpx.AsyncClient, query: dict[str, str], trigger: str) -> dict[str, Any]:
        last_error: Exception | None = None
        for source_name in SEARCH_SOURCE_ORDER:
            try:
                if source_name == "baidu_html":
                    result = await self._search_baidu_html(client, query, trigger)
                elif source_name == "duckduckgo_html":
                    result = await self._search_duckduckgo(client, query, trigger)
                else:
                    continue
                result["source_name"] = source_name
                result.setdefault("status", "ok")
                result.setdefault("error_type", "")
                result.setdefault("error_message", "")
                if result.get("raw_count", 0) > 0 or result.get("accepted_count", 0) > 0:
                    return result
            except Exception as exc:
                last_error = exc
                continue
        if last_error is not None:
            return {
                "items": [],
                "raw_count": 0,
                "accepted_count": 0,
                "source_name": SEARCH_SOURCE_ORDER[-1],
                "status": "failed",
                "error_type": type(last_error).__name__,
                "error_message": str(last_error),
            }
        return {
            "items": [],
            "raw_count": 0,
            "accepted_count": 0,
            "source_name": "none",
            "status": "failed",
            "error_type": "SearchSourceUnavailable",
            "error_message": "no search sources configured",
        }

    async def _search_baidu_html(self, client: httpx.AsyncClient, query: dict[str, str], trigger: str) -> dict[str, Any]:
        resp = await client.get(
            "https://www.baidu.com/s",
            params={"wd": query["query"]},
            headers={"User-Agent": "Mozilla/5.0"},
        )
        resp.raise_for_status()
        page_html = resp.text
        chunks = re.findall(
            r'<h3[^>]*>\s*<a[^>]*href="(?P<url>[^"]+)"[^>]*>(?P<title>.*?)</a>\s*</h3>(?P<body>.*?)(?=<h3|<div id="page"|</body>)',
            page_html,
            re.S,
        )
        cleaned: list[dict[str, Any]] = []
        for raw_url, raw_title, raw_body in chunks[:10]:
            title = self._clean_html_text(raw_title)
            snippet = self._normalize_web_snippet(self._extract_baidu_snippet(raw_body))
            resolved_url = self._extract_baidu_target_url(raw_url, raw_body)
            if self._is_baidu_noise_title(title, query["query"]):
                continue
            if not self._is_readable_web_snippet(snippet):
                continue
            if not title and not snippet:
                continue
            domain = self._extract_domain(resolved_url)
            source_hint = self._classify_source(domain, query["source_hint"])
            item = {
                "title": title,
                "snippet": snippet,
                "url": resolved_url,
                "raw_url": raw_url,
                "link_resolved": resolved_url != raw_url,
                "domain": domain,
                "source_hint": source_hint,
                "evidence_type": "real_web_evidence",
                "place_name": query["place_name"],
                "trigger": trigger,
                "score": self._score_result(title, snippet, query["place_name"], source_hint),
            }
            if not self._is_hometown_relevant(item, query):
                continue
            cleaned.append(item)
        cleaned.sort(key=lambda item: item.get("score", 0.0), reverse=True)
        accepted = cleaned[:6]
        return {
            "items": accepted,
            "raw_count": min(len(chunks), 10),
            "accepted_count": len(accepted),
        }

    async def _search_duckduckgo(self, client: httpx.AsyncClient, query: dict[str, str], trigger: str) -> dict[str, Any]:
        url = f"https://duckduckgo.com/html/?q={quote(query['query'])}"
        resp = await client.get(url, headers={"User-Agent": "HometownLettersBot/1.0"})
        resp.raise_for_status()
        page_html = resp.text
        chunks = re.findall(r'<a[^>]*class="result__a"[^>]*href="(?P<url>[^"]+)"[^>]*>(?P<title>.*?)</a>.*?(?:<a class="result__snippet"[^>]*>|<div class="result__snippet"[^>]*>)(?P<snippet>.*?)(?:</a>|</div>)', page_html, re.S)
        cleaned: list[dict[str, Any]] = []
        for raw_url, raw_title, raw_snippet in chunks[:8]:
            title = self._clean_html_text(raw_title)
            snippet = self._clean_html_text(raw_snippet)
            if not title and not snippet:
                continue
            domain = self._extract_domain(raw_url)
            source_hint = self._classify_source(domain, query["source_hint"])
            item = {
                "title": title,
                "snippet": snippet,
                "url": raw_url,
                "domain": domain,
                "source_hint": source_hint,
                "evidence_type": "real_web_evidence",
                "place_name": query["place_name"],
                "trigger": trigger,
                "score": self._score_result(title, snippet, query["place_name"], source_hint),
            }
            if not self._is_hometown_relevant(item, query):
                continue
            cleaned.append(item)
        cleaned.sort(key=lambda item: item.get("score", 0.0), reverse=True)
        accepted = cleaned[:6]
        return {
            "items": accepted,
            "raw_count": min(len(chunks), 8),
            "accepted_count": len(accepted),
        }

    async def _fallback_evidence_for_query(self, query: dict[str, str], trigger: str) -> dict[str, Any]:
        place_name = str(query.get("place_name", "")).strip()
        candidates: list[dict[str, Any]] = []
        wiki = await self._fetch_wikipedia_summary(place_name)
        if wiki:
            candidates.append({
                "title": f"{place_name} 维基资料",
                "snippet": wiki,
                "url": "",
                "source_hint": "wikipedia",
                "evidence_type": "fallback_geo_hint",
                "place_name": place_name,
                "trigger": trigger,
            })
        geocode = await self._fetch_nominatim_summary(place_name)
        if geocode:
            candidates.append({
                "title": f"{place_name} 地理线索",
                "snippet": geocode,
                "url": "",
                "source_hint": "nominatim",
                "evidence_type": "fallback_geo_hint",
                "place_name": place_name,
                "trigger": trigger,
            })
        commons = await self._fetch_commons_refs(place_name)
        for item in commons:
            candidates.append({
                "title": str(item.get("title", "")).strip() or f"{place_name} 图片线索",
                "snippet": str(item.get("snippet", "")).strip() or f"{place_name} 的真实图片资料线索",
                "url": str(item.get("url", "")).strip(),
                "source_hint": "wikimedia_commons",
                "evidence_type": "fallback_geo_hint",
                "place_name": place_name,
                "trigger": trigger,
            })
        accepted: list[dict[str, Any]] = []
        for item in candidates[:6]:
            if self._is_relevant_fallback(item, query):
                accepted.append(item)
        return {
            "accepted": accepted,
            "candidate_count": min(len(candidates), 6),
            "accepted_count": len(accepted),
        }

    async def _fetch_wikipedia_summary(self, term: str) -> str:
        term = term.strip()
        if not term:
            return ""
        async with httpx.AsyncClient(timeout=12.0, follow_redirects=True) as client:
            direct = f"https://zh.wikipedia.org/api/rest_v1/page/summary/{quote(term)}"
            try:
                resp = await client.get(direct, headers={"User-Agent": "HometownLettersBot/1.0"})
                if resp.status_code == 200:
                    data = resp.json()
                    extract = str(data.get("extract", "")).strip()
                    if extract:
                        return extract[:220]
            except Exception:
                pass
            search_url = "https://zh.wikipedia.org/w/api.php"
            params = {
                "action": "query",
                "list": "search",
                "srsearch": term,
                "format": "json",
                "utf8": 1,
            }
            try:
                resp = await client.get(search_url, params=params, headers={"User-Agent": "HometownLettersBot/1.0"})
                if resp.status_code == 200:
                    data = resp.json()
                    items = ((data.get("query") or {}).get("search") or [])
                    if items:
                        snippet = re.sub("<.*?>", "", str(items[0].get("snippet", ""))).strip()
                        if snippet:
                            return snippet[:220]
            except Exception:
                pass
        return ""

    async def _fetch_nominatim_summary(self, term: str) -> str:
        term = term.strip()
        if not term:
            return ""
        url = "https://nominatim.openstreetmap.org/search"
        params = {"q": term, "format": "jsonv2", "limit": 1}
        async with httpx.AsyncClient(timeout=12.0, follow_redirects=True) as client:
            try:
                resp = await client.get(url, params=params, headers={"User-Agent": "HometownLettersBot/1.0"})
                if resp.status_code != 200:
                    return ""
                data = resp.json()
                if isinstance(data, list) and data:
                    item = data[0]
                    display_name = str(item.get("display_name", "")).strip()
                    item_type = str(item.get("type", "")).strip()
                    return f"{display_name}，类型：{item_type}"[:220]
            except Exception:
                return ""
        return ""

    async def _fetch_commons_refs(self, term: str) -> list[dict[str, Any]]:
        term = term.strip()
        if not term:
            return []
        url = "https://commons.wikimedia.org/w/api.php"
        params = {
            "action": "query",
            "generator": "search",
            "gsrsearch": term,
            "gsrnamespace": 6,
            "prop": "imageinfo",
            "iiprop": "url",
            "iiurlwidth": 600,
            "format": "json",
            "origin": "*",
        }
        async with httpx.AsyncClient(timeout=12.0, follow_redirects=True) as client:
            try:
                resp = await client.get(url, params=params, headers={"User-Agent": "HometownLettersBot/1.0"})
                if resp.status_code != 200:
                    return []
                data = resp.json()
            except Exception:
                return []
        pages = ((data.get("query") or {}).get("pages") or {})
        refs: list[dict[str, Any]] = []
        for page in pages.values():
            title = str(page.get("title", "")).strip()
            imageinfo = page.get("imageinfo", []) or []
            image_url = ""
            if imageinfo and isinstance(imageinfo[0], dict):
                image_url = str(imageinfo[0].get("thumburl", imageinfo[0].get("url", ""))).strip()
            refs.append({
                "title": title,
                "url": image_url,
                "snippet": f"{term} 的图片资料：{title}"[:180],
            })
            if len(refs) >= 4:
                break
        return refs

    def _group_scene_evidence(self, items: list[dict[str, Any]]) -> dict[str, list[dict[str, Any]]]:
        grouped: dict[str, list[dict[str, Any]]] = {}
        for item in items:
            place_name = str(item.get("place_name", "")).strip() or "故乡日常"
            grouped.setdefault(place_name, [])
            grouped[place_name].append(item)
        for place_name in list(grouped.keys()):
            grouped[place_name] = grouped[place_name][:12]
        return grouped

    def _build_image_refs(self, scene_evidence: dict[str, list[dict[str, Any]]]) -> list[dict[str, Any]]:
        refs: list[dict[str, Any]] = []
        for place_name, items in scene_evidence.items():
            for item in items[:3]:
                refs.append({
                    "place_name": place_name,
                    "title": item.get("title", ""),
                    "url": item.get("url", ""),
                    "snippet": item.get("snippet", ""),
                    "source_hint": item.get("source_hint", ""),
                })
        return refs[:24]

    def _merge_seed_scene_evidence(self, grouped: dict[str, list[dict[str, Any]]], hometown_profile: dict[str, Any]) -> None:
        for place in hometown_profile.get("placesForDailyScenes", []):
            if not isinstance(place, dict):
                continue
            place_name = str(place.get("name", "")).strip()
            description = str(place.get("description", "")).strip()
            kind = str(place.get("kind", "")).strip()
            if not place_name:
                continue
            grouped.setdefault(place_name, [])
            grouped[place_name].append({
                "title": f"{place_name} 的基础场景骨架",
                "snippet": description or f"{place_name} 是故乡里会反复出现的日常场景。",
                "url": "",
                "source_hint": "hometown_profile_seed",
                "place_name": place_name,
                "trigger": "bootstrap_seed",
                "scene_kind": kind,
            })
            grouped[place_name] = grouped[place_name][-12:]

    def _merge_memory_seed_evidence(self, scene_evidence: dict[str, list[dict[str, Any]]], memory_analysis: dict[str, Any]) -> None:
        place_candidates = [str(x).strip() for x in memory_analysis.get("place_candidates", []) if str(x).strip()]
        summary = str(memory_analysis.get("summary", "")).strip()
        objects = self._as_list(memory_analysis.get("objects", []))
        visual = self._as_list(memory_analysis.get("visual_clues", []))
        for place_name in place_candidates[:3]:
            scene_evidence.setdefault(place_name, [])
            scene_evidence[place_name].append({
                "title": f"{place_name} 的玩家记忆证据",
                "snippet": summary or f"玩家最近写到 {place_name}，它开始成为故乡证据的一部分。",
                "url": "",
                "source_hint": "player_memory_seed",
                "place_name": place_name,
                "trigger": "memory_seed",
                "objects": objects[:4],
                "visual_clues": visual[:4],
            })
            scene_evidence[place_name] = scene_evidence[place_name][-12:]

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

    def _geo_tokens(self, hometown_input: dict[str, Any]) -> dict[str, str]:
        province = self._strip_suffix(str(hometown_input.get("province", "")), ["省", "市", "自治区", "特别行政区"])
        city = self._strip_suffix(str(hometown_input.get("city", "")), ["市", "州", "地区"])
        county = self._strip_suffix(str(hometown_input.get("county", "")), ["市", "县", "区"])
        county_city = self._clean_query(" ".join([county, city])) or county or city
        city_province = self._clean_query(" ".join([city, province])) or city or province
        return {
            "province_short": province,
            "city_short": city,
            "county_short": county,
            "county_city": county_city,
            "city_province": city_province,
        }

    def _place_aliases(self, place: str, geo: dict[str, str]) -> list[str]:
        raw = str(place).strip()
        aliases = [
            raw,
            self._clean_query(f"{geo['county_short']} {raw}"),
            self._clean_query(f"{geo['city_short']} {raw}"),
        ]
        if "湖" in raw:
            aliases.extend([
                self._clean_query(f"{geo['county_short']} 湖边"),
                self._clean_query(f"{geo['city_short']} 湖边"),
                "东江湖" if "东江湖" in raw or raw == "东江湖" else "",
            ])
        if "街" in raw:
            aliases.extend([
                self._clean_query(f"{geo['county_short']} 老街"),
                self._clean_query(f"{geo['county_short']} 县城"),
            ])
        if "学校" in raw or "小学" in raw:
            aliases.extend([
                self._clean_query(f"{geo['county_short']} 小学"),
                self._clean_query(f"{geo['county_short']} 学校门口"),
            ])
        return [alias for alias in aliases if alias]

    def _geo_guard_terms(self, hometown_input: dict[str, Any], hometown_profile: dict[str, Any], place_name: str) -> list[str]:
        geo = self._geo_tokens(hometown_input)
        candidates = [
            geo.get("province_short", ""),
            geo.get("city_short", ""),
            geo.get("county_short", ""),
            str(hometown_profile.get("hometownName", "")).strip(),
            str(place_name).strip(),
        ]
        for item in hometown_profile.get("placesForDailyScenes", []):
            if isinstance(item, dict):
                name = str(item.get("name", "")).strip()
                if "东江湖" in name:
                    candidates.append("东江湖")
        if "东江湖" in str(place_name):
            candidates.append("东江湖")
        output: list[str] = []
        for item in candidates:
            if item and item not in output:
                output.append(item)
        return output

    def _bootstrap_templates(self, alias: str, place_name: str, hometown_profile: dict[str, Any]) -> list[tuple[str, str]]:
        templates: list[tuple[str, str]] = [
            (alias, "base_broad"),
            (f"{alias} 街景", "base_broad"),
            (f"{alias} 日常", "life_scene"),
            (f"{alias} 县城", "life_scene"),
            (f"{alias} 小店 路口", "life_scene"),
        ]
        for keyword in self._place_visual_keywords(place_name, hometown_profile):
            templates.append((f"{alias} {keyword}", "visual_detail"))
        return templates

    def _place_visual_keywords(self, place_name: str, hometown_profile: dict[str, Any]) -> list[str]:
        name = str(place_name)
        keywords: list[str] = []
        if "湖" in name:
            keywords.extend(["湖边 护栏 小船", "湖边 台阶 树影", "湖面 雾气 堤岸"])
        if "街" in name:
            keywords.extend(["老街 店铺 招牌", "县城 街口 小卖部", "塑料椅子 电线杆"])
        if "学校" in name or "小学" in name:
            keywords.extend(["校门 放学路 横幅", "学校门口 小卖部", "操场 树影"])
        if "桥" in name:
            keywords.extend(["大桥 栏杆 河面", "桥头 路口 电线杆"])
        for hint in hometown_profile.get("localCulture", []):
            text = str(hint)
            if "粉" in text or "米粉" in text:
                keywords.append("早餐 米粉 小店")
        return keywords[:4]

    def _clean_query(self, query: str) -> str:
        text = re.sub(r"\s+", " ", query).strip()
        tokens = [token for token in text.split(" ") if token]
        cleaned: list[str] = []
        for token in tokens:
            if token not in cleaned:
                cleaned.append(token)
        return " ".join(cleaned)

    def _strip_suffix(self, text: str, suffixes: list[str]) -> str:
        value = text.strip()
        for suffix in suffixes:
            if value.endswith(suffix):
                value = value[: -len(suffix)]
                break
        return value.strip()

    def _clean_html_text(self, text: str) -> str:
        return re.sub(r"<.*?>", "", html.unescape(text)).strip()

    def _extract_baidu_snippet(self, raw_body: str) -> str:
        body = raw_body or ""
        patterns = [
            r'data-url="[^"]+"[^>]*>\s*(?P<snippet>[^<]{20,300})\s*</p>',
            r'<div[^>]*class="[^"]*content-right_8Zs40[^"]*"[^>]*>(?P<snippet>.*?)</div>',
            r'<div[^>]*class="[^"]*c-abstract[^"]*"[^>]*>(?P<snippet>.*?)</div>',
            r'<span[^>]*class="[^"]*content-right-text_2vA0M[^"]*"[^>]*>(?P<snippet>.*?)</span>',
            r'<div[^>]*class="[^"]*c-span-last[^"]*"[^>]*>(?P<snippet>.*?)</div>',
            r'<p[^>]*class="[^"]*cos-text-body[^"]*"[^>]*>(?P<snippet>.*?)</p>',
        ]
        for pattern in patterns:
            match = re.search(pattern, body, re.S)
            if match:
                snippet = self._clean_html_text(match.group("snippet"))
                if snippet:
                    return snippet
        stripped = self._clean_html_text(body)
        return stripped[:220]

    def _extract_baidu_target_url(self, raw_url: str, raw_body: str) -> str:
        body = raw_body or ""
        patterns = [
            r'data-url="(?P<url>https?://[^"]+)"',
            r'mu="(?P<url>https?://[^"]+)"',
        ]
        for pattern in patterns:
            match = re.search(pattern, body, re.S)
            if match:
                return html.unescape(match.group("url")).strip()
        return raw_url

    def _is_baidu_noise_title(self, title: str, query_text: str) -> bool:
        text = (title or "").strip()
        query_text = (query_text or "").strip()
        if not text:
            return True
        if "最新相关信息" in text:
            return True
        if query_text and text == query_text:
            return True
        return False

    def _is_readable_web_snippet(self, snippet: str) -> bool:
        text = (snippet or "").strip()
        if len(text) < 16:
            return False
        banned = ["class=", "style=", "padding-bottom", "background-image", "_image_", "_content_", "cos-row", "data-module", "href="]
        if any(token in text for token in banned):
            return False
        cjk_count = len(re.findall(r"[\u4e00-\u9fff]", text))
        if cjk_count < 8:
            return False
        return True

    def _normalize_web_snippet(self, snippet: str) -> str:
        text = self._clean_html_text(snippet or "")
        cut_markers = [
            '"}],"clamp":',
            '],"clamp":',
            '"isSingleLine":',
            '"summarySpan":',
            "position: relative",
            "_image_14uts_",
            "background-image:",
            "data-module",
        ]
        for marker in cut_markers:
            idx = text.find(marker)
            if idx != -1:
                text = text[:idx]
        text = re.sub(r'\s+', ' ', text).strip()
        return text[:260]

    def _extract_domain(self, url: str) -> str:
        try:
            host = urlparse(url).netloc.lower()
        except Exception:
            return ""
        if host.startswith("www."):
            host = host[4:]
        return host

    def _classify_source(self, domain: str, fallback: str) -> str:
        for suffix, name in DOMAIN_SOURCE_MAP.items():
            if domain.endswith(suffix):
                return name
        return fallback

    def _score_result(self, title: str, snippet: str, place_name: str, source_hint: str) -> float:
        haystack = f"{title} {snippet}"
        score = 1.0
        if place_name and place_name in haystack:
            score += 2.2
        for token in ["街景", "老街", "湖边", "学校", "小店", "小卖部", "桥", "堤岸", "步道", "县城", "街口", "日常"]:
            if token in haystack:
                score += 0.45
        if source_hint in {"xiaohongshu", "travel_blog", "forum", "community"}:
            score += 0.35
        return score

    def _dedupe_results(self, items: list[dict[str, Any]]) -> list[dict[str, Any]]:
        items = sorted(items, key=lambda item: item.get("score", 0.0), reverse=True)
        seen: set[str] = set()
        deduped: list[dict[str, Any]] = []
        for item in items:
            key = f"{item.get('evidence_type','')}|{item.get('place_name','')}|{item.get('title','')}|{item.get('url','')}"
            if key in seen:
                continue
            seen.add(key)
            deduped.append(item)
        return deduped

    def _merge_results_into_cache(self, cache: dict[str, Any], grouped: dict[str, list[dict[str, Any]]]) -> dict[str, Any]:
        scene_evidence = cache.get("scene_evidence", {})
        real_web_evidence = cache.get("real_web_evidence", {})
        fallback_geo_hints = cache.get("fallback_geo_hints", {})
        for place_name, items in grouped.items():
            real_items = [item for item in items if str(item.get("evidence_type", "")) != "fallback_geo_hint"]
            fallback_items = [item for item in items if str(item.get("evidence_type", "")) == "fallback_geo_hint"]
            if real_items:
                scene_evidence.setdefault(place_name, [])
                scene_evidence[place_name].extend(real_items)
                scene_evidence[place_name] = self._dedupe_results(scene_evidence[place_name])[:12]
                real_web = [item for item in real_items if str(item.get("evidence_type", "")) == "real_web_evidence"]
                if real_web:
                    real_web_evidence.setdefault(place_name, [])
                    real_web_evidence[place_name].extend(real_web)
                    real_web_evidence[place_name] = self._dedupe_results(real_web_evidence[place_name])[:12]
            if fallback_items:
                fallback_geo_hints.setdefault(place_name, [])
                fallback_geo_hints[place_name].extend(fallback_items)
                fallback_geo_hints[place_name] = self._dedupe_results(fallback_geo_hints[place_name])[:12]
        cache["scene_evidence"] = scene_evidence
        cache["real_web_evidence"] = real_web_evidence
        cache["fallback_geo_hints"] = fallback_geo_hints
        return cache

    def _sanitize_cache(self, cache: dict[str, Any]) -> dict[str, Any]:
        scene_evidence = cache.get("scene_evidence", {})
        real_web_evidence = cache.get("real_web_evidence", {})
        fallback_geo_hints = cache.get("fallback_geo_hints", {})
        guard_terms = self._guard_terms_from_base_profile(cache.get("base_profile", {}))
        cleaned_scene: dict[str, list[dict[str, Any]]] = {}
        cleaned_real_web: dict[str, list[dict[str, Any]]] = {}
        cleaned_fallback: dict[str, list[dict[str, Any]]] = fallback_geo_hints if isinstance(fallback_geo_hints, dict) else {}

        for place_name, items in scene_evidence.items():
            for item in items:
                normalized_item = dict(item)
                normalized_item["snippet"] = self._normalize_web_snippet(str(item.get("snippet", "")))
                source_hint = str(item.get("source_hint", "")).strip()
                evidence_type = str(item.get("evidence_type", "")).strip()
                if source_hint in {"hometown_profile_seed", "player_memory_seed"}:
                    cleaned_scene.setdefault(place_name, []).append(normalized_item)
                    continue
                if source_hint in {"wikipedia", "nominatim", "wikimedia_commons"} or evidence_type == "fallback_geo_hint":
                    if self._is_hometown_relevant(normalized_item, {"geo_guard_terms": guard_terms}):
                        cleaned_fallback.setdefault(place_name, []).append({**normalized_item, "evidence_type": "fallback_geo_hint"})
                    continue
                if not self._is_hometown_relevant(normalized_item, {"geo_guard_terms": guard_terms}):
                    continue
                if not self._is_readable_web_snippet(str(normalized_item.get("snippet", ""))):
                    continue
                cleaned_scene.setdefault(place_name, []).append(normalized_item)
                if str(item.get("evidence_type", "")).strip() == "real_web_evidence" or source_hint not in {"hometown_profile_seed", "player_memory_seed"}:
                    cleaned_real_web.setdefault(place_name, []).append({**normalized_item, "evidence_type": "real_web_evidence"})

        for group in [cleaned_scene, cleaned_real_web, cleaned_fallback]:
            for place_name in list(group.keys()):
                group[place_name] = self._dedupe_results(group[place_name])[:12]

        cache["scene_evidence"] = cleaned_scene
        cache["real_web_evidence"] = cleaned_real_web
        cache["fallback_geo_hints"] = cleaned_fallback
        cache["image_evidence"] = self._build_image_refs(cleaned_scene)
        return cache

    def sanitize_cache(self, cache: dict[str, Any]) -> dict[str, Any]:
        return self._sanitize_cache(cache)

    def _is_relevant_fallback(self, item: dict[str, Any], query: dict[str, Any]) -> bool:
        guard_terms = [str(x).strip() for x in query.get("geo_guard_terms", []) if str(x).strip()]
        if not guard_terms:
            guard_terms = ["湖南", "郴州", "资兴", "东江湖"]
        haystack = " ".join([
            str(item.get("title", "")),
            str(item.get("snippet", "")),
            str(item.get("url", "")),
            str(item.get("place_name", "")),
        ])
        return any(term and term in haystack for term in guard_terms)

    def _is_hometown_relevant(self, item: dict[str, Any], query: dict[str, Any]) -> bool:
        guard_terms = [str(x).strip() for x in query.get("geo_guard_terms", []) if str(x).strip()]
        if not guard_terms:
            guard_terms = ["湖南", "郴州", "资兴", "东江湖"]
        haystack = " ".join([
            str(item.get("title", "")),
            str(item.get("snippet", "")),
            str(item.get("url", "")),
            str(item.get("place_name", "")),
        ])
        place_name = str(query.get("place_name", "")).strip()
        if place_name and place_name in haystack:
            return True
        return any(term and term in haystack for term in guard_terms)

    def _guard_terms_from_base_profile(self, base_profile: dict[str, Any]) -> list[str]:
        terms = [
            str(base_profile.get("province", "")).strip(),
            str(base_profile.get("city", "")).strip(),
            str(base_profile.get("county", "")).strip(),
            str(base_profile.get("hometown_name", "")).strip(),
            "湖南",
            "郴州",
            "资兴",
            "东江湖",
        ]
        output: list[str] = []
        for term in terms:
            if term and term not in output:
                output.append(term)
                stripped = self._strip_suffix(term, ["省", "市", "区", "县", "州", "地区"])
                if stripped and stripped not in output:
                    output.append(stripped)
        return output
