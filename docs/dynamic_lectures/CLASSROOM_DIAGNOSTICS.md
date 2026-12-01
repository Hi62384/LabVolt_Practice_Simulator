# Classroom diagnostics and reproduction

The host's F8 inspector retains bounded classroom events even when closed. The frame monitor is active during gameplay, including a paused scene tree. Detailed snapshots are refreshed on topic/phase transitions, on demand and periodically for the selected live session.

## Capturing a problem

1. Enter the affected classroom and begin the lecture; record the same room without a lecture first if possible.
2. Open F8, select the session, enable detailed recording, and close it. Reproduce the lag or lesson problem with the inspector closed.
3. Reopen F8, mark the problem, allow the post-mark window to accumulate, then export full JSON + text, or choose Performance, STT, Curriculum, Marked, or Replay and Export focused.
4. To diagnose speech, explicitly arm the local microphone sample, close F8, and submit one question to a teacher or classmate. Reopen F8 to play or separately export the private WAV. It is never included in an ordinary report. Disarm/delete the sample when finished.
5. Reports use `user://classroom_debug`, never the source project. Inspect a report before sharing: it can contain lecture dialogue and locally recognized speech. No raw microphone audio or API credentials are deliberately included.

Frame intervals are wall-clock intervals, not GPU timings. Inclusive CPU spans can overlap. Nearby timestamps are correlations, not causal proof. Means and maxima of measured subsystem calls are separate from rolling frame-time distributions. The native headless integration fixture measures actual Main scene process timings in an empty classroom, an active ELM253 Week 1 lecture and a paused lecture; it cannot verify GPU frame consistency or acoustic recognition.

## Offline receipt replay

Enable detailed recording before reproducing. The report contains the session seed, source curriculum, selected teaching actions, actual accepted dialogue and retained structured responses. Full and replay exports also contain an offline receipt verification summary. Run the read-only checker with an imported Mono project:

```sh
godot --headless --path . --script res://tests/campus/academics/replay_classroom_report.gd -- /path/to/report.json
```

The checker uses the production coverage-receipt logic to reproduce which facts were delivered. It flags missing/contradictory receipts, dropped history, and unavailable seeds. It does not execute imported actions or recreate graphics, timing, microphones, live AI, networking or grade changes. A partial retained history is explicitly incomplete, not a successful full replay.

## Verification

The NPC native regression workflow includes the bounded capture/replay tests, production Main/room timing integration, actual inspector controls, curriculum validation across courses, whiteboard delivery and interruptions, isolated startup routes and voice/network regressions. Actual GPU/physical-microphone and live-provider tests require a suitable native installation, consent and configured provider.
