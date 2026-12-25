#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
. /etc/os-release
export DEBIAN_FRONTEND=noninteractive ANSIBLE_UNSAFE_WRITES=1

apt-get -qq update
apt-get -qq install -y --no-install-recommends iproute2 python3-venv sudo >/dev/null
python3 -m venv /opt/ansible
/opt/ansible/bin/pip -q install -c requirements.txt ansible-core
export PATH=/opt/ansible/bin:$PATH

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
