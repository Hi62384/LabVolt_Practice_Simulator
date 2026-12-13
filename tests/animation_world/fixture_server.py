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
CONSTRUCTION = json.loads(Path(__file__).with_name("construction_fixture.json").read_text(encoding="utf-8"))
EXAMPLES = [
    "Explain how a pulley trades pulling distance for force. Animate the rope and rising load.",
    "Explain how a seed germinates. Animate roots and a shoot growing toward light.",
]

TOPIC_NARRATION = (
    "The little dragon moves along a rising path. "
    "Its wings push air down, and the upward force helps support its weight."
)

# These are deliberately authored transport fixtures. Their review decisions
# exercise orchestration and do not evaluate an AI model's scientific quality.
LENGTH_BRIEF = (
    "The bright marker is a circle moving along the straight path. "
    "Its position tells us where it is relative to the starting point. "
    "As the marker moves right, its distance from that point increases."
)
LENGTH_BAD_NARRATION = (
    "The bright marker is a triangle. Its position changes along the straight path as time passes."
)
LENGTH_CORRECTED = (
    "The bright marker is a circle. Its position changes along the straight path as time passes."
)
LENGTH_LATER = (
    "The second marker moves along its own straight path. We compare its position with its starting point."
)


def length_topic_plan(request: str, mode: str, feedback: list) -> dict:
    """Return authored inputs for length/retry tests, never live teaching evidence."""
    tag = request.split()[0]
    lines = [LENGTH_BRIEF]
    if tag in ("AW_LENGTH_REPAIR", "AW_LENGTH_LARGE_CORRECTION", "AW_LENGTH_REPAIR_OUTAGE"):
        lines = [LENGTH_BAD_NARRATION]
        if tag == "AW_LENGTH_REPAIR_OUTAGE":
            lines.append(LENGTH_LATER)
    elif tag in ("AW_LENGTH_OVERLONG_ONCE", "AW_LENGTH_OVERLONG_ALWAYS"):
        if tag.endswith("ALWAYS") or not feedback:
            lines = ["The bright marker moves along the path while we compare its position. " * 9]
    elif tag in ("AW_LENGTH_MULTI", "AW_LENGTH_METADATA"):
        lines = [
            "The first marker moves along the straight path.",
            "The second marker moves along the same straight path.",
            "The third marker moves along another straight path.",
        ] if tag == "AW_LENGTH_MULTI" else [LENGTH_CORRECTED, LENGTH_LATER]
    elif mode == "standard":
        lines[0] += (" The path stays fixed so we can compare two positions using the same reference. "
                     "Position and distance describe different things: one locates the marker, while the other "
                     "compares how far it is from the starting point. We follow the circle itself as it moves.")
    elif mode == "detailed":
        lines[0] += (" The path stays fixed so we can compare two positions using the same reference. "
                     "Position and distance describe different things: one locates the marker, while the other "
                     "compares how far it is from the starting point. The horizontal path supplies a shared "
                     "direction and scale for our comparison. We watch the moving circle rather than the "
                     "stationary label. A later position lies farther right than an earlier one in this example. "
                     "This is an illustrative path, not a measurement taken from a real moving object. "
                     "The final view lets us compare the marker with the same reference that we used at the start.")
    lines = [line.strip() for line in lines]
    scenes = []
    for index, narration in enumerate(lines):
        scenes.append({"narration": narration, "goal": f"Compare marker {index + 1} with its starting point.",
                       "objectives": [f"marker {index + 1} position"],
                       "required_relationships": [f"marker {index + 1} follows its straight path"],
                       "dependencies": [f"scene_{index}"] if index else [], "intent": "process"})
    if tag == "AW_LENGTH_METADATA":
        for index, scene in enumerate(scenes):
            scene["goal"] = f"Compare marker {index + 1}. " + "Preserve the shared reference and all supplied relationships. " * 5
            scene["objectives"] = [f"Scene {index + 1} objective {item + 1}: " + ("Compare the moving marker with the fixed reference and retain the complete given observation. " * 3)[:208] for item in range(10)]
            scene["required_relationships"] = [f"Scene {index + 1} relationship {item + 1}: " + ("The bright marker stays on its straight path while its changing position remains visible. " * 3)[:205] for item in range(10)]
    result = {"title": "Authored marker length fixture", "narration": " ".join(lines),
              "visual_complexity": "complex" if len(scenes) > 1 else "simple",
              "learning_plan": {"learning_objective": "Compare changing positions",
                                "requested_concepts": [f"marker {i + 1} position" for i in range(len(scenes))],
                                "shared_visuals": "Keep a bright circle on a blue straight path with a readable position label.",
                                "shared_model": {"assumptions": ["Illustrative path, not measured data."],
                                                 "coordinate_convention": "Rightward x", "units": {"position": "px"}},
                                "scenes": scenes}}
    if tag == "AW_LENGTH_BAD_PLAN":
        result["learning_plan"]["scenes"][0]["narration"] = "A malformed partition rewrites the supplied explanation."
    return result


