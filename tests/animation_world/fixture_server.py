"""Authored loopback provider for Animation World integration tests.

This verifies actual request transport and orchestration. Its explicitly
authored illustrations and always-scripted reviews are not live model evidence.
Only fake request bodies are recorded; authorization headers are never logged.
"""
from __future__ import annotations

import io
import copy
from pathlib import Path
import json
import math
import re
import struct
import threading
import time
import wave
from http.server import BaseHTTPRequestHandler

TIDES = json.loads(Path(__file__).with_name("tides_recorded.json").read_text(encoding="utf-8"))
CATALYST = json.loads(Path(__file__).with_name("catalyst_recorded.json").read_text(encoding="utf-8"))
EXAMPLES = [
    "Explain how a pulley trades pulling distance for force. Animate the rope and rising load.",
    "Explain how a seed germinates. Animate roots and a shoot growing toward light.",
]

TOPIC_NARRATION = (
    "The little dragon moves along a rising path. "
    "Its wings push air down, and the upward force helps support its weight."
)


def illustration(narration: str, concept_ids: list[str]) -> dict:
    """A small authored motion document, not a pretend general AI generator."""
    sentences = [part.strip() for part in re.split(r"(?<=[.!?])\s+", narration) if part.strip()]
    scene = {
        "version": 1, "title": "Observe a changing position", "duration": 12,
        "parameters": {"pace": [0.1, 0, 1]},
        "objects": [
            {"id": "track", "type": "path", "x": 140, "y": 280,
             "points": [[0, 0], [600, 0]], "color": "#82c8dc"},
            {"id": "moving", "type": "circle", "radius": 16,
             "color": "#46dfc1", "fill": "#46dfc1",
             "follow": {"path": "track", "progress": "t*pace"}},
            {"id": "label", "type": "text", "x": 140, "y": 180,
             "width": 650, "font": 30, "text": "Watch the position change",
             "color": "#e2edf4"},
        ],
    }
    beats = []
    for index, sentence in enumerate(sentences):
        beat = {"id": f"b{index + 1}", "narration": sentence, "stage": 0,
                "focus_ids": ["motion.track"] if index == 0 else ["motion.moving", "motion.label"],
                "reveal_ids": ["motion"] if index == 0 else []}
        if index == 0:
            beat["animation_commands"] = [{"target": "motion", "command": {"op": "play"}}]
        beats.append(beat)
    if narration.startswith("In AC, voltage can reverse polarity"):
        elements = [
            {"id": "flow", "kind": "flow", "stage": 0,
             "flow": {"axis": "horizontal", "motion": "oscillate", "carrier": "packet", "count": 6,
                      "rate": 0.15, "caption": "Illustrative direction of current"}},
            {"id": "wave", "kind": "plot", "stage": 0,
             "plot": {"function": "sin(u)", "x_range": [0, 6.28], "y_range": [-1.2, 1.2],
                      "x_label": "Time (s)", "y_label": "Current (A)", "trace_seconds": 4}},
        ]
        for index, beat in enumerate(beats):
            beat["focus_ids"] = ["flow.packets"] if index == 0 else ["wave.curve"]
            beat["reveal_ids"] = ["flow", "wave"] if index == 0 else []
            beat.pop("animation_commands", None)
        return {"method": "brief_explanation", "purpose": "Observe current reversal and the signed current graph.",
                "concept_ids": concept_ids, "depends_on": [], "slide": {
                    "title": "Current can reverse direction", "layout": "comparison", "elements": elements, "beats": beats}}
    return {"method": "brief_explanation", "purpose": "Observe a visible change along the path.",
            "concept_ids": concept_ids, "depends_on": [],
            "slide": {"title": "Motion observation", "elements": [
                {"id": "motion", "kind": "animation", "stage": 0, "scene": scene}], "beats": beats}}


