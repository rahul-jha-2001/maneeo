#!/usr/bin/env bash
# Network evidence for the VPS provider. Runs ~10 minutes, read-only apart from
# installing mtr/dig/curl. Raw output: /root/netcheck-<UTC time>.txt; summary at the end.
set -u
OUT="/root/netcheck-$(date -u +%Y%m%dT%H%M%SZ).txt"
exec > >(tee "$OUT") 2>&1

DB_HOST=aws-0-ap-south-1.pooler.supabase.com
START="$(date -u)"
section() { printf '\n===== %s  [%s UTC] =====\n' "$1" "$(date -u +%H:%M:%S)"; }

export DEBIAN_FRONTEND=noninteractive
command -v mtr >/dev/null && command -v dig >/dev/null && command -v curl >/dev/null ||
  { apt-get update -qq && apt-get install -y -qq mtr-tiny dnsutils curl >/dev/null; }

section "Host"
date -u; hostname
echo "public IP: $(curl -4 -s -m 5 https://api.ipify.org)"
uname -r; uptime
GW=$(ip -4 route show default | awk '{print $3; exit}')
IFACE=$(ip -4 route show default | awk '{print $5; exit}')
echo "default gateway: $GW via $IFACE"
cat /etc/resolv.conf | grep -v '^#'

section "Interface counters (before)"
ip -s link show "$IFACE"
section "Kernel UDP/TCP counters (before)"
nstat -az 2>/dev/null | grep -E "UdpInErrors|UdpRcvbufErrors|UdpSndbufErrors|TcpRetransSegs|TcpOutSegs|TcpExtTCPTimeouts|TcpExtTCPLostRetransmit" || grep -E "^(Udp|Tcp):" /proc/net/snmp

section "CPU steal (a busy host node also delays traffic) - vmstat 1 10, column st"
vmstat 1 10

section "Ping: gateway, 8.8.8.8, 1.1.1.1, 9.9.9.9 (300 each, 0.2 s apart, in parallel)"
pids=()
for t in "$GW" 8.8.8.8 1.1.1.1 9.9.9.9; do
  ( ping -n -c 300 -i 0.2 -W 2 "$t" > "/tmp/ping-$t.txt" 2>&1 ) &
  pids+=($!)
done
wait "${pids[@]}"   # plain "wait" would also wait for the tee above, forever
for t in "$GW" 8.8.8.8 1.1.1.1 9.9.9.9; do echo "-- $t"; tail -2 "/tmp/ping-$t.txt"; done

section "MTR (200 cycles each): loss at every hop"
for t in 8.8.8.8 1.1.1.1 "$DB_HOST" oauth2.googleapis.com; do
  echo "-- $t"; mtr -rwzbc 200 -i 0.5 "$t"
done

section "DNS: 200 lookups each against 8.8.8.8 and 1.1.1.1 (one try, 2 s limit)"
for r in 8.8.8.8 1.1.1.1; do
  : > "/tmp/dns-$r.txt"
  for i in $(seq 200); do
    s=$(date +%s%N)
    if dig @"$r" +tries=1 +time=2 +short "$DB_HOST" A >/dev/null 2>&1; then st=ok; else st=FAIL; fi
    echo "$(( ($(date +%s%N)-s)/1000000 )) $st" >> "/tmp/dns-$r.txt"
    sleep 0.2
  done
done

section "HTTPS: 100 requests to https://www.google.com/generate_204"
: > /tmp/https.txt
for i in $(seq 100); do
  curl -4 -s -o /dev/null -m 20 -w "%{time_connect} %{time_appconnect} %{time_total} %{http_code}\n" \
    https://www.google.com/generate_204 >> /tmp/https.txt || echo "20 20 20 000" >> /tmp/https.txt
  sleep 0.5
done
cat /tmp/https.txt

section "Interface counters (after)"
ip -s link show "$IFACE"
section "Kernel UDP/TCP counters (after)"
nstat -az 2>/dev/null | grep -E "UdpInErrors|UdpRcvbufErrors|UdpSndbufErrors|TcpRetransSegs|TcpOutSegs|TcpExtTCPTimeouts|TcpExtTCPLostRetransmit" || grep -E "^(Udp|Tcp):" /proc/net/snmp

section "SUMMARY"
echo "time window: $START  ->  $(date -u)"
for t in "$GW" 8.8.8.8 1.1.1.1 9.9.9.9; do
  printf 'ping %-16s %s\n' "$t" "$(grep -o '[0-9.]*% packet loss' "/tmp/ping-$t.txt")"
done
for r in 8.8.8.8 1.1.1.1; do
  awk -v r="$r" '{n++; if($2=="FAIL")f++; else if($1>500)s++} END{printf "dns  %-16s %d lookups, %d failed (no answer in 2 s), %d slower than 500 ms\n", r, n, f+0, s+0}' "/tmp/dns-$r.txt"
done
awk '{n++; if($4!="204")f++; if($1>1)c++; if($3>2)t++} END{printf "https google       %d requests, %d failed, %d with TCP connect > 1 s, %d slower than 2 s total\n", n, f+0, c+0, t+0}' /tmp/https.txt
vmstat 1 5 | awk 'NR==2{for(i=1;i<=NF;i++) if($i=="st") c=i} NR>3 && c{s+=$c; n++} END{printf "cpu steal          %.1f%% average over 5 s (time the host node gives our CPU to others)\n", s/n}' 
echo "raw report saved to: $OUT"
