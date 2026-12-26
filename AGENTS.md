# AGENTS.md — Ansible Role

## What this is

An Ansible role. Standard role layout: `tasks/`, `handlers/`, `defaults/`, `vars/`, `templates/`, `files/`, `meta/`.

The role's Galaxy namespace and name are defined in `meta/main.yml`. The fully-qualified role name (e.g., `<namespace>.<role_name>`) is what you reference in playbooks and `molecule/default/converge.yml`.

## Dev commands

All driven by `make`:

| Command | What it does |
|---|---|
| `make lint` | Runs `yamllint .` |
| `make audit` | Syncs `.venv` from `uv.lock`, then audits every installed distribution against OSV (`pip-audit`, run ephemerally so it stays out of the lockfile). Exits 1 on a match. Do not add `--local`: it audits the system interpreter and reports a false clean |
| `make test` | Runs `molecule test` (single distro, defaults to `ubuntu2404`) |
| `make test/ubuntu-2404` | Test against a specific distro |
| `make test/all` | Test against all 7 distros sequentially |

Available distro targets: `ubuntu-2604`, `ubuntu-2404`, `ubuntu-2204`, `debian-12`, `rocky-9`, `amazonlinux-2023`.

Override distro without a make target: `MOLECULE_DISTRO=debian12 molecule test`.

## Molecule setup

- **Driver**: Docker (uses `geerlingguy/docker-${MOLECULE_DISTRO}-ansible:latest` images)
- **Config**: `molecule/default/molecule.yml`
- **Converge playbook**: `molecule/default/converge.yml` — references the role by its Galaxy name
- Requires Docker running locally. The devcontainer includes docker-in-docker.
- Fedora 45+ targets ship Python 3.15, which ansible-core 2.21 cannot run modules on (only 2.22+ supports it, and 2.22 drops Python 3.12). `molecule/default/prepare.yml` bootstraps `python3.14` on those targets and `make test/fedora-45` sets `MOLECULE_PYTHON_INTERPRETER=/usr/bin/python3.14` (consumed by `molecule.yml`).

## CI workflow (`.github/workflows/ci.yml`)

Two jobs run on push/PR:
1. **Lint** — `make lint`
2. **Test** — `make test` across matrix: `debian12`, `ubuntu2204`, `ubuntu2404`, `ubuntu2604`, `rockylinux9`

## Dependencies

Managed by [uv](https://docs.astral.sh/uv/): declared in `pyproject.toml`, pinned in `uv.lock`, installed into `.venv` by `make setup` (devcontainer does this automatically on create). Run everything through `uv run <tool>` or a `make` target. Never hand-edit `uv.lock` — change `pyproject.toml` (or run `uv add`/`uv lock`) and commit both files together; the lock also embeds the project name, so renaming the project requires a `uv lock` regeneration. Key versions: ansible-core 2.21, molecule 26.10, ansible-lint 26.11, yamllint 1.38. Python is pinned to 3.12 (`.python-version`); ansible-core is capped at `<2.22` because 2.22 drops Python 3.12 support.

## YAML linting

Config in `.yamllint`: extends default, line-length max 120 (warning level). Ignores `venv/` and `.venv/`.

## Conventions

- All YAML files start with `#SPDX-License-Identifier: MIT-0` header
- Standard Ansible role structure; add tasks to `tasks/main.yml`, defaults to `defaults/main.yml`
- **No invisible knobs**: every variable the role reads must appear in `defaults/main.yml`. Tunables get a working default; genuinely required variables get an empty placeholder (e.g. `plex_version: ""`) whose comment names the accepted values, and `tasks/main.yml` validates them with an `ansible.builtin.assert` so an unset or invalid value fails fast with an actionable message. `vars/main.yml` is only for internal constants the operator must never override
- **One version switch**: every role exposes exactly one install-policy variable, `<role_name>_version`, accepting `present` (install the newest release once, then never upgrade and never look it up again), `latest` (resolve the newest release on every converge and upgrade when it differs), an explicit pin such as `v3.7.19` (ensure exactly that release, downgrades included, downloading nothing once it matches), or `absent` (stop and disable the service and remove the unit and software, keeping the service user/group and the config and data directories so a re-install reuses them). Any other value — including the required `""` default — fails the run from the first task in `tasks/main.yml`, naming the accepted values. Never add a separate `<role_name>_state`. See `.agents/skills/convert-base-role/SKILL.md` for the task shape, install decision and molecule coverage
- `tasks/main.yml` is the orchestrator. Include `setup-{{ ansible_facts.os_family }}.yml` only when there is genuinely OS-specific work; otherwise include the role's shared task file directly
- Placeholder setup files: `tasks/setup-Debian.yml` and `tasks/setup-RedHat.yml` — delete both if the role needs no OS-specific setup (test-only dependencies then belong in the molecule converge pre-task)
- **Keep the role in scope**: do not install generic tools it only depends on (e.g. `unzip`, `curl`, `gnupg`). Assert each is present and fail with an actionable message; install it in the molecule converge pre-task for tests (see [Out-of-scope dependencies](#out-of-scope-dependencies))
- `molecule/default/converge.yml` includes a pre-task for updating apt cache on Debian and a post-task placeholder for verification

## Out-of-scope dependencies

A role installs and manages only its own target software. It must not pull in generic tools
it merely depends on to do its job — for example `unzip`, `curl`, or `gnupg`. Silently
installing such packages changes the host beyond the role's remit and can clash with choices
the operator has already made. Follow three rules instead:

- **The role checks, never installs.** Before using a dependency, assert it is available and
  fail with an actionable message that names the package to install.
- **Molecule provides it.** Install the tool in the converge pre-task
  (`molecule/default/converge.yml`), where test-only requirements already live.
- **README documents it.** List the requirement under *Requirements* so operators provision
  it themselves.

Example — a role that unpacks a `.zip` archive needs `unzip` (prefix the registered variable
with the role's `<role_name>_`):

```yaml
- name: Assert unzip is available on the target
  ansible.builtin.command: which unzip
  changed_when: false
  failed_when: false
  register: role_unzip_check

- name: Fail when unzip is missing
  ansible.builtin.fail:
    msg: >-
      This role requires the 'unzip' command on the managed host but it was not found in
      PATH. Install it first (Debian/Ubuntu: apt install unzip; RedHat: dnf install unzip).
  when: role_unzip_check.rc | default(2) != 0
```

```yaml
# molecule/default/converge.yml -> pre_tasks
- name: Install unzip for tests
  ansible.builtin.package:
    name: unzip
    state: present
```

## License

This role is licensed under MIT. See `LICENSE` file for details.

## Repository Management

- **Debian/Ubuntu**: See `CONVENTIONS-DEBIAN.md` for APT repository patterns (uses `deb822_repository`)
- **RedHat/CentOS/Rocky/Amazon Linux**: See `CONVENTIONS-REDHAT.md` for YUM/DNF repository patterns (uses `yum_repository`)

## Commit Messages

This role uses Conventional Commits format. See `.agents/skills/conventional-commits/SKILL.md` for the skill definition.

Trigger with: "commit these changes" or similar requests.
