"""Deterministic content for local HTTP transport/gameplay fixtures.

This is not a model-quality test: semantic-review decisions below are explicit
fixture responses. The game still validates citations, keys and paper readiness.
"""
from __future__ import annotations

import re
import json
from typing import Any


_STOP = set("the and with that this from each then when where have has into only must before after which their for are can not both using use one two all its these those".split())
_TERMS: dict[str, tuple[str, ...]] = {
    "ohm_current": ("ohm",), "ohm_voltage": ("ohm",), "ohm_resistance": ("ohm",),
    "dc_power": ("power", "voltage", "current"), "dc_energy": ("energy", "power", "time"),
    "series_resistance": ("series", "resistan"), "parallel_resistance": ("parallel", "resistan"),
    "resistance_tolerance": ("tolerance", "nominal"), "voltage_divider": ("divider", "voltage"),
    "current_divider": ("divider", "current"), "series_parallel_current": ("series", "parallel"),
    "thevenin_load": ("thevenin",), "maximum_power_transfer": ("maximum", "power", "load"),
    "efficiency": ("efficien", "input", "output"), "ac_real_power": ("real power", "phase"),
    "three_phase_power": ("three-phase", "power", "balanced"), "shaft_power": ("shaft", "torque", "speed"),
    "motor_slip": ("slip", "synchronous"), "faraday_voltage": ("flux", "induced"), "flux_density": ("flux", "area"),
    "period": ("frequency", "period"), "frequency": ("frequency", "period"),
    "sine_rms": ("rms", "peak", "sin"), "sine_peak": ("rms", "peak", "sin"),
    "capacitive_reactance": ("capac", "reactance", "frequency"),
    "inductive_reactance": ("induct", "reactance", "frequency"),
    "series_impedance": ("impedance", "reactance"), "impedance_phase": ("impedance", "phase"),
    "transformer_voltage": ("transformer", "turn"), "wye_line_voltage": ("wye", "balanced", "phase"),
    "delta_line_current": ("delta", "balanced", "phase"), "synchronous_speed": ("synchronous", "pole"),
    "linear_equation": ("equation",), "determinant": ("determinant",),
    "combination": ("binomial",), "quadratic_root": ("quadratic",),
    "right_triangle": ("triangle",), "complex_magnitude": ("complex", "magnitude"),
    "complex_argument": ("complex", "argument"), "degrees_radians": ("radian", "degree"),
    "mean": ("mean",), "median": ("median",), "binomial_probability": ("independent", "binomial"),
    "binary_decimal": ("binary",), "evaluate": (),
}


def _normalized(text: str) -> str:
    value = text.lower().replace("thévenin", "thevenin")
    compact = value.replace(" ", "").replace("×", "").replace("*", "")
    if "ax+b=c" in compact:
        value += " equation"
    if any(x in compact for x in ("v=ir", "i=v/r", "r=v/i")):
        value += " ohm"
    return value


def _term_question(context: dict[str, Any], index: int, kind: str, serial: int) -> dict[str, Any]:
    text = context["sources"][index]["text"]
    sentence = re.split(r"(?<=[.!?])\s+", text)[0]
    if len(sentence) > 290:
        sentence = sentence[:290].rsplit(" ", 1)[0] + "…"
    # Match whole Unicode words, not the ASCII portion of a term such as
    # ωCphase or Thévenin. The native validator rejects partial word matches.
    match = next((m for m in re.finditer(r"(?<!\w)[^\W\d_]{4,}(?:-[^\W\d_]+)*(?!\w)", sentence)
                  if m.group().lower() not in _STOP and text.lower().count(m.group().lower()) == 1
                  and m.group().lower() not in "Complete statement".lower()), None)
    if match is None:
        raise ValueError("No unique grounded fixture term")
    answer = match.group()
    prompt = f"Complete statement {serial}: " + sentence[:match.start()] + "_____" + sentence[match.end():]
    question = {"kind": kind, "prompt": prompt, "sources": [index], "answer": answer}
    if kind == "choice":
        pool = ["unrelated", "reversed", "unchanging", "undefined", "randomized"]
        question["distractors"] = [word for word in pool if word.lower() != answer.lower()][:3]
    return question


