---
name: cskill-create
description: >-
  Use when adding a new skill to this repository: a new plugin under plugins/ or a new
  repo-local tool under .claude/skills/. Triggers: "create a skill for X", "add a plugin for
  X", "I want a skill that does Y", "new skill for the marketplace", "scaffold a plugin",
  "turn this into a repo skill", or any "/cskill-create [topic]" request. Not for refreshing
  a plugin that already exists (cupgrade) or for cutting a release (release-guru).
argument-hint: "[what the skill is for] [local]"
---

# cskill-create: build a new skill and prove it helps

A new skill here is about ten coordinated files, half of which no check looks at. An agent
simply asked for one produces something that looks complete: fifteen questions nobody
answers, a thousand-line plan nobody reads, evals it graded itself, a plugin next to one that
already covers the topic. This runbook is the loop that replaces that: research, a short
interview, an approved plan, a baseline that has to fail, the build, tests run and graded by
other agents, and a judge that accepts the skill or sends it back.

**Core principle: you are the author, never the examiner.** You interview, plan, write and
fix. Agents that have not seen your reasoning research the topic, run the evals, grade them,
audit the facts and rule on the result.

Usage: `/cskill-create <topic> [local]`. Paths are relative to the repo root; `agents/`,
`references/` and `scripts/` mean the ones under `.claude/skills/cskill-create/`. Scratch
work goes in `.claude/skills/cskill-create-workspace/<slug>/` (gitignored), written `<ws>`.

## Rules for the whole run

1. **`<ws>/log.md` first and last.** If it exists, resume from its State block instead of
   starting over. Update it at every stage boundary. After a context compaction, read it
   again, and invoke this skill again if these rules are no longer in view.
2. **Nothing under the target directory until every baseline run has reported.** A file that
   exists can be found by a baseline run, and a skill written before the baseline is written
   against guesses.
3. **Every fact has a source in `research.md`, and you re-open that page yourself** before a
   command, flag, default or version goes into the skill. For how the tool behaves, the
   source at the release tag decides over the docs when it is public: the auditor checks
   against the code, so a docs statement the code contradicts fails one round later.
4. **You do not grade or accept your own work.** Graders grade and the judge rules. You may
   answer a FIX verdict item by item; you may not overrule it.
5. **Approved evals are frozen**: each prompt, each `expected_output`, every approved
   assertion. Add assertions freely. Rewording, loosening or deleting one is the user's
   decision, and so is a new eval after a failed red gate. `cskill-check.sh --approved`
   fails on a change.
6. **The user reads two things: 3 to 6 questions and one plan of at most 150 lines.** Every
   other decision is yours and is listed under "My calls" in the plan.
7. **Three skill-creator instructions do not apply here.** Evals live in `evals/evals.json`,
   not in case folders. The baseline comes before the draft. The judge reviews each round,
   not the user in a browser. The full table is in `references/repo-rules.md`.
8. **One commit, at the end, on `cskill/<name>`. No push unless this request asks for it.**
   No AI attribution in the message.

## Targets

| Request | Target | Ends with |
| --- | --- | --- |
| default | plugin `plugins/<name>/`, registered in both catalogs and the README | commit, upgrade memo, report |
| the skill is a tool for working on this repository, not something shipped to users | `.claude/skills/<name>/`, allowlisted in `.gitignore` | commit, report |

## Stages

| Stage | Who | Writes | Gate |
| --- | --- | --- | --- |
| 0 Preflight | you | `log.md` | overlap with an existing plugin stops the run |
| 1 Scout | scout agent | `research.md` | every finding has a source and a quote |
| 2 Interview | you, the user | `interview.md` | 3 to 6 questions |
| 3 Plan | you, the user | `plan.md`, `evals.approved.json` | the user approves |
| 4 Red | testers, graders | `iteration-1/baseline.md` | 3 or more failing assertions, in 2 or more evals |
| 5 Build | you | the skill and its registrations | `cskill-check.sh` and `scripts/check.sh --all` |
| 6 Test round N | testers, graders, auditor | `iteration-N/` | every run graded |
| 7 Judge N | judge agent | `iteration-N/verdict.md` | ACCEPT, or FIX back to 5; 3 rounds at most |
| 8 Finish | you | memo, commit, report | `cskill-check.sh --final` |

