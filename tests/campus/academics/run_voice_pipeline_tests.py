"""Run deterministic voice and opt-in lecture regressions with isolated user data.

Requires a built Mono game project. This suite does not audition voices, contact
OpenAI, use microphone hardware or claim acoustic echo-cancellation coverage.
The default voice suite is unchanged. Explicit --cases may also select the
lightweight curriculum, assessment, classroom-event, privacy and notation cases;
these are component fixtures, not full rendered multiplayer or live-AI tests.
"""
from __future__ import annotations
import argparse
import json
import os
import re
from pathlib import Path
import subprocess
import sys
import tempfile
import time

SPAWN_CASES = ("test_faculty", "test_npc_spawn_smoke")

SOCIAL_CASES = (
    "test_student_background_budget", "test_student_population_portable",
    "test_character_memory_v5", "test_character_memory_summaries",
    "test_character_memory_resilience", "test_character_memory_migration",
)

LECTURE_CASES = (
    "test_predefined_curriculum",
    "test_predefined_plan_content",
    "test_generated_math_teaching",
    "test_educational_digital_examples",
    "test_educational_math_concepts",
    "test_educational_switching_visuals",
    "test_segment_minisegment_plan",
    "test_educational_slide",
    "test_interactive_presentation_quality",
    "test_fresh_presentation_generation",
    "test_fresh_presentation_activities",
    "test_curriculum_generation_contract",
    "test_generated_presentation_fixtures",
    "test_acceptance_electron_sequences",
    "test_acceptance_measurement_sequences",
    "test_presentation_speech_contract",
    "test_speech_continuity",
    "test_speech_continuity_controls",
    "test_recorded_continuous_narration",
    "test_presentation_speech_callers",
    "test_generated_semantic_flexibility",
    "test_presentation_audio_receiver_geometry",
    "test_remote_presentation_audio_clock",
    "test_question_visual_failures",
    "test_question_presentation_readiness",
    "test_speech_nested_resume",
    "test_presentation_preparation",
    "test_interactive_presentation_runtime",
    "test_interactive_presentation_delivery",
    "test_presentation_physical_actions",
    "test_presentation_annotation_rendering",
    "test_question_visual_transactions",
    "test_presentation_transport",
    "test_classroom_journal_export",
    "test_board_measured_layout",
    "test_classroom_debug_allocation",
    "test_chat_network",
    "test_text_chat",
    "test_dynamic_curriculum",
    "test_curriculum_teacher_profiles",
    "test_student_population_and_discipline",
    "test_whiteboard_snapshot",
    "test_lab_teaching_runtime",
    "test_lecture_debug_live",
    "test_classroom_performance_capture",
    "test_classroom_performance_live",
    "test_formal_classmates",
    "test_lecture_question_budget",
    "test_lecture_student_selection",
    "test_lecture_hand_projection",
    "test_lecture_hand_invitation",
    "test_lecture_narration_review",
    "test_teaching_presentation_overhaul",
    "test_dynamic_lesson_feedback",
    "test_dynamic_classroom_events",
    "test_lecture_randomness",
    "test_lecture_runtime",
    "test_lecture_coverage",
    "test_lecture_presentation_delivery",
    "test_lecture_erase_selection",
    "test_progressive_presentations",
    "test_lecture_delivery",
    "test_lecture_interruptions",
    "test_authored_assessment",
    "test_assessment_curriculum",
    "test_dynamic_event_lifecycle",
    "test_lecture_question_fallback",
    "test_lecture_snapshot_privacy",
    "test_equation_board_strokes",
)

