# AGENTS.md — Ansible Role

## What this is

An Ansible role. Standard role layout: `tasks/`, `handlers/`, `defaults/`, `vars/`, `templates/`, `files/`, `meta/`.

The role's Galaxy namespace and name are defined in `meta/main.yml`. The fully-qualified role name (e.g., `<namespace>.<role_name>`) is what you reference in playbooks and `molecule/default/converge.yml`.

## Dev commands

All driven by `make`:

| Command | What it does |
|---|---|
| `make lint` | Runs `yamllint .` |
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
- `tasks/main.yml` is the orchestrator. Include `setup-{{ ansible_facts.os_family }}.yml` only when there is genuinely OS-specific work; otherwise include the role's shared task file directly
- Placeholder setup files: `tasks/setup-Debian.yml` and `tasks/setup-RedHat.yml` — delete both if the role needs no OS-specific setup (test-only dependencies then belong in the molecule converge pre-task)
- `molecule/default/converge.yml` includes a pre-task for updating apt cache on Debian and a post-task placeholder for verification

## License

This role is licensed under MIT. See `LICENSE` file for details.

## Repository Management

- **Debian/Ubuntu**: See `CONVENTIONS-DEBIAN.md` for APT repository patterns (uses `deb822_repository`)
- **RedHat/CentOS/Rocky/Amazon Linux**: See `CONVENTIONS-REDHAT.md` for YUM/DNF repository patterns (uses `yum_repository`)

## Commit Messages

This role uses Conventional Commits format. See `.agents/skills/conventional-commits/SKILL.md` for the skill definition.

Trigger with: "commit these changes" or similar requests.
