"""Runner text-boundary regressions; no Godot gameplay or network peers."""
import io
import http.client
import threading
import itertools
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch

import run_dynamic_lecture_network as runner


class BeforePeers(Exception):
    pass


class RunnerEncodingTests(unittest.TestCase):
    def setUp(self):
        self.output = Path(self.enterContext(tempfile.TemporaryDirectory()))
        text = "Electron drift ←; 1 × 10^-3 ≤ α; β and Ω."
        fact = {"id": "requirement", "title": "α and β", "text": text,
                "kind": "formula", "requires": ["Ω"]}
        self.fixture = {
            "scope": "Text boundary only", "source_version": "fixture-source",
            "source_ids": [fact["id"]], "source_requirements": [fact],
            "items": {fact["id"]: {"narration": text, "slide": {"text": text}}},
            "activities": {fact["id"]: [{"material": text}]},
            "validation": [{"fact_id": fact["id"], "compiled": True, "source_unchanged": True}],
            "errors": [],
        }
        self.payload = json.dumps(self.fixture, ensure_ascii=False).encode("utf-8")
        self.exporter_output = "DYNAMIC_LECTURE_FIXTURES PASS\n"

    def startup(self):
        payload = self.output / "exporter-payload.json"
        payload.write_bytes(self.payload)
        real_run = subprocess.run

        def export(command, **kwargs):
            # Replace Godot only: keep the real child stdout pipe, decoding,
            # export-file loading and main() source guards under test.
            target = command[command.index("--") + 1]
            code = ("from pathlib import Path; import sys; "
                    "Path(sys.argv[1]).write_bytes(Path(sys.argv[2]).read_bytes()); "
                    "sys.stdout.buffer.write(bytes.fromhex(sys.argv[3]))")
            return real_run([sys.executable, "-c", code, target, str(payload),
                             self.exporter_output.encode("utf-8").hex()], **kwargs)

        self.enterContext(patch.dict(os.environ))
        self.enterContext(patch.object(sys, "argv", ["runner", "--godot", "unused-godot",
                         "--dotnet-root", str(self.output), "--output", str(self.output)]))
        # Exercise the Windows default even when this test runs on UTF-8 hosts.
        self.enterContext(patch.object(io, "text_encoding", side_effect=lambda encoding, stacklevel=2: encoding or "cp1252"))
        self.enterContext(patch.object(subprocess, "_text_encoding", return_value="cp1252"))
        self.enterContext(patch.object(runner.subprocess, "run", side_effect=export))
        self.enterContext(patch.multiple(runner.Handler, fresh_items={}, fresh_activities={},
                                        fresh_requirements={}, fresh_source_version=""))
        self.server = self.enterContext(patch.object(runner, "ThreadingHTTPServer", side_effect=BeforePeers))
        return runner.main()

    def assert_preserved(self):
        self.server.assert_called_once()
        self.assertEqual(runner.Handler.fresh_requirements,
                         {fact["id"]: fact for fact in self.fixture["source_requirements"]})
        self.assertEqual(runner.Handler.fresh_items, self.fixture["items"])
        self.assertEqual(runner.Handler.fresh_activities, self.fixture["activities"])
        self.assertEqual(runner.Handler.fresh_source_version, self.fixture["source_version"])
        self.assertEqual((self.output / "fixture-export.log").read_text(encoding="utf-8"), self.exporter_output)

    def test_utf8_fixture_survives_cp1252_defaults(self):
        with self.assertRaises(BeforePeers):
            self.startup()
        self.assert_preserved()

    def test_unicode_exporter_output_is_preserved(self):
        self.exporter_output += "Exported ← × ≤ α β Ω\n"
        with self.assertRaises(BeforePeers):
            self.startup()
        self.assert_preserved()

    def test_invalid_utf8_fixture_is_rejected_before_peers(self):
        self.payload = self.payload.replace("←".encode("utf-8"), b"\xff", 1)
        with self.assertRaises(UnicodeDecodeError) as error:
            self.startup()
        self.assertEqual(error.exception.object[error.exception.start], 0xff)
        self.server.assert_not_called()
        self.assertEqual(runner.Handler.fresh_requirements, {})

    def test_progress_survives_redirected_cp1252_stdout(self):
        args = SimpleNamespace(output=self.output, godot=Path("unused-godot"), native=False,
                               headless_guest=False, retry_failures=False, source_subset=None,
                               fixture_export=self.fixture, guest_audio_delay_ms=0, course="ELM253",
                               teacher="mr_bro", week=1, visual_questions=False,
                               representative=False, timeout=1000)
        host_log = 'DYNAMIC_LECTURE_HOST_READY\nDYNAMIC_LECTURE_HOST PASS {"unit":"Ω"}\n'

        def peer(command, *, stdout, **_kwargs):
            host = command[-2] == "host"
            # Native children write UTF-8 bytes directly to the log descriptor.
            stdout.buffer.write((host_log if host else "DYNAMIC_LECTURE_GUEST PASS\n").encode("utf-8"))
            stdout.flush()
            polls = itertools.chain([None, None] if host else [None], itertools.repeat(0))
            return SimpleNamespace(pid=123, returncode=0, poll=Mock(side_effect=polls))

        self.enterContext(patch.object(runner.subprocess, "Popen", side_effect=peer))
        self.enterContext(patch.object(runner, "source_receipt", return_value={}))
        self.enterContext(patch.object(runner, "sample_process", return_value={}))
        self.enterContext(patch.object(runner.time, "monotonic", side_effect=itertools.count(0, 25)))
        self.enterContext(patch.object(runner.time, "sleep"))
        self.enterContext(patch.multiple(runner.Handler, requests=[], request_sequence=0,
                                        request_limit=4096, fresh_generation_evidence=[], lecture_failures={}))
        buffer = io.BytesIO()
        console = self.enterContext(io.TextIOWrapper(buffer, encoding="cp1252"))
        with patch.object(sys, "stdout", console):
            result = runner.run_pair(args, "room", {})
        console.flush()
        self.assertTrue(result["passed"])
        self.assertIn(r'"unit":"\u03a9"', buffer.getvalue().decode("cp1252"))
        self.assertEqual((self.output / "room/host.log").read_text(encoding="utf-8"), host_log)


