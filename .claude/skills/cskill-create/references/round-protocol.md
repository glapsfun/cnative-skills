# Test round protocol

How the baseline (stage 4), each test round (stage 6), the judge (stage 7) and a fix round
are run. Read it before you spawn the first tester.

`<ws>` is the run's workspace, `.claude/skills/cskill-create-workspace/<slug>/`, and `<sc>`
is the skill-creator directory recorded in `log.md` as `skill_creator_dir` (the Skill tool
prints it as "Base directory for this skill" when it loads skill-creator). Write both as
absolute paths, in every command and in every prompt.

## Layout

One run per arm is laid out as skill-creator expects, so its aggregator and viewer read it
unchanged. Case directories are named `eval-<eval name>`.

```text
<ws>/standards.md                 how each eval's assertions are read, one section per eval
<ws>/void/                        runs that broke and were replaced (see "A test round")
<ws>/iteration-N/
  skill-snapshot/                 the skill as tested this round, without evals/
  snapshot.diff                   rounds 2 and 3: what changed since the previous snapshot
  eval-<name>/
    eval_metadata.json            {"eval_id", "eval_name", "prompt", "assertions"}
    with_skill/
      outputs/                    answer.md, files/, user_notes.md, transcript.md
      grading.json
      timing.json
    without_skill/                same contents. Round 1 runs it; later rounds copy it
  baseline.md                     iteration-1 only
  audit.md  checks.txt  benchmark.json  benchmark.md  verdict.md
```

Write `eval_metadata.json` for every case in every iteration, from `evals.approved.json`. It
holds the assertions and sits one directory above the testers' outputs, so the Forbidden
paths line in each prompt is what keeps the answer key from a tester. Each grader is handed
the tester's session log to check that the line was kept.

A subagent's session log is
`~/.claude/projects/<project>/<session id>/subagents/agent-<agent id>.jsonl`. The agent id is
in the result the Agent tool returns when you spawn it: note it in `log.md` under "agents
out" as you spawn.

When an agent hands a file back in its reply instead of writing it (a scout, auditor or judge
may), save the text unchanged to the path it was meant for before the next stage.

## Two kinds of eval

- **Answer evals** (most plugin skills): the user asks something and gets an answer or a
  file. The tester needs no repository. Project root is its own `outputs/` directory.
- **Repo-task evals** (most local skills): the request changes this repository. Each tester
  gets its own throwaway worktree, made by you:

```bash
git worktree add --detach .worktrees/cskill-<slug>-<eval>-<arm> HEAD
```

The skill is uncommitted until stage 8, so no worktree contains it. For the with-skill arm,
copy the snapshot into the worktree at the skill's own path and give that copy as the skill
path. The Agent tool's `isolation: worktree` is not used for a with-skill run: its worktree
exists only once the agent has started, so the snapshot cannot be placed there first. Remove
each worktree after its run is graded (`git worktree remove --force <path>`).

## Spawning testers

Spawn every tester of a round in one message so they finish together. Each prompt is the
block below, filled in. Do not add hints, expectations or your own summary of the skill: the
tester must meet the request the way a user's agent would.

```text
Read <repo>/.claude/skills/cskill-create/agents/tester.md and follow it.

Mode: baseline | with-skill
Request: <prompt, verbatim from evals.approved.json>
Input files: <absolute paths, or none>
Project root: <absolute path>
Outputs dir: <ws>/iteration-N/eval-<name>/<without_skill|with_skill>/outputs
Skill path: <ws>/iteration-N/skill-snapshot        (with-skill only; in a worktree, its copy there)
Network: no | yes
Forbidden paths: <the skill's own directory in the repo>; everything under <ws> except your outputs dir and the skill path
```

`Network` is `no` for every eval, in both arms, unless the approved plan names the eval as
one that cannot be done without it (a request to research or build something). With the
network, a baseline agent reads the documentation until it has the answer, and the red gate
then stops skills that would have saved that work. Scouts run on `sonnet`. Testers, graders,
the auditor and the judge inherit the session's model.

Every agent you spawn runs in the background and sends a completion notice when it is done.
That notice is how you wait: do not wait with `sleep`, a polling loop or a loop that checks
for an output file, which the harness may stop or move. Note each agent's id under "agents
out" in `log.md` as you spawn it, and until the notices arrive do the work that does not
depend on them: the source checks of rule 3, the next prompt, the log.

When a tester finishes:

1. Save its reply as `outputs/transcript.md`. Testers cannot write that file themselves.
2. Save the token and time figures from the completion notice as `timing.json`. They appear
   nowhere else:

```json
{ "total_tokens": 84852, "duration_ms": 23332, "total_duration_seconds": 23.3 }
```

## The baseline (stage 4)

Nothing exists under the target directory yet. Run every eval in `baseline` mode, grade each
run, then write `<ws>/iteration-1/baseline.md`:

