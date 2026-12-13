# Generated presentation coverage and verification

The coverage audit inventories the **actual course provider**. It does not
generate slides, select fallback content, call an AI service, or claim that an
available drawing primitive proves a scientific explanation is correct.

The independently composed presentations in
`tests/campus/academics/generated_presentation_fixtures.gd` are **test data only**.
No production module imports that file. They exercise the same strict
`educational_slide.build()` path used for newly generated presentations, using
actual curriculum concept IDs and unfamiliar graphical object IDs.

## Current production inventory

| Course | Lecture weeks | Main segments | Requirements | Named concepts |
| --- | ---: | ---: | ---: | ---: |
| ELM253 | 11 | 48 | 229 | 120 |
| ETY155 | 12 | 41 | 169 | 81 |
| DGS266 | 8 | 24 | 88 | 47 |
| MTH147 | 9 | 38 | 136 | 63 |
| MTH255 | 10 | 38 | 180 | 89 |
| Total | **50** | **189** | **802** | **400** |

Main-segment totals include provider worked-application and misconception
segments. The authored conceptual catalog itself contains 130 main segments.
Requirements also include formulas, applications and misconceptions; they are
not all separate slides. Laboratory activities remain outside this lecture
presentation audit.

These totals are observed inventory values, not a fixed allowlist in the audit.
A new provider course or week without an authoritative curriculum produces an
explicit inventory error. A curriculum week missing from the provider also
produces an error.

## Exhaustive fresh-generation contract

`test_curriculum_generation_contract.gd` exercises the real provider,
`Sources.build()`, permanent stage construction, `Plans.preparation_stage()`,
`Plans.prompt()`, and `HostOpenAIClient` request serialization for the entire
inventory. It checks **189 production stages, all 802 requirements, 315 bounded
portions, and 2,026 prompts across every eligible shipped teacher profile**.
Each required fact's full text, identity, kind and prerequisites survives the
route. The contract also preserves all **50 source-resource records, including
12 actual circuit netlists, and 451 variables-and-units records**. Earlier
portions retain their complete source text in compact prerequisite records so
independent semantic review can verify later portions. A second independent
lecture gets a different session identity while retaining the identical
curriculum and passing the same prompt budget checks.

All 189 stages also enter `Plans.generate_fresh()` and reach exactly one real
request boundary. A test subclass intercepts only the final `_call()` and
returns an intentional unavailable-provider result. This verifies the actual
preflight, request envelope, output reservation and explicit retry result
without an API key, network call or invented model response. Failure never
becomes successful template delivery. Generated-mode method lists exclude
handwriting, independent reading and static-slide fallback executors.

| Observed limit | Largest observed value | Production limit |
| --- | ---: | ---: |
| Facts in one stage | 10 | 32 |
| Portions in one stage | 3 | 8 |
| Plain prompt characters | 19,105 | 23,000 |
| JSON-escaped prompt characters | 19,653 | 22,000 |
| Actual serialized request characters | 19,741 | 24,000 |
| Reserved completion tokens | 10,000 | 10,000 |

The conservative input bound is 20,798 tokens: UTF-8 bytes of the serialized
wire payload plus 1,024 tokens of envelope allowance. Adding the 10,000 reserved
output tokens fits the shipped model's local context metadata. This is a bound,
**not tokenization, measured API usage, cost, or proof that a model will finish
every answer within the output limit**. No late-week fact-size or portion-count
blocker was found in this run.

These results establish complete **source routing and prompt contracts**.
They do not promote the nine rendered fixtures into 802 generated or reviewed
presentations. Actual model output remains subject to structural, scientific,
visual, narration and session-diversity acceptance.

The final focused checks passed: **45,644** curriculum-contract assertions,
**1,647** coverage-accounting assertions and **137** strict fixture/scientific
assertions. The native renderer captured all nine compositions without an
unexpected engine error or changing source during capture.

### Capability mapping review

Fourteen initially unresolved mappings were inspected against their complete
authoritative source contexts. They now have scoped tool mappings:

| Source requirements | Count | Evidence used for mapping |
| --- | ---: | --- |
| ELM253 Week 10 switching application and misconception | 2 | Explicit polarity switching and square-wave versus sinusoidal voltage. |
| ETY155 Week 6 network reduction | 3 | Shared terminals, branch topology and equivalent external behavior. |
| ETY155 Week 8 source polarity | 4 | Signed loop voltage sum and source orientation. |
| ETY155 Weeks 3 and 11 worked applications | 2 | Populated source netlists for a potentiometer and load-power example. |
| DGS266 Weeks 3–5 worked applications | 3 | Explicit Boolean operand/operator expressions, including AND, OR and XOR. |