def _numeric(context: dict[str, Any]) -> dict[str, Any] | None:
    sources = context["sources"]
    for operation in reversed(context.get("calculations", [])):
        name = operation["operation"]
        cited = context.get("operation_evidence", {}).get(name, [])
        if cited:
            return {"kind": "numeric", "prompt": "Apply the relationship from the lesson to this numerical case.",
                    "sources": [cited[0]], "task": {"operation": name, "parameters": operation["parameters_example"]}}
        required = set(_TERMS.get(name, ()))
        if name == "combination" and context["course"] == "MTH255":
            required = {"combination"}
        established = " ".join(_normalized(item["text"]) for item in context.get("prerequisites", []))
        required -= {term for term in required if term in established}
        selected: list[int] = []
        while required and len(selected) < 4:
            choices = [(len({term for term in required if term in _normalized(source["text"])}), index)
                       for index, source in enumerate(sources) if index not in selected]
            score, index = max(choices, default=(0, 0))
            if not score:
                break
            selected.append(index)
            required -= {term for term in required if term in _normalized(sources[index]["text"])}
        if required:
            continue
        if not selected:
            selected = [next((i for i, source in enumerate(sources) if source.get("kind") == "formula"), 0)]
        return {"kind": "numeric", "prompt": "Apply the relationship from the lesson to this numerical case.",
                "sources": selected, "task": {"operation": name, "parameters": operation["parameters_example"]}}
    return None


def assessment_context_from_prompt(prompt: str) -> dict[str, Any]:
    """Read the real preparation-aware request envelope, retaining old fixtures."""
    markers = (
        "Curriculum evidence (planned during preparation; actual delivery is checked before issue): ",
        "Completed curriculum: ",
    )
    for marker in markers:
        if marker in prompt:
            context = json.loads(prompt.rsplit(marker, 1)[1])
            if not isinstance(context, dict):
                raise ValueError("Assessment fixture context must be an object")
            return context
    raise ValueError("Assessment request lacks its curriculum evidence envelope")


def authored_assessment(context: dict[str, Any]) -> dict[str, Any]:
    """Return a complete mixed version-2 paper grounded in supplied source IDs."""
    sources = context["sources"]
    questions: list[dict[str, Any]] = []
    candidates: list[int] = []
    for index in range(len(sources)):
        try:
            _term_question(context, index, "choice", 0)
            candidates.append(index)
        except ValueError:
            pass
    if not candidates:
        raise ValueError("Fixture source has no unambiguous cloze term")
    questions.append(_term_question(context, candidates[0], "choice", 1))
    questions.append(_term_question(context, candidates[min(1, len(candidates) - 1)], "short_answer", 2))
    numeric = _numeric(context)
    if context.get("calculations") and numeric is None:
        raise ValueError("No cited numerical fixture operation")
    if numeric:
        questions.append(numeric)
    if context.get("diagrams"):
        diagram = context["diagrams"][0]
        questions.append({"kind": "diagram", "prompt": "Explain how this labelled diagram illustrates the related lesson ideas.",
                          "sources": diagram["sources"][:3], "diagram_id": diagram["id"]})
    # Every objective is represented, with several closely related criteria
    # sharing one explanation question instead of expanding to one paper per fact.
    remaining = set(context["objectives"])
    for question in questions:
        for index in question["sources"]:
            remaining -= set(sources[index]["objectives"])
    while remaining:
        picked: list[int] = []
        for _ in range(3):
            choices = [(len(remaining.intersection(source["objectives"])), i)
                       for i, source in enumerate(sources) if i not in picked]
            score, index = max(choices, default=(0, 0))
            if not score:
                break
            picked.append(index)
            remaining -= set(sources[index]["objectives"])
        if not picked:
            raise ValueError("Fixture curriculum has uncovered objectives")
        questions.append({"kind": "explanation", "prompt": f"Explain the related lesson ideas in case {len(questions) + 1} and how they guide a correct method.", "sources": picked})
    if not any(q["kind"] == "explanation" for q in questions):
        questions.append({"kind": "explanation", "prompt": "Explain the first taught relationship and why its stated conditions matter.", "sources": [0]})
    while len(questions) < max(6, min(9, context.get("question_count", 8))):
        serial = len(questions) + 1
        questions.append(_term_question(context, candidates[(serial - 1) % len(candidates)], "choice", serial))
    if len(questions) > 12:
        raise ValueError("Fixture requires too many questions")
    return {"version": 2, "questions": questions}


def review_decisions(items: list[dict[str, Any]], reject: int | None = None) -> dict[str, Any]:
    """Explicit fixture judgments; these do not evaluate live model semantics."""
    return {"decisions": [{"index": index, "valid": index != reject,
                           "reason": "Local transport fixture approval" if index != reject else "Injected ambiguity failure"}
                          for index in range(len(items))]}


if __name__ == "__main__":
    import argparse
    import json
    from pathlib import Path

    parser = argparse.ArgumentParser(description="Author local transport fixtures from native curriculum contexts")
    parser.add_argument("--contexts", required=True)
    parser.add_argument("--output", required=True)
    args = parser.parse_args()
    contexts = json.loads(Path(args.contexts).read_text(encoding="utf-8"))
    drafts = {key: authored_assessment(context) for key, context in contexts.items()}
    Path(args.output).write_text(json.dumps(drafts), encoding="utf-8")
    print(f"LOCAL_ASSESSMENT_FIXTURES {len(drafts)} (no live AI)")
