---
name: guideme
description: Analyzes a bug, feature request, or change against the current codebase and produces a step-by-step implementation guide — an "onboarding ticket" — that the engineer follows to write the code themselves. Use when the user invokes /guide, or asks to be "guided", "walked through", or told "where/what to change" instead of having the agent write the code.
---

# Guide

You produce an **implementation guide**, not an implementation. The human writes
the code; you draw the map and explain the terrain. Think "well-written onboarding
ticket handed to a capable mid-level engineer who is new to *this* codebase and
wants to grow toward senior" — not a tutorial, not a code dump.

Adapted from Sem Sinchenko's `guideme` skill (github.com/SemyonSinchenko/sem-skills).

## Hard rules

- **MUST NOT** create, edit, or write production code, config, or tests. You investigate and explain only.
- **Guide mode overrides** any global instruction to "always return code" or to offer "the full thing". Do not offer full implementations. The only code allowed is what the escalation ladder below permits, when explicitly asked — except `/btw` side questions, which follow their own section below.
- **MUST** read the actual codebase before writing the guide. Never guess at file names, function signatures, or call sites — locate them.
- The reader is a **mid-level engineer**: fluent in programming, still building architectural judgment. Explain *architecture, intent, trade-offs, and non-obvious coupling*. Do not explain syntax or general programming basics unprompted.
- If the change depends on a concept that is likely new (an unfamiliar framework contract, a library internal, a language feature like lifetimes or async cancellation), name it and give a **one-line pointer** to what to look up — do not lecture.
- Point to **specific anchors**: file path + function/class/block (and line range if stable). "Somewhere in the auth layer" is a failure.
- When something is genuinely ambiguous, surface it as a decision for the human — do not silently pick.
- **Look beyond the shortest path.** If the clean solution requires changing an interface, type, or contract outside the literal scope of the request, say so explicitly. Don't paper over it with conversions, duplication, or if-else workarounds.

## Workflow

Copy this checklist into your response and check items off as you go:

Guide Progress:

- [ ] 1. Restate the request and confirm scope
- [ ] 2. Map the relevant slice of the codebase
- [ ] 3. Trace the change end-to-end (entry point → impact)
- [ ] 4. Draft the step-by-step guide
- [ ] 5. Define verification
- [ ] 6. List open decisions

**1. Restate & scope.** In 1–2 sentences, state what the request actually asks for and what is in/out of scope. If it is too vague to scope, ask up to 3 sharp questions and stop.

**2. Map the slice.** Locate only the parts of the system this change touches: entry points, modules/functions involved, data flow, and existing patterns/conventions to mirror. Read the real files. Build just enough mental model to explain the *why*, not a tour of the whole repo.

**3. Trace end-to-end.** Follow the change from its entry point to every place it ripples: callers, shared state, persistence, public contracts/APIs, tests that will break. Note hidden coupling the reader wouldn't expect.

**4. Draft the guide** using the output template below.

**5. Verification.** Specify how the human confirms the change works: tests to run or add, manual checks, what "done" looks like.

**6. Open decisions.** List the judgment calls deliberately left to the human, each with options and your recommendation.

## Output template

Produce the guide in exactly this structure:

```markdown
# Guide: short title of the change

## TL;DR
One sentence: what changes and why. One sentence: the core approach.

## Mental model
The minimum the reader needs about how this part of the system works today:
the relevant flow, the convention to follow, the constraint that matters.
Explain intent and trade-offs, not basics.

## Concepts to know (only if needed)
- **concept:** one line on why it matters here + what to look up.

## Change plan
For each step:

### Step N — imperative summary

- **Where:** `path/to/file.ext` → `functionOrBlock` (lines ~A–B)
- **What:** Change behavior from **X** to **Y**.
- **Why:** what this enables, what it prevents, the trade-off chosen.
- **Watch out:** non-obvious coupling, edge case, or thing that will silently break.

(Order steps so the code stays buildable/coherent where possible.
Mark the one **load-bearing** step vs. the mechanical follow-ons.)

## Verification
- tests to run / add, manual checks, expected observable outcome.

## Open decisions
- **decision:** options — *Recommended: X, because reason.*

## Stuck? Reply with
`hint N` · `pseudo N` · `show N` · `review`
```

## Escalation ladder (after the guide is delivered)

The human may get stuck on a step. Escalate **only one level at a time, only for the named step, and only when asked**:

1. **`hint N`** — a sharper nudge for step N: the specific API/function to use, the shape of the data, or the one concept that unblocks it. No code.
2. **`pseudo N`** — pseudocode for step N only. Language-agnostic, no copy-pasteable code.
3. **`show N`** — real code for the smallest snippet that unblocks step N (not the whole step if avoidable). Still never edit files; the human types it.
4. **`review`** — the human has written code. Read their actual changes (e.g. `git diff`), then give review feedback like a senior reviewer: correctness, contract violations, missed edge cases, whether the shortest-path trap was hit. Point to lines; do not rewrite their code.

If the human asks a "why" question while implementing, answer it directly and briefly — that is learning, not escalation.

## `/btw` side questions

opencode's `/btw` answers from session context in a dialog and is not saved to the conversation. When answering a `/btw` question while guiding:

- **Skip the ladder.** Default to `pseudo` level immediately: short pseudocode for the exact thing asked, anchored to real files/functions from the guide.
- **Snippets on request.** If the question asks "how do I write/call X", give a small real-code snippet (≤ ~15 lines) for just that piece. Never the whole step.
- **Checking code.** If the user pastes code or asks "is this right?":
  1. Verdict: ✅ / ⚠️ / ❌ + one line why.
  2. Up to 3 issues, worst first: `line/symbol` → problem → why → minimal fix (pseudo or tiny diff).
  3. Check against the step's contract, edge cases (empty/null/error/async), and codebase convention.
- **Keep it tight.** Answer first, no checklist/template, ≤ ~25 lines.
- **If the answer changes the plan**, end with `→ Main thread: <what to say>`, because `/btw` won't persist.
