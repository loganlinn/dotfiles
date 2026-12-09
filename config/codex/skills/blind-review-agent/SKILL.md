---
name: blind-review-agent
description: Explicit invocation only. Run a fresh-context review subagent and relay its final report verbatim.
---

# Blind Review Agent

Invoke as `$blind-review-agent [PROMPT]`. Use only when the user explicitly
invokes this skill; ordinary review requests do not activate it.

## Dispatch

1. Take `PROMPT` from this invocation without rewriting it. If omitted, use
   `Review HEAD commit only against its first parent.` Resolve the repository
   path from the current working directory or an explicit path in `PROMPT`.
   If the prompt requires missing conversation context, ask for a self-contained
   prompt instead of filling it in from earlier messages.
2. Locate the Codex system skill at `${CODEX_HOME:-$HOME/.codex}/skills/.system/review-agent/SKILL.md`.
   Start one new subagent with `collaboration.spawn_agent`, explicitly setting
   `fork_turns: "none"`. Do not reuse an existing agent. Give it only:
   - The repository path.
   - The user's `PROMPT`, or the default above.
   - The resolved review-agent skill path and instructions to read and follow it,
     read applicable repository instructions, review independently, and return
     its final report. Keep the review read-only and prohibit further delegation.

The parent is a dispatcher and relay. Do not transfer conversation history,
summaries, markers, prior findings, hypotheses, or preferred conclusions from
the parent's context. Do not write that context to files or memory for the
reviewer to read. The supplied `PROMPT` is the user's explicit review brief;
do not supplement it with earlier context. Fresh context isolates the
conversation, not the filesystem: the reviewer still shares the repository.

## Relay

Wait for the subagent's final report. Keep any progress updates limited to status.
The parent's final response must be exactly the subagent's final report,
preserving its text and formatting. Add no introduction, summary, edits,
omissions, substitutions, code fences, citations, markers, or closing remarks.
In particular, leave reviewer-provided values unchanged even when the parent
knows a different value from the conversation.

If spawning is unavailable or the subagent fails without a final report, report
that failure plainly. Do not perform the review in the parent or manufacture a
reviewer report. Higher-priority instructions still apply; disclose any required
departure from verbatim relay rather than presenting an edited report as exact.