These rules use subject descriptions, real netlist resources and mathematical
syntax rather than course-ID exceptions. An empty diagram and an ordinary
English conjunction do not qualify. The current inventory therefore has no
unresolved tool mappings; scientific review still remains separate for every
requirement. Unknown future subjects continue to report `requires_subject_review`.

## Audit API

```gdscript
const Audit = preload("res://scripts/campus/academics/presentation_coverage_audit.gd")
const Document = preload("res://scripts/procedural_animation/document.gd")

var inventory = Audit.inventory(course_provider)
var coverage = Audit.audit_sessions(
    inventory,
    session_records,
    Document.supported_capabilities() + ["narration_cues"]
)
```

Each session record has this shape:

```json
{
  "session_id": "unique-session-identity",
  "course": "ELM253",
  "week": 1,
  "teacher_id": "teacher-identity",
  "evidence_kind": "live_ai",
  "minisegments": [
    {
      "concept_ids": ["objective:ELM253:1:quantities:concept:current-and-charge-flow"],
      "presentation": {"elements": [], "beats": []},
      "validation": {"ok": true, "errors": []}
    }
  ],
  "generation": {
    "latency_ms": 1000,
    "input_tokens": 100,
    "output_tokens": 100,
    "cost_usd": 0.001,
    "cost_kind": "estimated"
  }
}
```

The numbers above illustrate the schema and are **not measured generation
results**. `presentation` must contain the real document, not those empty
example arrays. Use `fixture` for deterministic test input and
`session_recovery` for restoration of the exact existing session. A recovery
record does not count as a new independent generation for diversity testing.

The audit reports:

- Every requirement and its course, week and owning segment.
- Inferred required tools and separate scientific subject checks.
- Missing tools, unknown capability mappings and unavailable lesson sources.
- Ungenerated requirements, fixture-only evidence, actual live-model evidence,
  generation failures and deterministic validation failures.
- Text-only presentations, dynamic concepts without demonstrated motion,
  malformed documents and missing narration references.
- Repeated semantic structures within independent sessions and reuse across
  different curriculum weeks.
- Recorded token counts, preparation latency and separately totalled estimated
  or measured cost. Missing cost evidence remains unreported.

Semantic fingerprints omit paint, coordinates, label wording and numerical
substitutions. They preserve object types, relationships, mathematical
expression structure and reveal/action order. Renaming opaque object IDs does
not count as a new composition. These comparisons detect concrete repetition;
they are not proof that two explanations are pedagogically different.

### Scientific and visual review receipts

Structural validation never automatically satisfies scientific or rendered
review. An optional fourth argument to `audit_sessions()` accepts explicit
review receipts keyed by requirement ID:

```json
{
  "requirement-id": {
    "scientific_status": "passed",
    "subject_checks": ["each required subject check identifier"],
    "scientific_evidence": "path/to/numerical-test-report.json",
    "visual_status": "passed",
    "review_kind": "assistant_render_review",
    "visual_evidence": ["path/to/reviewed-frame-sequence.png"]
  }
}
```

The audit records these as external evidence; it does not reexecute their tests
or independently verify their contents. A science receipt must cover every
required subject check. A visual receipt requires actual evidence references
and `human_render_review` or `assistant_render_review`. Adding receipts to
fixture input cannot turn it into live AI evidence.

`generation_coverage_complete` describes generation coverage only. `complete`
also requires scientific and visual review, resolved capability mappings and
independent live-session diversity evidence. An inventory with no generation
receipts therefore reports all 802 requirements untested. The nine test
compositions provide fixture evidence for nine selected concepts; the other
793 requirements remain untested by those fixtures.

## Reproducible commands

Use an imported Godot Mono project with the .NET assembly built. Substitute
local executable and output paths:

```sh
LABVOLT_PRESENTATION_AUDIT_OUTPUT=/tmp/coverage/catalog.json \
LABVOLT_GENERATED_FIXTURE_REPORT=/tmp/coverage/fixtures.json \
LABVOLT_CURRICULUM_CONTRACT_REPORT=/tmp/coverage/contracts.json \
python3 tests/campus/academics/run_character_regressions.py \
  --godot /path/to/Godot_mono \
  --dotnet-root /path/to/dotnet \
  --output /tmp/coverage/logs \
  --tests test_presentation_coverage_audit test_generated_presentation_fixtures \
          test_curriculum_generation_contract

python3 tests/campus/academics/run_generated_presentation_render.py \
  --godot /path/to/Godot_mono \
  --dotnet-root /path/to/dotnet \
  --output /tmp/coverage/rendered \
  --xorg-display 122
```

