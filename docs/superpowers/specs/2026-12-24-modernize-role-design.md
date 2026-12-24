# Modernize the Erlang role

**Status:** Implemented in https://github.com/michaelrigart/ansible-role-erlang/pull/1
**Sign-off:** Michael, 2026-12-24: "I follow your recommendations", on the spec as written, including `arch` as
the only accepted option in brackets and `python3-debian` on the target
**Size:** about 200 lines of non-test code (added plus deleted): the three task files, defaults, meta,
one workflow and the lint configuration. Based on a trial version of the role.

## Summary

- The role parses and runs on ansible-core 2.21 and installs Erlang on Ubuntu 24.04 and Debian 13.
- Erlang Solutions, today's package source, stopped publishing in January 2025. Debian and Ubuntu now
  install the distribution's packages: OTP 25 on Ubuntu 24.04, OTP 27 on Debian 13.
- An extra apt repository stays possible through `erlang_ppa_repo` and `erlang_ppa_key`, now empty by
  default. `erlang_ppa_key_id` goes, and with it the check that the key at a URL has the expected ID. A
  playbook that sets it for an extra repository fails with a message: pin the key by putting the key itself
  in `erlang_ppa_key`.
- RedHat stays, on the RabbitMQ team's yum repository: EL 9 and 10, x86_64 only.
- CI runs the syntax check and `ansible-lint`, and applies the role twice in containers. New since your
  answers: EL 9, EL 10 and the extra apt repository are in that CI matrix too.

## Mandate

- **Goal.** The role installs Erlang on Ubuntu 24.04 and Debian 13 with ansible-core 2.21, from a source
  that is still maintained.
- **Done when.**
  1. In clean `ubuntu:24.04` and `debian:13` containers the role installs an Erlang that starts, and a
     second run reports `changed=0`.
  2. `ansible-playbook --syntax-check` and `ansible-lint` pass, and no run of the role prints an Ansible
     deprecation warning.
  3. A GitHub Actions workflow in this repository runs both on every pull request, plus the container
     runs listed under CI.
- **May touch.** Every file in `michaelrigart/ansible-role-erlang` on branch `feat/modernize`. No other
  repository, and never `master`.