## Stage 0: Preflight

1. Make the slug (one to three words of the topic, kebab-case) and `<ws>`. The slug names
   the workspace only: the skill's name is decided in the plan. Resume if `<ws>/log.md`
   exists; otherwise start it now. It is written even when the run stops here.
2. Look for overlap before any research, by task and not only by name. Read every
   description first, then search inside the skills:

   ```bash
   grep -h '"description"' .claude-plugin/marketplace.json
   grep -m1 -A8 '^description:' .claude/skills/*/SKILL.md
   grep -ril "<word stem>" plugins/*/skills/ .claude/skills/*/SKILL.md
   ```

   Use the stem of each main keyword ("autoscal" finds autoscaler and autoscaling). The last
   grep finds a topic that lives inside skills with other names: kustomize has no plugin of
   its own and is covered in three. Open the routing lines of what it finds.
3. Check for work in flight: `git status --short`, `git branch --list 'cskill/*'`,
   `git worktree list`. If the index already holds staged work that is not this run's, stop
   and ask: the final commit would carry it.

**If an existing plugin or repo skill already covers the requested tasks, stop here.** A hit
is one of two kinds, and only the first is overlap:

- **It names or routes the tasks**: its description or a routing line names the requested
  tool, commands or resources themselves. Stop. Thin coverage of a named task is a gap to
  list, not grounds for a second skill.
- **It only includes the area**: a broad description that would match almost any request in
  its field, or a few lines in a reference file. Continue, and record the neighbour and
  where the border runs in `log.md` and under Scope, Out in the plan.

A hit that is both counts as the first kind.

On a stop, write the comparison to `<ws>/overlap.md` and show it: the request against what
exists, task by task with file and line, then the gaps. Offer the two ways on: extend what
exists (`cupgrade` for upstream changes, or a direct edit), or build a separate skill with a
stated boundary and a trimmed description on the existing one (its frontmatter, both
manifests, its catalog entry and its README row). The user chooses.

This holds when the user cannot be reached. "They can't answer, so I'll build what they asked
for and flag the overlap" leaves two plugins whose descriptions match the same requests, and
1,500 lines to review before the question can even be answered. In an unattended run that
hits overlap, the comparison is the deliverable.

`log.md` starts with this block, and the journal grows below it:

```markdown
# cskill-create log: <slug>

## State
- topic: <the request>
- target: plugin | local
- name: <once decided>            branch: cskill/<name>
- stage: <0-8>                    round: <N>
- next: <the next step, for example "user approval" or "stage 4">
- skill_creator_dir: <path>
- evals_sha256: <sha256 of evals.approved.json>
- agents out: <runs that have not reported>

## Journal
- <output of `date -u '+%F %H:%M'` when you write the line> stage 1 done: research.md written, <tool> <version>
```

Take each journal time from `date` as you write the line, or leave it out.

## Stage 1: Scout

Spawn one agent on the `sonnet` model with this prompt, all paths absolute:

```text
Read <repo>/.claude/skills/cskill-create/agents/scout.md and follow it.
Topic: <topic>    Target: <plugin|local>
Repo root: <repo>    Workspace: <ws>
Overlap notes: <what stage 0 found>
```

Wait for its completion notice, not with a polling loop ("Spawning testers" in
`references/round-protocol.md`). Split a wide topic between two scouts by area and merge
their files. Then check every finding in `research.md` yourself, in every section, Scope and
Unresolved included, before the interview:

- the Source opens: a full URL for a plugin target, pinned to the release tag for a file in
  the upstream repository; `path:line` or a command for a local target. A file name alone is
  not a source;
- the Quote is on that page and covers every fact in the item (a version and its date are
  two facts);
