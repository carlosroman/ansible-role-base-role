---
#SPDX-License-Identifier: MIT-0
name: convert-base-role
description: Use when asked to convert, adapt, or turn this base Ansible role into a role for a specific target (software, service, or application), e.g. "convert this role into a Traefik role". Covers renaming, metadata, README, defaults, tasks, molecule, and validation, including the required <role_name>_version install policy (present/latest/pin/absent).
---

# Skill: Convert Base Role

## Required Inputs

Before implementing, gather the following from the user. This skill is target-agnostic and
must not assume or research sources on its own — if any item is missing, ask the user
before writing tasks that depend on it:

| Input | Needed for | Example question |
|-------|-----------|------------------|
| Install method | `tasks/setup-*.yml` | OS package, upstream repo, static binary, or container? |
| Latest-release source | `<role_name>_version=latest` | Where does the newest release come from — a GitHub `releases/latest` API repo, the distro repo's candidate, a container registry tag? |
| Installed-version probe | install decision | Which command or fact reports what the target runs today (`<binary> version`, `ansible_facts.packages`, image tag)? |
| Release-name scheme | `<role_name>_version` validation | What does a release look like: `v3.7.19`, `3.7.19-1`, `2026-04`? |
| APT repo URL + GPG key source | `setup-Debian.yml` | Which APT repository URI and signing key should be used? |
| RPM repo URL + GPG key | `setup-RedHat.yml` | Which `baseurl` and `gpgkey` should be used? |
| Binary source + checksum | `setup-*.yml` | Where are the binaries published (e.g., GitHub releases page, download site) and how are they verified (checksums, signatures)? |
| Container image + tag | container tasks | Which image and tag should be used? |
| Service ports | defaults, molecule verify | Which ports does the service listen on? |
| Config file locations | templates, handlers | Where do config and data live (`/etc/...`, `/var/lib/...`)? |
| Service name and user | handlers, systemd | What systemd unit and service user does it use? |
| systemd unit source | `templates/`, `setup-*.yml` | Does the package/binary ship its own systemd unit, or must the role install one? |

Only the inputs matching the chosen install method apply — for a static binary install,
ask for the binary source instead of APT/RPM repos, and vice versa. When installing
binaries, always download with an explicit version and verify the checksum or signature
(`ansible.builtin.get_url` with `checksum`). The version itself never lives in a task: it
comes from `<role_name>_version` (see **Install Policy** below). Binary archives often do
not include a systemd unit: check whether the archive or upstream repo ships one, and if
not, the role must create it (see workflow step 8).

If the user provides upstream documentation links instead, extract the facts above and
confirm them back before implementing. Never invent repository URLs, key fingerprints, or
package names.

## Naming Conventions

Derive these names from the target and reuse them everywhere:

| Name | Rule | Example (Traefik) |
|------|------|-------------------|
| `role_name` | Lowercase, underscores | `traefik` |
| Galaxy name | `<namespace>.<role_name>` | `carlosroman.traefik` |
| Repo name | `ansible-role-<role_name>` | `ansible-role-traefik` |
| Variable prefix | `<role_name>_` | `traefik_port` |

## Install Policy: `<role_name>_version`

