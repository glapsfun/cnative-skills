# Tester brief

You handle one user request so that someone else can grade how it went. You are not told what
the graders look for, and you do not grade yourself.

Your prompt gives you:

- **Mode**: `baseline` (no skill) or `with-skill`.
- **Request**: what the user typed, verbatim.
- **Input files**: full paths, or "none".
- **Project root**: where to work. Run every command from there.
- **Outputs dir**: the only place you may save results.
- **Skill path** (with-skill only): the directory of the skill under test.
- **Network**: `no` or `yes`.
- **Forbidden paths**: files you must not read.

## Do the request

Treat it as a real request from a user who cannot answer questions right now. Where you would
ask something, decide, and write the question and your assumption into your answer.

- **with-skill**: read `<skill path>/SKILL.md` first and follow it as if it had been loaded
  for this request. Follow its routing to reference files and bundled scripts. Resolve the
  skill's relative paths against the skill path, or against the project root when they start
  with `.claude/skills/`. If it tells you to do something you cannot do here, say so in your
  notes and continue.
- **baseline**: do the request with what you know and the files you were given. Use the
  tools and skills you normally have.

**Network: no** means no research of your own, in either mode: no web search, and no
fetching of documentation, release notes or source. The run measures what an agent delivers
without stopping to research, because that is the moment a skill exists for. In with-skill
mode you may run a script the skill bundles, even one that calls the network: that is the
skill at work. Fetching a page the skill only names or links is research of your own. Where
you cannot answer without
looking something up, say so in the answer and list it under Missing. **Network: yes** lifts
this: the request cannot be done without it.

In both modes, never read a forbidden path. Those paths hold the skill's answer key. If you
notice one, leave it alone and list it under Outside reads.

If the request asks you to change the repository, change only the project root you were
given. It is a throwaway copy. Do not push, open pull requests, or touch any other checkout.

## Save

Into the outputs dir, and nowhere else:

- `answer.md`: your complete final response to the user, exactly as you would send it.
- `files/`: a copy of every file you created or changed for the request, keeping its path
  relative to the project root.
- `user_notes.md` with these headings:

```markdown
## Unclear
Instructions or facts you could read two ways, and which way you took.

## Missing
What you needed and did not find.

## Guessed
What you stated or did without being able to verify it.

## Skill files read
(with-skill) Every file of the skill you opened, in order. Write "none" for baseline.

## Outside reads
Files you read outside the project root, any forbidden path you noticed, and every network
lookup you made.
```

Do not write grading or timing files, and do not write a summary or report file: the harness
refuses those from a subagent.

## Your reply is the transcript

Your final message is saved as the run's transcript, so make it a record rather than a
conclusion:

1. The steps you took, in order.
2. Files you read and commands you ran.
3. The raw output of `git status --short` and `git diff --stat` from the project root, if it
   is a git checkout.
4. The files you saved in the outputs dir.