The native runner captures three board frames and one 6.5 m seated frame for
each of nine compositions. Its manifest includes actual simulated measurement
values, object positions, narration cues and per-capture process-time samples.
It hashes relevant source files before and after capture and rejects changing
source, unexpected engine errors, script errors and unchanged frame sequences.
The documented Windows-only CEF extension errors are listed separately on
Linux rather than silently discarded.

The runner removes `OPENAI_API_KEY` and uses isolated user data. Its narration
cues and timeline are test-controlled. It establishes rendering and local
simulation evidence, **not actual audible-speech synchronization**, native
Windows performance, subjective voice quality or live model reliability.

## Preserved verification snapshot

The `evidence/` directory contains the observed results and source hashes:

- `verification-summary.json`: test results, evidence scope, limits and source
  SHA-256 values for the native render.
- `catalog-coverage.json.gz`: complete inventory and all 802 coverage rows with
  no generation evidence supplied.
- `curriculum-contract.json.gz`: every production stage, portion, requirement
  and teacher-prompt budget measurement.
- `fixture-coverage.json.gz`: strict compilation, numerical probes and the
  fixture-only coverage ledger.
- `render-manifest.json.gz`: complete test presentation documents and actual
  measurement, particle-position and cue traces from all 27 captured board
  states.
- `frames/`: three board states and one seated classroom view for each of the
  nine compositions. `contact-sheet.png` shows the final board states together.
- `SHA256SUMS.json`: integrity hashes for the evidence files.

The JSON archives are ordinary gzip files. The snapshot accompanies a particular
source state; the supplied commands regenerate it after changes. Screenshot
harness process-time monitor samples include setup and capture work on software
OpenGL and are not a steady-state frame-cost or full-gameplay benchmark.
The native source hashes identify the exact capture, which preceded the final
external motion-history cache-invalidation fix. That fix changed no visual
geometry, and the 137 fixture checks passed again afterward. The summary keeps
the capture's hashes separate from the final regression-source hashes.

![Nine independently composed native test presentations](evidence/contact-sheet.png)

## Representative numerical and runtime checks

| Composition | Numerical or state evidence |
| --- | --- |
| ELM253 current measurement | Counts real path crossings; 8 packets/cycle × 0.25 cycles/s × 4 s × 0.5 C/packet = 4 C; stopwatch gives 4 s and current 1 A; seek, restore and 60 FPS stepping agree. |
| ELM253 Week 9 transformer | Secondary voltage follows turns ratio; changing 3 to 12 secondary turns with 6 primary turns changes 12 V RMS input to 6 or 24 V RMS output; normalized flux is cosine and induced voltage is sine. |
| ELM253 capacitor | An ideal 1 kΩ, 1 mF charging example has a 1 s time constant; measured voltage, current and curve agree with the same exponential. |
| ELM253 inductor | An ideal 10 Ω, 10 H example has a 1 s time constant; current and voltage agree with the same RL state. |
| ELM253 advanced AC | Three equal sinusoidal phases are 120° apart; their instantaneous sum is zero at 25 independent samples. |
| ETY155 branching DC | A 12 V source drives 2 A and 1 A through 6 Ω and 12 Ω branches; the displayed sum changes with both branches; an open switch stops current while particles remain present. |
| MTH147 equations | Equal-length bar models preserve equality when the same three units are removed and the remaining eight units split into two equal parts. |
| MTH255 complex numbers | Rotating 3 + 4j by multiplication by j gives −4 + 3j, retaining magnitude 5; narration ending in `j.` retains the next beat's sentence boundary. |
| DGS266 logic | All four AND input combinations agree across the state model, displayed values and truth table. |

Particle illustrations are explicitly labelled charge packets. They do not
represent individual electrons with coulomb-scale charge. Circuit fixtures use
separate source terminals and complete external paths; particle geometry is
not presented as a general-purpose circuit solver.

## Remaining acceptance evidence

Passing these tests does not establish all 802 explanations as complete.
[Speech and startup](SPEECH_AND_STARTUP.md), [supplementary explanations](QUESTION_FAILURES.md)
and [Main multiplayer](MULTIPLAYER.md) now provide controlled actual-PCM and
representative classroom interruption/restoration evidence. Production
acceptance still needs fresh live-model sessions across the curriculum, repeated
sessions for diversity, natural local/cloud-provider output and full-lecture
quality review. Generation costs must come from provider usage data; this fixture
suite does not invent a cost estimate for calls it did not make.

The nine compositions do not individually demonstrate the complete microscopic
thermal-motion/drift/voltage/zoom sequence, equal-duration low/high-current
comparison, polarity-correct conventional-current reveal, or phasor-to-sine and
RMS/heating progression. Those specific minimum examples require separate
sequence evidence; source routing and tool availability do not establish it.
