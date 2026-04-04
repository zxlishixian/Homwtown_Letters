from __future__ import annotations

from typing import Any

from fastapi import BackgroundTasks, FastAPI
from pydantic import BaseModel, Field

from .agents.hometown_agent import HometownAgent
from .services.evidence_cache_store import EvidenceCacheStore
from .services.evidence_fusion_service import EvidenceFusionService
from .services.evidence_retrieval_service import EvidenceRetrievalService
from .services.hometown_bootstrap_service import HometownBootstrapService
from .services.memory_analysis_service import MemoryAnalysisService
from .services.profile_updater_service import ProfileUpdaterService
from .services.scene_library_service import SceneLibraryService
from .tools.extract_tool import ExtractTool
from .tools.image_analyze_tool import ImageAnalyzeTool
from .tools.search_tool import SearchTool
from .tools.store_tool import StoreTool


app = FastAPI(title="Hometown Letters Backend", version="0.1.0")

store = EvidenceCacheStore()
retrieval_service = EvidenceRetrievalService(store)
bootstrap_service = HometownBootstrapService(store, retrieval_service)
memory_analysis_service = MemoryAnalysisService()
fusion_service = EvidenceFusionService()
profile_updater_service = ProfileUpdaterService()
store_tool = StoreTool(store)
scene_library_service = SceneLibraryService(store_tool)
search_tool = SearchTool(retrieval_service)
extract_tool = ExtractTool()
image_analyze_tool = ImageAnalyzeTool()
hometown_agent = HometownAgent(store_tool, search_tool, extract_tool, image_analyze_tool)


class HometownBootstrapRequest(BaseModel):
    user_id: str
    hometown_input: dict[str, Any]
    hometown_profile: dict[str, Any]


class MemorySubmitRequest(BaseModel):
    user_id: str
    memory: dict[str, Any]
    current_day: int = 0
    hometown_profile: dict[str, Any] = Field(default_factory=dict)
    current_profile: dict[str, Any] = Field(default_factory=dict)
    text_settings: dict[str, Any] = Field(default_factory=dict)


class EvidenceContextRequest(BaseModel):
    user_id: str
    current_place: str
    current_day: int = 0
    hometown_input: dict[str, Any] = Field(default_factory=dict)
    hometown_profile: dict[str, Any] = Field(default_factory=dict)
    past_self_profile: dict[str, Any] = Field(default_factory=dict)
    image_memory_refs: list[dict[str, Any]] = Field(default_factory=list)
    recent_memory_analysis: list[dict[str, Any]] = Field(default_factory=list)


class GenerationContextRequest(BaseModel):
    user_id: str
    current_place: str
    current_day: int = 0
    hometown_input: dict[str, Any] = Field(default_factory=dict)
    hometown_profile: dict[str, Any] = Field(default_factory=dict)
    daily_state: dict[str, Any] = Field(default_factory=dict)
    player_letters: list[dict[str, Any]] = Field(default_factory=list)
    past_self_profile: dict[str, Any] = Field(default_factory=dict)
    image_memory_refs: list[dict[str, Any]] = Field(default_factory=list)
    recent_memory_analysis: list[dict[str, Any]] = Field(default_factory=list)
    pending_intent: dict[str, Any] = Field(default_factory=dict)
    letter_signals: list[dict[str, Any]] = Field(default_factory=list)
    action: dict[str, Any] = Field(default_factory=dict)


@app.get("/health")
async def health() -> dict[str, Any]:
    return {"ok": True, "service": "hometown-letters-backend"}


@app.on_event("startup")
async def startup_agent_loop() -> None:
    import asyncio
    asyncio.create_task(hometown_agent.run_forever())


@app.post("/api/hometown/bootstrap")
async def api_hometown_bootstrap(body: HometownBootstrapRequest, background_tasks: BackgroundTasks) -> dict[str, Any]:
    base = await bootstrap_service.bootstrap(body.user_id, body.hometown_input, body.hometown_profile)
    background_tasks.add_task(hometown_agent.notify_bootstrap, body.user_id, body.hometown_input, body.hometown_profile)
    return {"ok": True, "data": base}