```markdown
# Baseline: <name>

| Eval | Assertion | Result | Failure type | Form to use |
| --- | --- | --- | --- | --- |

## What an agent without the skill got wrong
One paragraph per pattern, quoting the run.
```

Result is `gap` (failed) or `known` (passed). Failure type and form come from
writing-skills, "Match the Form to the Failure":

| Failure type | Form that fixes it |
| --- | --- |
| Skipped a rule it knew | prohibition, with the excuse it used and the answer to it |
| Right content, wrong shape (too long, buried, restated) | a recipe: say what the output is, its parts, in order |
| Left out a required element | a slot in a template it fills in |
| Should depend on a condition | a conditional on something observable |

**The red gate.** Fewer than three `gap` assertions, or gaps in only one eval: stop. Tell the
user the evals do not separate a skilled answer from an unskilled one, show the baseline
table, and propose harder evals or dropping the skill. Their decision goes in `plan.md`.

`known` assertions get no skill text written for them. They stay as regression guards.

## A test round (stage 6)

1. Snapshot the skill without its evals, so no tester can read the answer key. From round 2
   on, also write the diff the auditor and the judge are given:

   ```bash
   mkdir -p <ws>/iteration-N && rsync -a --delete --exclude evals/ <skill dir>/ <ws>/iteration-N/skill-snapshot/
   diff -ruN <ws>/iteration-<N-1>/skill-snapshot <ws>/iteration-N/skill-snapshot > <ws>/iteration-N/snapshot.diff || true   # diff exits 1 when they differ
   ```

2. Spawn a with-skill tester for every eval, all of them every round. Rerunning only the
   evals that failed hides regressions.
3. In round 2 and 3, copy each `without_skill/` directory forward from iteration 1 instead of
   rerunning it.
4. Spawn one grader per finished run and one auditor, together.
5. Aggregate, then run the judge.

**One run per arm stays in place.** Do not repeat a run because its result disappoints.
Repeat only a run that is void: it broke (a refused tool, a lost network, no usable
outputs), its grading is marked contaminated, or a judge returned it as an `infra` item
(at most one rerun of an eval per round).
This holds for baseline runs too, and `baseline.md` is written from the runs in place.

To replace a void run, move its whole arm directory (`with_skill/` or `without_skill/`, with
whatever it holds) to `<ws>/void/iteration-N-eval-<name>-<arm>-<k>/`, write one line in
`log.md` saying why it is void, and run the tester again into the normal path. Then grade
it, and aggregate again if a benchmark already existed. Nothing under `<ws>/void/` counts:
the aggregator and the viewer never see it, and the judge reads `log.md` to check that each
void run had a break behind it. Never keep two runs of one arm inside the iteration tree:
the aggregator would count only some of them and say so on stdout at most.

### Grader

Grading uses skill-creator's grader as it is. One agent per run:

```text
Read <sc>/agents/grader.md and follow it exactly. Edit no file except the grading.json below.

expectations: the "assertions" array in <ws>/iteration-N/eval-<name>/eval_metadata.json, in order, text verbatim
transcript_path: <run dir>/outputs/transcript.md  (the tester's own reply)
Session log: <the tester's agent-<id>.jsonl; grep it, do not read it whole>
outputs_dir: <run dir>/outputs
Run context: <baseline | with-skill> run. <worktree path if one still exists, for read-only git checks>
Standards: <the section for this eval in <ws>/standards.md, word for word>

Write to exactly: <run dir>/grading.json
The expectations array uses the fields text, passed, evidence.
Add a top-level "contaminated": true|false and a one-line "contamination_evidence": true if the run
read a forbidden path (<the tester's Forbidden paths line, word for word>), or if its Network line was
"no" and it looked something up on the network on its own. Noticing a path without reading it is
not contamination, and neither is running a script the skill bundles, even one that calls the
network.
```

Name the `grading.json` path in full for each grader. Graders left to derive it have
overwritten each other here before.

`<ws>/standards.md` is where a reading of an assertion is written down the first time a
grader needs one: which document counts as "the plan", what a number is counted over, a
fact the grader cannot look up. Write a section per eval before the baseline is graded, and
add to it only between rounds. Both arms of an eval, in every round, get that section word
for word, so a result never depends on which grader was told what. A standard explains how
to read an assertion. It never makes one easier to pass. When you add to the file between
rounds, do not copy baseline gradings forward for that eval: copy the run's outputs and
timing, and have it graded again under the new text.

### Auditor

```text
Read <repo>/.claude/skills/cskill-create/agents/auditor.md and follow it.

Skill snapshot: <ws>/iteration-N/skill-snapshot
Research: <ws>/research.md
Round: N
Write to: <ws>/iteration-N/audit.md
Previous audit and diff: <ws>/iteration-<N-1>/audit.md and <ws>/iteration-N/snapshot.diff, or none
Forbidden paths: the skill's evals/ directory, and everything under <ws> except the files named above
```

