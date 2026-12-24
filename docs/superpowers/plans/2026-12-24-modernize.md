# Modernize ansible-role-hosts Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task, under the `plan-run` skill. Steps use checkbox (`- [ ]`) syntax for tracking.

**Status:** Implemented on 2026-12-24; do not run it again. The one open step is CI on the pull request.

**Goal:** The role writes a correct `/etc/hosts` on Ubuntu 24.04 and Debian 13 under ansible-core
2.21, and CI checks that on every PR.

**Architecture:** A container test applies the real role on both systems and compares the entries of
`/etc/hosts`; it comes first and drives the template changes. Lint and metadata follow, then the
workflow that runs both, and the README.

**Tech Stack:** Ansible, Jinja, Bash, Docker, GitHub Actions.

**Spec:** `docs/superpowers/specs/2026-12-24-modernize-design.md`

## Global Constraints

- Only this repository, on `feat/modernize`. The role gets no dependency; CI and tests get only those
  in the spec's mandate.
- Variables, the `configuration` tag, the `127.0.1.1` line and the Galaxy name do not change.
- No explanatory comments in code. Commit messages are imperative and name no tool.
- The session that runs the plan does all three tasks itself: they are small and build on each other.

## Review Focus

- **Facts were never gathered.** The role fails and leaves the file as it was.
  Pinned by the last case in Task 1.

The five kinds of host are in the mandate and are cases of the test. No other uncovered input was
found: an extra host without `ip`, `fqdn` or `hostname` fails with an error that names the key, as it
does today.

---

### Task 1: A container test, and a template that passes it

**Depends on:** nothing.

**Files:**
- Create: `tests/requirements.txt`, `tests/Dockerfile`, `tests/apply.sh` (executable)
- Modify: `tests/test.yml`, `tests/inventory`, `templates/hosts.j2`

**Interfaces:**
- Produces: an image built from the context `tests/` with the build argument `IMAGE`, which runs
  `/role/tests/apply.sh`, needs the checkout mounted on `/role`, `NET_ADMIN` and an IPv6 network, and
  exits 0 when every case passes. `tests/requirements.txt` pins `ansible-core==2.21.3` and
  `ansible-lint==26.11.1`.

- [x] **Step 1: Write the test**

`tests/inventory`: `web1.example.com ansible_connection=local`

`tests/test.yml`: one play named `Test the hosts role` on `all`, with `hosts_ipv4` holding
`10.0.0.9`, `db1.example.com`, `db1`, `hosts_ipv6` holding `2001:db8::9`, `db2.example.com`, `db2`,
and the role as `"{{ playbook_dir }}/.."  # noqa: role-name[path]` with `become: true`.

`tests/Dockerfile`: `ARG IMAGE`, `FROM ${IMAGE}`; installs `iproute2`, `python3-venv` and `sudo`
without recommended packages; a virtual environment in `/opt/ansible` with `requirements.txt`, first
on `PATH`; `CMD ["/role/tests/apply.sh"]`.

`tests/apply.sh`:

