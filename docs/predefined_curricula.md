# Permanent lecture curricula

The lecture curriculum is authored course data. Loading a class does not ask a model to create the week's curriculum and does not look for a previously generated curriculum in a cache. The teacher plans the instruction **inside the current main segment**; the course's main segments and educational requirements remain fixed.

## Coverage

The packaged catalog covers every lecture-content week currently exposed by the five course providers.

| Course | Content weeks | Main topic rows | Main segments including retained applications and recaps | Individual requirements | Concept explanations |
| --- | ---: | ---: | ---: | ---: | ---: |
| ELM253 | 11 | 37 | 48 | 229 | 120 |
| ETY155 | 12 | 29 | 41 | 169 | 81 |
| DGS266 | 8 | 16 | 24 | 88 | 47 |
| MTH147 | 9 | 20 | 38 | 136 | 63 |
| MTH255 | 10 | 28 | 38 | 180 | 89 |
| **Total** | **50** | **130** | **189** | **802** | **400** |

The 802 requirements comprise 400 concept explanations, 83 formula/relationship explanations, 180 applications or worked examples, and 139 misconceptions or recaps. The 189 main segments preserve the 130 existing catalog topics, 50 provider worked applications, and nine existing MTH147 recaps.

These are content-coverage counts. The assessment fixture includes 46 ordinary lecture contexts and four native exam contexts. Native exams retain their existing routing; the ordinary-lecture planning path does not replace their assessment policy. Practical laboratories retain their existing source model, local grouping limit, equipment requirements, and practical assessment path.

## Authoritative material and educational audit

The new asset is [lecture_requirements.json](../assets/campus/curricula/lecture_requirements.json). It contains original educational explanations and explicit prerequisites reviewed against the repository's existing course material:

- [curriculum_objective_catalog.gd](../scripts/campus/academics/curriculum_objective_catalog.gd) supplies the existing course/week topic sequence and original relationships.
- [curriculum_teaching_anchors.gd](../scripts/campus/academics/curriculum_teaching_anchors.gd) supplies the existing foundational teaching support.
- The course providers supply their theory, original source-document references, and worked applications. The math providers also supply their existing solution steps and misconception recaps.
- The MTH147 authored units and MTH255 [curriculum.json](../assets/mth255/curriculum.json) were checked for topics absent from the short overview paragraphs. MTH255 [source_coverage.json](../assets/mth255/source_coverage.json) supplies document names and their week mappings where the provider previously omitted those references. Private Library identifiers are not copied into the new source-reference metadata.

This audit used the material present in the repository. References to an original document preserve the repository's provenance; they do not assert that a missing original PDF or slide deck was independently inspected. Existing proposed simulator sequences remain proposed sequences, not newly asserted official timetables.

Every main topic has multiple separate conceptual requirements, an application, a misconception, and definitions of relevant variables, units, or domains. Existing formula paragraphs are retained, with variable and unit context added. Thirteen additional explicit formula requirements close gaps found during the audit: exponent rules and domains, three-by-three determinant expansion, complex multiplication and reciprocals, trigonometric identities and sinusoid combinations, RC transient relationships, logarithm laws, recovering ratios from decibels, and probability unions with overlap.

ELM253 week one's first segment now has separate requirements for charge, current, the ampere, voltage and energy, resistance, measurement units, alternating current, and RMS. Later segments address nodes, meter connections, instrument range, resolution, and electrical prediction. The first segment cannot receive completion credit for one short overview paragraph. Capacitor and inductor explanations introduce their physical behavior before their AC relationships. Mathematical requirements state relevant restrictions, such as nonzero denominators, positive logarithm arguments, angle conventions, and checking transformed solutions in the original problem.

## Data and API contract

[curriculum_concept_catalog.gd](../scripts/campus/academics/curriculum_concept_catalog.gd) loads the immutable JSON catalog once and returns detached entries. Its primary entry points are:

```gdscript
Concepts.for_segment(course, week, topic_slug)
Concepts.application_prerequisites(course, week)
Concepts.prerequisite_reference(concept_id)
Concepts.catalog_errors()
Concepts.validate_entries(entries)
```

A concept has a stable slug, descriptive title, substantive authoritative text, and explicit local prerequisites. A segment can also name prerequisite concepts from earlier topics or weeks. For example:

```json
{
  "slug": "ampere",
  "title": "Ampere",
  "text": "One ampere means one coulomb passes a point each second. The relation I = ΔQ/Δt is an average current over the stated interval, with I in amperes, Q in coulombs and t in seconds.",
  "requires": ["charge", "current-and-charge-flow"]
}
```

The stable projected identity is `objective:ELM253:1:quantities:concept:ampere`. Identity describes the educational requirement, rather than the wording or a generated response.

