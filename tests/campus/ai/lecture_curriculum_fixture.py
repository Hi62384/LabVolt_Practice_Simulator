"""Structured local test responses; these do not evaluate a real AI model.

The HTTP fixture imports the reusable narration helper. Permanent lecture
curricula load directly from course data; only segment plans are generated.
"""
from __future__ import annotations

import random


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
