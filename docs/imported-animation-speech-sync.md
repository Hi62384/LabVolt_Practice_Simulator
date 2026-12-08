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
