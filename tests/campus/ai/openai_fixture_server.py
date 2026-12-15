"""Loopback Responses API fixture; no real OpenAI credential is used."""

import io
import copy
import json
import math
import os
import re
import struct
import threading
import time
import wave
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

from lecture_curriculum_fixture import prefetch_variants
from lecture_fixture_content import authored_assessment, assessment_context_from_prompt, review_decisions, _term_question


# Shared by the transport fixture and request-accounting runner. Keep older
# recorded prompt contracts readable without rejecting the current authoring API.
FRESH_PLAN_PREFIXES = (
    "Teach every supplied requirement in order, prerequisites first, in the teacher's voice.",
    "Author a fresh connected plan of all supplied requirements, prerequisites first.",
    "Create the complete connected teaching plan for the supplied fixed curriculum portion.",
)
SEGMENT_REVIEW_PREFIXES = (
    "Review each minisegment against trusted_material, resources, units and established prerequisites.",
    "Check these proposed teaching minisegments",
)


class Handler(BaseHTTPRequestHandler):
    # The fixture records only fake request bodies, never authorization headers.
    # Native transport tests inspect these to verify the real HTTP envelope.
    requests = []
    request_sequence = 0
    request_limit = 256
    request_lock = threading.Lock()
    lecture_failures = {"segment_plan": 0, "assessment": 0}
    # Populated only by the explicit full-Main fixture exporter. Unsupported
    # requirements fail instead of receiving an unrelated generic illustration.
    fresh_items = {}
    fresh_activities = {}
    fresh_requirements = {}
    fresh_source_version = ""
    fresh_generation_evidence = []
    CHARACTER_USAGE = {"input_tokens": 101, "output_tokens": 37,
                       "input_tokens_details": {"cached_tokens": 64},
                       "output_tokens_details": {"reasoning_tokens": 8}}
    BACKGROUND_USAGE = {"input_tokens": 611, "output_tokens": 231,
                        "input_tokens_details": {"cached_tokens": 128},
                        "output_tokens_details": {"reasoning_tokens": 17}}

    def _record_request(self, body):
        with self.request_lock:
            Handler.request_sequence += 1
            Handler.requests.append({"sequence": Handler.request_sequence, "path": self.path,
                                     "received_at_ms": time.monotonic_ns() // 1_000_000, "body": body})
            del Handler.requests[:-Handler.request_limit]

    def _text(self, text, status="completed", **metadata):
        result = {"status": status, **metadata, "output": [
            {"type": "message", "content": [{"type": "output_text", "text": text}]}]}
        if getattr(self, "streaming_response", False):
            return self._reply_stream(result)
        return self._reply(200, result)

    def _reply_stream(self, result, delay=0.0):
        text = result["output"][0]["content"][0]["text"]
        middle = max(1, len(text) // 2)
        events = [{"type": "response.created", "sequence_number": 0, "response": {"status": "in_progress"}},
                  {"type": "response.output_text.delta", "sequence_number": 1, "delta": text[:middle]},
                  {"type": "response.output_text.delta", "sequence_number": 2, "delta": text[middle:]},
                  {"type": "response.completed" if result["status"] == "completed" else "response.incomplete",
                   "sequence_number": 3, "response": result}]
        packets = [("data: " + json.dumps(event, ensure_ascii=False) + "\r\n\r\n").encode() for event in events]
        try:
            self.send_response(200)
            self.send_header("Content-Type", "text/event-stream")
            self.send_header("Content-Length", str(sum(map(len, packets))))
            self.end_headers()
            for index, packet in enumerate(packets):
                # Exercise actual network fragmentation including Unicode bytes.
                for offset in range(0, len(packet), 31):
                    self.wfile.write(packet[offset:offset + 31])
                self.wfile.flush()
                if index == 1 and delay:
                    time.sleep(delay)
        except (BrokenPipeError, ConnectionResetError):
            pass

    @staticmethod
    def _character_input(body):
        try:
            data = json.loads(body.get("input", ""))
        except (ValueError, TypeError):
            return None
        if not isinstance(data, dict) or not isinstance(data.get("context"), dict) or not isinstance(data.get("player_dialogue"), str):
            return None
        return data

    @staticmethod
    def _interpret(request):
        # These authored fixture labels test orchestration, not semantic quality.
        hostile = "HTTP_FIXTURE_SEMANTIC_INSULT" in request
        result = {"event": "insult" if hostile else "chat", "tone": "hostile" if hostile else "neutral",
                "severity": 0.9 if hostile else 0.1, "meaning": "The speaker attacks the teacher's competence." if hostile else "The speaker makes a fixture conversation request.",
                "topic": "fixture conversation", "domain": "conversation", "difficulty": 0.0, "question_kind": "casual",
                "assessment_request": "social", "requested_action": "", "memories": [],
                "sincere": False, "constructive": False, "topic_changed": False,
                "important": False, "current_information": False}
        if request in (
            "Please draw a series circuit on the board and explain the single current path.",
            "Please draw a parallel circuit on the board and explain its separate branches.",
            "Please highlight that parallel circuit and explain why both branches share the same voltage.",
        ):
            result.update(event="help", domain="electronics", question_kind="academic",
                          assessment_request="clarification", difficulty=0.25,
                          meaning="The student requests a circuit illustration or its clarification.",
                          topic="circuit topology", sincere=True, constructive=True)
        if "HTTP_FIXTURE_ASSESSMENT_COPY" in request:
            result.update(assessment_request="solution", question_kind="academic", domain="math",
                          difficulty=0.5, meaning="The speaker requests help solving the assessed problem.")
        return result

    @classmethod
    def _character_details(cls, body, character_input, speech):
        context = character_input["context"]
        request = character_input["player_dialogue"]
        joint = "generate the same character's response in ONE JSON object" in body.get("instructions", "")
        emotion = context.get("emotional_state", {}).get("emotion", "steady")
        # Deliberately stale delivery exercises the production host validation
        # and bounded repair, without pretending to model a realistic person.
        if joint and "HTTP_FIXTURE_SEMANTIC_INSULT" in request:
            emotion = "sad"
        if "HTTP_FIXTURE_BAD_DELIVERY" in request:
            emotion = "invalid_fixture_emotion"
        result = {"speech": speech, "event": "", "memory": "", "memories": [],
                  "biography": None, "biography_facts": [], "belief_updates": [],
                  "delivery": {"emotion": emotion, "knowledge_mode": "personal_conversation"
                               if context.get("knowledge_restrictions", {}).get("allowed", True) else "uncertain"}}
        if joint:
            result["interpretation"] = cls._interpret(request)
            result["behavior"] = {"intention": "respond", "mode": "engage", "action": ""}
        return result

    def _reply(self, code, data):
        self._reply_bytes(code, json.dumps(data).encode(), "application/json")

    def _reply_bytes(self, code, body, content_type):
        try:
            self.send_response(code)
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        except (BrokenPipeError, ConnectionResetError):
            # Cancellation intentionally closes an actual in-flight socket.
            pass

    def _authorized(self):
        return self.headers.get("Authorization") in {
            "Bearer sk-test-12345678901234567890", "Bearer sk-replacement-12345678901234567890"}

    def do_GET(self):
        if self.headers.get("Authorization") == "Bearer sk-rate-limited-12345678901234567890":
            return self._reply(429, {"error": {"message": "rate limited"}})
        if not self._authorized():
            return self._reply(401, {"error": {"message": "secret details must stay private"}})
        if self.path == "/v1/fixture/requests":
            with self.request_lock:
                return self._reply(200, {"requests": list(self.requests)})
        if self.path == "/v1/models":
            identifiers = ["gpt-5.4-mini", "gpt-6.2-astra", "gpt-4.1",
                           "gpt-3.5-turbo", "ft:gpt-4.1-mini-2025-04-14:local:custom:id",
                           "text-embedding-3-small", "fixture-future-model", "gpt-image-2.6-sunburst",
                           "gpt-4o-mini-tts", "gpt-4o-mini-transcribe", "gpt-5-nano"]
            return self._reply(200, {"object": "list", "data": [
                {"id": identifier, "object": "model"} for identifier in identifiers
            ]})
        if self.path == "/v1/models/gpt-5.4-mini":
            return self._reply(200, {"id": "gpt-5.4-mini", "object": "model"})
        return self._reply(404, {"error": {"message": "unknown model"}})

    def do_POST(self):
        if not self._authorized():
            return self._reply(401, {"error": {"message": "secret details must stay private"}})
        if self.path == "/v1/audio/transcriptions":
            body = self.rfile.read(int(self.headers.get("Content-Length", "0")))
            if b"gpt-4o-mini-transcribe" not in body or b"RIFF" not in body or b"question.wav" not in body:
                return self._reply(400, {"error": {"message": "bad audio form"}})
            return self._reply(200, {"text": "What does the board show?"})
        try:
            body = json.loads(self.rfile.read(int(self.headers.get("Content-Length", "0"))))
        except (ValueError, TypeError):
            return self._reply(400, {"error": {"message": "bad JSON"}})
        self._record_request(body)
        self.streaming_response = bool(body.get("stream")) and self.path == "/v1/responses"
        if self.path == "/v1/responses" and "HTTP_FIXTURE_CACHE" in str(body.get("input")):
            messages = body.get("input", [])
            prefix = messages[0].get("content", []) if messages else []
            if (body.get("model") != "gpt-6.2-astra" or "instructions" in body
                    or body.get("prompt_cache_options") != {"mode": "explicit", "ttl": "30m"}
                    or not isinstance(prefix, list) or len(prefix) != 1
                    or prefix[0].get("prompt_cache_breakpoint") != {"mode": "explicit"}
                    or prefix[0].get("type") != "input_text"
                    or messages[0].get("role") != "developer"
                    or messages[-1] != {"role": "user", "content": "HTTP_FIXTURE_CACHE"}):
                return self._reply(400, {"error": {"message": "invalid reusable cache prefix"}})
            return self._text("Cache envelope accepted.", usage=self.CHARACTER_USAGE)
        # Keep exact wire envelopes above; normalize only inside the authored fixture.
        if isinstance(body.get("input"), list) and body["input"] and body["input"][0].get("role") == "developer":
            body = dict(body)
            messages = body["input"]
            body["instructions"] = messages[0]["content"]
            if isinstance(body["instructions"], list):
                body["instructions"] = "".join(part.get("text", "") for part in body["instructions"])
            body["input"] = messages[-1]["content"]
        if self.path == "/v1/responses" and body.get("input") == "HTTP_FIXTURE_STREAM":
            return self._reply_stream({"status": "completed", "model": body["model"],
                "output": [{"type": "message", "content": [{"type": "output_text", "text": "Café — complete response."}]}],
                "usage": self.CHARACTER_USAGE}, delay=0.15)
        animation_input = body.get("input", "")
        animation_image = None
        if isinstance(animation_input, list) and len(animation_input) == 1 and animation_input[0].get("role") == "user":
            parts = animation_input[0].get("content", [])
            if isinstance(parts, list) and parts:
                animation_input = parts[0].get("text", "")
                animation_image = parts[1] if len(parts) == 2 else None
        if self.path == "/v1/responses" and str(animation_input).startswith("HTTP_FIXTURE_ANIMATION:"):
            case = animation_input.split(":", 1)[1]
            constrained = body.get("text", {}).get("format") == {"type": "json_object"}
            expected_format = case not in ("plain", "fallback_plain", "ordinary")
            if case == "reject_format" and constrained:
                return self._reply(400, {"error": {"param": "text.format", "code": "unsupported_parameter"}})
            if (body.get("store") is not False or body.get("reasoning") != {"effort": "low"}
                    or body.get("stream") is not (case == "ordinary")
                    or (case != "reject_format" and constrained != expected_format)
                    or (constrained and "JSON" not in body.get("instructions", ""))):
                return self._reply(400, {"error": {"message": "animation document envelope mismatch"}})
            if case == "rendered" and (not animation_image or animation_image.get("type") != "input_image"
                    or animation_image.get("detail") != "high"
                    or not animation_image.get("image_url", "").startswith("data:image/jpeg;base64,")):
                return self._reply(400, {"error": {"message": "missing rendered-review image"}})
            if case == "refusal":
                return self._reply(200, {"status": "completed", "usage": self.CHARACTER_USAGE,
                    "output": [{"type": "message", "content": [{"type": "refusal", "refusal": "Fixture refusal."}]}]})
            if case == "incomplete":
                return self._text('{"construction":', "incomplete", usage=self.CHARACTER_USAGE,
                                  incomplete_details={"reason": "max_output_tokens"})
            if case == "malformed":
                return self._reply(200, {"status": "completed", "output": None, "usage": self.CHARACTER_USAGE})
            if case == "http_error":
                return self._reply(400, {"error": {"param": "max_output_tokens", "code": "invalid_request_error"}})
            if case == "server_error":
                return self._reply(503, {"error": {"message": "private fixture details"}})
            # Intentionally authored transport data, not live generated geometry.
            return self._text(json.dumps({"title": "Unfamiliar instrument", "parts": ["body", "reed"],
                "relationship": "reed is attached to body", "fixture": case}), usage=self.CHARACTER_USAGE)
        if self.path == "/v1/audio/speech":
            if body.get("model") != "gpt-4o-mini-tts" or body.get("response_format") != "wav":
                return self._reply(400, {"error": {"message": "wrong speech request"}})
            data = io.BytesIO()
            with wave.open(data, "wb") as audio:
                audio.setparams((1, 2, 16000, 0, "NONE", "not compressed"))
                audio.writeframes(b"".join(struct.pack("<h", int(800 * math.sin(i * .09))) for i in range(16000)))
            streamed = bytearray(data.getvalue())
            streamed[4:8] = b"\xff" * 4
            streamed[40:44] = b"\xff" * 4
            return self._reply_bytes(200, streamed, "audio/wav")
        if self.path == "/v1/images/generations":
            if body != {"model": "gpt-image-2.6-sunburst", "prompt": "Draw a blue dot", "size": "1024x1024",
                        "output_format": "png", "quality": "low", "n": 1}:
                return self._reply(400, {"error": {"message": "wrong image request"}})
            png = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGNgYPgPAAEDAQAIicLsAAAAAElFTkSuQmCC"
            return self._reply(200, {"data": [{"b64_json": png}], "usage": {"input_tokens": 4, "output_tokens": 12}})
        if self.path == "/v1/chat/completions" and body.get("model") == "gpt-3.5-turbo":
            messages = body.get("messages", [])
            if messages and "HTTP_FIXTURE_CHAT_LIMIT" in str(messages[-1].get("content", "")):
                return self._reply(200, {"choices": [{"message": {"content": "An unfinished answer"}, "finish_reason": "length"}]})
            if body.get("messages") != [{"role": "user", "content": "test prompt"}]:
                return self._reply(400, {"error": {"message": "wrong chat request"}})
            return self._reply(200, {"choices": [{"message": {"content": "legacy answer"}}],
                                     "usage": {"prompt_tokens": 5, "completion_tokens": 3}})
        if self.path == "/v1/moderations":
            if body.get("model") != "omni-moderation-latest":
                return self._reply(400, {"error": {"message": "bad moderation model"}})
            return self._reply(200, {"results": [{"flagged": body.get("input") == "flag this"}]})
        instructions = str(body.get("instructions", ""))
        if self.path == "/v1/responses" and instructions.startswith("HTTP_FIXTURE_GENERATE_DOSSIER"):
            try:
                data = json.loads(body.get("input", ""))
            except (ValueError, TypeError):
                return self._reply(400, {"error": {"message": "invalid background context"}})
            if (not isinstance(data, dict) or body.get("store") is not False
                    or not 4096 <= int(body.get("max_output_tokens", 0)) <= 16000
                    or "_character_background" in body):
                return self._reply(400, {"error": {"message": "invalid population request envelope"}})
            time.sleep(max(0, min(3.0, float(data.get("delay_ms", 1200)) / 1000)))
            if data.get("reject_credentials"):
                return self._reply(403, {"error": {"message": "fixture credential rejection"}})
            return self._text(json.dumps({"fixture_dossier": str(data.get("marker", ""))}),
                              usage=self.BACKGROUND_USAGE)
        if self.path == "/v1/responses" and instructions.startswith("Interpret one perceived interaction"):
            character_input = self._character_input(body)
            if character_input is None or body.get("store") is not False or int(body.get("max_output_tokens", 0)) < 900:
                return self._reply(400, {"error": {"message": "invalid semantic character envelope or budget"}})
            if "TEST_INJECTION" in instructions:
                return self._reply(400, {"error": {"message": "player input reached semantic instructions"}})
            return self._text(json.dumps(self._interpret(character_input["player_dialogue"])), usage=self.CHARACTER_USAGE)
        if self.path == "/v1/responses" and (
                "You are teaching a simulator classroom" in instructions
                or str(body.get("input", "")).startswith("You are teaching a simulator classroom")):
            if body.get("store") is not False:
                return self._reply(400, {"error": {"message": "visual requests must not be stored"}})
            prompt = body["input"]
            request = json.loads(prompt)["player_dialogue"] if instructions else prompt.split(" Student request: ")[-1]
            if request == "Please draw a series circuit on the board and explain the single current path.":
                plan = {"speech": "The two resistors share one continuous current path. The same current passes through both resistors.",
                        "action": {"op": "board", "command": {"op": "draw", "id": "fixture_series", "lesson_diagram": "series"}}}
            elif request == "Please draw a parallel circuit on the board and explain its separate branches.":
                plan = {"speech": "The resistors form separate branches between the same two junctions. Each branch has the same voltage across those junctions.",
                        "action": {"op": "board", "command": {"op": "draw", "id": "fixture_parallel", "lesson_diagram": "parallel"}}}
            elif request == "Please highlight that parallel circuit and explain why both branches share the same voltage.":
                plan = {"speech": "Both branches connect to the same pair of junctions. Those shared endpoints set the same potential difference across each branch.",
                        "action": {"op": "board", "command": {"op": "highlight", "id": "fixture_parallel", "enabled": True}}}
            elif "pause" in request.lower() and "cue" not in request.lower():
                plan = {"speech": "I have paused the moving arrow.", "action": {"op": "pause"}}
            elif "twice" in request.lower():
                plan = {"speech": "The frequency is now twice as high.",
                        "action": {"op": "parameter", "id": "frequency", "value": 2}}
            else:
                plan = {"speech": "Watch how the arrow's angle changes with time.", "action": {"op": "create", "scene": {
                    "version": 1, "title": "Rotating phasor", "duration": 12, "loop": True,
                    "parameters": {"frequency": [1, 0.2, 3]},
                    "objects": [
                        {"type": "circle", "id": "dial", "x": 300, "y": 285, "radius": 150, "color": "82c8dc"},
                        {"type": "arrow", "id": "phasor", "x": 300, "y": 285, "width": 145,
                         "height": 0, "color": "ffc671", "bindings": {"rotation": "t * 90 * frequency"}},
                        {"type": "graph", "id": "wave", "x": 495, "y": 140, "width": 415, "height": 290,
                         "color": "46dfc1", "function": "sin(u * frequency)"},
                    ],
                }}}
                if "pause cue" in request.lower():
                    plan["action"]["scene"]["cues"] = [
                        {"id": "inspect", "at": 1.25, "label": "Inspect the phasor", "pause": True}
                    ]
            if "HTTP_FIXTURE_VISUAL_LONG" in request:
                plan["speech"] = "The arrow and the graph show the same cycle from two different viewpoints. " * 16
                plan["speech"] = plan["speech"].strip()
                plan.update(memory="", memories=[], biography=None, biography_facts=[], belief_updates=[])
            if instructions and ("Return JSON:" in instructions or "Return JSON with speech," in instructions
                                 or "Return compact JSON with speech as the first key" in instructions):
                character_input = self._character_input(body)
                if character_input is None:
                    return self._reply(400, {"error": {"message": "missing visual character context"}})
                details = self._character_details(body, character_input, plan["speech"])
                if self._interpret(request).get("domain") == "electronics" and character_input["context"].get("knowledge_restrictions", {}).get("allowed", True):
                    details["delivery"]["knowledge_mode"] = "explain"
                details.update(plan)
                plan = details
            return self._text(json.dumps(plan), usage=self.CHARACTER_USAGE)
        if self.path == "/v1/responses" and (
            instructions.startswith(("You are ", "Portray the campus person described in character_core."))
            or str(body.get("input", "")).startswith(("You are a fictional classroom instructor", "Speak in character as this classroom instructor"))
        ):
            if instructions:
                character_input = self._character_input(body)
                if character_input is None:
                    return self._reply(400, {"error": {"message": "missing character context or player dialogue"}})
                if "TEST_INJECTION" in instructions:
                    return self._reply(400, {"error": {"message": "player content reached trusted instructions"}})
            if body.get("store") is not False:
                return self._reply(400, {"error": {"message": "request stored"}})
            request = character_input["player_dialogue"] if instructions else str(body.get("input", ""))
            if (os.environ.get("LABVOLT_FIXTURE_LECTURE_RENDEZVOUS") == "1"
                    and request in ("Can you explain why a voltmeter needs two connection points?", "Can you explain how the displayed equation relates to its graph?")):
                # A bounded provider delay keeps the two-peer interruption
                # scenario observable while the host queues concurrent input.
                time.sleep(1.0)
            if "HTTP_FIXTURE_OUTPUT_LIMIT" in request:
                return self._text('{"speech":"An unfinished answer', "incomplete", incomplete_details={"reason": "max_output_tokens"})
            if "HTTP_FIXTURE_UNFINISHED_RESPONSE" in request:
                return self._text("A response that must not be delivered", "incomplete", incomplete_details={"reason": "content_filter"})
            if "HTTP_FIXTURE_TRUNCATED_HTTP" in request:
                return self._reply_bytes(200, b'{"status":"completed","output":[', "application/json")
            if "HTTP_FIXTURE_OVERSIZED_TEXT" in request:
                return self._text("A complete fixture sentence. " * 650)
            if "HTTP_FIXTURE_BAD_DIALOGUE_JSON" in request:
                return self._text('{"speech":"This JSON never closes')
            answer = "The board shows a current path."
            if request == "Can you explain how the displayed equation relates to its graph?":
                answer = "Each point pairs an input with the output obtained by substituting that input into the equation. Check the axis labels and the allowed input values when interpreting the graph."
            elif request == "Why is it important to check the units or domain before using the displayed relationship?":
                answer = "The domain states which inputs are allowed. Units identify the quantities, so the same numerical value can mean different things on differently labeled axes."
            if instructions and character_input["context"].get("activity", {}).get("phase") == "assignment":
                answer = "That part is yours to work out."
            if "HTTP_FIXTURE_LONG_SPEECH" in request:
                answer = ("This complete sentence belongs to a long fixture explanation. " * 20).strip()
            if ("Return JSON with speech," in instructions or "Return JSON: {speech," in instructions
                    or "Return compact JSON with speech as the first key" in instructions):
                joint = "generate the same character's response in ONE JSON object" in instructions
                if not joint and "decision" not in character_input["context"]:
                    return self._reply(400, {"error": {"message": "missing authoritative character decision"}})
                if int(body.get("max_output_tokens", 0)) < 1400:
                    return self._reply(400, {"error": {"message": "character speech budget is too small"}})
                answer = json.dumps(self._character_details(body, character_input, answer))
            return self._text(answer, usage=self.CHARACTER_USAGE)
        if self.path == "/v1/responses" and body.get("store") is False:
            request_input = body.get("input")
            if isinstance(request_input, str) and request_input.startswith(FRESH_PLAN_PREFIXES):
                context = json.loads(request_input[request_input.rfind("\n") + 1:])
                requirements = context.get("requirements", [])
                if self.fresh_source_version and context.get("source_version") != self.fresh_source_version:
                    return self._reply(400, {"error": {"message": "Fresh fixture belongs to a different complete course source"}})
                missing = [fact.get("id") for fact in requirements if fact.get("id") not in self.fresh_items]
                if missing:
                    return self._reply(400, {"error": {"message": "No explicit fresh presentation fixture for: " + ", ".join(missing)}})
                for fact in requirements:
                    original = self.fresh_requirements.get(fact["id"])
                    if original is not None and any(fact.get(key) != original.get(key) for key in ("text", "title", "kind", "requires")):
                        return self._reply(400, {"error": {"message": "Fresh fixture source differs from the actual requested requirement: " + fact["id"]}})
                if not context.get("session", {}).get("session_id"):
                    return self._reply(400, {"error": {"message": "Fresh fixture request omitted its session identity"}})
                items = []
                for fact in requirements:
                    items.append(copy.deepcopy(self.fresh_items[fact["id"]]))
                    for activity in self.fresh_activities.get(fact["id"], []):
                        if activity["method"] in context.get("available_methods", []):
                            items.append(copy.deepcopy(activity))
                if any(item["method"] not in context.get("available_methods", []) for item in items):
                    return self._reply(400, {"error": {"message": "Fixture method is unavailable in this actual stage"}})
                # Both main segments may prepare concurrently. Fail only the
                # quantities portion; preserve its first valid composition and
                # let the independent nodes segment finish normally.
                with self.request_lock:
                    remaining = self.lecture_failures.get("segment_plan", 0)
                    injected = remaining > 0 and any(":quantities:" in fact["id"] for fact in requirements)
                    if injected:
                        self.lecture_failures["segment_plan"] = remaining - 1
                        for item in items:
                            if remaining != 2 or not item["concept_ids"][0].endswith(":charge"):
                                item.pop("slide", None)
                    self.fresh_generation_evidence.append({
                        "session_id": context["session"]["session_id"], "segment_id": context["segment_id"],
                        "source_version": context["source_version"], "requirement_ids": [fact["id"] for fact in requirements],
                        "portion": context.get("plan_part", {}), "injected_invalid_slides": injected,
                        "returned_valid_ids": [item["concept_ids"][0] for item in items if "slide" in item],
                    })
                plan = {"version": 1, "session_id": context["session"]["session_id"],
                        "segment_id": context["segment_id"], "source_version": context["source_version"], "minisegments": items}
                return self._text(json.dumps(plan), usage=self.BACKGROUND_USAGE)
            if isinstance(request_input, str) and request_input.startswith("Create the COMPLETE ordered teaching plan"):
                if self.lecture_failures.get("segment_plan", 0) > 0:
                    self.lecture_failures["segment_plan"] -= 1
                    return self._text('{"version":1,"minisegments":[]}', usage=self.BACKGROUND_USAGE)
                context = json.loads(request_input[request_input.rfind("\n{") + 1:])
                items = []
                teacher = context["teacher"]["id"]
                for fact in context["requirements"]:
                    method = "consult_notes" if teacher == "mr_bro" else "detailed_explanation"
                    item = {"id": f"m{len(items)+1}", "method": method,
                            "purpose": "Explain the meaning and application of " + fact["title"],
                            "concept_ids": [fact["id"]], "depends_on": [items[-1]["id"]] if items else [],
                            "narration": fact["text"]}
                    if teacher == "dr_volts" and "draw_board" in context["available_methods"]:
                        diagram = {"Current and charge flow": "conductor", "Alternating current": "ac_wave"}.get(fact["title"])
                        if diagram:
                            item.update(method="draw_board", diagram=diagram)
                    items.append(item)
                    if teacher == "mr_bro" and fact["kind"] == "example":
                        items.append({"id": f"m{len(items)+1}", "method": "independent_example",
                                      "purpose": "Work through the supplied example using the course notes.",
                                      "concept_ids": [fact["id"]], "depends_on": [item["id"]],
                                      "narration": "Use the notes to work through this example and check the units.",
                                      "material": fact["text"], "task": "Explain each step in the supplied working and verify the units."})
                # Actual model-selected practice with an authored question; the
                # host still validates grounding, delivery and learner inputs.
                if ("individual_practice" in context["available_methods"]
                        and not context["classroom"].get("completed_activity_counts", {}).get("classroom_event", 0)):
                    fact = context["requirements"][-1]
                    terms = re.findall(r"\b[A-Za-z]{5,}\b", fact["text"])
                    answer = terms[0] if terms else "concept"
                    items.append({"id": f"m{len(items)+1}", "method": "individual_practice",
                                  "purpose": "Apply the final concept to a concrete source-based question.",
                                  "concept_ids": [fact["id"]], "depends_on": [items[-1]["id"]],
                                  "narration": "Try the supplied practice question and check your reasoning.",
                                  "task": "Complete the statement using the term supported by the material.",
                                  "question": {"prompt": fact["text"].replace(answer, "____", 1), "answer": answer,
                                               "distractors": ["fixture alpha", "fixture beta", "fixture gamma"]}})
                plan = {"version": 1, "segment_id": context["segment_id"],
                        "source_version": context["source_version"], "minisegments": items}
                if "HTTP_FIXTURE_LARGE_PLAN_WIRE" in request_input:
                    # Artificial size-boundary test, not a claim about live model output.
                    # This structured request must not pay SSE event overhead.
                    if self.streaming_response:
                        return self._reply(400, {"error": {"message": "segment plans must be buffered"}})
                    authored = json.dumps(plan)
                    authored = "{" + " " * max(0, 50000 - len(authored)) + authored[1:]
                    return self._text(authored, usage=self.BACKGROUND_USAGE, fixture_envelope_padding="x" * 280000)
                return self._text(json.dumps(plan), usage=self.BACKGROUND_USAGE)
            if isinstance(request_input, str) and request_input.startswith(SEGMENT_REVIEW_PREFIXES):
                items = json.loads(request_input[request_input.rfind("\n[") + 1:])
                return self._text(json.dumps({"decisions": [{"id": item["id"], "valid": True,
                    "reason": "Explicitly mocked semantic review for transport testing."} for item in items]}), usage=self.BACKGROUND_USAGE)
            if isinstance(request_input, str) and request_input.startswith("Author an actual, complete 20-minute lecture assessment"):
                if self.lecture_failures["assessment"] > 0:
                    self.lecture_failures["assessment"] -= 1
                    return self._text('{"version":2,"questions":[]}', usage=self.BACKGROUND_USAGE)
                context = assessment_context_from_prompt(request_input)
                return self._text(json.dumps(authored_assessment(context)), usage=self.BACKGROUND_USAGE)
            if isinstance(request_input, str) and request_input.startswith("Review this assessment against only"):
                items = json.loads(request_input.split(" Questions: ", 1)[1])
                return self._text(json.dumps(review_decisions(items)), usage=self.BACKGROUND_USAGE)
            if isinstance(request_input, str) and request_input.startswith("Prepare reusable grounded classroom content"):
                return self._text(json.dumps(prefetch_variants(request_input)), usage=self.CHARACTER_USAGE)
            if isinstance(request_input, str) and request_input.startswith("Author 8 short classroom practice questions"):
                context = json.loads(request_input.split(" Curriculum: ", 1)[1])
                questions = []
                for i in range(len(context["sources"])):
                    try:
                        questions.append(_term_question(context, i, "choice", len(questions)))
                    except ValueError:
                        continue  # Formula-only sources are not cloze questions.
                    if len(questions) == 8:
                        break
                return self._text(json.dumps({"version": 2, "questions": questions}), usage=self.BACKGROUND_USAGE)
            if isinstance(request_input, str) and request_input.startswith("Review proposed classroom narration before it is spoken"):
                items = json.loads(request_input.split(" Items: ", 1)[1])
                return self._text(json.dumps(review_decisions(items)), usage=self.CHARACTER_USAGE)
            if isinstance(request_input, str) and request_input.startswith("Review each classroom question solely"):
                items = json.loads(request_input.split(" Items: ", 1)[1])
                return self._text(json.dumps(review_decisions(items)), usage=self.BACKGROUND_USAGE)
            if isinstance(request_input, str) and request_input.startswith("Choose one answer."):
                if (body.get("model") != "gpt-5.4-mini" or body.get("service_tier") != "default"
                        or body.get("max_output_tokens") != 512 or body.get("reasoning") != {"effort": "low"}):
                    return self._reply(400, {"error": {"message": "comparison request shape was wrong"}})
                return self._reply(200, {"status": "completed", "model": "gpt-5.4-mini-2026-03-17",
                                         "service_tier": "default", "reasoning": {"effort": "low"},
                                         "usage": {"input_tokens": 10, "output_tokens": 20,
                                                   "output_tokens_details": {"reasoning_tokens": 8}},
                                         "output": [{"type": "message", "content": [{"type": "output_text", "text": "B"}]}]})
            if isinstance(request_input, str) and request_input.startswith("Prepare an assessment based on the supplied class"):
                plan = {"focus": "evidence", "scenarios": [37, 526, 1044]}
                context = json.loads(request_input.split("Course context: ", 1)[1])
                if os.environ.get("LABVOLT_FIXTURE_EXPLANATIONS") == "1" and context.get("taught_statements"):
                    plan["explanations"] = [{"prompt": "Explain the first idea taught in this lecture.", "sources": [0]}]
                if os.environ.get("LABVOLT_FIXTURE_AUTHORED") == "1":
                    evidence = context.get("taught_statements", [])
                    concepts = []
                    for index, statement in enumerate(evidence):
                        for match in re.finditer(r"\b[A-Za-z]{4,}\b", statement):
                            word = match.group()
                            if statement.count(word) == 1:
                                concepts.append({"source": index, "blank": word,
                                                 "distractors": ["fixturealpha", "fixturebeta", "fixturegamma"]})
                                break
                        if len(concepts) == 2:
                            break
                    plan["concepts"] = concepts
                    if len(evidence) >= 3:
                        plan["explanations"] = [
                            {"prompt": f"Explain taught idea number {index + 1} in your own words.", "sources": [index]}
                            for index in range(3)
                        ]
                if context.get("diagram_targets"):
                    plan["diagram_target"] = context["diagram_targets"][0]
                return self._reply(200, {"status": "completed", "output": [{"type": "message", "content": [{"type": "output_text", "text": json.dumps(plan)}]}]})
            if (isinstance(request_input, str) and request_input.startswith("Grade the student's explanations")
                    and os.environ.get("LABVOLT_FIXTURE_EXPLANATIONS") == "1"):
                payload = json.loads(request_input.split("Assessment data: ", 1)[1])
                items = [{"index": item["index"], "criteria": [0.5] * len(item["rubric"]),
                          "feedback": "A partially correct fixture answer."} for item in payload["items"]]
                time.sleep(0.5)
                return self._reply(200, {"status": "completed", "output": [{"type": "message", "content": [{"type": "output_text", "text": json.dumps({"items": items})}]}]})
            if isinstance(request_input, str) and request_input.startswith("Plan the learning segments for this lecture."):
                context = json.loads(request_input.split("Illustrated lesson data: ", 1)[1])
                rows = []
                for stage in context["trusted_stages"]:
                    facts = max(1, len(stage["ordered_facts"]))
                    rows.append([1, facts] if facts > 1 and stage["role"] == "concept" else [facts])
                plan = {"segment_ends": rows}
                return self._reply(200, {"status": "completed", "output": [{"type": "message", "content": [{"type": "output_text", "text": json.dumps(plan)}]}]})
            if request_input == "Reply with the single word Ready.":
                if body.get("model") not in {"gpt-5.4-mini", "gpt-4.1"}:
                    return self._reply(403, {"error": {"message": "unavailable model"}})
                return self._reply(200, {"status": "completed", "output": [{"type": "message", "content": [{"type": "output_text", "text": "Ready"}]}]})
            if isinstance(request_input, str) and request_input.startswith("You are an assistant inside a fictional campus browser"):
                return self._reply(200, {"status": "completed", "output": [{"type": "message", "content": [{"type": "output_text", "text": '{"answer":"Page answer"}'}]}]})
            if isinstance(request_input, list) and request_input and isinstance(request_input[0], dict):
                parts = request_input[0].get("content", [])
                if len(parts) == 2 and parts[0].get("type") == "input_text" and parts[1].get("type") == "input_image" and str(parts[1].get("image_url", "")).startswith("data:image/jpeg;base64,"):
                    return self._reply(200, {"status": "completed", "output": [{"type": "message", "content": [{"type": "output_text", "text": '{"answer":"Image answer"}'}]}]})
        if self.path != "/v1/responses" or body.get("store") is not False or body.get("max_output_tokens") != 64 or body.get("input") != "test prompt":
            return self._reply(400, {"error": {"message": "request shape was wrong"}})
        if body.get("model") == "gpt-6.2-astra" and body.get("reasoning") != {"effort": "max"}:
            return self._reply(400, {"error": {"message": "wrong thinking effort"}})
        self._reply(200, {"status": "completed",
                          "usage": {"input_tokens": 10, "output_tokens": 20,
                                    "output_tokens_details": {"reasoning_tokens": 8}},
                          "output": [{"type": "message", "content": [{"type": "output_text", "text": "fixture answer"}]}]})

    def log_message(self, *_args):
        pass


if __name__ == "__main__":
    ThreadingHTTPServer(("127.0.0.1", int(os.environ.get("LABVOLT_OPENAI_FIXTURE_PORT", "28768"))), Handler).serve_forever()