class Handler(BaseHTTPRequestHandler):
    requests: list[dict] = []
    transient_attempts: dict[str, int] = {}
    lock = threading.Lock()

    def first_transient(self, key: str) -> bool:
        with self.lock:
            count = self.transient_attempts.get(key, 0)
            self.transient_attempts[key] = count + 1
        return count == 0

    def log_message(self, *_args):
        pass

    def reply(self, status: int, value, content_type="application/json"):
        data = value if isinstance(value, bytes) else json.dumps(value).encode()
        try:
            self.send_response(status)
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)
        except (BrokenPipeError, ConnectionResetError):
            pass  # Tests deliberately cancel real in-flight HTTP requests.

    def text(self, value):
        text = value if isinstance(value, str) else json.dumps(value)
        result = {"id": "fixture-animation-world", "status": "completed",
                  "model": "gpt-5.4-mini", "usage": {"input_tokens": 100, "output_tokens": 80},
                  "output": [{"type": "message", "content": [{"type": "output_text", "text": text}]}]}
        if getattr(self, "streaming", False):
            events = [{"type": "response.created", "sequence_number": 0, "response": {"status": "in_progress"}},
                      {"type": "response.output_text.delta", "sequence_number": 1, "delta": text},
                      {"type": "response.completed", "sequence_number": 2, "response": result}]
            wire = b"".join(("data: " + json.dumps(event) + "\r\n\r\n").encode() for event in events)
            return self.reply(200, wire, "text/event-stream")
        return self.reply(200, result)

    def authorized(self):
        return self.headers.get("Authorization") == "Bearer sk-test-12345678901234567890"

    def do_GET(self):
        if not self.authorized():
            return self.reply(401, {"error": {"message": "Fixture credential rejected."}})
        if self.path == "/v1/fixture/requests":
            with self.lock:
                return self.reply(200, {"requests": list(self.requests)})
        if self.path == "/v1/models":
            with self.lock:
                self.requests.append({"sequence": len(self.requests) + 1, "path": self.path, "body": {}, "method": "GET"})
            # Leave time for the settings view to close while a real model
            # request is awaiting HTTP. This reproduces the lifetime race.
            time.sleep(0.65)
            return self.reply(200, {"object": "list", "data": [
                {"id": value, "object": "model"} for value in ["gpt-5.4-mini", "gpt-4o-mini-tts"]]})
        if self.path == "/v1/models/gpt-5.4-mini":
            return self.reply(200, {"id": "gpt-5.4-mini", "object": "model"})
        return self.reply(404, {"error": {"message": "Unknown fixture route."}})

    def do_POST(self):
        if not self.authorized():
            return self.reply(401, {"error": {"message": "Fixture credential rejected."}})
        try:
            body = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))))
        except (ValueError, TypeError):
            return self.reply(400, {"error": {"message": "Malformed fixture request."}})
        with self.lock:
            self.requests.append({"sequence": len(self.requests) + 1, "path": self.path, "body": body})
        self.streaming = bool(body.get("stream"))
        if self.path == "/v1/audio/speech":
            if "AW_TTS_ERROR" in str(body.get("input", "")):
                return self.reply(400, {"error": {"message": "Injected speech failure."}})
            if "AW_SLOW_SPEECH" in str(body.get("input", "")):
                time.sleep(0.65)
            output = io.BytesIO()
            with wave.open(output, "wb") as wav:
                wav.setnchannels(1)
                wav.setsampwidth(2)
                wav.setframerate(24000)
                # Synthetic audio lasts long enough to test pause/resume and
                # real audio clocks. It never pretends to synthesize the words.
                wav.writeframes(b"".join(struct.pack("<h", int(1000 * math.sin(i * 2 * math.pi * 220 / 24000)))
                                         for i in range(14400)))
            return self.reply(200, output.getvalue(), "audio/wav")
        if self.path != "/v1/responses" or body.get("store") is not False:
            return self.reply(400, {"error": {"message": "Unexpected fixture protocol."}})
        prompt = body.get("input", "")
        if isinstance(prompt, list):
            content = prompt[-1].get("content", "")
            if isinstance(content, list):
                images = [p for p in content if p.get("type") == "input_image"]
                if images and not all(p.get("image_url", "").startswith("data:image/jpeg;base64,/9j/") for p in images):
                    return self.reply(400, {"error": {"message": "Invalid rendered review image."}})
                prompt = "\n".join(str(p.get("text", "")) for p in content if p.get("type") == "input_text")
            else:
                prompt = str(content)
        if prompt == "Reply with the single word Ready.":
            return self.text("Ready")
        try:
            context = json.loads(prompt.rsplit("\n", 1)[-1])
        except (ValueError, TypeError):
            return self.reply(400, {"error": {"message": "Expected bounded JSON context at end of prompt."}})
        if isinstance(context, list):
            decisions = []
            for item in context:
                narration = str(item.get("narration", ""))
                if "AW_TRANSIENT_REVIEW" in narration and self.first_transient("review"):
                    return self.reply(429, {"error": {"code": "rate_limit_exceeded", "message": "Injected temporary review rate limit."}})
                spec = json.dumps(item, ensure_ascii=False)
                is_tides = "Moon" in narration and "bulge" in narration
                valid = "AW_REVIEW_REJECT" not in narration
                reason = "Authored fixture acceptance." if valid else "Injected semantic mismatch."
                if is_tides:
                    # Reproduce the actual reviewer rejection, followed by a
                    # controlled acceptance to exercise the repair orchestration.
                    valid = '420+100*cos(t*0.5)' in spec and '200+100*sin(t*0.5)' in spec
                    reason = "Authored repair acceptance (not live science review)." if valid else TIDES["review_reason"]
                elif "AW_REVIEW_REPAIR" in narration:
                    valid = "1-t*pace" in spec
                    reason = "Authored repair acceptance." if valid else "Marker moves in the wrong direction; reverse its path."
                decisions.append({"id": item["id"], "valid": valid, "reason": reason})
            return self.text({"decisions": decisions})
        if isinstance(context, dict) and "previous_example" in context and "nonce" in context:
            time.sleep(.35)
            return self.text({"example": EXAMPLES[1] if context["previous_example"] == EXAMPLES[0] else EXAMPLES[0]})
        if isinstance(context, dict) and context.get("animation_world_story_plan"):
            # Deterministic authored plan for integration coverage only.
            script = context["narration"]
            sentences = re.split(r"(?<=[.!?])\s+", script)
            midpoint = len(sentences) // 2
            return self.text({"shared_visuals": "Keep the same track and marker.", "scenes": [
                {"narration": " ".join(sentences[:midpoint]), "goal": "Introduce the movement."},
                {"narration": " ".join(sentences[midpoint:]), "goal": "Continue the movement on the same track."},
            ]})
        if isinstance(context, dict) and "requirements" in context:
            narration = str(context.get("animation_world_text", ""))
            if not narration:
                return self.reply(400, {"error": {"message": "Exact narration context missing."}})
            if "AW_DELAY" in narration:
                time.sleep(0.75)
            if "AW_PROVIDER_FAIL" in narration:
                return self.reply(401, {"error": {"message": "Injected rejected credentials sk-secretfixture123456789."}})
            if "AW_TRANSIENT_PLAN" in narration and self.first_transient("plan"):
                return self.reply(503, {"error": {"code": "server_error", "message": "Injected temporary composition outage."}})
            if "AW_RETRY_CANCEL" in narration or "AW_PERSISTENT_TRANSIENT" in narration:
                return self.reply(429, {"error": {"code": "rate_limit_exceeded", "message": "Injected temporary rate limit."}})
            if "AW_MALFORMED" in narration:
                return self.text("{not a complete JSON document")
            if "AW_REWRITE" in narration:
                narration = "The provider rewrote the supplied narration. This must be rejected even with a valid animation."
            attempt = int(re.search(r"_a(\d+)_", context["plan_part"]["namespace"]).group(1))
            if narration == CATALYST["narration"]:
                if context.get("animation_world_request") != CATALYST["input"]:
                    return self.reply(400, {"error": {"message": "Original visual request lost before composition."}})
                # Intentionally repeat the real weak output, even on repair.
                # The workbench must detect it and still offer a draft preview.
                return self.text({"minisegments": [{"method": "brief_explanation",
                    "purpose": "Compare the reaction pathways.", "concept_ids": ["animation_world_text"],
                    "slide": copy.deepcopy(CATALYST["slide"])}]})
            if "Moon" in narration and "bulge" in narration:
                if attempt <= 2:
                    return self.text(TIDES["drafts"][attempt - 1])
                draft = context.get("rejected_draft")
                if not draft:
                    return self.reply(400, {"error": {"message": "Expected retained rejected tides draft."}})
                # Only the repair path is under test: use a bounded object/cue
                # patch and a fixture reviewer, not a claim of physical fidelity.
                objects = draft["slide"]["elements"][0]["scene"]["objects"]
                coast = next((obj for obj in objects if obj["id"] == "coast"), None)
                if coast is None:
                    # The guarded composer may have rejected the second
                    # historical draft's unrelated additions. Preserve this
                    # missing-target failure as a model patch, not an HTTP
                    # server crash that would masquerade as provider outage.
                    return self.text({"animation_world_patch": [
                        {"op": "update_object", "element": "tides", "id": "coast",
                         "set": {"x": 420}}]})
                fixed = copy.deepcopy(coast)
                fixed.pop("follow", None)
                fixed["bindings"] = {"x": "420+100*cos(t*0.5)", "y": "200+100*sin(t*0.5)"}
                return self.text({"animation_world_patch": [
                    {"op": "replace_object", "element": "tides", "id": "coast", "value": fixed}]})
            item = illustration(narration, [fact["id"] for fact in context["requirements"]])
            story = context.get("animation_world_story_context", {})
            if story.get("index") == 2 and story.get("reusable_scenes"):
                element = item["slide"]["elements"][0]
                element.pop("scene")
                element["reuse_scene"] = story["reusable_scenes"][0]["key"]
                element["reuse_patch"] = [{"op": "update_object", "element": "motion", "id": "label",
                                           "set": {"text": "Observe the next movement"}}]
            if "AW_STORYBOARD" in narration:
                # Authored, deterministic multi-beat motion; no live model.
                scene = item["slide"]["elements"][0]["scene"]
                scene["duration"] = 12
                for index, beat in enumerate(item["slide"]["beats"]):
                    count = len(item["slide"]["beats"])
                    beat["animation_windows"] = {"motion": [12 * index / count, 12 * (index + 1) / count]}
            if "AW_LOCAL_FONT" in narration:
                item["slide"]["elements"][0]["scene"]["objects"][2]["font"] = 15
            if "AW_REVIEW_REPAIR" in narration:
                if attempt == 1:
                    # Nonrepairable structural failure, distinct from semantic review.
                    item["slide"]["elements"][0]["scene"]["objects"][0]["type"] = "invalid"
                elif attempt >= 3:
                    draft = context.get("rejected_draft")
                    if not draft:
                        return self.reply(400, {"error": {"message": "Expected rejected draft for patch."}})
                    moving = copy.deepcopy(draft["slide"]["elements"][0]["scene"]["objects"][1])
                    moving["follow"]["progress"] = "1-t*pace"
                    return self.text({"animation_world_patch": [
                        {"op": "replace_object", "element": "motion", "id": "moving", "value": moving}]})
            return self.text({"minisegments": [item]})
        if isinstance(context, dict) and context.get("request") == CATALYST["input"]:
            return self.text({"title": "How Catalysts Lower Reaction Barriers", "narration": CATALYST["narration"]})
        if isinstance(context, dict) and context.get("request") == TIDES["input"]:
            return self.text(TIDES["explanation"])
        if "AW_TOPIC_MALFORMED" in prompt:
            return self.text({"title": "Invalid topic response", "narration": ""})
        return self.text({"title": "How a dragon rises", "narration": TOPIC_NARRATION})
