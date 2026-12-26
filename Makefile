-include .env

MOLECULE_TEST ?= uv run molecule test

.PHONY : setup
setup :
	@(uv sync)

.PHONY : test
test :
	@(${MOLECULE_TEST})

.PHONY : test/ubuntu-2604
test/ubuntu-2604 :
	@(MOLECULE_DISTRO=ubuntu2604 ${MOLECULE_TEST})

.PHONY : test/ubuntu-2404
test/ubuntu-2404 :
	@(MOLECULE_DISTRO=ubuntu2404 ${MOLECULE_TEST})

.PHONY : test/ubuntu-2204
test/ubuntu-2204 :
	@(MOLECULE_DISTRO=ubuntu2204 ${MOLECULE_TEST})

.PHONY : test/debian-13
test/debian-13 :
	@(MOLECULE_DISTRO=debian13 ${MOLECULE_TEST})

.PHONY : test/debian-12
test/debian-12 :
	@(MOLECULE_DISTRO=debian12 ${MOLECULE_TEST})

.PHONY : test/rocky-9
test/rocky-9 :
	@(MOLECULE_DISTRO=rockylinux9 ${MOLECULE_TEST})

.PHONY : test/rocky-10
test/rocky-10 :
	@(MOLECULE_DISTRO=rockylinux10 ${MOLECULE_TEST})

.PHONY : test/amazonlinux-2023
test/amazonlinux-2023 :
	@(MOLECULE_DISTRO=amazonlinux2023 ${MOLECULE_TEST})

.PHONY : test/fedora-45
test/fedora-45 :
	@(MOLECULE_DISTRO=fedora45 MOLECULE_PYTHON_INTERPRETER=/usr/bin/python3.14 ${MOLECULE_TEST})

.PHONY : test/all
test/all : test/ubuntu-2604
test/all : test/ubuntu-2404
test/all : test/ubuntu-2204
test/all : test/debian-13
test/all : test/debian-12
test/all : test/fedora-45
test/all : test/rocky-10
test/all : test/rocky-9
test/all : test/amazonlinux-2023

.PHONY : lint
lint :
	@(uv run yamllint .)

# Security audit of the project environment: syncs .venv from uv.lock, then asks
# the OSV database about every installed distribution. Exits 1 on a match.
#
# Two deliberate details. No `--local`: that flag audits the system interpreter
# rather than this project's venv and reports a false clean (it finds 0 packages
# in a uv project). And pip-audit is supplied ephemerally with `--with` instead
# of being added to a dependency group, so the auditing tool never lands in
# uv.lock; the trade-off is that its own requirements float in the overlay, so
# a finding may point at pip-audit's deps rather than the role's — check the
# package name before chasing it.
.PHONY : audit
audit :
	@(uv run --with pip-audit pip-audit --strict --progress-spinner=off --vulnerability-service osv)
