# Modernize the Erlang role: implementation plan

> **For agentic workers:** run this plan task by task in the line's own checkout. Steps use checkbox
> (`- [ ]`) syntax for tracking.

**Status:** Completed 2026-12-24; do not run again

**Goal:** The role installs Erlang on Ubuntu 24.04 and Debian 13 with ansible-core 2.21, and CI proves it on
every pull request.

**Architecture:** One script, `tests/apply.sh`, applies the role twice inside a container and checks the
result. It is written first and fails on today's role; the role is then rewritten until it passes. CI runs
the same script in a matrix of images, beside the syntax check and `ansible-lint`.

**Tech stack:** ansible-core 2.21, ansible-lint, POSIX shell, GitHub Actions, Docker images.

**Spec:** `docs/superpowers/specs/2026-12-24-modernize-role-design.md`

## Global constraints

- Pins: `ansible-core==2.21.3`, `ansible-lint==26.11.1`, `actions/checkout` v7.0.1 at commit
  `3d3c42e5aac5ba805825da76410c181273ba90b1`. No other dependency.
- Images: `ubuntu:24.04`, `debian:13`, `almalinux:9`, `almalinux:10`.
- Public variables stay, except `erlang_ppa_key_id`. Every user-visible change is in the README.
- `ansible-lint` passes the `production` profile in strict mode. A rule is silenced only on one line.
- No explanatory comments in the code. Commit messages are imperative and name no tool as author.
- Push `feat/modernize` by name, never `master`.

## Review focus

1. An extra repository added while the package index is less than an hour old: the version from that
   repository is installed, not the distribution's. Task 2, the origin check.
2. A playbook that sets `erlang_ppa_repo: null`, as the old role allowed: it is treated as not set. Task 2.
3. `erlang_ppa_key_id` left in a playbook that has no extra repository: ignored, the role works. Task 2.
4. An `erlang_ppa_repo` the role cannot represent, and a leftover key ID beside a repository: a failure with a
   message that says what to do, before anything on the host changes. Task 2.
5. `--tags package` selects the install tasks, as before. Task 2.

## Files

| File | Responsibility |
|---|---|
| `tests/apply.sh` | prepares a clean container, applies the role, checks the result |
| `tests/test.yml`, `tests/inventory` | the playbook and host the script and the syntax check use |
| `tests/vars/extra-repository.yml` | the variables for the run with an extra apt repository |
| `tests/requirements.txt` | the two pinned Python packages |
| `tasks/main.yml`, `tasks/debian.yml`, `tasks/redhat.yml` | the role |
| `defaults/main.yml`, `meta/main.yml` | defaults and Galaxy metadata |
| `.ansible-lint`, `.github/workflows/ci.yml` | lint configuration and CI |
| `README.md` | variables, changes, upgrade step, how to run the tests |

---

### Task 1: The check that fails on today's role

**Depends on:** nothing

**Files:** create `tests/apply.sh` (mode 755), `tests/requirements.txt`,
`tests/vars/extra-repository.yml`; modify `tests/test.yml`, `tests/inventory`.

**Interfaces, produced:** `tests/apply.sh [ansible-playbook arguments]`, run as root inside a container that
has the repository mounted. Exit 0 means every check passed. With `EXPECTED_ORIGIN=<host>` in the
environment it also requires that the installed `erlang-base` came from that host.

- [x] **Step 1: Write the fixtures.**
  - `tests/requirements.txt`: the two pins from Global constraints, one per line.
  - `tests/inventory`: `localhost ansible_connection=local`.
  - `tests/test.yml`: one named play, `hosts: all`, `become: true`, whose role is
    `"{{ playbook_dir }}/.."` with `# noqa: role-name[path]` on that line.
  - `tests/vars/extra-repository.yml`:

```yaml
---
erlang_ppa_repo: deb [arch=amd64] https://deb1.rabbitmq.com/rabbitmq-erlang/debian/trixie trixie main
erlang_ppa_key: https://github.com/rabbitmq/signing-keys/releases/download/3.0/rabbitmq-release-signing-key.asc
erlang_packages:
  - erlang-base
```