CASES = (
    "test_microphone_authorized_capture",
    "test_microphone_frame_stall",
    "test_voice_meter_input",
    "test_microphone_capture_lifecycle",
    "test_microphone_cold_boot",
    "test_character_relationship_decisions",
    "test_subtitle_audibility",
    "test_voice_reply_recovery",
    "test_voice_diagnostics_snapshot",
    "test_realtime_stream_buffer",
    "test_character_worldviews",
    "test_teacher_personality_isolated",
    "test_character_interaction_pipeline",
    "test_character_request_accounting",
    "test_character_dossier_pipeline",
    "test_character_evolution_pipeline",
    "test_character_request_timing",
    "test_character_voice_identity",
    "test_character_voice_studio",
    "test_custom_voice_recovery",
    "test_teacher_speech_player",
    "test_speech_playback_frame_stall",
    "test_teacher_speech_synth",
    "test_persistent_speech_cache",
    "test_kokoro_voice_profiles",
    "test_speech_chunk_recovery",
    "test_voice_segment_pipeline",
    "test_teacher_speech_long_delivery",
    "test_voice_audio_transport",
    "test_voice_playback_lifecycle",
    "test_voice_speech_scheduler",
    "test_voice_audio_dsp",
    "test_student_voice_turns",
    "test_voice_lecture_deadline",
    "test_subtitle_stability",
    "test_withdrawal_recovery",
    "test_character_stream_progress",
    "test_ambient_manual_conversation",
    "test_unattended_lecture_lifecycle",
    "test_voice_route_lifecycle",
    "test_voice_segment_route",
    "test_voice_segment_benchmark",
    "test_npc_voice_context",
    "test_manual_conversation_lifecycle",
)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True)
    parser.add_argument("--logs", required=True)
    parser.add_argument("--cases", nargs="+", choices=CASES + SPAWN_CASES + LECTURE_CASES + SOCIAL_CASES, default=CASES)
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[3]
    sys.path.insert(0, str(root / "tests/menu_startup"))
    from run_menu_routes import inspect
    logs = Path(args.logs).resolve()
    logs.mkdir(parents=True, exist_ok=True)
    results = []
    for case in args.cases:
        with tempfile.TemporaryDirectory(prefix=case + "-", dir=logs) as profile:
            env = dict(os.environ, XDG_DATA_HOME=profile, APPDATA=profile, LOCALAPPDATA=profile)
            env.pop("OPENAI_API_KEY", None)
            env.pop("LABVOLT_SPEECH_PROVIDER", None)
            command = [args.godot, "--headless", "--path", str(root)]
            if case == "test_microphone_cold_boot":
                # A startup scene, not a custom SceneTree with deferred add_child.
                # This exercises Godot's real root readiness propagation.
                command += [f"res://tests/campus/academics/{case}.tscn"]
            else:
                command += ["--script", f"res://tests/campus/academics/{case}.gd"]
            if case == "test_assessment_curriculum":
                # Generate and validate papers against this process's exact
                # source contexts, not only the context/schema prerequisites.
                command += ["--", f"author_fixture_python={sys.executable}"]
            began = time.monotonic()
            try:
                run = subprocess.run(command, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                     encoding="utf-8", errors="replace", timeout=60)
                output, code = run.stdout, run.returncode
            except subprocess.TimeoutExpired as error:
                output = error.stdout or b""
                if isinstance(output, bytes):
                    output = output.decode("utf-8", errors="replace")
                output += "\nTEST TIMEOUT\n"
                code = 124
            (logs / f"{case}.log").write_text(output, encoding="utf-8")
            checked = inspect(output, "")
            failed = code != 0 or not re.search(r"\bPASS\b", output) or bool(checked["unexpected_errors"]) or any(
                marker in output for marker in ("SCRIPT ERROR", "Parse Error", "Assertion failed", "TEST TIMEOUT")
            )
            results.append({"case": case, "passed": not failed, "exit_code": code,
                            "elapsed_seconds": round(time.monotonic() - began, 3),
                            "known_environment_errors": checked["known_environment_errors"],
                            "warnings": [line for line in output.splitlines() if line.startswith("WARNING:")]})
            print(("FAIL " if failed else "PASS ") + case, flush=True)
            if case in ("test_voice_segment_benchmark", "test_classroom_performance_live"):
                for line in output.splitlines():
                    if line.startswith(("VOICE_SEGMENT_BENCHMARK_DATA ", "CLASSROOM_PERFORMANCE_LIVE_DATA ", "CLASSROOM_PERFORMANCE_LIVE_COSTS ")):
                        print(line, flush=True)
            if failed:
                # Make actionable errors visible immediately in CI, not only in
                # a ZIP uploaded after the entire suite finishes.
                print("\n".join(output.splitlines()[-50:]), flush=True)
    kind = "deterministic native audio pipeline regression"
    if any(case in LECTURE_CASES for case in args.cases):
        kind = ("deterministic core lecture component regression" if all(case in LECTURE_CASES for case in args.cases)
                else "deterministic voice and core lecture component regression")
    report = {"kind": kind, "live_api": False,
              "microphone_hardware": False, "voice_listening": False, "cases": results}
    (logs / "summary.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    return int(any(not item["passed"] for item in results))


if __name__ == "__main__":
    raise SystemExit(main())