class LectureProtocolTests(unittest.TestCase):
    def test_current_and_legacy_generation_and_review_contracts(self):
        fact = {"id": "fixture:charge", "title": "Charge", "text": "Charge is measured in coulombs.",
                "kind": "concept", "requires": []}
        item = {"method": "explain", "concept_ids": [fact["id"]],
                "slide": {"beats": [{"narration": fact["text"]}]}}
        self.enterContext(patch.multiple(runner.Handler, fresh_items={fact["id"]: item},
                                        fresh_activities={}, fresh_requirements={fact["id"]: fact},
                                        fresh_source_version="source", fresh_generation_evidence=[],
                                        requests=[], request_sequence=0, lecture_failures={}))
        server = runner.ThreadingHTTPServer(("127.0.0.1", 0), runner.Handler)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        self.addCleanup(server.server_close)
        self.addCleanup(thread.join, 5)
        self.addCleanup(server.shutdown)

        def post(prompt, **fields):
            connection = http.client.HTTPConnection(*server.server_address, timeout=5)
            try:
                connection.request("POST", "/v1/responses", json.dumps({"input": prompt, "store": False, **fields}),
                                   {"Authorization": "Bearer sk-test-12345678901234567890",
                                    "Content-Type": "application/json"})
                response = connection.getresponse()
                return response.status, json.loads(response.read())
            finally:
                connection.close()

        context = {"segment_id": "segment", "source_version": "source",
                   "session": {"session_id": "session"}, "requirements": [fact],
                   "available_methods": ["explain"]}
        # The first prefixes must be the actual current production prompts.
        source = (Path(__file__).resolve().parents[3] / "scripts/campus/academics/segment_minisegment_plan.gd").read_text(encoding="utf-8")
        # The current compact classroom prompt is the alternate branch of
        # the standalone Animation World / classroom authoring selection.
        self.assertIn('else "' + runner.FRESH_PLAN_PREFIXES[0], source)
        self.assertIn('instruction:="' + runner.SEGMENT_REVIEW_PREFIXES[0], source)
        for prefix in runner.FRESH_PLAN_PREFIXES:
            status, reply = post(prefix + "\n" + json.dumps(context))
            self.assertEqual(status, 200, reply)
            plan = json.loads(reply["output"][0]["content"][0]["text"])
            self.assertEqual(plan["minisegments"], [item])
            self.assertEqual(plan["session_id"], "session")
        for prefix in runner.SEGMENT_REVIEW_PREFIXES:
            status, reply = post(prefix + "\n" + json.dumps([{"id": "m1"}]))
            self.assertEqual(status, 200, reply)
            decisions = json.loads(reply["output"][0]["content"][0]["text"])["decisions"]
            self.assertEqual([(d["id"], d["valid"]) for d in decisions], [("m1", True)])
        self.assertEqual(runner.request_counts(runner.Handler.requests),
                         {"fresh_segment_plan": 3, "segment_review": 2})
        self.assertEqual(len(runner.Handler.fresh_generation_evidence), 3)
        # Matching a compact or legacy prompt never bypasses source identity,
        # exact required facts, method eligibility or session ownership.
        for invalid_context in (
            {**context, "source_version": "wrong-source"},
            {**context, "session": {}},
            {**context, "requirements": [{**fact, "id": "unknown"}]},
            {**context, "requirements": [{**fact, "text": "Unsupported claim."}]},
            {**context, "available_methods": []},
        ):
            with self.subTest(context=invalid_context):
                self.assertEqual(post(runner.FRESH_PLAN_PREFIXES[0] + "\n" + json.dumps(invalid_context))[0], 400)
        self.assertEqual(len(runner.Handler.fresh_generation_evidence), 3)
        self.assertEqual(post("Unrecognized prompt.\n" + json.dumps(context))[0], 400)

        # The visual branch must recognize the same compact joint character
        # envelope as ordinary dialogue, while retaining the exact action.
        root = Path(__file__).resolve().parents[3]
        compact = "Return compact JSON with speech as the first key"
        joint = "generate the same character\'s response in ONE JSON object"
        visual = "You are teaching a simulator classroom"
        self.assertIn(compact, (root / "scripts/campus/academics/character_mind.gd").read_text(encoding="utf-8"))
        self.assertIn(joint, (root / "scripts/campus/academics/character_interaction.gd").read_text(encoding="utf-8"))
        self.assertIn(visual, (root / "scripts/campus/academics/classroom_visuals.gd").read_text(encoding="utf-8"))
        for request, object_id, op in (
            ("Please draw a series circuit on the board and explain the single current path.", "fixture_series", "draw"),
            ("Please draw a parallel circuit on the board and explain its separate branches.", "fixture_parallel", "draw"),
            ("Please highlight that parallel circuit and explain why both branches share the same voltage.", "fixture_parallel", "highlight"),
        ):
            for contract in (compact, "Return JSON: {speech,"):
                with self.subTest(request=request, contract=contract):
                    status, reply = post(json.dumps({"context": {"knowledge_restrictions": {"allowed": True}}, "player_dialogue": request}),
                                         instructions=f"{contract}. {joint}. {visual}.", max_output_tokens=2400)
                    self.assertEqual(status, 200, reply)
                    result = json.loads(reply["output"][0]["content"][0]["text"])
                    self.assertEqual(result["action"]["command"]["id"], object_id)
                    self.assertEqual(result["action"]["command"]["op"], op)
                    self.assertEqual(result["interpretation"]["domain"], "electronics")
                    self.assertEqual(result["interpretation"]["event"], "help")
                    self.assertEqual(result["delivery"]["knowledge_mode"], "explain")
                    self.assertTrue(result["speech"])


if __name__ == "__main__":
    unittest.main()