- a claim about behaviour cites the code at the tag where it is public, not only the docs;
- a count names its set, and the set's size matches a listing you make yourself from where
  the set is defined.

Then list every file outside `<ws>/sources/` that is not Markdown or JSON
(`find <ws> -type f -not -path '*/sources/*' -not -name '*.md' -not -name '*.json'`). A script
that does the planned skill's job goes back to the scout, which moves each command inline and
deletes it; run each inline command once yourself.

Send the findings that fail back to the scout once, naming the check that failed and
nothing about what you expect to find. Move one that still fails under Unresolved yourself,
with the reason, and never patch a finding from memory. Items under Unresolved never become
facts in the plan or the skill, unless a scout later gives one a Source and Quote that pass.
An area the scout did not cover gets a new scout, before any eval is written: the evals
follow the research, not the reverse.

## Stage 2: Interview

Ask 3 to 6 questions, in one or two `AskUserQuestion` calls. A question earns its place only
when all three hold:

- the answer changes what gets built;
- the request, the repo and `research.md` do not already answer it;
- you can name the options and say which you would pick.

Tie each one to a finding: "Karpenter comes self-hosted or as EKS Auto Mode, with incompatible
APIs. Cover both, or self-hosted only?" The usual candidates are where the scope ends, which
versions to cover, whether to bundle a script, and which user tasks the evals must cover.
Write each question and answer to `<ws>/interview.md` as you get it.

## Stage 3: Plan

1. Invoke `superpowers:writing-skills` and `anthropic-skills:skill-creator` with the Skill
   tool, any time before you write the plan. Record the base directory skill-creator prints
   as `skill_creator_dir`. Rule 7 decides where they and this runbook differ.
2. Classify the skill (reference, technique, pattern, discipline). The type decides what
   kind of eval can test it.
3. Fill `references/plan-template.md` into `<ws>/plan.md`, and write the evals to
   `<ws>/evals.approved.json`: 3 to 5 evals, each with 3 or more assertions aimed at the
   Likely blind spots in `research.md`.
4. Show the plan and ask for approval. Say how many background agents the test rounds will
   start: they can raise permission prompts. On approval, set the plan's Status and record
   the sha256 of `evals.approved.json`. Without approval there is no stage 4.

## Stage 4: Red

Follow "The baseline" in `references/round-protocol.md`: run every eval without the skill,
have each run graded by its own grader, write `baseline.md`, and apply the red gate. Fewer
than 3 failing assertions, or failures in only one eval, means the evals cannot tell a
skilled answer from an unskilled one: stop and take that to the user.

Testers get no network unless the plan marks an eval as needing it: with it, an agent
researches until it passes, and the gate measures patience. A skill is for the moment an
agent answers without stopping to research. A with-skill tester may still run a script the
skill bundles, even one that calls the network.

While the runs are out, create nothing under the target directory. Use the wait for rule 3.

## Stage 5: Build

```bash
git checkout -b cskill/<name>
bash .claude/skills/cskill-create/scripts/cskill-init.sh <name> --evals <ws>/evals.approved.json   # add --local for a local skill
```

Then write the skill by `references/repo-rules.md`:

- Each `gap` in `baseline.md` gets content, in the form its failure type calls for. A
  `known` item gets none: such text only buries the rest.
- Examples come from upstream's docs, cited, or use placeholders: one built on an eval's
  values passes that eval and helps nobody else. Before the gate, grep the skill (not its
  `evals/`) for each concrete value in the eval prompts: name, path, key, pattern, duration.
- Fill every `TODO(cskill)` and add the registrations `cskill-init.sh` printed.
- Stage, format and run the gates ("The gates" in `references/repo-rules.md`) until every
  command exits 0.

## Stage 6: Test round

Follow "A test round" in `references/round-protocol.md`: snapshot the skill without its
`evals/`, spawn a with-skill tester for every eval, save each reply as the transcript and
each completion notice as `timing.json`, then one grader per run and one auditor, and
aggregate. Briefs: `agents/tester.md`, `agents/auditor.md`. The auditor never sees the evals.

