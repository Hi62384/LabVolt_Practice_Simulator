# Directly authored animation reference

Animation World already accepts version-1 `labvolt.animation_debug` ZIPs with a hashed manifest and declarative scene source. The Import Animation ZIP shortcut opens the same safe importer; no validation limits or code execution rules are relaxed.

- `manual_ac_reference.zip` is the exact manually authored reference delivered to the user, with SHA-256 `887fd5a53d71dcbb192880a32810c17fa6a71818107ae0bc11f504b45a9718f1`.
- One shared circuit and graph, seven narration cues, 123 words. A 12 ohm resistive load and 12 V illustrative peak produce a 1 A peak. Scene-clock windows control the drawing and a shared eight-second illustrative cycle drives polarity, signed current arrow, readout and graph cursor.
- The graph stays hidden initially. A translation moves the entire circuit together before the graph appears. The initial inspection deliberately holds the positive state. The audio timeline is estimated until speech is prepared.
- Import is silent by default and does not call a provider. Generate TTS is an explicit opt-in action using local saved speech settings; no text-generation or semantic-review call is made. Replay uses the prepared utterance. Imported content remains diagnostic/unapproved, including after TTS.
- The existing workbench test runs this exact ZIP through production import, numerical phase/terminal checks, native captures (when enabled), and a real loopback HTTP speech-only fixture. No real provider or paid synthesis is required. The synthetic audio verifies transport and continuity, not natural speech.
- These examples are reference lessons for authoring and user feedback, not runtime topic-specific fallbacks. The downloadable package intentionally contains no executable code, recorded audio, claims of semantic approval, or credentials.