Every role built from this base exposes exactly **one** variable that decides what happens
to the software's version: `<role_name>_version`. It replaces the older split between a
`<role_name>_state` switch and a separate pin, and is the same contract AGENTS.md states
under *One version switch*. Reference implementation:
[`carlosroman.traefik`](https://github.com/carlosroman/ansible-role-traefik/blob/main/defaults/main.yml)
(`defaults/main.yml`, `tasks/main.yml`, `tasks/install.yml`, `tasks/absent.yml`).

| `<role_name>_version` | Contract |
|-----------------------|----------|
| `present` | Install once. A host with nothing installed gets the newest release; a host that already has it is left alone version-wise and **no** latest-release lookup is made. |
| `latest` | Always current. Resolve the newest release on every converge and replace what is installed whenever it differs. |
| `v3.7.19` (or `3.7.19`) | Pin exactly. Install when the installed version differs from the pin — downgrades included — and download nothing once it matches. |
| `absent` | Stop and disable the service, remove the unit and the binary or packages. |
| anything else, `""` included | Fail the run before touching the host, naming the accepted values. |

Rules that keep the four values behaving identically in every role:

- **Required, never defaulted.** The default is `""`, whose comment names every accepted
  value, so a role that is applied without an opinion fails loudly instead of guessing.
- **Validate before anything else.** The assert is the first task in `tasks/main.yml`,
  runs on every host, and works in check mode — an unset or malformed value must fail
  before the role creates a user, a directory or a download.
- **Compare, then act.** Decide from the version the target *reports*, never from a
  marker file: read what is installed, compare it to the wanted release with the leading
  `v` stripped from both sides, and skip the download when they match.
- **No needless network.** A pinned version never calls the release API; `present` calls
  it only on the converge that installs; a host already running the wanted version
  downloads nothing at all.
- **`absent` means `remove`, not `purge`.** The service unit and the software go away;
  the service user and group and the config and data directories survive so a
  re-install reuses them. A converge on a host where the target was never installed must
  report no changes.
- **Idempotent in both directions.** Re-running any of the four values reports
  `changed=0`, and moving the value up or down the version ladder converges in one pass.

### Required shape

`defaults/main.yml` — the required placeholder:

```yaml
# <Target> release policy. Required: the empty default makes the role fail
# until you set it to one of:
#   present  -> install the newest release once, then never upgrade
#   latest   -> upgrade whenever <Target> publishes a new release
#   v3.7.19  -> pin an explicit release (3.7.19 works too), downgrades included
#   absent   -> stop and disable the service and remove the unit and the
#               binary; config and data directories survive a re-install
<role_name>_version: ""
```

`tasks/main.yml` — validate, then dispatch. Keep `is string` before the match: an
unquoted `3.7` is a YAML float, which has no length and would fail inside the expression
instead of with this message. Adapt the regex to the target's published scheme (a
two-part `1.30` or a date `2026-04` target needs different digits), but keep rejecting
partial versions — they name no release and would 404 on every converge.

```yaml
- name: Validate <role_name>_version
  ansible.builtin.assert:
    that:
      - <role_name>_version is defined
      - <role_name>_version is string
      - <role_name>_version is match('^(present|latest|absent|v?[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)*)$')
    fail_msg: >-
      <role_name>_version is required and must be 'present', 'latest', 'absent' or an
      explicit release such as 'v3.7.19'. Quote a release: unquoted 3.7 is a YAML float
      and 3.7 names no release. Got: '{{ <role_name>_version | default('<unset>', true) }}'

- name: Remove <Target>
  ansible.builtin.import_tasks: absent.yml
  when: <role_name>_version == 'absent'

- name: Install and configure <Target>
  when: <role_name>_version != 'absent'
  block:
    - name: Include installation tasks
      ansible.builtin.import_tasks: install.yml

    - name: Include configuration tasks
      ansible.builtin.import_tasks: configure.yml
```

`install.yml` — resolve and decide, in that order. `delegate_to: localhost` without
`run_once`: pins come from `host_vars`, so one play may mix hosts that need the lookup
with hosts that do not. Three probes feed the decisions and must run before them: `stat`
the install path (registers `<role_name>_installed_stat`), run the version probe with
`check_mode: false`, `changed_when: false` and `failed_when: false` so it is read-only in
a dry run and a broken binary counts as absent (registers `<role_name>_installed_version`
through `regex_search`, defaulting to `''`), and the release lookup registered as
`<role_name>_latest_release` (`ansible.builtin.uri`, `changed_when: false`).

```yaml
- name: Set the release-lookup decision fact
  ansible.builtin.set_fact:
    <role_name>_needs_latest_lookup: >-
      {{ <role_name>_version == 'latest'
         or (<role_name>_version == 'present' and not <role_name>_installed_stat.stat.exists) }}

- name: Set the wanted release fact
  ansible.builtin.set_fact:
    <role_name>_wanted_version: >-
      {{ ('v' ~ <role_name>_version) if <role_name>_version is match('^[0-9]')
         else (<role_name>_version if <role_name>_version is match('^v')
               else <role_name>_latest_release.json.tag_name) }}

- name: Set the install decision fact
  ansible.builtin.set_fact:
    <role_name>_install_needed: >-
      {{ false
         if <role_name>_version == 'present' and <role_name>_installed_stat.stat.exists
         else <role_name>_installed_version | length == 0
              or <role_name>_installed_version | regex_replace('^v', '')
                 != <role_name>_wanted_version | regex_replace('^v', '') }}
```