# Exact reported requests. The following are TEST-AUTHORED explanation plans,
# not recorded provider responses and not evidence of live scientific review.
AC_TOPIC = "Explain how alternating current changes direction, showing electrons moving back and forth inside a wire, the changing polarity of the AC source, and a synchronized sine wave."
OXBOW_TOPIC = "Explain how a river bend becomes an oxbow lake. Animate a top-down river as the outer banks erode, sand builds up on the inner banks, and a flood cuts through the narrowing neck. Narrate how sediment seals off the old bend."


def reported_topic_plan(request: str) -> dict:
    if request == AC_TOPIC:
        title = "Alternating current changes direction"
        shared = ("Use the same simple AC source, straight resistive wire and current graph in each view. "
                  "Place positive and negative terminal signs outside the source with distinct readable colors. "
                  "The signed graph uses time along the horizontal axis and current in amperes along the vertical axis. "
                  "Use one shared phase variable for source polarity, signed current, electron motion and the graph marker. "
                  "The electron displacement is illustrative rather than microscopic scale.")
        assumptions = ["Ideal resistive circuit, so source voltage and current have the same phase.",
                       "Electron drift is opposite to conventional current in the wire.",
                       "Use a slowed illustrative cycle, not a claim about actual electron speed."]
        rows = [
            ("In this simple circuit, the AC source pushes charge through a wire. When the source has one polarity, the conventional current points one way and the electrons drift the other way.",
             "Identify the source, wire, and two different directions in one circuit.",
             ["AC source polarity", "Electron drift", "Conventional current"],
             ["Positive signed current and the electron drift point in opposite directions.", "Both terminal signs stay outside the source."]),
            ("The source voltage passes through zero and then reverses polarity. The current in this resistive circuit also passes through zero and reverses, so the electrons move back the other way.",
             "Show zero current and the reversal continuously, without jumping to a new circuit.",
             ["Zero crossing", "Changing polarity", "Back-and-forth electron movement"],
             ["Both signs become neutral at zero.", "The source and wire remain connected while the current direction reverses."]),
            ("The graph shows current against time. Its positive and negative halves describe opposite directions, not positive and negative electrons. The moving point on the graph matches the current at that moment.",
             "Connect the same physical change to the moving sine-wave marker.",
             ["Signed current", "Sine wave", "Synchronization"],
             ["Current, graph marker and terminal signs use a common phase.", "At the zero crossing the signed current arrow vanishes."]),
        ]
    else:
        title = "How an oxbow lake forms"
        shared = ("Use a fixed overhead view of the same river and floodplain. Blue indicates water, tan indicates "
                  "new sediment and muted green indicates land. Keep the direction of flow recognizable. "
                  "Show river banks changing shape rather than unrelated arrows, and keep the developing bend "
                  "in the same place across scenes. Show the new channel and old bend as distinct water paths "
                  "once the cutoff occurs, then show sediment closing both connections.")
        assumptions = ["Illustrative river bend, not a survey of one real river.",
                       "Outer-bank erosion and inner-bank deposition gradually move and reshape a bend.",
                       "A flood may cut through a sufficiently narrow neck; sediment can isolate the old bend."]
        rows = [
            ("A river flows around a bend. Water can erode the outer bank while sand and other sediment build up along the inner bank. Over time this changes the shape of the bend.",
             "Show actual changes to the two banks in a stable top-down view.",
             ["Outer-bank erosion", "Inner-bank deposition"],
             ["The land-water boundary retreats on the eroding bank.", "New sediment occupies part of the old water area at the inner bank."]),
            ("As the bend grows, the two sides of the river can come closer together. The thin strip of land between them is called the neck, and the river still follows the longer curved route.",
             "Make the narrowing neck visible without disconnecting the original river.",
             ["Bend growth", "Narrow neck"],
             ["The gap between the approaching banks becomes smaller.", "The water remains connected along the original bend."]),
            ("During a flood, water may cut a shorter channel through the narrow neck. More water then follows the new route instead of flowing around the long bend.",
             "Show the continuous river before and after a cutoff through the neck.",
             ["Flood cutoff", "New channel"],
             ["Water visibly occupies the new channel.", "The old bend remains present beside the new channel."]),
            ("Sediment builds up at the two ends of the old bend. When those connections close, the curved body of water is separated from the main river. This is an oxbow lake.",
             "Show both connections sealing and the separated crescent-shaped lake.",
             ["Sediment seals the ends", "Isolated oxbow lake"],
             ["Both former connections contain sediment.", "The main river remains continuous while the old bend is isolated."]),
        ]
    scenes = [{"narration": narration, "goal": goal, "objectives": objectives,
               "required_relationships": relations, "dependencies": [], "intent": "process"}
              for narration, goal, objectives, relations in rows]
    return {"title": title, "narration": " ".join(scene["narration"] for scene in scenes),
            "visual_complexity": "complex",
            "learning_plan": {"learning_objective": title, "shared_visuals": shared,
                              "shared_model": {"assumptions": assumptions},
                              "requested_concepts": [objective for scene in scenes for objective in scene["objectives"]],
                              "scenes": scenes}}