@app.post("/api/memory/submit")
async def api_memory_submit(body: MemorySubmitRequest, background_tasks: BackgroundTasks) -> dict[str, Any]:
    if not store.load_json(body.user_id, "hometown_base_profile", {}):
        bootstrap_profile = {
            "hometown_name": body.hometown_profile.get("hometownName", ""),
            "province": body.hometown_profile.get("province", ""),
            "city": body.hometown_profile.get("city", ""),
            "county": body.hometown_profile.get("county", ""),
            "landmarks": body.hometown_profile.get("landmarks", []),
            "atmosphere": body.hometown_profile.get("atmosphereKeywords", []),
            "places": [item.get("name", "") for item in body.hometown_profile.get("placesForDailyScenes", []) if isinstance(item, dict)],
        }
        store.save_json(body.user_id, "hometown_base_profile", bootstrap_profile)
    analysis = await memory_analysis_service.analyze(body.memory, body.hometown_profile, body.current_profile, body.text_settings)
    store.append_log(body.user_id, "memory_log", {
        "memory_id": body.memory.get("id", ""),
        "event": "memory_analysis",
        "summary": analysis.get("summary", ""),
        "place_candidates": analysis.get("place_candidates", []),
        "visual_clues": analysis.get("visual_clues", []),
    })
    ledger = store.load_json(body.user_id, "memory_ledger", [])
    ledger.append({
        "memory_id": body.memory.get("id", ""),
        "text": body.memory.get("text", ""),
        "day_recorded": body.memory.get("day_recorded", body.current_day),
        "analysis": analysis,
    })
    store.save_json(body.user_id, "memory_ledger", ledger[-200:])
    updated_profile = profile_updater_service.build_profile(ledger, body.current_day, body.hometown_profile)
    store.save_json(body.user_id, "past_self_profile", updated_profile)
    store.snapshot_profile(body.user_id, updated_profile, "memory_submit")
    stored_profile = store.load_json(body.user_id, "past_self_profile", {})
    if not stored_profile and updated_profile:
        store.save_json(body.user_id, "past_self_profile", updated_profile)
    evidence_cache = store.load_json(body.user_id, "evidence_cache", {
        "base_profile": {},
        "scene_evidence": {},
        "real_web_evidence": {},
        "fallback_geo_hints": {},
        "image_evidence": [],
        "query_history": [],
    })
    scene_library_service.update_from_memory(
        body.user_id,
        body.memory,
        analysis,
        evidence_cache,
        updated_profile,
        body.current_day,
        body.hometown_profile,
    )
    background_tasks.add_task(
        hometown_agent.notify_memory,
        body.user_id,
        body.memory,
        analysis,
        body.hometown_profile,
        body.current_day,
        body.text_settings,
    )
    return {"ok": True, "data": {"analysis": analysis, "profile": updated_profile}}


@app.post("/api/evidence/context")
async def api_evidence_context(body: EvidenceContextRequest, background_tasks: BackgroundTasks) -> dict[str, Any]:
    cache = store.load_json(body.user_id, "evidence_cache", {"base_profile": {}, "scene_evidence": {}, "real_web_evidence": {}, "fallback_geo_hints": {}, "image_evidence": [], "query_history": []})
    if not cache.get("scene_evidence"):
        background_tasks.add_task(hometown_agent.notify_bootstrap, body.user_id, body.hometown_input, body.hometown_profile)
    background_tasks.add_task(
        hometown_agent.notify_context,
        body.user_id,
        body.current_place,
        body.image_memory_refs,
        body.recent_memory_analysis,
    )
    fusion_cache = await retrieval_service.build_fusion_context(
        body.user_id,
        body.current_place,
        body.hometown_profile,
        body.image_memory_refs,
        body.recent_memory_analysis,
    )
    fused = fusion_service.fuse(
        fusion_cache.get("base_profile", {}),
        store.load_json(body.user_id, "evidence_cache", {"base_profile": {}, "scene_evidence": {}, "image_evidence": [], "query_history": []}),
        body.past_self_profile,
        body.image_memory_refs,
        body.recent_memory_analysis,
        body.current_place,
    )
    store.append_log(body.user_id, "fusion_log", {
        "event": "evidence_context",
        "current_place": body.current_place,
        "current_day": body.current_day,
        "player_image_count": len(body.image_memory_refs),
    })
    return {"ok": True, "data": {"retrieval": fusion_cache, "fusion": fused}}