Gate every download, unpack and dependency probe on `<role_name>_install_needed | bool`,
notify the restart handler when the binary is replaced, and gate dependency checks
(`tasks/check-deps.yml`) on the same flag so a converged host pays for nothing.

`absent.yml` — key every task off the current state (`stat` the unit file first) so
systemd is never asked about a unit that is not there, and `daemon_reload` only after the
unit is actually removed. A target with no service (a plain CLI tool) skips the systemd
tasks and removes only the binary or packages; the data directories still survive.

### Mapping onto the install method

- **OS package (apt/dnf).** `present` → `state: present`, `latest` → `state: latest`,
  `absent` → `state: absent`, and a pin → `state: present` with the version appended per
  family (apt `name=1.2.3`, dnf `name-1.2.3`). Read what is installed from
  `ansible_facts.packages` (run `ansible.builtin.package_facts` first when facts are not
  gathered) and fail with an actionable message when the repository offers no such
  candidate rather than installing the wrong version.
- **Static binary.** The full pattern above: normalise the tag, query
  `https://api.github.com/repos/<owner>/<repo>/releases/latest` with `ansible.builtin.uri`
  and `delegate_to: localhost` only when the answer decides the install, verify against
  the upstream checksums file, and skip the download when the installed version matches.
- **Container image.** `<role_name>_version` is the tag policy: `latest` pulls on every
  converge, a pin uses that exact tag, `present` pulls only when the image is missing
  locally, and `absent` removes the container.

Roles that predate this interface carry a `<role_name>_state` variable. When converting
one, do not silently ignore it: assert it is undefined and fail naming both variables,
because ignoring `state: absent` would re-install a host the operator just removed.

## Workflow

1. **Identify the target and gather inputs.** Collect everything in **Required Inputs**
   above; ask the user for anything missing. If the target is ambiguous (e.g., acronym,
   multiple editions), confirm which one.
2. **Rename the repository and project.** Rename the repo (on GitHub and locally) to
   `ansible-role-<role_name>` and update the `origin` remote if needed. In
   `pyproject.toml`, set `[project] name = "ansible-role-<role_name>"`, then regenerate
   the lockfile with `uv lock` — the lock embeds the project name, but never hand-edit
   `uv.lock` and never bump dependency versions as part of the rename. Commit
   `pyproject.toml` and `uv.lock` together.
3. **Update `meta/main.yml`:**
   - `galaxy_info.role_name`
   - `galaxy_info.description` (e.g., `Role used to install <Target>`)
   - `galaxy_info.galaxy_tags` (target name plus relevant tags, all lowercase)
   - Leave `namespace`, `author`, `company`, `license`, `min_ansible_version` as-is.
4. **Replace `README.md`** using the template below. Fill in sections with real content;
   keep clearly-labeled placeholders only for features not implemented yet.
5. **Define variables in `defaults/main.yml`** with the `<role_name>_` prefix and a comment
   for each one. `<role_name>_version` is the first of them and is always present: the
   `""` placeholder plus the comment listing `present` / `latest` / a pin / `absent`,
   exactly as in **Install Policy** above.
6. **Implement tasks:**
   - Put the `ansible.builtin.assert` that validates `<role_name>_version` at the top of
     `tasks/main.yml`, then the `absent` / install-and-configure dispatch (see **Install
     Policy**); no task that changes the host may run before the assert.
   - Keep `tasks/main.yml` as the orchestrator. Use
     `ansible.builtin.include_tasks: setup-{{ ansible_facts.os_family }}.yml` only when
     there is genuinely OS-specific work; if the target is platform-agnostic (e.g., a
     self-contained binary or container), include the shared task file directly and
     delete both placeholder setup files (test-only dependencies like `unzip` then go
     in the molecule converge pre-task).
   - Put OS-specific work in `tasks/setup-Debian.yml` and `tasks/setup-RedHat.yml`,
     replacing the placeholder debug tasks.
   - Follow `CONVENTIONS-DEBIAN.md` for APT repositories (`deb822_repository`) and
     `CONVENTIONS-REDHAT.md` for YUM/DNF repositories (`yum_repository`).
7. **Add `handlers/`** for service restart/reload triggered by config changes, and config
   templates under `templates/` (owner/group/mode set explicitly).
