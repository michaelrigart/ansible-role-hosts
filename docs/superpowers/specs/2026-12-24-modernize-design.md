# Modernize ansible-role-hosts

**Status:** Implemented — the pull request from branch `feat/modernize`
**Sign-off:** Michael, 2026-12-24, in the line's own pane: "I follow your recommendations", to the
question whether he signs this spec, the two container images and their three packages included, as
presented at `adff39c`, after the spec review approved it in its third round
(xr-1798126643-01f5843f).
**Size:** about 100 lines of non-test code: 50 in the role and its metadata, 50 in the workflow and
the lint configuration. The container test adds about 80 lines of test code. Based on the seven
existing files and a trial of each part.

## Summary

- **Goal:** the role writes a correct `/etc/hosts` on Ubuntu 24.04 and Debian 13 under
  ansible-core 2.21, and CI checks that on every PR.
- **Done when:** the role applies cleanly on both systems and a second run changes nothing; syntax
  check and `ansible-lint` pass without deprecation warnings; GitHub Actions runs all of it.
- **Behaviour that changes:** the role writes the IPv6 loopback lines each OS installs itself, and
  it no longer fails on a host without a default IPv4 address.
- **Your choices:** those IPv6 lines, Galaxy metadata that lists only the two tested systems, a
  container test in CI, and the pinned CI dependencies.

## Mandate

- **Goal.** `ansible-role-hosts` writes a correct `/etc/hosts` on Ubuntu 24.04 and Debian 13 under
  ansible-core 2.21, and CI checks that on every PR.
- **Done when.**
  1. On both systems the role applies cleanly, `/etc/hosts` then holds exactly the entries under
     Entries, and a second run reports `changed=0`. This holds for a host with both default
     addresses, with only IPv4, with only IPv6, with neither, and with a default IPv4 route over an
     interface that has no address.
  2. `ansible-playbook -i tests/inventory tests/test.yml --syntax-check` and `ansible-lint`
     (production profile, warnings fatal) exit 0, and neither the syntax check nor a run of the
     role prints `[DEPRECATION WARNING]`.
  3. A GitHub Actions workflow runs the checks of 1 and 2 on every PR, and is green on this one.
- **May touch.** This repository only, on `feat/modernize`. Not `master`, the sibling roles, the
  repository's settings or Ansible Galaxy.