@app.post("/api/generation/context")
async def api_generation_context(body: GenerationContextRequest, background_tasks: BackgroundTasks) -> dict[str, Any]:
    cache = store.load_json(body.user_id, "evidence_cache", {
        "base_profile": {},
        "scene_evidence": {},
        "real_web_evidence": {},
        "fallback_geo_hints": {},
        "image_evidence": [],
        "query_history": [],
    })
    if not cache.get("scene_evidence"):
        background_tasks.add_task(hometown_agent.notify_bootstrap, body.user_id, body.hometown_input, body.hometown_profile)
    background_tasks.add_task(
        hometown_agent.notify_context,
        body.user_id,
        body.current_place,
        body.image_memory_refs,
        body.recent_memory_analysis,
    )

    fusion_cache = await retrieval_service.build_fusion_context(
        body.user_id,
        body.current_place,
        body.hometown_profile,
        body.image_memory_refs,
        body.recent_memory_analysis,
    )
    scene_library = store_tool.load_scene_library(body.user_id)
    selected_scene = scene_library_service.select_scene(
        scene_library,
        body.current_day,
        body.recent_memory_analysis,
        body.current_place,
        body.pending_intent,
        body.letter_signals,
    )

    authoritative_profile = store.load_json(body.user_id, "past_self_profile", {})
    if not authoritative_profile:
        timeline = store.load_json(body.user_id, "profile_timeline", [])
        if timeline:
            authoritative_profile = timeline[-1].get("profile", {})
    if not authoritative_profile:
        authoritative_profile = body.past_self_profile

    fused = fusion_service.fuse(
        fusion_cache.get("base_profile", {}),
        store.load_json(body.user_id, "evidence_cache", {
            "base_profile": {},
            "scene_evidence": {},
            "real_web_evidence": {},
            "fallback_geo_hints": {},
            "image_evidence": [],
            "query_history": [],
        }),
        authoritative_profile,
        body.image_memory_refs,
        body.recent_memory_analysis,
        body.current_place,
    )

    generation_context = fusion_service.build_generation_context(
        fusion_cache.get("base_profile", {}),
        fusion_cache,
        fused,
        authoritative_profile,
        selected_scene,
        body.current_place,
        body.current_day,
        body.daily_state,
        body.player_letters,
        body.image_memory_refs,
        body.recent_memory_analysis,
    )

    store.append_log(body.user_id, "fusion_log", {
        "event": "generation_context",
        "current_place": body.current_place,
        "current_day": body.current_day,
        "player_image_count": len(body.image_memory_refs),
        "recent_memory_count": len(body.recent_memory_analysis),
        "letter_count": len(body.player_letters),
        "pending_intent_target": body.pending_intent.get("target", "") if body.pending_intent else "",
        "letter_signal_count": len(body.letter_signals),
        "selected_scene_id": selected_scene.get("id", "") if selected_scene else "",
        "selected_scene_name": selected_scene.get("name", "") if selected_scene else "",
        "selected_scene_type": selected_scene.get("scene_type", "") if selected_scene else "",
        "selected_scene_score": selected_scene.get("_selection_score", 0.0) if selected_scene else 0.0,
        "selected_scene_intent_bias": selected_scene.get("_intent_bias", 0.0) if selected_scene else 0.0,
    })

    return {
        "ok": True,
        "data": {
            "base_profile": fusion_cache.get("base_profile", {}),
            "past_self_profile": authoritative_profile if authoritative_profile else {},
            "retrieval": fusion_cache if fusion_cache else {
                "base_profile": {},
                "current_scene_evidence": [],
                "nearby_scene_evidence": [],
                "image_evidence": [],
                "player_image_refs": [],
                "recent_memory_analysis": [],
                "query_history": [],
            },
            "fusion": fused if fused else {
                "base_profile": {},
                "current_scene_evidence": [],
                "player_shaped_bias": {
                    "identity": [],
                    "sensory": [],
                    "recent": [],
                },
                "image_strategy": {
                    "player_image_weight": 0.0,
                    "hometown_image_evidence_weight": 0.0,
                    "hometown_text_evidence_weight": 0.0,
                    "text_weight": 1.0,
                    "mode": "empty",
                },
                "prompt_context": {
                    "memory_decides_what": [],
                    "profile_decides_how": "",
                    "evidence_decides_realism": [],
                },
            },
            "generation_context": generation_context,
        },
    }


