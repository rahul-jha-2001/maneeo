# VPS network investigation (2026-12-07)

The production API on the VPS (187.55.162.155, hostname `vpszpsqzzwrt.vps.cloudonfire.com`, provider GTHost/ipbnb, AS63023) has calls that stall for 1 to 5 seconds. This note records what is wrong, how we know, and what is still open. The raw measurements are in [2026-12-07-vps-network-evidence/](2026-12-07-vps-network-evidence/).

## Finding

Some packets the server sends out never arrive. The loss happens in the provider's network, in the first few routers after the server and before traffic reaches Google, AWS, Facebook or Cloudflare. A lost packet costs a fixed wait before it is resent: 1 s for a TCP connection or a DNS query from the containers, 5 s for a DNS query on the host. Those waits are the stalls users see.

A second, separate problem: the server's IP address is registered as located in Frankfurt. Facebook therefore serves it from a European edge, so every WhatsApp API call takes about 1 s even when nothing is lost.

## How we know

| Suspect | Evidence | Verdict |
|---|---|---|
| Our code | Traces: SQL median 30 ms. The call test opens bare connections without any app code, and they stall too. | Ruled out |
| Our server | Interface errors 0; no new drops; kernel UDP errors 0; CPU steal 0–1%. Inbound traffic from two outside networks (home Jio connection, phone) lost 0 of 300 pings. | Ruled out |
| The destinations | Stalls hit Google, AWS (Supabase), Facebook, Sarvam, Cloudflare and Quad9 at similar rates. Separate companies cannot fail together. | Ruled out |
| Provider network | The only part of the route all these calls share is the provider's hops: `10.10.66.1 → 10.10.200.2 → hop 3 (does not answer)`. After that, traffic enters Google's or Cloudflare's network directly. | Very likely |

The stalls are almost exactly 1 s (1006, 1006, 1032, 1035, 1181 ms). That is the retransmit timer: Linux resends an unanswered connection packet after 1 s, and the containers' resolver retries after 1 s (`timeout:1`). A slow service would give random delays, not a fixed 1 s.

## Measurements

### API outbound calls from inside the api container (07:01–07:04 UTC, 40 rounds)

| Service | Median ms | p95 ms | Calls over 1 s | Slowest call, by phase |
|---|---|---|---|---|
| Firebase keys (www.googleapis.com) | 28 | 1027 | 2/40 | dns=1006 |
| Google OAuth2 | 106 | 1093 | 2/40 | dns=1006 |
| Firebase users (identitytoolkit) | 302 | 1293 | 2/40 | tcp=1035 |
| FCM push | 133 | 432 | 1/40 | tcp=1006 |
| Sarvam | 115 | 1144 | 7/40 | tcp=1032 |
| Database (new connection + SELECT 1) | 242 | 1236 | 4/40 | connect=1181 |
| WhatsApp (graph.facebook.com) | 1008 | 2024 | 20/40 | tcp=229 even when nothing is lost (European edge) |

18 of the 240 calls to services other than WhatsApp (about 7%) lost a packet.

### VPS network check (06:36–06:49 UTC)

| Test | Result | Healthy |
|---|---|---|
| Ping provider gateway (187.55.162.1), 300 | 0% loss | 0% |
| Ping 8.8.8.8 / 1.1.1.1 / 9.9.9.9, 300 each | 0.3% / 2.3% / 1.7% loss | 0% |
| DNS lookups to 8.8.8.8 / 1.1.1.1, 200 each | 8 / 2 unanswered | 0 |
| HTTPS to google.com, 100 | 3 took 5 s (DNS retry); the rest about 0.13 s | 0 slow |
| Interface errors / CPU steal | 0 / 0% | 0 / ~0 |

An earlier spot check the same day showed 50% loss to 8.8.8.8 and 10% to 1.1.1.1. The problem varies over time.

### Inbound, toward the VPS (06:19–06:24 UTC)

| From | Result |
|---|---|
| Home computer (Jio), 300 pings | 0% loss |
| Phone, 300 pings | 0% loss |
| 100 requests to api.maneeo.shop/health/ready | 0 failed, average 0.58 s |

The delay spikes seen from the home computer start at its own router (hop 1, worst 297 ms), so they belong to the home connection, not to the VPS.

## Open

- The loss is not pinned to one router: the provider's hop 3 does not answer tests. Only the provider can look inside it.
- We have two snapshots, not a day-long record. A check every 15 minutes for 24 hours would show when the loss peaks.

## Next steps

1. Send a ticket to the provider. Ask them to investigate loss on the outbound path past 10.10.200.2, and to correct the IP's registered location (Frankfurt) to the server's real location.
2. Record the check every 15 minutes for 24 hours, so a quiet period during their check cannot hide the problem.
3. Reduce the impact in the app: reuse connections, cache DNS on the server, and avoid outbound calls on the request path (the Firebase token cache already does this).
4. If the provider cannot fix it, move to AWS Mumbai (ap-south-1), next to the database.

## How to rerun

- `netcheck.sh`: run it on the VPS as root; it takes about 13 minutes and writes `/root/netcheck-<time>.txt`.
- `callcheck.py`: run it inside the api container. It takes about 3 minutes.

  ```
  ssh root@<vps> 'docker exec -i $(docker ps -qf label=com.docker.compose.project=maneeo -f label=com.docker.compose.service=api) python -' < callcheck.py
  ```