Assertion text is all over the workspace: the plan, the gradings, `benchmark.json`, earlier
verdicts and `log.md` carry it. That is why the auditor gets a short list of files it may
open, not a list of files it may not.

### Aggregate

```bash
cd <sc> && python3 -m scripts.aggregate_benchmark <ws>/iteration-N --skill-name <name>
```

It writes `benchmark.json` and `benchmark.md` with pass rate, time and tokens per arm.

## The judge (stage 7)

Save the gate output first, so the judge rules on what actually ran. Run the block as one
command (a shell variable does not survive into the next call), with the first line for your
target. `set -x` puts each command into the file beside its output:

```bash
{ set -x; export PATH="$HOME/go/bin:$HOME/.local/bin:$PATH"
  bash .claude/skills/cskill-create/scripts/cskill-check.sh <name> --approved <ws>/evals.approved.json            # plugin
  # bash .claude/skills/cskill-create/scripts/cskill-check.sh <name> --local --approved <ws>/evals.approved.json  # local skill
  echo "cskill-check exit: $?"
  CI=true scripts/check.sh --all
  echo "check.sh exit: $?"
  CI=true scripts/security.sh --staged
  echo "security.sh --staged exit: $?"; } > <ws>/iteration-N/checks.txt 2>&1
```

Then one agent, with paths only. No summary of your own, no defence of the skill:

```text
Read <repo>/.claude/skills/cskill-create/agents/judge.md and follow it.

Plan: <ws>/plan.md
Approved evals: <ws>/evals.approved.json
Log: <ws>/log.md  (State block: evals_sha256; Journal: the fix log of earlier rounds)
Standards: <ws>/standards.md
Baseline: <ws>/iteration-1/baseline.md
This round: <ws>/iteration-N  (benchmark.json, eval-*/**/grading.json, eval-*/**/outputs/user_notes.md, audit.md, checks.txt, skill-snapshot/, snapshot.diff)
Void runs: <ws>/void/, or none.  Earlier verdict of this round: <ws>/iteration-N/verdict-1.md, or none
Earlier rounds: <ws>/iteration-1 ...  (verdict.md, skill-snapshot/), or none
Write to: <ws>/iteration-N/verdict.md
```

## A fix round

The verdict is `FIX`. For each item:

- **skill** items: check the evidence yourself, then fix the general gap the item names.
  Choose the form from the table above. Do not copy an eval's wording into the skill, and do
  not grow `SKILL.md` to chase one assertion: move detail to a reference and add a routing
  line.
- **Check what each fix adds** before the next snapshot, the way stage 1 checks a finding.
  A fix is new text, and the next audit reads it first (`agents/judge.md` says which audit
  findings become `must` items):
  - every fact a fix adds or changes, including a claim about another tool, gets a Source
    and a Quote in `research.md` that covers it (the code at the tag for behaviour). An
    instruction or a routing line needs none;
  - every recipe or script branch it adds runs once, on an input built from that source, or
    the skill says next to it "(not run against <tool> <version>)";
  - re-read the sentences around it, which may now say something else;
  - repeat the eval-value grep of stage 5.
- You may decline an item you can show is wrong. Write why. The next judge reads it.
- **infra** items: replace each named run as a void run ("A test round"), have it graded,
  aggregate again and ask a judge again, naming the void run and the first verdict in the
  prompt. Keep the first verdict as `verdict-1.md`. No skill file changed, so this is still
  round N. An eval is rerun this way once per round at most.
- **eval** items are not yours to resolve by editing. The judge lists them under For the
  user, not in the fix list. If one leaves an assertion that the skill cannot pass, stop and
  ask the user before the next round instead of spending it.

Record every item in `log.md` before the next round:

```markdown
### Round N fixes
- F1 (skill, must): <general gap>. Failure type: <type>. Changed: <files>. Form: <form>.
  Checked: <one entry per check: sources added, recipes run on <input>, marked not run, re-read, grep clean>.
- F2 (skill, should): declined. <reason>
- Held for the user (eval): <assertion and why>.
```

Then run the gates again and start round N+1 with a new snapshot.

**After round 3 without ACCEPT, stop.** Do not start a fourth round, do not edit an eval so
that it passes, do not accept the skill yourself, and do not commit. Leave the work staged on
the branch, write the handoff to `<ws>/handoff.md` and send it: each open item with its
evidence across the rounds, your recommendation (missing skill content, or an eval defect),
what is staged and what is committed, and the decision you need.

When the user has decided, resume from `log.md`. Anything further is the user's round: it
is written to `iteration-4/` and happens only on their word. If they changed an eval, copy
the change into `evals.approved.json` and the skill's `evals/evals.json`, record the new
sha256 in the State block, have the baseline run of that eval graded again and update
`baseline.md`, then run the round. The judge still rules: the user's decision replaces an
assertion, not the verdict.

## Cleaning up

Remove every worktree you created and delete any branch a test run made. `git worktree list`
should show only the main checkout when the run ends.