@app.get("/debug/hometown/{user_id}")
async def debug_hometown(user_id: str) -> dict[str, Any]:
    evidence_cache = store.load_json(user_id, "evidence_cache", {})
    base_profile = store.load_json(user_id, "hometown_base_profile", {})
    if not base_profile:
        base_profile = evidence_cache.get("base_profile", {})
    return {
        "base_profile": base_profile,
        "evidence_cache": evidence_cache,
        "scene_library": store_tool.load_scene_library(user_id),
        "profile_diff": store.compare_latest_profile_snapshots(user_id),
    }


@app.get("/debug/profile/{user_id}")
async def debug_profile(user_id: str) -> dict[str, Any]:
    current_profile = store.load_json(user_id, "past_self_profile", {})
    timeline = store.load_json(user_id, "profile_timeline", [])
    if not current_profile and timeline:
        current_profile = timeline[-1].get("profile", {})
    return {
        "current_profile": current_profile,
        "timeline": timeline,
        "diff": store.compare_latest_profile_snapshots(user_id),
        "memory_ledger": store.load_json(user_id, "memory_ledger", []),
    }


@app.get("/debug/logs/{user_id}")
async def debug_logs(user_id: str) -> dict[str, Any]:
    return {
        "search_log": store.read_log(user_id, "search_log", limit=120),
        "memory_log": store.read_log(user_id, "memory_log", limit=120),
        "fusion_log": store.read_log(user_id, "fusion_log", limit=120),
        "agent_log": store.read_log(user_id, "agent_log", limit=120),
    }


@app.get("/debug/agent/{user_id}")
async def debug_agent(user_id: str) -> dict[str, Any]:
    return {
        "agent_state": store.load_json(user_id, "agent_state", {}),
        "agent_log": store.read_log(user_id, "agent_log", limit=120),
    }


@app.get("/debug/scene-library/{user_id}")
async def debug_scene_library(user_id: str) -> dict[str, Any]:
    return store_tool.load_scene_library(user_id)


@app.post("/debug/scene-library/rebuild/{user_id}")
async def debug_rebuild_scene_library(user_id: str) -> dict[str, Any]:
    memory_ledger = store.load_json(user_id, "memory_ledger", [])
    evidence_cache = store.load_json(user_id, "evidence_cache", {
        "base_profile": {},
        "scene_evidence": {},
        "real_web_evidence": {},
        "fallback_geo_hints": {},
        "image_evidence": [],
        "query_history": [],
    })
    profile = store.load_json(user_id, "past_self_profile", {})
    hometown_profile = store.load_json(user_id, "hometown_base_profile", {})
    library = scene_library_service.rebuild_from_ledger(
        user_id,
        memory_ledger,
        evidence_cache,
        profile,
        hometown_profile,
    )
    return {"ok": True, "data": library}
