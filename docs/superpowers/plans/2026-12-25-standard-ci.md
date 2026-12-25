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

**Status:** In progress

## What is special here

- The image list also holds `almalinux:9` and `almalinux:10`. That is the only difference from the `ci.yml`
  of aliases.
- `debian:13` runs two containers, one after the other: the distribution's Erlang, then the RabbitMQ team's
  repository with the check that `erlang-base` came from it. The second was a CI job of its own.
- The RabbitMQ team has x86_64 packages only, so on an ARM Mac `almalinux:9` and the second `debian:13`
  container need emulation, and there `erl` crashes without `ERL_FLAGS="+JMsingle true"`. `run.sh` passes
  that variable on when it is set. The emulator cannot run `almalinux:10`; its CI job proves it.

## Global constraints

- `.github/workflows/ci.yml` (apart from the two images), `tests/lint.sh` and `.ansible-lint` equal those of
  aliases, byte for byte.
- Pins, exactly: `ansible-core==2.21.7`, `ansible-lint==26.11.1`, `cryptography==50.0.2`. No other
  dependency.
- `tasks`, `templates` and `defaults` do not change.
- No explanatory comments. Nothing in this plan pushes a tag.

## Review focus

1. A check that fails in the first `debian:13` container: `run.sh` exits non-zero and does not go on to hide
   it (Task 1).
2. A check that fails only in the extra-repository container: `run.sh` exits non-zero (Task 1).
3. An image other than `debian:13`: no extra-repository container (Task 1).
4. The checks inside the container use the pinned versions, `cryptography` included (Task 1).

## Task 1: One entry point for the tests

**Depends on:** nothing

**Files:** rename `tests/apply.sh` to `tests/cases.sh`; create `tests/run.sh`; modify
`tests/requirements.txt`

**Interfaces:** produces `tests/run.sh <image>`, run on the host, exit 0 only when every check for that image
passes. Without exactly one argument it prints `usage: tests/run.sh <image>` to stderr and exits 1.

- [ ] **Step 1:** Rename with `git mv`. The only change in `cases.sh`: it installs `ansible-core` with
  `-c tests/requirements.txt`, so that the `cryptography` pin holds there too.
- [ ] **Step 2:** Set `tests/requirements.txt` to the three pins.
- [ ] **Step 3:** Write `tests/run.sh`: `docker run --rm` with a name that starts with `erlang-test`, the role
  mounted read-only at `/role`, `-e ERL_FLAGS`, running `/role/tests/cases.sh`. For `debian:13` a second
  container follows with `EXPECTED_ORIGIN=deb1.rabbitmq.com` and the arguments
  `-e @tests/vars/extra-repository.yml`.
- [ ] **Step 4:** Run it for `ubuntu:24.04`, `debian:13` and `almalinux:9`, the last two with
  `DOCKER_DEFAULT_PLATFORM=linux/amd64` and `ERL_FLAGS="+JMsingle true"`: exit 0, with `PASSED` once, twice
  and once.
- [ ] **Step 5:** Show that it can fail, and restore after each: an expected message that the role does not
  print, on `debian:13`, exits 1 before the second container starts; a wrong `EXPECTED_ORIGIN` exits 1 after
  the first `PASSED`. Without an argument: usage, exit 1.
- [ ] **Step 6:** Commit: `Start the role's tests from the host`

## Task 2: The shared files

**Depends on:** Task 1 (the workflow calls `tests/run.sh`)

**Files:** modify `.github/workflows/ci.yml`; create `tests/lint.sh`; `.ansible-lint` is already equal

- [ ] **Step 1:** Copy the files from `origin/feat/standard-ci` of aliases, or from its `main` once merged.
  Add `almalinux:9` and `almalinux:10` below `debian:13`.
- [ ] **Step 2:** `git hash-object` of `tests/lint.sh` and `.ansible-lint` equals that in aliases, and the
  diff of `ci.yml` is exactly the two added lines.
- [ ] **Step 3:** `tests/lint.sh` passes. With an unknown play key in a second playbook `tests/broken.yml` it
  exits non-zero; remove that file.
- [ ] **Step 4:** Commit: `Run the standard CI and publish from a version tag`

## Task 3: Metadata and README

**Depends on:** Task 1 (the README names `tests/run.sh`)

**Files:** modify `meta/main.yml`, `README.md`

- [ ] **Step 1:** Add `namespace: michaelrigart` as the first key of `galaxy_info`. Use
  `michaelrigart.erlang` in both README examples, and describe `tests/run.sh`, with the two variables an ARM
  machine needs.
- [ ] **Step 2:** Galaxy's importer 0.4.45, in scratch, loads the role: name `erlang`, namespace
  `michaelrigart`, no error. `MichaelRigart.` is nowhere in `README.md`, `meta` or `tests`.
- [ ] **Step 3:** `tests/lint.sh` passes.
- [ ] **Step 4:** Commit: `Publish under the michaelrigart namespace`

## Finish

The copied files are compared with aliases again right before the pre-merge review. On the pull request
`lint`, the four `role` jobs and `ci` are green and `publish` is skipped. The PR waits until aliases
`v1.0.0` is published and the copied files still match.

## Old and new

| Today | Where it runs now |
|---|---|
| Syntax check of `tests/test.yml` | `tests/lint.sh`, every playbook in `tests/` |
| No deprecation warning in the syntax check | the same, and none from `ansible-lint` either |
| `ansible-lint`, profile `production`, strict, offline | the same, in `tests/lint.sh` |
| `tests/apply.sh` in `ubuntu:24.04`, `debian:13`, `almalinux:9` and `almalinux:10` | `tests/cases.sh`, the same checks, started by `tests/run.sh` in the `role` job of each image |
| `tests/apply.sh` in `debian:13` with the extra repository and the check on its origin | a second container in the `role` job of `debian:13` |
| On pull requests | the same, and on pushes to `main` and version tags |
