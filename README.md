Ansible Hosts Role
==================

An ansible role for configuring the /etc/hosts file. It will automatically set your default ipv4 and ipv6 address using the inventory_hostname and inventory_hostname_short variables.
All extra hosts need to be listed in the variables below.

Requirements
------------

- ansible-core 2.21 or later
- Gathered facts: without them the role fails

The role is tested on Ubuntu 24.04 and Debian 13.

Role Variables
--------------

Both lists are empty by default. Every host needs all three keys.

```yaml
hosts_ipv4:
  - ip: 10.0.0.9
    fqdn: db1.example.com
    hostname: db1
hosts_ipv6:
  - ip: 2001:db8::9
    fqdn: db1.example.com
    hostname: db1
```

Behaviour
---------

- The role replaces the whole file.
- On Ubuntu it writes the IPv6 loopback entries that Ubuntu's installer writes, and on every other system Debian's. Earlier versions removed them. Outside Ubuntu, `localhost` therefore resolves to `::1` again as well as to `127.0.0.1`, so a client may try `::1` first and miss a service that listens on IPv4 only. On Ubuntu it stays `127.0.0.1` only.
- It writes a line for each default address that Ansible's facts report, and leaves it out when there is none. Earlier versions failed on a host without a default ipv4 address. For a host with an ipv6 route but no global ipv6 address, the facts report its link-local address or `::1`.
- Where cloud-init has `manage_etc_hosts` turned on, it rewrites the file at every boot. It is off by default.

Example Playbook
----------------

```yaml
- hosts: servers
  roles:
     - { role: MichaelRigart.hosts, become: true }
```

Development
-----------

Every pull request runs these checks:

```sh
pip install --requirement tests/requirements.txt
ansible-playbook -i tests/inventory tests/test.yml --syntax-check
ansible-lint

docker network create --ipv6 hosts-test
docker build --build-arg IMAGE=debian:13 --tag hosts-test tests
docker run --rm --cap-add NET_ADMIN --network hosts-test --volume "$PWD:/role:ro" hosts-test
```

The last two commands are repeated for `ubuntu:24.04`. Apply `tests/test.yml` in the container only: anywhere else it rewrites that machine's own /etc/hosts.

License
-------

GPLv3

Author Information
------------------

Michaël Rigart <michael@netronix.be>