- **Increments.** One.
- **Dependencies.** Each looked up at its registry and the intended one. The role needs one distribution
  package on the target, and only when an extra apt repository is set: `python3-debian`, which Ansible's
  `deb822_repository` module runs on, as `apt_repository` ran on `python3-apt`. The version is the
  distribution's: [0.1.49 on Ubuntu 24.04](https://packages.ubuntu.com/noble/python3-debian),
  [1.0.1 on Debian 13](https://packages.debian.org/trixie/python3-debian). For CI only:
  - `ansible-core` 2.21.3, https://pypi.org/project/ansible-core/ (2026-08-10); the version in
    ansible 14.2
  - `ansible-lint` 26.11.1, https://pypi.org/project/ansible-lint/ (2026-11-25)
  - `actions/checkout` v7.0.1, https://github.com/actions/checkout (2026-07-20), pinned by commit id
  - container images `ubuntu:24.04`, `debian:13`, `almalinux:9` and `almalinux:10`, https://hub.docker.com
- **Pre-authorised actions.** None.
- **Decisions I expect to make without you.**
  1. A new lint rule or warning turns up: I fix the cause. I only silence a rule on one line, with the
     reason in the PR, where the rule does not fit a role that tests itself.
  2. EL 10 fails in CI (it cannot run on this Mac): I fix it if the cause is in the role. If the package
     source is at fault, EL 10 leaves the matrix, the metadata and the README, and the PR says so.
  3. The RabbitMQ repository is down during CI: I run the job again, and do not change the design for it.

## Why

- `tasks/main.yml` uses `include`, which ansible-core removed, so no playbook with this role parses.
- `apt_key` and `apt_repository` are deprecated and leave ansible-core in 2.25. `apt-key` itself is gone
  from Debian 13. `deb822_repository` replaces both.
- Erlang Solutions [announced the end of its packages](https://github.com/esl/packages) from 20 January
  2025. `packages.erlang-solutions.com`, which every default of this role points at, answers with errors.
- `tests/test.yml` names the role by its folder, `../../ansible-role-erlang`. In any checkout with another
  folder name it tests a different copy, or none.

## Design

### Package sources

| System | Source | Erlang today |
|---|---|---|
| Ubuntu 24.04 | the distribution (universe) | OTP 25 |
| Debian 13 | the distribution (main) | OTP 27 |
| Debian or Ubuntu with `erlang_ppa_repo` set | that repository, beside the distribution | its own |
| EL 9 and 10, x86_64 | `yum1.rabbitmq.com/erlang/el/9` | OTP 29 |

The RabbitMQ team publishes no `el/10`: its documentation sends EL 10 to `el/9`. It has no aarch64 packages
in either repository, so on RedHat the role does not work on aarch64.

### Debian and Ubuntu

1. When `erlang_ppa_repo` is set, read it as an apt line: `deb` or `deb-src`, optionally `[arch=<list>]`, then
   the URI, the suite and any components. When it does not fit, fail with a message that shows that form.
   One pattern does both the check and the split, so the two cannot disagree. Fail as well when
   `erlang_ppa_key_id` is still set, because ignoring it would drop a security check without a word.
2. When it is set, write it with `deb822_repository` as `erlang.sources`, signed by `erlang_ppa_key`, which
   is a URL, a keyring path or an armored key. An empty key is left out. The module needs `python3-debian`
   on the target and installs it itself only when told to, so the role tells it to.
3. Install `erlang_packages` in one `apt` call. The package index is refreshed when it is older than an
   hour, as now, and always when step 2 changed the repository: otherwise a fresh index would hide the
   new repository and the distribution's version would be installed.

"Set" means not empty and not null, so an existing `erlang_ppa_repo: null` keeps working.

### RedHat

The three steps stay: import the key, write the repository file, install. They use `dnf` in place of `yum`.
The variables stay and get new defaults: `erlang_rpm_key`, `erlang_yum_repo_name` and
`erlang_yum_repo_baseurl` point to the RabbitMQ team's repository. The file keeps its name,
`erlang-solutions.repo`, and its section id, so a host that ran the old role has the dead repository
replaced and not left beside the new one.

### Everything else

- `import_tasks` replaces `include`, because it passes the `package` tag on to the imported tasks:
  `--tags package` keeps working.
- Full module names, `ansible_facts[...]`, `true`/`false`, quoted file modes, list arguments for loops.
- `meta/main.yml`: Galaxy tags for categories, `role_name: erlang`, platforms Ubuntu noble, Debian trixie, EL
  9 and 10, and `min_ansible_version: '2.21'`, the only version tested.
- `tests/test.yml` finds the role relative to the playbook, whatever the checkout is called.

### Changes for users of the role

The README names each one:

| Change | Why |
|---|---|
| Debian and Ubuntu install the distribution's Erlang by default | Erlang Solutions stopped |
| `erlang_ppa_key_id` is gone: the role fails when it is set together with `erlang_ppa_repo` | `deb822_repository` cannot check an ID. The armored key itself in `erlang_ppa_key` pins it, more strictly than an ID did |
| `erlang_ppa_repo` no longer accepts `ppa:owner/name` | `deb822_repository` does not look PPAs up; the full `deb` line of the PPA works |
| Of the options in brackets, `erlang_ppa_repo` accepts only `arch` | `erlang_ppa_key` replaces `signed-by`; mapping the rare others adds code no known playbook needs |
| RedHat installs from the RabbitMQ team, x86_64 only | Erlang Solutions stopped |
| EL 7 and 8 are not supported | ansible-core 2.21 needs Python 3.9 on the target; their package tools use an older one |

The README also covers a Debian or Ubuntu host that ran the old role. The old role left a `.list` file in
`/etc/apt/sources.list.d/`, for Erlang Solutions or for the custom repository, and the README says to delete it
before the first run:

- a dead Erlang Solutions entry makes `apt update` fail;
- a custom repository's old entry has no `Signed-By`, and beside the new entry for the same repository apt on
  Ubuntu 24.04 can refuse to read any source ("Conflicting values set for option Signed-By").

The role does not delete the file: its name depends on what the repository was then.

The README warns that OTP 25 is too old for RabbitMQ 4, with the extra repository as the way to a newer
version. It documents the `erlang_yum_*` and `erlang_rpm_key` variables, which it does not mention today.

### CI

One workflow on `pull_request`, with read-only permissions and two jobs:

- **lint:** the syntax check, which fails on a deprecation warning, and `ansible-lint` with the `production`
  profile in strict mode.
- **install:** `tests/apply.sh` in a container, one job for each of `ubuntu:24.04`, `debian:13`,
  `almalinux:9`, `almalinux:10`, and `debian:13` with the RabbitMQ team's apt repository as the extra one,
  written with `[arch=amd64]`.

`tests/apply.sh` installs ansible-core in the container and applies the role twice. It fails on an Ansible
deprecation warning, on a second run that changes something, and when `erl` does not start. With the extra
repository it also fails when the installed package did not come from there. The same script runs by
hand with `docker run`, so CI and a local check are the same. Versions are pinned in
`tests/requirements.txt`, read by both jobs.

ansible-core itself makes Python print a `CryptographyDeprecationWarning`. That is not a warning about this
role, and the checks ignore it.

## Rejected

- **RabbitMQ team's repository by default on Debian and Ubuntu:** amd64 only, needs version pinning, and
  adds a third party where the distribution already ships Erlang with security updates.
- **Dropping the extra apt repository:** smaller, but it removes public variables no current OS forces out.
- **New variables that match `deb822_repository`:** cleaner, but every playbook that sets
  `erlang_ppa_repo` would break.
- **`apt_repository` with a key file:** keeps the one-line form, but prints a deprecation warning.
- **Dropping RedHat, or taking it from EPEL:** EPEL 10 has no Erlang, and EPEL 9 needs a repository this role
  does not manage.
- **Molecule:** a framework and a driver for what one short script does.

## Risks

| Risk | Caught by |
|---|---|
| The RabbitMQ repositories move or change key | three CI jobs install from them on every pull request |
| Distribution packages change version | nothing pins a version; CI only asks that `erl` starts |
| EL 10 cannot be tried on this Mac (the emulator lacks x86-64-v3) | its CI job, before the PR is reported ready |
| `erl` crashes on x86_64 images under emulation on this Mac | local runs set `ERL_FLAGS="+JMsingle true"`; CI runs on real x86_64 without it |

## Verified before writing this

A trial version, kept outside the repository, was applied twice on `ubuntu:24.04` (OTP 25), `debian:13`
(OTP 27), `almalinux:9` x86_64 (OTP 29), and on `ubuntu:24.04` and `debian:13` x86_64 with the RabbitMQ
team's apt repository (OTP 29, installed from there). Every second run reported `changed=0`, and
`ansible-lint` passed the production profile.

## Decisions made without you

### 1. With an extra repository, every run refreshes the package index

- **What came up.** Step 3 under "Debian and Ubuntu" refreshes the index when the run changed the repository
  file. If the first run stops between writing that file and refreshing the index (the repository is briefly
  unreachable, another process holds the apt lock), the next run finds the file unchanged and may find an
  index less than an hour old. It then installs the distribution's Erlang, reports success, and never
  replaces it. The old `apt_repository` removed its file again when the refresh failed;
  `deb822_repository` does not.
- **Options.** Keep the sentence and accept the case; delete the file when the install fails; refresh on every
  run while `erlang_ppa_repo` is set.
- **Taken.** Refresh on every run while `erlang_ppa_repo` is set. It is one condition and needs no state from an
  earlier task. A run without changes still reports `changed=0`. Hosts without an extra repository keep the
  one-hour rule.
- **Cost, accepted.** On hosts with an extra repository each run does one `apt update`, so a rerun within the
  hour fails while that repository is unreachable, where the one-hour rule would have let it pass. Every run
  after the hour already fails then, today and with the old role. That failure is loud and passes by itself;
  the wrong version it prevents is silent and stays.
- **Test.** With an extra repository, `tests/apply.sh` also removes the package and that repository's index
  files, leaves the repository file in place, applies the role, and requires the package to come from the extra
  repository.
- **To reverse.** Set `cache_valid_time` in `tasks/debian.yml` back to depend on a registered result of the
  repository task, and drop that part of the test.
