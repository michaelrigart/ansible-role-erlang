Ansible Erlang Role
===================

An ansible role for installing Erlang.

For more information on Erlang, [visit the Erlang website](https://www.erlang.org)

Requirements
------------

ansible-core 2.21 or newer.

| System | Package source | Erlang/OTP |
|---|---|---|
| Ubuntu 24.04 | the distribution | 25 |
| Debian 13 | the distribution | 27 |
| RedHat family 9 and 10, x86_64 only | [the RabbitMQ team](https://www.rabbitmq.com/docs/install-rpm) | the latest |

OTP 25 is too old for RabbitMQ 4, which needs [at least 26.2, and 27 for current
releases](https://www.rabbitmq.com/docs/which-erlang). Add an extra repository on Ubuntu 24.04 to get a newer
version.

The role does not upgrade or replace an Erlang that is already installed. After changing the repository on such a
host, upgrade the packages once by hand.

Role Variables
--------------

```yaml
# All systems
erlang_packages: list of packages to install (erlang)

# Debian and Ubuntu
erlang_ppa_repo: extra apt repository to install from (none)
erlang_ppa_key: signing key of that repository (none)

# RedHat family
erlang_rpm_key: URL of the gpg key (RabbitMQ team)
erlang_yum_repo_path: directory for the repository file (/etc/yum.repos.d)
erlang_yum_repo_name: name of the repository (RabbitMQ Erlang - $basearch)
erlang_yum_repo_baseurl: URL of the repository (RabbitMQ team, el/9)
erlang_yum_repo_gpgcheck: check package signatures ('1')
erlang_yum_repo_enabled: enable the repository ('1')
```

View the default vars - defaults/main.yml - for a more detailed example.

`erlang_ppa_repo` reads `deb [arch=<list>] <uri> <suite> <components>`. The `arch` option may be left out, and
the components only for a suite that ends in `/`.

`erlang_ppa_key` is a URL, the path of a keyring on the host, or the armored key itself. Use the key itself to
pin it.

Example Playbook
-------------------------

```yaml
- hosts: servers
  roles:
     - { role: michaelrigart.erlang, become: true }
```

With a newer Erlang from the RabbitMQ team's repository, which has amd64 packages only:

```yaml
- hosts: servers
  roles:
    - role: michaelrigart.erlang
      become: true
      vars:
        erlang_ppa_repo: deb [arch=amd64] https://deb1.rabbitmq.com/rabbitmq-erlang/ubuntu/noble noble main
        erlang_ppa_key: https://github.com/rabbitmq/signing-keys/releases/download/3.0/rabbitmq-release-signing-key.asc
```

Upgrading from an older version
-------------------------------

Erlang Solutions, the package source of older versions, stopped publishing packages in January 2025.

- Debian and Ubuntu install the distribution's Erlang by default. Erlang Solutions packages that are already
  installed stay, and get no more updates.
- The RedHat family installs from the RabbitMQ team, on x86_64 only. Versions 7 and 8 are not supported:
  ansible-core 2.21 needs Python 3.9 on the host.
- `erlang_ppa_key_id` is gone, because Ansible's `deb822_repository` module cannot check a key ID. The role fails
  when it is set together with `erlang_ppa_repo`. Put the armored key in `erlang_ppa_key` to pin it.
- `erlang_ppa_repo` no longer accepts `ppa:owner/name`. Use the full `deb` line of the PPA, and its signing key
  in `erlang_ppa_key`.
- `arch` is the only option `erlang_ppa_repo` accepts in brackets. Use `erlang_ppa_key` instead of `signed-by`.
- An extra repository installs `python3-debian` on the host, which `deb822_repository` needs.

On a Debian or Ubuntu host that ran an older version, first delete the `.list` file it left in
`/etc/apt/sources.list.d/`. Its name comes from the URL of the repository, such as
`packages_erlang_solutions_com_ubuntu.list`. With the dead Erlang Solutions entry `apt update` fails, and a second
entry for a repository that is still in use can stop apt with `Conflicting values set for option Signed-By`.

Tests
-----

`tests/run.sh` applies the role twice in a clean container of the given image and checks the result:

```sh
tests/run.sh ubuntu:24.04
```

`debian:13` is also tested with the RabbitMQ team's repository. That test and the `almalinux` images need an
x86_64 machine.

`tests/lint.sh` checks the syntax and runs `ansible-lint`, with the versions in `tests/requirements.txt`. CI runs
both scripts, with every supported system.

License
-------

GPLv3

Author Information
------------------

Michaël Rigart <michael@netronix.be>