def illustration(narration: str, concept_ids: list[str]) -> dict:
    """A small authored motion document, not a pretend general AI generator."""
    if narration == CONSTRUCTION["narration"]:
        sentences = re.split(r"(?<=[.!?])\s+", narration)
        return {"method": "brief_explanation", "purpose": "Observe the preserved attachments in a custom rotating assembly.",
                "concept_ids": concept_ids, "depends_on": [], "slide": {
                    "title": "A wheel built from a custom recipe", "elements": [
                        {"id": "motion", "kind": "animation", "stage": 0,
                         "scene": copy.deepcopy(CONSTRUCTION["scene"])}],
                    "beats": [{"id": f"b{i + 1}", "narration": sentence, "stage": 0,
                               "intent": "continuous", "focus_ids": ["motion.rotor"],
                               "reveal_ids": ["motion"] if i == 0 else [],
                               "animation_windows": {"motion": [i * 4, (i + 1) * 4]}}
                              for i, sentence in enumerate(sentences)]}}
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


def review_checks(item, frames=None):
    """Authored protocol fixtures, never presented as live scientific review."""
    objects = []
    for element in item.get("slide", {}).get("elements", []):
        for obj in element.get("scene", {}).get("objects", []):
            if obj.get("type") not in ("group", "camera", "text", "equation", "value"):
                objects.append(element["id"] + "." + obj["id"])
        if not objects:
            objects.append(element["id"])
    requirements = item.get("animation_world_story_context", {}).get("required_relationships", [])
    cited_frame = None
    if frames is not None:
        # A fixture that received actual pixels must cite geometry present in
        # the same supplied frame map; source-only acceptance is insufficient.
        for frame in frames:
            visible = frame.get("visible_objects", [])
            actual = [ref for ref in objects if ref in visible or any(
                value.startswith(ref + ".") for value in visible)]
            if actual:
                objects = actual
                cited_frame = int(frame["frame"])
                break
        if cited_frame is None:
            return []
    checks = [{"relationship": relation, "objects": objects[:3],
               "evidence": ("Authored transport fixture: the supplied renderer frame contains the cited visible scene geometry; this is not live scientific review."
                            if cited_frame is not None else
                            "Authored protocol fixture: source geometry, time bindings and beat windows retain the requested demonstration."),
               "source": "rendered_frame" if cited_frame is not None else "source_spec"}
              for relation in (requirements or ["Authored fixture demonstration"])] if objects else []
    if cited_frame is not None:
        for check in checks:
            check["frame_index"] = cited_frame
    return checks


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

    def reasoning_exhausted(self, body):
        # Reproduce the reported Responses API incomplete result. All
        # output tokens were reasoning tokens, with no final output text.
        limit = int(body.get("max_output_tokens", 0))
        return self.reply(200, {"id": "fixture-reasoning-exhausted", "model": self.response_model,
                                "status": "incomplete",
                                "incomplete_details": {"reason": "max_output_tokens"},
                                "reasoning": body.get("reasoning", {}),
                                "usage": {"input_tokens": 715, "output_tokens": limit,
                                          "output_tokens_details": {"reasoning_tokens": limit}},
                                "output": [{"type": "reasoning", "summary": []}]})

    def text(self, value, fragmented=False):
        text = value if isinstance(value, str) else json.dumps(value)
        result = {"id": "fixture-animation-world", "status": "completed",
                  "model": getattr(self, "response_model", "gpt-5.4-mini"),
                  "usage": {"input_tokens": 100, "output_tokens": 80},
                  "output": [{"type": "message", "content": [{"type": "output_text", "text": text}]}]}
        if getattr(self, "streaming", False):
            events = [{"type": "response.created", "sequence_number": 0, "response": {"status": "in_progress"}}]
            # A legal but highly fragmented stream: each tiny output delta
            # repeats event metadata. Its compact terminal document is small.
            parts = list(text) if fragmented else [text]
            for sequence, part in enumerate(parts, 1):
                events.append({"type": "response.output_text.delta", "sequence_number": sequence,
                               "item_id": "msg_fixture_animation_document", "output_index": 0,
                               "content_index": 0, "delta": part, "logprobs": []})
            events.append({"type": "response.completed", "sequence_number": len(events), "response": result})
            wire = b"".join(("data: " + json.dumps(event) + "\r\n\r\n").encode() for event in events)
            if fragmented:
                assert len(wire) > 262144 and len(json.dumps(result).encode()) < 65536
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
        self.response_model = str(body.get("model", "gpt-5.4-mini"))
        if self.path == "/v1/audio/speech":
            spoken = str(body.get("input", ""))
            # The exact manual meter reference uses deliberately different PCM
            # durations and one slow response. A text-weighted timeline cannot
            # reconstruct these boundaries. These are test tones, not speech.
            frames = 14400
            if spoken.startswith("Our twelve volt source drives one amp"):
                time.sleep(0.65)
            elif spoken.startswith("Think of the voltmeter as a measuring device"):
                frames = 36000
            elif spoken.startswith("Both branches connect to the same two points"):
                frames = 7200
            if spoken == "This test deliberately fails once.":
                with self.lock:
                    count = sum(row["path"] == self.path and row["body"].get("input") == spoken
                                for row in self.requests)
                if count == 1:
                    return self.reply(400, {"error": {"message": "Injected one-time missing narration."}})
            if "AW_TTS_ERROR" in spoken:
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
                                         for i in range(frames)))
            return self.reply(200, output.getvalue(), "audio/wav")
        if self.path != "/v1/responses" or body.get("store") is not False:
            return self.reply(400, {"error": {"message": "Unexpected fixture protocol."}})
        prompt = body.get("input", "")
        images = []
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
        if isinstance(context, dict):
            request = context.get("request")
            if context.get("mode") in ("segment", "topic") and prompt.startswith("Return ONE compact JSON animation plan"):
                narration = str(request)
                if "AW_DELAY" in narration:
                    time.sleep(.75)
                if "AW_MALFORMED" in narration:
                    return self.text("{not a complete JSON document")
                if "AW_PROVIDER_FAIL" in narration:
                    return self.reply(401, {"error": {"message": "Injected rejected credentials."}})
                if context["mode"] == "topic":
                    narration = "A bright marker moves along a straight path. Its position changes as time passes."
                sentences = [part.strip() for part in re.split(r"(?<=[.!?])\s+", narration) if part.strip()]
                if narration.startswith("In a copper conductor, mobile electrons"):
                    # Reproduce the live schema failure with a natural plural
                    # carrier spelling. The compiler, not a second request,
                    # must normalize it and preserve the exact script.
                    return self.text({"title": "Mobile electrons in copper",
                                      "objects": [{"id": "wire", "shape": "path", "size": [5, .3],
                                                   "points": [[-2.5, 0], [2.5, 0]], "material": "copper"},
                                                  {"id": "mobile", "shape": "particles", "route": "wire",
                                                   "carrier": "electrons", "motion": "flowing", "count": 24}],
                                      "beats": [{"say": sentence, "focus": ["wire", "mobile"], "intent": "continuous",
                                                 **({"annotations": [{"target": "wire", "text": "Electric charge", "quantity": "coulomb", "unit": "C"}]}
                                                    if "coulomb" in sentence.lower() else {})}
                                                for sentence in sentences]})
                beats = []
                for index, sentence in enumerate(sentences):
                    beats.append({"say": sentence, "focus": ["track", "marker"], "intent": "process",
                                  "actions": [{"op": "follow", "target": "marker", "path": "track",
                                               "to": (index + 1) / len(sentences)}]})
                return self.text({"title": "Motion observation",
                                  "objects": [{"id": "track", "shape": "path", "size": [6, .3],
                                               "points": [[-3, 0], [3, 0]], "material": "schematic"},
                                              {"id": "marker", "shape": "sphere", "size": [.4, .4],
                                               "material": "abstract"}],
                                  "beats": beats})
            if isinstance(request, str) and request.startswith("AW_REASONING_") and "animation_length" in context:
                effort = body.get("reasoning", {}).get("effort", "")
                if request == "AW_REASONING_EXPLANATION_PERSISTENT" or (request == "AW_REASONING_RECOVERY" and effort == "high"):
                    return self.reasoning_exhausted(body)
                if request == "AW_REASONING_RECOVERY" and effort != "low":
                    return self.reply(400, {"error": {"message": "Explanation recovery must explicitly request low effort."}})
                return self.text(length_topic_plan(request, str(context["animation_length"]["mode"]), context.get("validation_feedback", [])))
            if isinstance(request, str) and request.startswith("AW_LENGTH_"):
                if context.get("animation_world_narration_repair"):
                    if request.startswith("AW_LENGTH_REPAIR_OUTAGE"):
                        return self.reply(401, {"error": {"message": "Injected text-repair provider outage."}})
                    if context.get("max_words", 0) < len(LENGTH_CORRECTED.split()):
                        return self.reply(400, {"error": {"message": "Corrected narration budget was lost."}})
                    return self.text({"narration": LENGTH_CORRECTED})
                if "animation_length" in context:
                    return self.text(length_topic_plan(request, str(context["animation_length"]["mode"]), context.get("validation_feedback", [])))
            if request in (AC_TOPIC, OXBOW_TOPIC):
                return self.text(reported_topic_plan(request), fragmented=True)
            if request == "AW_OVERSIZED_DOCUMENT" or (request == "AW_COMPACT_RETRY" and not context.get("validation_feedback")):
                # The buffered body itself exceeds 1 MiB. Unlike the
                # fragmented-stream case it must still be rejected.
                return self.reply(200, b'{"oversized":"' + b'x' * (1024 * 1024) + b'"}')
            if request == "AW_BAD_COORDINATED_PLAN" and "validation_feedback" in context:
                # Valid primary narration, invalid scene partition. Never accept
                # the malformed plan; a separate storyboard must recover it.
                return self.text({"title": "How a dragon rises", "narration": TOPIC_NARRATION,
                                  "visual_complexity": "simple",
                                  "learning_plan": {"shared_visuals": "Keep the same marker.",
                                                    "scenes": [{"narration": "These are rewritten words.",
                                                                "goal": "Show movement."}]}})
            if request == "AW_OVERLONG_TEXT":
                # Within the transport limit, but above the 16k text cap.
                return self.text("x" * 16001)
            if request == "AW_COMPACT_RETRY":
                compact_limit = 2400 if context.get("animation_length", {}).get("mode") == "brief" else 3200
                if body.get("max_output_tokens") != compact_limit or "under 12000 characters" not in prompt:
                    return self.reply(400, {"error": {"message": "Expected a genuinely compact retry."}})
                return self.text({"title": "How a dragon rises", "narration": TOPIC_NARRATION})
        if isinstance(context, list):
            frames = None
            if images:
                try:
                    frames = json.loads(prompt.rsplit("\n", 2)[-2]).get("frames", [])
                except (ValueError, TypeError, AttributeError):
                    return self.reply(400, {"error": {"message": "Rendered review needs its actual frame map."}})
            decisions = []
            for item in context:
                narration = str(item.get("narration", ""))
                request = str(item.get("animation_world_request", item.get("original_request", "")))
                if request.startswith("AW_REASONING_"):
                    effort = body.get("reasoning", {}).get("effort", "")
                    if request == "AW_REASONING_REVIEW_PERSISTENT" or (request == "AW_REASONING_RECOVERY" and effort == "high"):
                        return self.reasoning_exhausted(body)
                    if request == "AW_REASONING_RECOVERY" and effort != "low":
                        return self.reply(400, {"error": {"message": "Reviewer has its own high-to-low recovery lane."}})
                if request.startswith(("AW_LENGTH_REPAIR", "AW_LENGTH_LARGE_CORRECTION")) and "triangle" in narration:
                    decision = {"id": item["id"], "valid": False,
                                "reason": "The narration incorrectly identifies the circle as a triangle."}
                    if request.startswith("AW_LENGTH_LARGE_CORRECTION"):
                        decision["problem_type"] = "narration"
                        decision["corrected_narration"] = (LENGTH_CORRECTED + " ") * 10
                    decisions.append(decision)
                    continue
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
                decisions.append({"id": item["id"], "valid": valid, "reason": reason, "checks": review_checks(item, frames)})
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
            reasoning_request = context.get("animation_world_request", "")
            if isinstance(reasoning_request, str) and reasoning_request.startswith("AW_REASONING_"):
                effort = body.get("reasoning", {}).get("effort", "")
                if reasoning_request == "AW_REASONING_PLAN_PERSISTENT" or (reasoning_request == "AW_REASONING_RECOVERY" and effort in ("high", "low")) or (reasoning_request == "AW_REASONING_PLAN_RECOVERY" and effort == "high"):
                    return self.reasoning_exhausted(body)
                expected_effort = "none" if reasoning_request == "AW_REASONING_RECOVERY" else "low" if reasoning_request == "AW_REASONING_PLAN_RECOVERY" else "high"
                if effort != expected_effort:
                    return self.reply(400, {"error": {"message": "Unexpected adaptive composition effort: " + effort}})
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
            if "AW_GRAPH_ALIASES" in narration:
                scene = item["slide"]["elements"][0]["scene"]
                scene["version"] = 2
                scene["objects"].extend([
                    {"id": "direction", "type": "arrow", "x": 150, "y": 385, "width": 160,
                     "height": 0, "stroke": 5, "color": "#ffc671", "arrowhead": True},
                    {"id": "wave", "type": "graph", "x": 500, "y": 300, "width": 400, "height": 200,
                     "function": "sin(tau*u)", "x_min": 0, "x_max": 1, "y_min": -1.2, "y_max": 1.2,
                     "x_label": "Time (s)", "y_label": "Value", "marker": {}, "cursor": "clampf(t/12,0,1)"}
                ])
                item["slide"]["beats"][-1]["focus_ids"].append("motion.wave.curve")
                return self.text({"minisegments": [item]})
            if "AW_STROKE_ALIAS" in narration:
                # Nonconflicting SVG ink on a rounded rectangle, and a
                # quoted width on the path. Both must normalize locally.
                scene = item["slide"]["elements"][0]["scene"]
                scene["version"] = 2  # Rounded rectangles are a V2 capability.
                scene["objects"][0]["stroke"] = "4px"
                scene["objects"].append({"id": "swatch", "type": "round_rect", "x": 700, "y": 370,
                                         "width": 120, "height": 50, "radius": 12,
                                         "stroke": "#82c8dc", "fill": "#254b5a"})
                return self.text({"minisegments": [item]})
            if "AW_STROKE_CONFLICT" in narration:
                # The report supplies the compiler error, not the raw
                # value. Reproduce one plausible conflicting-ink input
                # that requires an actual numeric-field repair.
                if attempt == 1:
                    item["slide"]["elements"][0]["scene"]["objects"][0]["stroke"] = "#ffc671"
                    return self.text({"minisegments": [item]})
                issues = context.get("validation_issues", [])
                if not any(issue.get("code") == "numeric_property_type" and issue.get("object_id") == "track"
                           and issue.get("actual", {}).get("stroke") == "#ffc671"
                           and "stroke" in issue.get("permitted_properties", []) for issue in issues):
                    return self.reply(400, {"error": {"message": "Expected exact invalid stroke field and permitted numeric repair."}})
                return self.text({"animation_world_patch": [
                    {"op": "update_object", "element": "motion", "id": "track", "set": {"stroke": 4}}
                ]})
            if "AW_LATE_FORMULA" in narration:
                # Reproduce the live fourth-scene unknown binding. Only a
                # targeted, scoped correction may repair the saved candidate.
                if attempt == 1:
                    item["slide"]["elements"][0]["scene"]["objects"][2]["bindings"] = {"x": "if_placeholder"}
                    return self.text({"minisegments": [item]})
                if not (context.get("rejected_draft") or context.get("rejected_draft_excerpt")):
                    return self.reply(400, {"error": {"message": "Expected targeted late-scene formula repair."}})
                return self.text({"animation_world_patch": [
                    {"op": "update_object", "element": "motion", "id": "label", "set": {"bindings": {"x": "140"}}}
                ]})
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