- [x] **Step 2: Write `tests/apply.sh`** (`#!/bin/sh`, `set -eu`), in this order:
  1. Change to the repository root. On apt systems run `apt-get update` and install `python3-venv` and
     `ca-certificates`, and `python3-apt`, which real hosts have and whose absence makes Ansible refresh the
     index by itself; elsewhere install `python3.12` with `dnf`. The fresh package index matters: it is
     what review focus 1 needs.
  2. Create a virtual environment in `/tmp/venv` and install the `ansible-core` line of
     `tests/requirements.txt` in it.
  3. Define `play()`: runs `ansible-playbook -i tests/inventory tests/test.yml "$@"`, output to `/tmp/play.log`,
     prints the log and returns the playbook's status. When the log holds `[DEPRECATION WARNING]` it ends
     the whole script with an error, so an expected failure cannot hide one.
  4. Define `rejects <message> <arguments>`: fails the script unless `play` fails **and** the log holds
     `<message>`.
  5. Fail unless `ansible-playbook … --list-tasks --tags package` lists both `Debian | install packages` and
     `RedHat | install packages`.
  6. On apt systems without arguments, before the first apply:
     - `rejects "erlang_ppa_repo must read" -e '{"erlang_ppa_repo": "ppa:rabbitmq/rabbitmq-erlang"}'`
     - the same message for each of `deb [trusted=yes] https://example.org/apt trixie main`,
       `deb [arch=amd64][trusted=yes] https://example.org/apt trixie main`,
       `deb [arch=,] https://example.org/apt trixie main`, `deb nonsense trixie main`, two valid lines in one value,
       `deb https://example.org/apt trixie` and `deb https://example.org/apt trixie main # note`
     - `rejects "erlang_ppa_key_id is no longer supported"` for a valid `erlang_ppa_repo`
       (`deb https://example.org/apt trixie main`) with `erlang_ppa_key_id` `A14F4FCA`
     - after these, `/etc/apt/sources.list.d/erlang.sources` does not exist
  7. `play "$@"`, then `play "$@"` again; the second log must hold `changed=0 `.
  8. On apt systems without arguments: `play -e '{"erlang_ppa_repo": null, "erlang_ppa_key": null,
     "erlang_ppa_key_id": "A14F4FCA"}'` passes with `changed=0 `.
  9. With `EXPECTED_ORIGIN` set: the line after ` *** ` in `apt-cache policy erlang-base` names that host.
  10. `erl -noshell -eval` prints `OTP <release>` and halts; a failure to start fails the script.

- [x] **Step 3: Run it on today's role and see it fail.**

  Run: `docker run --rm -v <checkout>:/role:ro debian:13 /role/tests/apply.sh`
  Expected: non-zero, with `The 'ansible.builtin.include' action plugin has been removed`.

- [x] **Step 4: Commit:** `Add a container test for the role`.

---

### Task 2: The role

**Depends on:** Task 1 (`tests/apply.sh`)

**Files:** modify `tasks/main.yml`, `tasks/debian.yml`, `tasks/redhat.yml`, `defaults/main.yml`,
`meta/main.yml`; `templates/erlang-solutions.j2` stays as it is.

- [x] **Step 1: `tasks/main.yml`:** two named `ansible.builtin.import_tasks`, for `debian.yml` and `redhat.yml`, each with
  `when: ansible_facts['os_family'] == …` and `tags: package`.

- [x] **Step 2: `tasks/debian.yml`:** a block with `when: erlang_ppa_repo is truthy`, then the install task.
  - The block holds this variable, the only place the format is known:

```yaml
erlang_ppa_fields: >-
  {{ erlang_ppa_repo | regex_search(
     '^(deb|deb-src)[ \t]+(?:\[[ \t]*arch=([a-z0-9-]+(?:,[a-z0-9-]+)*)[ \t]*\][ \t]+)?([a-z][a-z0-9+.-]*:/\S+)[ \t]+(\S+)((?<=/)|(?<!/)(?:[ \t]+[^\s#]\S*)+)[ \t]*$',
     '\1', '\2', '\3', '\4', '\5') }}
```

  - The pattern rejects what apt itself would reject only after the file is written: an unknown option, a URI
    without a scheme, a suite without components that does not end in `/`, a trailing comment, an empty
    architecture, more than one line. Already run through ansible-core 2.21.3 on 7 valid and 10 invalid lines.
  - An assert that `erlang_ppa_fields is truthy`, message:
    `erlang_ppa_repo must read "deb [arch=<list>] <uri> <suite> <components>". The arch option may be left out, and the components only for a suite that ends in "/". Put the signing key in erlang_ppa_key.`
  - An assert that `erlang_ppa_key_id` is undefined or empty, message:
    `erlang_ppa_key_id is no longer supported. To pin the key, put the armored key itself in erlang_ppa_key.`
  - `ansible.builtin.deb822_repository`, registered as `erlang_repository`: `name: erlang`,
    `install_python_debian: true`, types, uris and suites from the fields; architectures (split on `,`),
    components (split on spaces) and `signed_by` omitted when empty.
  - The install task: `ansible.builtin.apt` with the whole `erlang_packages` list, `state: present`,
    `update_cache: true`, `cache_valid_time: '{{ 0 if erlang_repository is changed else 3600 }}'`.

