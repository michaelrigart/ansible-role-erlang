# Standard CI for the Erlang role

> **For agentic workers:** the line's own session does these tasks in order (superpowers:executing-plans).
> Steps use checkboxes for tracking.

**Goal:** the Erlang role runs the standard CI, loses no system and no check, and is ready to publish from a
tag.

**Architecture:** `ci.yml` calls only `tests/lint.sh` and `tests/run.sh <image>`. `run.sh` starts the
containers on the host, and `cases.sh`, today's `apply.sh`, holds the checks that run inside them.

**Tech stack:** GitHub Actions, bash, Docker, ansible-core 2.21.7, ansible-lint 26.11.1.

**Spec:** [One standard CI and Galaxy release for the 26 roles](https://github.com/michaelrigart/ansible-role-aliases/blob/609a894b6ab9e0be755699931f11b58093425dab/docs/superpowers/specs/2026-12-25-standard-ci-design.md),
step 2

**Status:** Implemented by the pull request from `feat/standard-ci`; Task 4 runs on that pull request

## What is special here

- The image list also holds `almalinux:9` and `almalinux:10`. That is the only difference from the `ci.yml`
  of aliases.
- `debian:13` runs two containers, one after the other: the distribution's Erlang, then the RabbitMQ team's
  repository with the check that `erlang-base` came from it. The second was a CI job of its own.
- The role's tests run only in CI, on the pull request. Checks before that need no container.

## Global constraints

- `.github/workflows/ci.yml` (apart from the two images), `tests/lint.sh` and `.ansible-lint` equal those of
  aliases, byte for byte.
- Pins, exactly: `ansible-core==2.21.7`, `ansible-lint==26.11.1`, `cryptography==50.0.2`. No other
  dependency.
- `tasks`, `templates` and `defaults` do not change.
- No explanatory comments. Nothing in this plan pushes a tag or starts a container on this machine.

## Review focus

1. A check that fails in the first `debian:13` container: `run.sh` exits non-zero and does not go on to hide
   it (Tasks 1 and 4).
2. A check that fails only in the extra-repository container: `run.sh` exits non-zero (Task 1).
3. An image other than `debian:13`: no extra-repository container (Task 1).
4. The checks inside the container use the pinned versions, `cryptography` included (Tasks 1 and 4).

## Task 1: One entry point for the tests

**Depends on:** nothing

**Files:** rename `tests/apply.sh` to `tests/cases.sh`; create `tests/run.sh`; modify
`tests/requirements.txt`

**Interfaces:** produces `tests/run.sh <image>`, run on the host, exit 0 only when every check for that image
passes. Without exactly one argument it prints `usage: tests/run.sh <image>` to stderr and exits 1.

- [x] **Step 1:** Rename with `git mv`. The only change in `cases.sh`: it installs `ansible-core` with
  `-c tests/requirements.txt`, so that the `cryptography` pin holds there too.
- [x] **Step 2:** Set `tests/requirements.txt` to the three pins.
- [x] **Step 3:** Write `tests/run.sh`: `docker run --rm`, the role mounted read-only at `/role`, running
  `/role/tests/cases.sh`. For `debian:13` a second container follows with
  `EXPECTED_ORIGIN=deb1.rabbitmq.com` and the arguments `-e @tests/vars/extra-repository.yml`.
- [x] **Step 4:** `shellcheck` passes for both scripts. Run `run.sh` with a stand-in `docker` first on the
  `PATH` that records its arguments and fails on the call it is told to:
  - `ubuntu:24.04`, `almalinux:9` and `almalinux:10`: one call, without `EXPECTED_ORIGIN`; exit 0;
  - `debian:13`: two calls, the first with neither the origin nor the extra variables, the second with both;
    exit 0;
  - `debian:13` with the first call failing: non-zero, no second call; with the second failing: non-zero;
  - without an argument: usage, exit 1, no call.
- [x] **Step 5:** Commit: `Start the role's tests from the host`

## Task 2: The shared files

**Depends on:** Task 1 (the workflow calls `tests/run.sh`)

**Files:** modify `.github/workflows/ci.yml`; create `tests/lint.sh`; `.ansible-lint` is already equal

- [x] **Step 1:** Copy the files from `origin/feat/standard-ci` of aliases, or from its `main` once merged.
  Add `almalinux:9` and `almalinux:10` below `debian:13`.
- [x] **Step 2:** `git hash-object` of `tests/lint.sh` and `.ansible-lint` equals that in aliases, and the
  diff of `ci.yml` is exactly the two added lines.
- [x] **Step 3:** `tests/lint.sh` passes. Then with a stand-in `ansible-lint` first on the `PATH` that exits 0,
  so that only the syntax check can fail: exit 0 as it is, and non-zero with an unknown play key in a second
  playbook `tests/broken.yml`. Remove that file.
- [x] **Step 4:** Commit: `Run the standard CI and publish from a version tag`

## Task 3: Metadata and README

**Depends on:** Task 1 (the README names `tests/run.sh`)

**Files:** modify `meta/main.yml`, `README.md`

- [x] **Step 1:** Add `namespace: michaelrigart` as the first key of `galaxy_info`. Use
  `michaelrigart.erlang` in both README examples, and describe `tests/run.sh`, with the images that
  need an x86_64 machine.
- [x] **Step 2:** Galaxy's importer 0.4.45, in scratch, loads the role: name `erlang`, namespace
  `michaelrigart`, no error. `MichaelRigart.` is nowhere in `README.md`, `meta` or `tests`.
- [x] **Step 3:** `tests/lint.sh` passes.
- [x] **Step 4:** Commit: `Publish under the michaelrigart namespace`

## Task 4: On GitHub

**Depends on:** Tasks 1 to 3, the final review and Codex's approval. The copied files are compared with
aliases again right before that review.

- [ ] **Step 1:** Push the branch and open the PR, with the table below and a link to the spec. `lint`, the four
  `role` jobs and `ci` are green and `publish` is skipped. The `debian:13` job prints `PASSED` twice, the
  others once.
- [ ] **Step 2:** Push one commit that breaks one assertion in `cases.sh`: the four `role` jobs and `ci` turn
  red. Then put the branch back on the reviewed head with `--force-with-lease`, and wait for green.
- [ ] **Step 3:** The PR waits until aliases `v1.0.0` is published and the copied files still match.

## Old and new

| Today | Where it runs now |
|---|---|
| Syntax check of `tests/test.yml` | `tests/lint.sh`, every playbook in `tests/` |
| No deprecation warning in the syntax check | the same, and none from `ansible-lint` either |
| `ansible-lint`, profile `production`, strict, offline | the same, in `tests/lint.sh` |
| `tests/apply.sh` in `ubuntu:24.04`, `debian:13`, `almalinux:9` and `almalinux:10` | `tests/cases.sh`, the same checks, started by `tests/run.sh` in the `role` job of each image |
| `tests/apply.sh` in `debian:13` with the extra repository and the check on its origin | a second container in the `role` job of `debian:13` |
| On pull requests | the same, and on pushes to `main` and version tags |