8. **Add a systemd unit if needed.** Determine whether the service is already managed by a
   unit that comes from the package or upstream archive. If the role must provide it:
   - Template `templates/<role_name>.service` (set `ExecStart`, `User`/`Group`,
     `Restart`, and hardening options; reference role variables, not hardcoded paths).
   - Install it to `/etc/systemd/system/<role_name>.service` with
     `ansible.builtin.template`, then `daemon_reload: true`.
   - Enable and start it with `ansible.builtin.systemd_service` (`enabled: true`,
     `state: started`).
   - If a unit already ships with the package, skip the template and only
     enable/start/manage the existing unit.
9. **Update `molecule/default/converge.yml`:**
   - The `roles:` entry must use the new Galaxy name and pass an **explicit pin** in
     `vars:` (`<role_name>_version: v3.7.19`) — never `latest`, so CI stays reproducible
     and rate-limit-free.
   - Replace the placeholder verify post-task with real idempotent verification
     (service running, port listening, config valid) **and assert the installed version
     equals the pin** — run the probe command and check the version string, guarded with
     `when: not ansible_check_mode` because a dry run has installed no binary.
   - When the role provides a systemd unit, verify it explicitly: assert the unit file
     exists, the service is `enabled`, and `systemctl is-active` reports `active`
     (e.g., `ansible.builtin.systemd_service` registered with `changed_when: false`).
     The molecule containers run privileged with cgroup support, so systemd works.
   - Add a converge playbook per install-policy branch, selected through the
     `MOLECULE_PLAYBOOK` variable `molecule.yml` already reads, and a `make` target per
     playbook. `converge-version.yml` (reject unset, reject the YAML float `3.7`, reject
     an unknown word, then drive `latest` to idempotence) is mandatory;
     `converge-absent.yml` (install → absent → absent again reporting `changed=0` →
     install again), `converge-present.yml` (pin an older release, then converge
     `present` while a newer one exists and prove no upgrade and no lookup) and the
     `converge-upgrade-old.yml` / `converge-upgrade-new.yml` pin flip (upgrade and back
     down) are expected for binary installs:

     ```makefile
     # Install-policy semantics (molecule/default/converge-version.yml).
     .PHONY : test/version
     test/version :
     	@(MOLECULE_PLAYBOOK=converge-version.yml ${MOLECULE_TEST})

     # apt remove semantics on one instance: install, absent, absent again
     # (the repeat must report changed=0), then install again.
     .PHONY : test/absent
     test/absent :
     	@(uv run molecule destroy || true ; \
     	  uv run molecule converge && \
     	  MOLECULE_PLAYBOOK=converge-absent.yml uv run molecule converge && \
     	  MOLECULE_PLAYBOOK=converge-absent.yml uv run molecule converge && \
     	  uv run molecule converge)
     ```

10. **Clean up placeholders.** Remove any remaining `my_role` debug tasks and base-role
    text, then audit for stragglers. This must print nothing (`.agents/` is excluded
    because the skills legitimately reference the base role):

    ```bash
    grep -ri --exclude-dir={.venv,.git,.agents} -e base_role -e base-role .
    ```
11. **Validate:**

    ```bash
    make setup
    make lint
    make test
    ```

12. **Commit as you go.** Commit each completed step (steps 2–9) separately with the
    conventional-commits skill (see `.agents/skills/conventional-commits/SKILL.md`)
    rather than one commit at the end. Each commit must pass `make lint` on its own;
    run `make test` once at the end (step 11) and commit any fixes as follow-up commits.
    Typical breakdown:

    - `template(meta): rename role to <role_name> for <Target>` (steps 2–3, including the
      `pyproject.toml` rename and regenerated `uv.lock`)
    - `docs(readme): convert base role readme to <Target> role` (step 4)
    - `feat(defaults): add <Target> role variables` (step 5)
    - `feat(tasks): implement <Target> installation and configuration` (steps 6–7)
    - `feat(tasks): add <Target> systemd unit` (step 8, binary installs)
    - `test(molecule): verify <Target> role` (step 9)
    - `test(molecule): cover <role_name>_version install policy` (step 9 variants, with
      the matching `Makefile` targets in the same commit)

## README Template

Replace the entire contents of `README.md` with this, substituting `<Target>`,
`<role_name>`, and `<description>`:

```markdown
# Ansible Role: <Target>

[![CI](https://github.com/carlosroman/ansible-role-<role_name>/actions/workflows/ci.yml/badge.svg)](https://github.com/carlosroman/ansible-role-<role_name>/actions/workflows/ci.yml)

<One or two sentences describing what the role installs and configures, with a link to the
target project.>

## Requirements

None.

## Role Variables

Available variables are listed below, along with their default values (see `defaults/main.yml`).

| Variable | Default | Description |
|----------|---------|-------------|
| `<role_name>_version` | `""` | **Required.** Install policy: `present` (install the newest release once, then never upgrade), `latest` (upgrade whenever <Target> publishes a new release), `absent` (remove <Target>), or an explicit release such as `v3.7.19`. See Version management below. |
| `<role_name>_example` | `value` | ... |

## Dependencies

None.

## Example Playbook

    - hosts: servers
      roles:
        - role: carlosroman.<role_name>
          vars:
            <role_name>_version: present

Pin an explicit release:

    - hosts: servers
      roles:
        - role: carlosroman.<role_name>
          vars:
            <role_name>_version: v3.7.19

Version management
------------------

`<role_name>_version` is one required variable that states the install policy:

| `<role_name>_version` | Behaviour |
|-----------------------|-----------|
| `present` | A host with nothing installed gets the newest release. A host that already has it is never touched version-wise, and no release lookup is made. |
| `latest` | Resolve the newest release on every converge and install it whenever it differs from the installed version. |
| `v3.7.19` (or `3.7.19`) | Ensure exactly that release, downgrades included. When the installed version already matches, nothing is downloaded and no lookup happens. |
| `absent` | Stop and disable the service, then remove it. |

Anything else — the unset default, `3.7`, a capital `V3.7.19` — fails the run from
`tasks/main.yml`, naming the accepted values, before the role changes anything on the
host. Quote a pin that YAML would otherwise read as a number: unquoted `3.7` is a float,
not a release.

`absent` is remove, not purge: the service user and group, `<config dir>` and
`<data dir>` survive so a later re-install reuses them.

## License

MIT

## Author Information

Carlos Roman ([@carlosroman](https://github.com/carlosroman)), Cliche Solutions Ltd
```

Notes:

- List every variable actually defined in `defaults/main.yml` in the table; do not invent
  variables that are not implemented. `<role_name>_version` is always defined, so the
  table and the *Version management* section always stay — fill the pin examples and the
  `absent` paragraph with the target's real release scheme and directory paths.
- Use indented code blocks for playbooks (4 spaces, not fenced blocks) so they render
  correctly in Ansible Galaxy.

## Validation Checklist

- [ ] All repo URLs, download/binary URLs, GPG keys, checksums, and package names came
      from the user, not invented
- [ ] `meta/main.yml` has the correct `role_name`, description, and tags
- [ ] `pyproject.toml` `[project] name` is `ansible-role-<role_name>` and `uv.lock` was
      regenerated with `uv lock` (not hand-edited), committed together with it
- [ ] `grep -ri --exclude-dir={.venv,.git,.agents} -e base_role -e base-role .` is empty
- [ ] README describes the target role, no base-role text remains
- [ ] No `my_role` or placeholder debug tasks remain in `tasks/`
- [ ] All variables use the `<role_name>_` prefix
- [ ] `<role_name>_version` exists in `defaults/main.yml` with a `""` default and a
      comment naming `present`, `latest`, a pin and `absent`
- [ ] `tasks/main.yml` validates it before any host-changing task and rejects the unset
      default, a YAML float such as unquoted `3.7`, and unknown words
- [ ] `present` performs no release lookup when the software is already installed, and a
      pin that matches the installed version downloads nothing
- [ ] a pin difference installs in one pass, downgrades included, and re-running any of
      the four values reports `changed=0`
- [ ] `absent` stops and removes the service and binary while config, data, user and
      group survive, and a second `absent` run (or one on a never-installed host) reports
      no changes
- [ ] Binary installs: checksum verification in place, and a systemd unit is either
      confirmed to ship with the package or created and installed by the role
- [ ] Molecule verifies the service is enabled and active (when the role manages a service)
- [ ] `molecule/default/converge.yml` references `carlosroman.<role_name>`, pins an
      explicit `<role_name>_version`, and asserts the installed version matches it
- [ ] `molecule/default/converge-version.yml` proves the rejects, and the `Makefile`
      exposes the policy playbooks (`test/version`, `test/absent`, ...)
- [ ] README documents the four values under *Version management*
- [ ] `make lint` passes
- [ ] `make test` passes
