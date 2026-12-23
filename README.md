# Termux Anon Setup — S26+ Ultra

Full Tor anonymization setup for Termux: **Tor + Orbot + MAC spoofing + DNS hardening + leak protection**, all in one script.

## Run it (single command in Termux)

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/russlle2/termux-anon-setup/main/phone-anon.sh)
```

Or download-then-run (same thing, in one paste):

```bash
curl -fsSL https://raw.githubusercontent.com/russlle2/termux-anon-setup/main/phone-anon.sh -o phone-anon.sh && bash phone-anon.sh
```

## What it does

1. **Pre-flight** — Termux/arch/root/network/IP/DNS checks
2. **Menu** — full install, Tor+Orbot, Tor only, MAC only, DNS only, leak test only, uninstall
3. **Phase 1** — `pkg update/upgrade` + dependencies (tor, socks5, proxychains-ng, torsocks, privoxy, macchanger, dnsutils, nmap, resolvectl, termux-api, lynx…)
4. **Phase 2** — hardened `torrc` (loopback-only SOCKS 9050/9150, DNSPort 5353, SafeLogging, guard lifetime, cookie auth, control port)
5. **Phase 3** — Orbot (pkg or F-Droid) + wake lock + storage
6. **Phase 4** — `mac-spoof random|aa:bb:…|restore` (root + non-root methods)
7. **Phase 5** — DNS through Tor (resolvectl port-aware resolv.conf), proxychains, torsocks, privoxy configs
8. **Phase 6** — `dns-leak-test` (9 tests: process, SOCKS, DNS port, IP diff, resolver, proxychains, bootstrap, MAC bit, manual URLs)
9. **Phase 7** — `tor-start`, `tor-stop`, `tor-status`, `tor-killswitch`, `tcurl`, `tnmap`, `tdig`, `onion-search`

## Requirements

- Termux from **F-Droid** (not Play Store)
- Internet
- Root (Magisk/TSU) optional — enables MAC spoofing, resolv.conf lock, killswitch

## Uninstall

Re-run and pick option **7**.