- **Increments.** One.
- **Dependencies.** CI and tests only; the role itself has none. Each was looked up at its registry
  on 2026-12-24 and is the intended one.
  - `ansible-core` 2.21.3, <https://pypi.org/project/ansible-core/2.21.3/>, released 2026-08-10
  - `ansible-lint` 26.11.1, <https://pypi.org/project/ansible-lint/26.11.1/>, released 2026-11-25
  - `actions/checkout` v7.0.1, <https://github.com/actions/checkout/releases/tag/v7.0.1>, pinned to
    `3d3c42e5aac5ba805825da76410c181273ba90b1`, released 2026-07-20
  - `actions/setup-python` v7.1.0, <https://github.com/actions/setup-python/releases/tag/v7.1.0>,
    pinned to `6d4fd22b20465ccc0f7354476588e8df7c9ca0e0`, released 2026-10-22
  - The official images `ubuntu:24.04` and `debian:13` (<https://hub.docker.com/_/ubuntu>,
    <https://hub.docker.com/_/debian>), with `iproute2`, `python3-venv` and `sudo` from their own
    archives. These follow the release tag, so the test runs on the OS as it is patched today.
- **Pre-authorised actions.** None.
- **Decisions I expect to make without you.**
  1. A lint rule or an action rejects something here: fix the code, not the rule. The one exception
     is the `noqa` under Test playbook.
  2. The container test behaves differently on GitHub's runners: change the test's setup, never what
     it checks.
  3. GitHub Actions turns out to be disabled for the repository: that is a forge setting, so I park
     it for you and finish the rest.

## Current state

Measured on 2026-12-24 with ansible-core 2.21.3 in `ubuntu:24.04` and `debian:13` containers.

- The role applies, and a second run changes nothing.
- `ansible-lint` reports 8 violations: `categories` in the metadata (2 rules), a short module name,
  an unquoted octal mode, two whitespace errors, an unnamed play and a role loaded by path.
- The template reads `ansible_default_ipv4` and `ansible_default_ipv6`. ansible-core 2.21 warns that
  these injected variables are deprecated, and 2.24 stops injecting them by default. Only a real run
  shows this: neither the syntax check nor lint does.
- Without a default IPv4 address the role fails: `object of type 'dict' has no attribute 'address'`.
  A default route over an interface without an address gives the same error, because the fact then
  holds only the interface. IPv6 does not have this case: there the kernel falls back to `::1`, so
  the fact always holds an address.
- The role replaces the whole file and leaves out the IPv6 loopback entries both installers write.
  On Debian, `localhost` then resolves to `127.0.0.1` only, no longer to `::1`.
- `tests/test.yml` loads `../../ansible-role-hosts`. From a checkout with another folder name that
  is a different checkout, so the test passes or fails on the wrong code. Its inventory is
  `localhost`, for which the long and the short host name are the same.
- The README leaves out the `hostname` key that the template needs for every extra host.

## Design

### Entries

`{{ name }}` stands for `inventory_hostname` followed by `inventory_hostname_short`.

| Entry | Written | Today |
|---|---|---|
| `127.0.0.1 localhost` | always | same |
| `127.0.1.1 {{ name }}` | always | same |
| `::1 localhost ip6-localhost ip6-loopback` | except on Ubuntu | missing |
| `::1 ip6-localhost ip6-loopback` | on Ubuntu | missing |
| `fe00::0 ip6-localnet`, `ff00::0 ip6-mcastprefix` | on Ubuntu | missing |
| `ff02::1 ip6-allnodes`, `ff02::2 ip6-allrouters` | always | missing |
| `<default IPv4 address> {{ name }}` | when the host has one | fails without one |
| each of `hosts_ipv4` | always | same |
| `<default IPv6 address> {{ name }}` | when the host has one | same |
| each of `hosts_ipv6` | always | same |

The IPv6 loopback entries are the ones the installers write: `netcfg` 1.197 on Debian 13 and
subiquity's `ubuntu/noble` branch on Ubuntu 24.04. Ubuntu leaves `localhost` off `::1`, so on Ubuntu
`localhost` keeps resolving to IPv4 only. A distribution other than Ubuntu gets Debian's entries.

The template reads `ansible_facts['default_ipv4']`, `ansible_facts['default_ipv6']` and
`ansible_facts['distribution']`. An address line is written when the fact holds an `address`
(`'address' in ansible_facts['default_ipv4']`), each family on its own. For IPv6 this changes
nothing; it is written the same way so that both lines read alike. When facts were never gathered
this test still fails the run, which is right: the role must not drop the line silently.

### Role and metadata

- `tasks/main.yml`: `ansible.builtin.template` and mode `"0644"`. The `configuration` tag stays.
- `meta/main.yml`: `galaxy_tags` replaces `categories`; `min_ansible_version` is `"2.21"`, the only
  version tested; platforms are Ubuntu `noble` and Debian `trixie`. EL and Fedora leave the list
  because nobody tests them; the role does not refuse to run there.
- No `namespace` or `role_name` in the metadata. The role is on Galaxy as `MichaelRigart.hosts`, and
  setting either could move it to another name.
- `defaults/main.yml`: only the missing newline. `hosts_ipv4` and `hosts_ipv6` keep their format.

### Test playbook

`tests/test.yml` loads `{{ playbook_dir }}/..`, which is its own checkout under any folder name.
This needs `# noqa: role-name[path]` on that line. It sets one extra IPv4 host and one extra IPv6
host. `tests/inventory` holds `web1.example.com ansible_connection=local`, so the long and the short
name differ and no entry but the loopback ones names `localhost`. The syntax check and the container
test both use this inventory.

### Lint configuration

`.ansible-lint` sets `profile: production`, `strict: true` and `offline: true`, so a plain
`ansible-lint` does the same locally and in CI. Offline is right because the role needs no
collections. Online, `ansible-lint` also derives a Galaxy namespace from the author's name and
rejects it.

### Container test

- `tests/requirements.txt` holds the two pinned Python packages, for lint and containers alike.
- `tests/Dockerfile` takes the base image as an argument and adds the packages named above and
  Ansible in a virtual environment.
- `tests/apply.sh` runs inside the container with the checkout mounted read-only. For each of the
  five kinds of host in the mandate it changes the container's default routes and applies
  `tests/test.yml` twice. It fails if a run fails, prints `[DEPRECATION WARNING]`, or changes
  anything the second time. It then compares the entries of `/etc/hosts` with the expected ones for
  that OS and that case, ignoring spacing, order, comments and blank lines.
- For the interface without an address it uses a dummy interface. Before it applies the role it
  checks that `ip -4 route get 8.8.8.8` names that interface and no source address. Without that
  check the case could silently become the one with neither address.
- Docker mounts `/etc/hosts` into the container, so Ansible cannot replace it by renaming. The test
  sets `ANSIBLE_UNSAFE_WRITES=1` for this; the role itself does not change.
- Each image needs one container, on a Docker network created with `--ipv6` and with the
  `NET_ADMIN` capability, which lets the script change the container's own routes.

### Workflow

`.github/workflows/ci.yml` runs on `pull_request` with `contents: read`:

- **lint**: installs `tests/requirements.txt` on Python 3.13, then runs the syntax check, which also
  fails on `[DEPRECATION WARNING]` in its output, and `ansible-lint`.
- **apply**: for each of the two images, builds `tests/Dockerfile` and runs the container test.

### README

It documents the `hostname` key, the tested systems and Ansible version, the two behaviour changes,
that the role replaces the whole file, and that cloud-init rewrites the file at every boot where
`manage_etc_hosts` is on (it is off by default). It says how to run the checks, and that
`tests/test.yml` belongs in the container only: elsewhere it rewrites that machine's `/etc/hosts`.

## Rejected

- **Debian's IPv6 entries on both systems.** Simpler, but it changes what `localhost` means on
  existing Ubuntu servers, where some services listen on IPv4 only.
- **Leaving the IPv6 entries out.** Debian's `localhost` stays wrong.
- **Molecule.** A framework and more dependencies for a role with one task.
- **A symlink under `tests/roles/`.** `ansible-lint` follows it in a loop and crashes.
- **A plain role name in the test.** Works only with a roles path set up outside the repository.
- **Managing cloud-init from the role.** A new feature; the README line is enough.

## Kept as is

With a permanent address, Debian's documentation puts that address in place of `127.0.1.1`. The role
writes both. That works, and changing it would alter existing servers without need.

A host with an IPv6 default route but no IPv6 address of its own gets `::1` as its address from
Ansible's facts, and the role writes that, as it does today.

## Risks

- **An existing Debian server gets `::1 localhost` back.** A client that connects to `localhost` may
  try `::1` first and find a service that listens on IPv4 only. This matches a fresh Debian install,
  and the README names it.
- **CI depends on moving parts:** the base images, and the packages that Ansible pulls in unpinned.
  A break shows up as a red PR, not on a server.

## After the merge

Galaxy shows the new metadata only after a re-import with Michael's Galaxy login. The role works
without it.