## Stage 7: Judge

Save the gate output to `iteration-N/checks.txt`, then spawn the judge with `agents/judge.md`
and paths only: no summary of yours, no defence of the skill.

- `VERDICT: ACCEPT`: go to stage 8, and change no skill file from here on: the commit is
  the snapshot the judge accepted. Open audit items go into the report under Open.
- `VERDICT: FIX`: handle each item as "A fix round" in `references/round-protocol.md` says,
  log it, pass the gates again, and run the next round.
- **After round 3 without ACCEPT, stop.** No fourth round, no edited eval, no self-accept,
  no commit. Leave the work staged, write `<ws>/handoff.md` and send it: each open item with
  its evidence, your recommendation, what is staged, and the decision you need.

## Stage 8: Finish

1. Plugin: write the upgrade memo ("The upgrade memo" in `references/repo-rules.md`). Both
   targets: run `cskill-check.sh` with `--final --verdict <ws>/iteration-N/verdict.md` added
   to the arguments you used at the gate. It fails without the judge's ACCEPT.
2. Search for statements the new skill makes stale (plugin counts in other skills' evals,
   lists of plugins in prose). List them as open items. Do not edit other plugins or skills.
3. Write the static viewer for an optional look:
   `python3 <skill_creator_dir>/eval-viewer/generate_review.py <ws>/iteration-N --skill-name <name> --benchmark <ws>/iteration-N/benchmark.json --static <ws>/review.html`
4. Run the gates once more and remove the worktrees you made.
5. Commit once: `feat(<name>): add <Tool> skill`, or `feat(<name>): add <purpose> repo skill`
   for a local one. Afterwards `git status --short` shows nothing this run made, or
   something was left out.

## Unattended runs

When the request says the user is unavailable, do not wait for answers. Write the 3 to 6
questions you would have asked to `interview.md`, each with the answer you assumed and why,
and list every assumption in the report. What happens at the plan depends on the request:

- It says to stop at the plan, or says nothing about going further: leave the plan's Status
  at `draft`, write `next: user approval` in the State block, and stop. An absent user has
  approved nothing.
- It approves in advance, or says to carry the work through: set the Status to
  `approved: assumed` and continue.

Three things are never assumed: building next to an overlapping plugin (stage 0), changing
an approved eval, and going on past a failed red gate. Only the last can be settled in
advance, by a request that says it in words ("build it even if the baseline passes"): record
that in `plan.md` as the user's override and continue.

## Final report

Use the block under "The final report" in `references/repo-rules.md`, every field. A run
that stops early writes `not run` for the stages it did not reach.

## Quick reference

| File | Use |
| --- | --- |
| `scripts/cskill-init.sh <name> --evals FILE [--local]` | Scaffold manifests, `openai.yaml` and `evals.json`; prints the registrations to add by hand |
| `scripts/cskill-check.sh <name> [--local] [--approved FILE] [--final --verdict FILE]` | The conventions `scripts/check.sh` does not enforce, frozen evals, the memo, the judge's ACCEPT |
| `agents/scout.md`, `agents/tester.md`, `agents/auditor.md`, `agents/judge.md` | Briefs the subagents read; your prompt carries paths and the request |
| `references/repo-rules.md` | What each target must contain, the gates, the overrides, the memo, the report |
| `references/plan-template.md` | The plan the user approves, and how to write evals |
| `references/round-protocol.md` | Baseline, test round, prompts, void runs, fix rounds, worktrees |

## Red flags: stop and go back a stage

- A file exists under the target directory and `baseline.md` does not.
- More than 6 questions, or a plan over 150 lines.
- An eval without assertions, or an assertion that names nothing a grader can check.
- A second plugin whose description matches requests an existing plugin already matches.
- You are about to call the skill done and no judge has written `VERDICT: ACCEPT`.
- A fix that quotes an eval, or a round that reran only the evals that failed.
- A fourth round.
