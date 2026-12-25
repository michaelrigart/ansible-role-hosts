# Standard CI and Galaxy release for the hosts role

> **For agentic workers:** the line's own session does these tasks in order (superpowers:executing-plans);
> they are small and build on each other. Steps use checkboxes for tracking.

**Goal:** the hosts role runs the standard CI and is ready to publish from a tag.

**Architecture:** `ci.yml` calls only `tests/lint.sh` and `tests/run.sh <image>`. `run.sh` starts the
container on the host, and `cases.sh` holds the checks that run inside it.

**Spec:** step 5 of
[One standard CI and Galaxy release for the 26 roles](https://github.com/michaelrigart/ansible-role-aliases/blob/609a894b6ab9e0be755699931f11b58093425dab/docs/superpowers/specs/2026-12-25-standard-ci-design.md),
in `michaelrigart/ansible-role-aliases`, signed in `609a894`

**Status:** Implemented by the pull request from `feat/standard-ci`; Task 4 runs on that pull request

## What is special here

- The test script already runs inside the container and becomes `cases.sh`. Its cases do not change. It first
  installs what `tests/Dockerfile` put in the image, so that file goes, as in aliases.
- The cases change the container's own routes. That needs `NET_ADMIN` and a network created with `--ipv6`,
  as now.
- `run.sh` records its container and network once Docker has created them and removes only those when it ends,
  also when it is broken off during the tests. It builds no image: a tag can take over one that was there.

## Global constraints

- `.github/workflows/ci.yml`, `tests/lint.sh` and `.ansible-lint` are byte for byte those of aliases'
  `feat/standard-ci`, or of its `main` once merged. Nothing in them is special for hosts.
- `tests/requirements.txt` is `ansible-core==2.21.7`, `ansible-lint==26.11.1`, `cryptography==50.0.2`.
  The tests need no collection, so no `ansible`.
- `tasks`, `templates` and `defaults` do not change. A test that shows the role itself is at fault is
  parked for Michael.
- No container runs on Michael's machine: GitHub's CI on the pull request runs the role's tests. Locally run
  only checks without a container, such as `tests/lint.sh`, shell syntax and metadata.
- No comments beyond the version behind each pinned action. Nothing here pushes a tag.

## Review focus

1. A check that fails inside the container: `run.sh` exits non-zero on the host, also after its cleanup
   (Tasks 2 and 4).
2. The container gets `NET_ADMIN` and the network with IPv6, as now (Task 2).
3. `run.sh` removes its container and network, whether it passes, fails or is broken off, and none
   that was there before (Task 2).

## Task 1: The shared files

**Depends on:** nothing

**Files:** replace `.github/workflows/ci.yml`; create `tests/lint.sh`; modify `tests/requirements.txt`.
`.ansible-lint` is already the same.

- [x] **Step 1:** Copy the files with their modes and compare their object ids with aliases: equal.
- [x] **Step 2:** `tests/lint.sh` exits 0. With an unknown play key in a second playbook, and with a task
  without a name: non-zero each time. Remove both.

## Task 2: One entry point for the tests

**Depends on:** Task 1 (`tests/requirements.txt`)

**Files:** rename `tests/apply.sh` to `tests/cases.sh` with `git mv` and modify it; create `tests/run.sh`;
delete `tests/Dockerfile`

**Interfaces:** produces `tests/run.sh <image>`, run on the host, exit 0 only when every case passes in a
fresh container of that image. Without an image it prints `usage: tests/run.sh <image>` and fails.

- [x] **Step 1:** Rename, and move the Dockerfile's packages and virtual environment to the top of `cases.sh`,
  with only `ansible-core` in it. Everything from `play()` on keeps its content.
- [x] **Step 2:** Write `tests/run.sh`: it creates the network with `--ipv6` and runs `/role/tests/cases.sh` in
  a container of the image, with `--cap-add NET_ADMIN` and the role mounted read-only at `/role`.
- [x] **Step 3:** `bash -n` passes for both scripts. Run `run.sh` with a stand-in `docker` first on the `PATH`
  that only records its arguments: the network has `--ipv6`; the container has the image,
  `--cap-add NET_ADMIN`, that network and the read-only mount; both are removed at the end; exit 0.
- [x] **Step 4:** With a stand-in on which the cases or creating the container fails, and one that
  terminates `run.sh` during the cases: non-zero, and what was created is removed. With a network or container
  of that name already there: it stays. Without an argument: usage, non-zero, and `docker` is never
  called.

## Task 3: Metadata and README

**Depends on:** Tasks 1 and 2 (the README names both scripts)

**Files:** modify `meta/main.yml`, `README.md`

- [x] **Step 1:** Add `namespace: michaelrigart` as the first key of `galaxy_info`. The README's example
  uses `michaelrigart.hosts`, and its Development section names `tests/lint.sh` and `tests/run.sh`.
- [x] **Step 2:** Galaxy's importer 0.4.45, in scratch, loads the role: name `hosts`, namespace
  `michaelrigart`, no error. `MichaelRigart.` appears nowhere in `README.md`, `meta` or `tests`.
- [x] **Step 3:** `tests/lint.sh` passes.

## Task 4: On GitHub

**Depends on:** Tasks 1 to 3 and the pre-merge review

- [x] **Step 1:** Compare the shared files with aliases again, right before the review.
- [ ] **Step 2:** Push the branch and open the PR, with the table below and a link to the spec. `lint`, both
  `role` jobs and `ci` are green; `publish` is skipped.
- [ ] **Step 3:** The log of each `role` job names all six cases. The PR says that the role's tests ran on
  GitHub only.
- [ ] **Step 4:** Push one commit that breaks one expected entry in `cases.sh`: both `role` jobs and `ci` turn
  red. Put the branch back on the reviewed head with `--force-with-lease` and wait for green.
- [ ] **Step 5:** The PR is on hold until aliases `v1.0.0` is published and the shared files still match.

## Old and new

| Today | Where it runs now |
|---|---|
| Syntax check of `tests/test.yml`, fails on a deprecation warning | `tests/lint.sh`, every playbook in `tests/` |
| `ansible-lint`, profile `production`, strict, offline | the same, and a deprecation warning fails it too |
| `tests/apply.sh` in `debian:13` and `ubuntu:24.04` | `tests/cases.sh`, the same cases, started by `tests/run.sh` |
| `tests/Dockerfile` installs the packages and Ansible | `tests/cases.sh` does, before the cases |
| Docker network with IPv6, `NET_ADMIN`, role mounted read-only | the same options, in `tests/run.sh` |
| On pull requests | the same, and on pushes to `main` and version tags |