[curriculum_objective_source.gd](../scripts/campus/academics/curriculum_objective_source.gd) projects the catalog into the existing source/assessment model. Each fact retains its text, kind, title, prerequisites, technical terms, variable/unit context, completion criteria, and source references. Objective-level metadata retains its purpose, concept requirements, relevant prior knowledge, and fixed position in the main sequence. The source fingerprint hashes actual educational material and its relationships. Assessment-difficulty metadata alone does not change that identity.

[predefined_curriculum.gd](../scripts/campus/academics/predefined_curriculum.gd) exposes:

```gdscript
Predefined.from_source(source)
Predefined.validate_source(source)
```

`from_source` accepts a predefined lecture source, validates its educational structure, and projects the fixed main segments through the retained structural validator. It returns `ok`, `stages`, `recipe`, `source_version`, `provenance: "predefined"`, and a stable course/week curriculum identity. It does not accept a practical-lab source.

Each projected stage includes `predefined_curriculum: true`, `source_fingerprint`, `required_fact_ids`, and the complete `trusted_facts`/`concept_requirements`. The runtime segment planner uses these requirements to validate coverage and successful delivery receipts.

### Prerequisites

Concept dependencies are educational relationships, not a requirement that every paragraph depend on the immediately preceding paragraph. The catalog has explicit dependency graphs for all 130 main topic rows, 212 references to relevant earlier concepts, and 167 explicit references for the retained worked applications. Formulas follow their underlying concepts; applications and misconceptions follow the concepts and relationships they use. The main segment order remains fixed independently of those concept dependencies.

The catalog validator rejects unresolved references, same-course prerequisites from future weeks, and cycles within or across courses. The source validator also rejects forward dependencies in the authored teaching order. Fixed main segments cannot be combined, split, omitted, or reordered by a recipe.

For the current segment, `prerequisite_material` contains the actual text and kind of each relevant external prerequisite. It excludes the segment's own requirements and unrelated previous lesson material. Cross-week references are explicitly marked `prerequisite_reference_not_student_mastery`; supplying earlier course material does not claim that a particular student mastered it. The runtime retains its separate ledger of material actually delivered in the current lecture.

### Existing paths retained

`ClassLessonPlan.apply_predefined_curriculum` loads ordinary lecture data. The legacy local recipe path remains for practical laboratories and its original eight-fact grouping limit is preserved. Permanent lecture segments have a separate limit of 32 detailed requirements.

The old whole-week curriculum prompt, model response purpose, curriculum cache, and `apply_cached_curriculum`/`cache_curriculum` APIs are removed. The explanation-content cache remains a separate feature: it can retain validated delivery variants without deciding the course curriculum.

`CampusCourseProvider.lesson` now always supplies `course_id`, `week`, `kind`, and `difficulty` for successful results. This fixes MTH255's initial presentation falling into the legacy path before a classroom activity supplied its missing course identifier.

## Verification

Verified with Godot **4.5.1 stable Mono** and the repository's built .NET project on Linux. The three known Windows-only CEF extension load messages are recognized by the repository runner's exact environment allowlist. Script errors, unexpected engine errors, assertion failures, missing pass markers, and timeouts still fail the suite.

| Test | Verified result |
| --- | --- |
| `test_predefined_curriculum.gd` | **2,746 checks passed** across all 50 weeks, 189 stages, 802 requirements, and 400 concepts; includes teacher-seed invariance, prerequisite text, malformed data, unknown dependencies, cycles, future-week references, omitted requirements, and lab separation. |
| `test_predefined_plan_content.gd` | **378 complete plans passed**: every stage with Mr Bro and Dr Volts; final-source planning prompts at most **14,823 characters** including completed activity counts; local plans have 1–11 minisegments according to the segment's content. |
| `test_dynamic_curriculum.gd` | **50 weeks passed**, covering actual local-plan receipts, cancellation, complete taught evidence, fixed structure, lab compatibility, and source validation. |
| `test_curriculum_teacher_profiles.gd` | **196 checks passed** across all **21 profiles**; identical main curriculum, no curriculum-generation request, one current segment plan, no credit merely for installing a plan, contrasting teacher methods. |
| `test_assessment_curriculum.gd` | **555 checks passed**: **50 authored fixture papers**, **150 independently solved advertised operations**, and **14 diagram contexts**; all source requirements and objectives retained; maximum assessment-generation prompt **16,543 characters**. |
| `test_lecture_coverage.gd` | Passed retained coverage, lab/generic recipe boundaries, board-note, and assessment behavior. |
| `test_lecture_response_limits.gd` | **22 checks passed** with a real local HTTP fixture. Valid 16,001-character JSON exercised the decoder boundary; oversized, incomplete, malformed, and obsolete whole-week requests were rejected. The actual compact segment-plan fixture response was 4,273 characters. |
| `test_dynamic_cache_restart.gd` | Separate native write/read processes passed **9 checks each**. Permanent curriculum loaded from packaged project data in both processes; three explanation variants survived restart and stale explanation keys were rejected. This run used the editor runtime, not an exported executable. |