- [x] **Step 3: `tasks/redhat.yml`:** the same three tasks with `ansible.builtin.rpm_key` (`when: erlang_rpm_key is truthy`),
  `ansible.builtin.template` (mode `'0644'`, same destination) and `ansible.builtin.dnf` with the whole list.

- [x] **Step 4: `defaults/main.yml`:**
  - `erlang_ppa_repo: ''`, `erlang_ppa_key: ''`, no `erlang_ppa_key_id`
  - `erlang_rpm_key: 'https://github.com/rabbitmq/signing-keys/releases/download/3.0/cloudsmith.rabbitmq-erlang.E495BB49CC4BBE5B.key'`
  - `erlang_yum_repo_name: 'RabbitMQ Erlang - $basearch'`
  - `erlang_yum_repo_baseurl: 'https://yum1.rabbitmq.com/erlang/el/9/$basearch'`
  - the others unchanged

- [x] **Step 5: `meta/main.yml`:** as the spec's "Everything else" says; `galaxy_tags: [development]`.

- [x] **Step 6: Run the test on each system.** Expected each time: exit 0 and an `OTP` line.
  - `docker run --rm -v <checkout>:/role:ro ubuntu:24.04 /role/tests/apply.sh` (OTP 25), and `debian:13` (OTP 27)
  - `docker run --rm --platform linux/amd64 -e "ERL_FLAGS=+JMsingle true" -v <checkout>:/role:ro almalinux:9 /role/tests/apply.sh`
    (OTP 29); the flag is for emulation on this Mac only
  - the same platform and flag for `debian:13` with `-e EXPECTED_ORIGIN=deb1.rabbitmq.com` and
    `-e @tests/vars/extra-repository.yml` as the script's arguments
  - `almalinux:10` runs in CI only

- [x] **Step 7: Revert checks,** each in a scratch copy: `cache_valid_time: 3600` fails the origin check; without
  the two asserts the `rejects` checks fail; `include_tasks` in place of `import_tasks` fails the tag check.

- [x] **Step 8: Commit:** `Install Erlang from maintained sources on current systems`, with the body naming
  the dead source and the removed variable.

---

### Task 3: Lint and CI

**Depends on:** Task 2 (the role must pass)

**Files:** create `.ansible-lint`, `.github/workflows/ci.yml`.

- [x] **Step 1: `.ansible-lint`:** `profile: production`, `strict: true`.
- [x] **Step 2: `.github/workflows/ci.yml`:** `on: pull_request`, `permissions: contents: read`, `defaults.run.shell: bash`
  (it turns on `pipefail`), jobs on `ubuntu-24.04`:
  - `lint`: check out; install `tests/requirements.txt` in a virtual environment with the runner's
    Python 3.12; syntax check, failing when the output holds `[DEPRECATION WARNING]`; `ansible-lint`.
  - `install`: check out, in every matrix job; `fail-fast: false`, a matrix of five `include` entries (the four images, and `debian:13` with
    the extra repository and `EXPECTED_ORIGIN`), each one `docker run --rm -v "$PWD:/role:ro" …`.
- [x] **Step 3: Run the lint job's commands locally.** Expected: the syntax check prints `playbook: tests/test.yml`
  with no deprecation warning; `ansible-lint` ends with `Passed: 0 failure(s), 0 warning(s)`.
- [x] **Step 4: Revert check:** in a scratch copy, a task that uses `ansible.builtin.include_tasks` without a name fails `ansible-lint`.
- [x] **Step 5: Commit:** `Run lint and container installs on every pull request`.

---

### Task 4: README and records

**Depends on:** Tasks 2 and 3 (documents what they built)

**Files:** modify `README.md`, this plan.

- [x] **Step 1: README,** plain and short: supported systems with source and OTP version; every variable with its
  default; an example with an extra repository; the spec's change table; the upgrade step (which `.list` file
  to delete and why); the OTP 25 and RabbitMQ 4 warning, after checking the minimum version in RabbitMQ's
  documentation; how to run the tests with `docker run`.
- [x] **Step 2: Check** every row of the spec's change table against the README, and every variable in
  `defaults/main.yml` against the README's list.
- [x] **Step 3: Mark this plan completed. Commit:** `Document the new package sources and the upgrade step`.

---

## Finish

Whole-branch review, then the pre-merge review, then push and open the PR. Its CI must be green on all six
jobs; `almalinux:10` has its first run there. The spec's status becomes `Implemented`, with the PR cited, in
the last commit before the final pre-merge review.
