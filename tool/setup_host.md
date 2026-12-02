# Starting a Host the phone can reach

English | [中文](setup_host.zh.md)

The GUI the desktop app opens listens on `127.0.0.1` only, which a phone cannot
reach. A phone-visible Host needs three deliberate changes.

## 1. Bind a concrete LAN address

```sh
dsh --profile web --no-open --host 10.13.146.32 --port 3080
```

`--host` takes one concrete local address literal. Wildcards (`0.0.0.0`, `::`)
are rejected at load, so "listen everywhere" is not available — name the
interface you actually intend to serve.

Find it with:

```sh
ipconfig getifaddr en0      # Wi-Fi
ipconfig getifaddr en1      # sometimes Ethernet/Thunderbolt
```

## 2. Name that authority as trusted

```sh
dsh --profile web --no-open --host 10.13.146.32 --port 3080 \
    --trusted-host 10.13.146.32:3080
```

A Host answers **403** for any request whose `Host` header is neither loopback,
nor its own bind literal, nor a declared `trustedHosts` entry. Behind a VPN the
phone usually dials a name that is none of those, so the flag is mandatory
whenever the two sides disagree.

The 403 is the single most misread failure in this system: it looks like an
auth problem but no credential is even considered.

## 3. Use TLS if the network is not trusted

Plain HTTP cannot mark the session cookie `Secure`, so both the launch token and
the cookie travel in the clear. Acceptable on a home LAN; not over a VPN exit or
public Wi-Fi.

```sh
dsh --profile web --no-open --host 10.13.146.32 --port 3080 \
    --trusted-host 10.13.146.32:3080 \
    --tls-cert /path/fullchain.pem --tls-key /path/key.pem
```

Both flags are one setting; supplying one is a usage error, and unreadable or
mismatched material fails startup rather than falling back to HTTP.

## Reaching the Host from another subnet (IPv6)

`--host` takes one **IPv6 literal** as well as IPv4 — pass it bare, without
brackets:

```sh
dsh --profile web --no-open --host fd00::2 --port 3080 \
    --trusted-host "[fd00::2]:3080"
```

Note the asymmetry, which is not a typo: `--host` is a bind address and takes the
bare literal, while `--trusted-host` is an authority and takes the **bracketed**
form. A bare IPv6 entry stops the Host at load with
`is not a bare host[:port] authority`.

The URL it prints is bracketed, and that bracketed authority is what the session
cookie is signed over:

```
dsh web: http://[fd00::2]:3080/?token=...
```

Find an address to bind:

```sh
ifconfig | grep inet6          # ignore ::1 and fe80:: for this purpose
```

### What IPv6 does and does not fix

It removes **NAT**, not **routing**. Two hosts on different IPv4 subnets usually
fail because one side is behind NAT or has no route; IPv6 helps only when both
ends actually hold routable addresses. Three kinds exist, and only two are usable
from a phone:

| Address kind | Range | Usable from the phone? |
|---|---|---|
| Link-local | `fe80::/10` | **No.** It never leaves one link, and the zone id (`%en0`) is meaningless on another device. The app rejects it at pairing time instead of timing out. |
| ULA | `fd00::/8` | Yes, if the same site routes it — typical for a VPN or a home router with IPv6 enabled. |
| Global | `2001:…` | Yes, subject to the firewall in between. |

If both machines are on the same VPN, the ULA is usually the right choice: it does
not change when the network does, and nothing has to be exposed to the internet.

### Firewall

macOS blocks incoming connections per application. If the Host answers on the
machine itself but the phone times out, check System Settings → Network →
Firewall before suspecting the address.

## Pairing

The startup line carries a one-time token:

```
dsh web: http://10.13.146.32:3080/?token=...
```

Paste that whole line into the app. The token is printed once and is never
placed in the model's context; there is no long-lived pairing code, so a lost
token means restarting the Host.

## Verifying from the Mac before involving a phone

```sh
# Should answer 302 with a Set-Cookie, not 403/401.
curl -i "http://10.13.146.32:3080/connect?token=<token>&interactions=answer"
```

A 403 here means the trust fence, not the token. Fix `--trusted-host` first.

## Cookies expire, and there is no logout

The session cookie lasts 30 days by default. Harness has no logout endpoint:
revoking means deleting the credential record and restarting the Host. The app
should therefore treat expiry as "pair again", not "log out".