```bash
#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
. /etc/os-release
export ANSIBLE_UNSAFE_WRITES=1

play() {
  ansible-playbook -i inventory test.yml >/tmp/play.log 2>&1 || { cat /tmp/play.log; return 1; }
  if grep -F '[DEPRECATION WARNING]' /tmp/play.log; then return 1; fi
}

expected() {
  echo '127.0.0.1 localhost'
  echo '127.0.1.1 web1.example.com web1'
  if [ "$ID" = ubuntu ]; then
    echo '::1 ip6-localhost ip6-loopback'
    echo 'fe00::0 ip6-localnet'
    echo 'ff00::0 ip6-mcastprefix'
  else
    echo '::1 localhost ip6-localhost ip6-loopback'
  fi
  echo 'ff02::1 ip6-allnodes'
  echo 'ff02::2 ip6-allrouters'
  echo '10.0.0.9 db1.example.com db1'
  echo '2001:db8::9 db2.example.com db2'
  for address in "$@"; do echo "$address web1.example.com web1"; done
}

check() {
  echo "$PRETTY_NAME: $1"
  shift
  play
  diff <(expected "$@" | sort) <(awk '{ sub(/#.*/, "") } NF { $1 = $1; print }' /etc/hosts | sort)
  play
  grep -q 'changed=0 ' /tmp/play.log || { cat /tmp/play.log; return 1; }
}

source_address() { ip -o route get "$1" | sed -n 's/.* src \([^ ]*\).*/\1/p'; }

ipv4=$(source_address 8.8.8.8)
ipv6=$(source_address 2404:6800:400a:800::1012)
read -ra ipv6_route <<<"$(ip -6 route show default)"
[ -n "$ipv4" ]
[ -n "$ipv6" ]

check 'both default addresses' "$ipv4" "$ipv6"

ip -6 route del default
check 'only IPv4' "$ipv4"

ip -6 route add "${ipv6_route[@]}"
ip -4 route del default
check 'only IPv6' "$ipv6"

ip -6 route del default
check 'no default address'

ip link add noaddress type dummy
ip link set noaddress up
ip -4 address flush dev eth0
ip -4 route add default dev noaddress
ip route get 8.8.8.8 | grep 'dev noaddress'
[ -z "$(source_address 8.8.8.8)" ]
check 'an IPv4 route over an interface without an address'

echo "$PRETTY_NAME: facts not gathered"
echo '192.0.2.1 unchanged' >/etc/hosts
if ANSIBLE_GATHERING=explicit ansible-playbook -i inventory test.yml >/tmp/play.log 2>&1; then
  cat /tmp/play.log
  exit 1
fi
[ "$(cat /etc/hosts)" = '192.0.2.1 unchanged' ]
```

- [x] **Step 2: See it fail on today's template**

Create the network once with `docker network create --ipv6 hosts-test`. For `debian:13` and
`ubuntu:24.04`, side by side:

```
docker build --build-arg IMAGE=debian:13 --tag hosts-test:debian tests
docker run --rm --cap-add NET_ADMIN --network hosts-test --volume "$PWD:/role:ro" hosts-test:debian
```

Expected: both exit 1 in the first case, on `[DEPRECATION WARNING]: INJECT_FACTS_AS_VARS`.

- [x] **Step 3: Change `templates/hosts.j2`**

Write the entries of the spec's Entries table: the loopback lines first, then the IPv4 lines, then
the IPv6 lines. The Ubuntu lines depend on `ansible_facts['distribution'] == 'Ubuntu'`, the two
address lines on `'address' in ansible_facts['default_ipv4']` and
`'address' in ansible_facts['default_ipv6']`.

- [x] **Step 4: See it pass**

Run both containers again. Expected: exit 0, with all six cases named for each system.

- [x] **Step 5: Check that the test can fail**

In a scratch copy, one at a time, each must make a container exit 1: the IPv4 guard as plain
`{% if ansible_facts['default_ipv4'] %}`; both address lines under one condition that needs both
addresses; Debian's `::1` line on Ubuntu; `inventory_hostname` in place of
`inventory_hostname_short`.

- [x] **Step 6: Lint the script and commit**

`shellcheck -e SC1091 tests/apply.sh` prints nothing. Commit as `Write correct entries on current
Debian and Ubuntu`, with the trailer
`Bug-introduced-by: 52b17b2f457139cfcf91973fa136d554221314d9`: the first commit left out the IPv6
loopback entries and assumed a default IPv4 address.

### Task 2: Pass lint, with metadata for the tested systems

**Depends on:** Task 1 (its `tests/test.yml` is linted too).

**Files:**
- Create: `.ansible-lint`
- Modify: `tasks/main.yml`, `meta/main.yml`, `defaults/main.yml`

**Interfaces:**
- Consumes: `tests/requirements.txt` from Task 1.
- Produces: a plain `ansible-lint` that exits 0 in the checkout.

