"""Structured local test responses; these do not evaluate a real AI model.

The HTTP fixture imports this module. The real curriculum validator still owns
acceptance, so fixture output cannot bypass source, order or coverage checks.
"""
from __future__ import annotations

import random


def curriculum(source: dict, seed: int = 0, supplementary: bool = False) -> dict:
    rng = random.Random(seed)
    remaining = {fact["id"]: fact for fact in source["facts"]}
    taught: set[str] = set()
    segments = []
    titles: set[str] = set()
    while remaining:
        ready = [fact for fact in remaining.values() if set(fact["requires"]) <= taught]
        if not ready:
            raise ValueError("Trusted source contains a dependency cycle")
        first = rng.choice(ready)
        selected = [first]
        taught.add(first["id"])
        del remaining[first["id"]]
        # Related statements form a topic; independent branches can change
        # order between sessions without ever skipping a prerequisite.
        limit = rng.choice((2, 3, 4))
        while len(selected) < limit and not first.get("foundation"):
            ready = [fact for fact in remaining.values()
                     if set(fact["requires"]) <= taught
                     and fact.get("focus", fact.get("topic")) == first.get("focus", first.get("topic"))
                     and fact.get("kind") == first.get("kind")
                     and not fact.get("foundation")]
            if not ready:
                break
            fact = rng.choice(ready)
            selected.append(fact)
            taught.add(fact["id"])
            del remaining[fact["id"]]
        title = first["text"][:85].strip()
        if title.lower() in titles:
            title = first["text"][:110].strip()
        if title.lower() in titles:
            title = (first["topic"] + ": " + first["text"])[:110].strip()
        titles.add(title.lower())
        ids = [fact["id"] for fact in selected]
        segments.append({
            "id": f"fixture-{len(segments)}-{first['id'].replace(':', '-')}",
            "title": title,
            "learning_objective": "Explain and apply: " + first["text"][:320],
            "fact_ids": ids,
            "objectives": sorted({key for fact in selected for key in fact["objective_ids"]}),
            "prerequisites": sorted({key for fact in selected for key in fact["requires"]} - set(ids)),
            "educational_depth": sorted({key for fact in selected for key in fact["depth"]}),
            "completion_requirements": ids[:],
            "capabilities": ["explain", "analogy", "write_board", "draw_board", "work_example",
                             "static_slide", "comparison", "misconception", "personal_story", "check",
                             "directed_question", "prediction", "teacher_example", "physical_demo"],
            "mandatory": True,
        })
    if supplementary and segments:
        extra = dict(segments[-1])
        extra.update(id="fixture-supplement", title="Practical application: " + extra["title"][:84],
                     mandatory=False, teaching_lens="Connect the taught relationship to a practical decision")
        extra["prerequisites"] = extra["fact_ids"][:]
        segments.append(extra)
    return {"version": 4, "source_version": source["source_version"], "segments": segments}


def prefetch_variants(prompt_or_fact: str, seed: int = 0) -> dict:
    """Return grounded alternatives using the host's same documented contract."""
    fact = prompt_or_fact.split("Trusted fact: ", 1)[-1].split(". Objective: ", 1)[0].strip()
    intros = ["Start with the relationship we can check.", "Picture how the parts relate to one another.",
              "Keep the meaning of the quantities in view.", "Connect the observation with its explanation."]
    random.Random(seed).shuffle(intros)
    return {"variants": [
        {"type": "explain", "text": intros[0] + " " + fact},
        {"type": "analogy", "text": "An analogy can help us picture the relationship, but the stated model supplies its exact limits. " + fact},
    ]}