Targeted native command pattern, with an isolated profile:

```sh
DOTNET_ROOT=/path/to/dotnet XDG_DATA_HOME=/path/to/isolated-profile \
  /path/to/Godot_v4.5.1-stable_mono_linux.x86_64 --headless --path . \
  --script res://tests/campus/academics/test_predefined_curriculum.gd
```

For assessment fixtures, append `-- author_fixture_python=/path/to/python`. Run the restart fixture twice, with `-- write` and `-- read`, in the same fresh isolated profile. The response-limit test uses the local OpenAI fixture server when `LABVOLT_OPENAI_FIXTURE_PORT` is supplied.

### Broader lecture regression

All **35 selected lecture component cases passed**. The first complete run passed 33 cases and exposed two stale test expectations. `test_dynamic_lesson_feedback` still expected the removed `trusted_local` lecture provenance; it now requires `predefined`, and its targeted rerun passed all 20 checks. `test_teaching_presentation_overhaul` still expected an opaque beige physical-board background; it now checks the intended transparent, hidden background plus visible measured educational content, and its targeted rerun passed. These corrections changed test expectations, not production behavior. The broad run and both follow-ups had no warnings or unexpected engine errors after the assertions were corrected.

The selection was every entry in `LECTURE_CASES` from `tests/campus/academics/run_voice_pipeline_tests.py` except `test_lecture_debug_live`, which was assigned its own current-state run. Coverage includes permanent curricula, minisegment validation, measured boards, student state and discipline, whiteboard snapshots, lab teaching, classroom performance capture, formal classmates, question selection and budgets, narration review, feedback, classroom events, delivery, interruptions, progression, assessments, privacy, and equation strokes. Real Main/network tests and the debug-inspector result are reported separately.

The runner was invoked with the Mono binary, an isolated logs directory, and that explicit case list. It generated a per-case JSON summary. The feedback correction was rerun through the same runner; the board correction was rerun by the board verification owner.

### Full formal-class recovery

**Assessment policy update — December 3, 2026.** The run below is retained as
historical evidence of the earlier manual assessment retry. Commit
`9ac371dd8dbc0deea010450433b5621c2591b690` subsequently added preclass assessment
candidates and bounded recovery to an explicitly labelled `validated_local`
paper after provider exhaustion or unavailability. Current full-source
failure-injection checks require that validated recovery, its actual delivered
source fingerprint, objective coverage and normal assessment lifecycle; they
do not represent the local paper as AI-authored. Normal successful-provider
runs still require AI-authored papers. Failure to validate a usable local paper
still fails preparation. The source-subset presentation retry remains a
separate scenario.

The final formal-route Main-scene ENet run passed with a host, a guest, and three NPC classmates. It used the actual formal-class scheduling route, which selected Bill for ETY155 week one. Rendering was headless; HTTP content and semantic judgments came from the local fixture, and TTS used its synthetic one-second tone.

The host loaded the permanent four-segment, 18-requirement curriculum. Two deliberately failed initial segment-plan responses produced one validated local fallback; the remaining three segment plans passed their normal review path. Across the lecture, five segment-plan requests and three segment reviews were recorded. All **18 of 18 requirements** received actual completed presentation receipts. A student interruption and one classroom practice completed without losing coverage.

Three injected assessment-authoring failures were rejected. The explicit preparation retry then produced a valid paper: four assessment draft requests, one successful assessment review, and one manual retry were recorded. The host scored the expected **83.3333%**, the guest scored the expected **16.6667%**, all three NPCs submitted their work, and official progression was persisted. The final state had no pending teaching, question, speech, or provider work.

Both peers emitted their pass markers and exited with code **0 before runner cleanup**. Neither required termination. The saved result reported `passed: true`, no unexpected engine errors, and **173.393 seconds** total wall time. This is a conclusive completion record, not a partial pass line from an interrupted runner.

The exact run used:

```sh
python tests/campus/academics/run_dynamic_lecture_network.py \
  --godot /path/to/Godot_v4.5.1-stable_mono_linux.x86_64 \
  --dotnet-root /path/to/dotnet \
  --route formal --retry-failures --timeout 900 \
  --network-port 26373 --fixture-port 28776 \
  --output /path/to/verification/network-formal-recovery
```

Its authoritative result is the runner's `formal/result.json`; host and guest logs retain the delivery ledger, action methods, grades, interruption evidence, and pass summaries. Native rendered ELM253 teacher comparisons, menus, and the isolated final performance measurement are covered by their separate verification reports.

These local fixtures verify data integrity, supported operations, transport, planning, and receipt behavior; they do not establish live-provider instructional quality, audible delivery quality, or student understanding.