- [x] **Step 1: Write `.ansible-lint`** with `profile: production`, `strict: true`, `offline: true`.

- [x] **Step 2: See it fail**

Run `ansible-lint` from an environment with `tests/requirements.txt`. Expected: 6 failures, in
`defaults/main.yml`, `meta/main.yml` and `tasks/main.yml`.

- [x] **Step 3: Fix the three files**

`tasks/main.yml`: `ansible.builtin.template`, `mode: "0644"`. `defaults/main.yml`: a newline at the
end. `meta/main.yml`: `min_ansible_version: "2.21"`; platforms Ubuntu `noble` and Debian `trixie`;
`galaxy_tags: [system]` in place of `categories`, as a block list; no blank line at the end; no
`namespace` or `role_name`.

- [x] **Step 4: See it pass**

`ansible-lint` exits 0. `ansible-playbook -i tests/inventory tests/test.yml --syntax-check` exits 0
and prints no `[DEPRECATION WARNING]`. Both containers of Task 1 still exit 0.

- [x] **Step 5: Commit** as `Pass ansible-lint and list the tested systems`.

### Task 3: Run the checks on every PR, and document the role

**Depends on:** Task 1 (the image and its arguments), Task 2 (a clean `ansible-lint`).

**Files:**
- Create: `.github/workflows/ci.yml`
- Modify: `README.md`

- [x] **Step 1: Write the workflow**

```yaml
---
name: CI

on:
  pull_request:

permissions:
  contents: read

jobs:
  lint:
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          persist-credentials: false
      - uses: actions/setup-python@6d4fd22b20465ccc0f7354476588e8df7c9ca0e0 # v7.1.0
        with:
          python-version: "3.13"
      - run: pip install --requirement tests/requirements.txt
      - name: Check the syntax
        shell: bash
        run: |
          ansible-playbook -i tests/inventory tests/test.yml --syntax-check 2>&1 | tee "$RUNNER_TEMP/syntax.log"
          ! grep -F '[DEPRECATION WARNING]' "$RUNNER_TEMP/syntax.log"
      - run: ansible-lint

  apply:
    runs-on: ubuntu-24.04
    strategy:
      fail-fast: false
      matrix:
        image: ["debian:13", "ubuntu:24.04"]
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          persist-credentials: false
      - run: docker network create --ipv6 hosts-test
      - run: docker build --build-arg IMAGE=${{ matrix.image }} --tag hosts-test tests
      - run: docker run --rm --cap-add NET_ADMIN --network hosts-test --volume "$PWD:/role:ro" hosts-test
```

- [x] **Step 2: Check it locally**

`ansible-lint` still exits 0 with the workflow in place. Run the syntax step's two lines with
`bash --noprofile --norc -eo pipefail` in a scratch copy, with `RUNNER_TEMP` set to a writable
scratch directory: exit 0 as it is, and exit 1 after a task
with `action: {module: ansible.builtin.debug}` is added to `tasks/main.yml`, a mapping that
ansible-core 2.21 still accepts with a deprecation warning.

- [x] **Step 3: Update `README.md`**

Keep its sections. Requirements: ansible-core 2.21 or later, facts gathered; tested on Ubuntu 24.04
and Debian 13. Role variables: both lists with their three keys `ip`, `fqdn` and `hostname`, as an
example that works. Behaviour: the role replaces the whole file; it writes the IPv6 loopback lines
of the OS's own installer, so on Debian `localhost` resolves to `::1` again; it leaves out the line
for a default address that the host does not have; cloud-init rewrites the file at every boot where
`manage_etc_hosts` is on, which is off by default. Development: the commands of Tasks 1 and 2, and
that `tests/test.yml` belongs in the container only, because elsewhere it rewrites that machine's
`/etc/hosts`.

- [x] **Step 4: Commit** the workflow as `Check every pull request` and the README as `Document the
  tested systems and the changed entries`.

- [ ] **Step 5: See it run**

After the PR is open, its `lint` job and both `apply` jobs are green.
