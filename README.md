# OKF maintenance: test kit

Two things that keep an Open Knowledge Format (OKF) bundle in step with the code, for you to try on your own
bundle:

- a **skill** for Claude Code that updates the affected concepts while a developer changes code, and
- two **pipeline checks** that catch what slips through: references to files that no longer exist, re-read
  dates that have passed, and diagrams that do not render.

## What is in the kit

| Folder | Content | Status |
| --- | --- | --- |
| `1-in-use/` | The skill, the bundle convention it follows, the validator, the diagram check, and the checks as a GitHub Actions workflow | In daily use in the project they were built for, where the checks run on every push. We ran the validator and the diagram check there again for this kit. |
| `2-new/skill-example/` | The skill with the paths changed for a second repository, plus the diff | This is the version we ran with a model on that second repository. |
| `2-new/validator-okf-0.3/` | The validator extended for OKF 0.3 bundles, with tests and the diff | New. Tested locally. Internal review still pending. |
| `2-new/gitlab/` | The two checks as GitLab CI jobs, and a five-line `pubspec.yaml` the validator needs | New. Script lines run locally in the job images. **Not run on a GitLab instance.** |

## Test 1: the skill (about 15 minutes)

Needs Claude Code and a repository with an OKF bundle whose concepts name the code they describe, as a relative
path or as a link that contains the repository path.

1. Copy `1-in-use/.claude/skills/maintain-knowledge/SKILL.md` to the same path in your repository.
2. Change these places in the file. `2-new/skill-example/` shows how we did it for a second repository.

   | In the file | Change to |
   | --- | --- |
   | `knowledge/` (several places, also in the `description` line) | your bundle folder |
   | `lib`, `tool`, `test` in step 2 of job 1, and `lib/` in the `description` | your code folders |
   | `origin/main` | the branch a change is compared with |
   | the link to `knowledge/conventions/knowledge-bundle.md` | the document that states your bundle's rules |
   | the last checklist line (`make knowledge_check`) | your own check, or a note that there is none |
   | the commit id named as a model for the commit message (step 4 of job 2) | a commit of your own, or delete the half sentence |

3. Start a fresh Claude Code session in the repository and give it an ordinary coding task that changes
   behaviour a concept describes. Do not mention documentation.
4. Look at the diff. Did Claude invoke the skill? Are the statements that the change made wrong corrected, and
   only those?

What we saw in one comparison: without the skill 1 of 3 affected statements was corrected, with it 3 of 3.
One run each, so an example and not a rate. In our runs the agent filled in the `generated` stamp with an
estimated time; check that field.

## Test 2: the diagram check (5 minutes)

Needs Node 22. Works on any bundle.

```bash
mkdir -p tool/okf && cp <kit>/1-in-use/tool/okf/check_mermaid* <kit>/1-in-use/tool/okf/package*.json tool/okf/
cd tool/okf && npm ci && npm test && node check_mermaid.mjs ../../<your bundle folder>
```

It lists every Mermaid block that does not parse and exits with 1 if there is one. On our own bundle it found
4 of 11.

## Test 3: the reference check (10 minutes)

Needs a Dart SDK, or Docker with the image `dart:stable`.

Which validator to use depends on your bundle:

| Your bundle | Use |
| --- | --- |
| declares `okf_version: "0.2"` and follows the conventions in `1-in-use/knowledge/conventions/knowledge-bundle.md` | the validator in `1-in-use/tool/okf/` |
| declares `okf_version: "0.3"` | the extended validator in `2-new/validator-okf-0.3/tool/okf/` |

For an OKF 0.3 bundle:

```bash
mkdir -p tool/okf
cp <kit>/2-new/validator-okf-0.3/tool/okf/*.dart tool/okf/
cp <kit>/2-new/gitlab/tool/okf/pubspec.yaml tool/okf/
cd tool/okf && dart pub get && cd ../..
dart run tool/okf/validate.dart <your bundle folder> --optional-key=resource --check-blob-urls
```

Run it from the repository root. The two switches:

- `--optional-key=resource`: do not require a `resource` key in every concept. Leave it out if your concepts
  carry one.
- `--check-blob-urls`: read GitHub and GitLab file links (`.../blob/<ref>/<path>`) as references into this
  repository and fail when the path does not exist. Use it when your sources are links. Leave it out when
  they are relative paths, which are always checked.

Then try the thing the check exists for: rename a source file that a concept cites, do not touch the concept,
and run it again. It should fail and name the concept.

What we saw on our own OKF 0.3 bundle: two faulty links found; with those fixed, 80 concepts and no errors;
after renaming one file, the job failed and named both concepts that cite it.

## Test 4: GitLab

`2-new/gitlab/.gitlab-ci.yml` holds both checks as jobs. Copy them into your `.gitlab-ci.yml`, set
`OKF_BUNDLE`, and commit `tool/okf/` as prepared in tests 2 and 3. We have run the script lines of both jobs
locally in the same images, but never on a GitLab instance, so this is the part we most want to hear about.

## Known limits

- The checks see paths, dates and diagram syntax. They cannot tell whether a sentence is true.
- Neither the skill nor the checks find effects in concepts that do not cite the changed file.
- The skill leaves no record that maintenance happened. You see it in the diff.
- `--check-blob-urls` reads the ref in a link as one path segment (a commit, a tag, or a branch name without
  a slash), and it does not check that the link points into this repository. That is why it is off by default.
- In an OKF 0.3 bundle a Markdown file with frontmatter but no `type` is still reported as an error.
- The validator in `1-in-use/` applies house rules on top of OKF, for example required fields. The convention
  document lists them.

## What would help us

- Your OKF version, and how your concepts cite code (relative path, link, something else).
- The last lines of the validator's and the diagram check's output.
- Whether Claude invoked the skill on its own, and what it changed.
- Anything that did not work in GitLab.
