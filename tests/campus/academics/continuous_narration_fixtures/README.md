# Continuous spoken narration fixture

`continuous_explanation.wav` contains original LabVolt narration synthesized as
one uninterrupted utterance with FFmpeg's CMU Flite `slt` voice. It includes
ordinary spoken articulation and sentence pauses. It contains no player
recording and required no cloud provider request. The manifest records its
exact source text, visual cue partition, sample duration and SHA-256.

Run `python tests/campus/academics/continuous_narration_fixtures/generate.py` to
regenerate it with an FFmpeg build that includes libflite. Tests read the
checked-in canonical mono 16 kHz PCM16 waveform, so the game and CI do not need
Flite. Only the newly synthesized waveform is distributed here.

This fixture verifies that the production scheduler accepts one continuous
utterance, retains all PCM frames and sentence pauses, emits visual cue events
without native restarts, and uses the measured audio clock. It does not prove
naturalness or transcript accuracy of another speech provider. Cue positions
are explicitly estimated; no phoneme or word timestamps are fabricated.

## Source attribution

CMU Flite is from the Language Technologies Institute, Carnegie Mellon
University, Alan W Black and contributors. The `slt` voice originates in CMU
ARCTIC, Carnegie Mellon University, John Kominek and Alan W Black. The existing
[voice fixture provenance](../voice_fixtures/README.md) records upstream license
notices and source links. The same source provenance applies to this original
generated fixture. No Flite executable, voice model or original speech
database is included, and no public-domain or endorsement claim is made.
