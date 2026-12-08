# Imported animation speech synchronization

The accepted manual meter animation is unchanged. Explicit Generate TTS now
prepares each compiled narration cue independently and waits for all speech
receipts. Compatible PCM clips are concatenated without artificial pauses;
the exact byte/sample offsets drive the existing narration-paced visual
windows. An inspection hold or incompatible audio format starts a new stream.
The terminal cue waits for native audio completion and the bounded audio-device
tail. A stalled or unexpectedly stopped stream fails rather than skipping ahead.

A missing speech receipt prevents the entire narrated run from starting.
Generate TTS retries preparation using the existing exact-input caches;
Replay captions is an explicit silent fallback after failure. No text or
visual generation is performed. The existing generated-animation and
classroom narration contracts are otherwise unchanged.

Independent cue boundaries are not word timestamps or proof of an accurate
spoken transcript. A provider that returns valid PCM containing incorrect
words still requires its transcript validation or human listening. The
initial preparation has more individual TTS requests than a whole-lesson
render; replay never makes another request for prepared audio.

## Regression fixture

`tests/animation_world/fixtures/manual_meter_v6.zip` is the exact user-tested
manual lesson (11 visual beats, SHA-256
`4db887d34641ed02dfd03465d6f95ce2b6adee642610561873cbfb083b2980e0`).
The `imported_speech_sync` integration case imports the actual archive,
exercises the real loopback synthesis transport and Godot PCM player with
different measured clip durations, checks that the cue offsets match the
actual PCM, injects a failed cue, retries with cached audio, and simulates an
unexpectedly stopped native stream. The fixture uses synthetic tones, not
live-provider speech. It cannot prove acoustic quality or word accuracy.
