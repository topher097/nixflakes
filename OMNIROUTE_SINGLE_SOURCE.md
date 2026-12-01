# OmniRoute single-source gateway

One host runs the OmniRoute service (**pgi-desktop**). Every other machine talks
to it over Tailscale. Done in commit `feat(omniroute): package gateway and wire
models into opencode` + the follow-up host change.

## Config layout

| File | Change |
| --- | --- |
| `hosts/pgi-desktop/default.nix` | imports `modules/apps/omniroute` — this host runs the service |
| `modules/apps/default.nix` | omniroute no longer imported on every host |
| `modules/apps/omniroute/default.nix` | gateway module; `networking.firewall.trustedInterfaces = [ "tailscale0" ]` is the tailnet gate (server already binds `0.0.0.0`) |
| `modules/core/tools/llm-agents/opencode.json` | `provider.omniroute.options.baseURL` → `http://pgi-desktop.tail8dc3e.ts.net:20128/v1` |
| `modules/core/tools/llm-agents/update_omniroute_models.sh` | default `OMNIROUTE_BASE_URL` → same host |

The Nix config only provisions the **service**. Settings, provider credentials
and API keys are NOT declarative — they live in `/var/lib/omniroute`
(systemd StateDirectory) on the gateway host:

- `storage.sqlite` — providers, credentials, combos, settings, dashboard password
- `.env` — `STORAGE_ENCRYPTION_KEY`, the AES key that encrypts `storage.sqlite`
  at rest. Losing it loses every stored credential, quietly.
- The server binds `0.0.0.0` by default; the `trustedInterfaces` firewall line
  keeps LAN/WAN closed. Dashboard and `/v1` have no API-key auth by default
  (`REQUIRE_API_KEY=false`) — do **not** open 20128 on any other interface.

## Migrating the state dir (move from topher-laptop to pgi-desktop)

Moving only `.env` is not enough — it holds the key, but the credentials
themselves live encrypted in `storage.sqlite`. Move the whole dir in one shot.
Raw-copying the running DB drops the WAL, so stop the service first (clean stop
checkpoints the WAL).

**0. Deploy the service to pgi-desktop** (fresh first-boot state gets created,
we overwrite it next):

```bash
# on pgi-desktop
sudo env NIXPKGS_ALLOW_UNFREE=1 nixos-rebuild switch --impure \
  --flake ~/nixflakes#pgi-desktop
```

`--impure` is needed because `modules/core/power` reads `/sys/class/power_supply`
at eval; `NIXPKGS_ALLOW_UNFREE=1` because the `tophvim` input pulls the unfree
`wezterm.nvim` plugin through an inner nixpkgs instance that ignores the host's
`allowUnfree` config.

**1. Package state on topher-laptop** (source):

```bash
sudo systemctl stop omniroute                       # clean stop checkpoints the WAL
sudo tar -C /var/lib/private/omniroute -czf /tmp/omniroute-state.tgz .
sudo chown topher /tmp/omniroute-state.tgz
tailscale file cp /tmp/omniroute-state.tgz pgi-desktop:   # Taildrop transfer
```

**2. Restore on pgi-desktop:**

```bash
tailscale file get /tmp/                            # move Taildrop staging → /tmp
sudo systemctl stop omniroute                       # stop the fresh first-boot instance
sudo rm -rf /var/lib/private/omniroute/*            # drop first-boot state (has a new key)
sudo tar -xzf /tmp/omniroute-state.tgz -C /var/lib/private/omniroute
sudo chown -R nobody:nogroup /var/lib/private/omniroute
sudo systemctl start omniroute
```

Ownership `nobody:nogroup` matches the DynamicUser identity of
`omniroute.service` (deterministic per unit name, identical on both machines).

**3. Verify from topher-laptop:**

`/v1/models` (and the model-list refresh script) requires the dashboard
`apiKeySecret` as Bearer; anonymous `/v1/models` returns 401 — that is the
correct behavior with this DB (it also held on the old local gateway and the
per-machine fallback seeds). Verify inference instead, which is anonymous:

```bash
curl -sS -X POST http://pgi-desktop.tail8dc3e.ts.net:20128/v1/chat/completions \
  -H 'Content-Type: application/json' \
  -d '{"model":"glm-flash","messages":[{"role":"user","content":"reply with just: ok"}],"max_tokens":5}'
```

Any non-401 response proves the migrated state, combos and provider routing
work (a provider-side error such as a 402/balance message still proves routing).

**4. Switch topher-laptop to client mode** (only after step 3 succeeds — the
local state dir is your rollback until here):

```bash
sudo nixos-rebuild switch --flake .#topher-laptop
sudo rm -rf /var/lib/private/omniroute /var/lib/omniroute
```

Alternative transfer if you have sshd access instead of Taildrop:

```bash
sudo tar -C /var/lib/private/omniroute -czf - . | ssh topher@pgi-desktop 'cat > /tmp/omniroute-state.tgz'
```

## Rollback

Before step 4, everything on topher-laptop is untouched: re-enable
`services.omniroute` there (re-add `./omniroute` to `modules/apps/default.nix`),
rebuild, and point `opencode.json` back at `http://localhost:20128/v1`.

## Local fallback (per-machine)

Every machine gets the `omniroute` package plus an on-demand
`omniroute-fallback.service` (localhost-only, port 20128, state at
`/var/lib/omniroute-fallback`) via `modules/apps/omniroute-fallback`.

The `just omniroute-fallback <host>` recipe runs after every rebuild
(wired into `switch`, `test`, `wsl-switch`, `wsl-test`):

1. Any HTTP response from `pgi-desktop.tail8dc3e.ts.net:20128` (including
   401) counts as "remote up" → local fallback is stopped, opencode.json
   restored if it was swapped.
2. Connection failure → start `omniroute-fallback.service`, wait for it to
   answer, then re-target the `~/.config/opencode/opencode.json` **symlink**
   at a localhost copy (`~/.cache/opencode/omniroute-fallback/opencode.json`).
   The original store target is saved to `opencode.json.target`.
3. `pgi-desktop` itself skips the recipe (it is the gateway).

State converges at the next rebuild: the `pre-rebuild` recipe (a dependency
of `switch`/`test`) first relinks opencode.json to the current home-manager
generation's store path — home-manager refuses to clobber the fallback
symlink (it points at ~/.cache, not the store), which used to fail the whole
`home-manager-topher.service` activation — then activation recreates the
managed symlink, and the recipe re-evaluates after it. Re-running the recipe
manually (`just omniroute-fallback <host>`) switches back without a rebuild.

Limitations of the fallback instance:

- Seeded once per machine, then frozen: topher-laptop's fallback dir
  (`/var/lib/omniroute-fallback`) was seeded on 2026-11-29 from this
  machine's pre-single-source gateway state (`storage.sqlite` + `.env` +
  `oauth/`, uid/gid 240). It carries the API keys, combos (glm-flash
  included) and dashboard password **as of that snapshot** — changes made in
  the gateway afterwards do not propagate; reseed manually (copy the three
  files again) to refresh. Other machines start fresh: seed them from
  pgi-desktop the same way if full offline service is needed.
  Seed target is `/var/lib/omniroute-fallback`, NOT `/var/lib/private/…`:
  the unit runs a static `User=` (not DynamicUser), so systemd creates no
  `/var/lib/private/…` indirection. A seed placed under `private/…` is never
  seen by the service — it starts on an empty state, generates a fresh
  `STORAGE_ENCRYPTION_KEY`, and every stored combo (e.g. `glm-flash`)
  disappears from `/v1` while the seeded DB sits untouched next to it.
- The service user is a static system user (`omniroute-fallback`, uid/gid
  240) instead of DynamicUser so seeded ownership is deterministic.
- When the remote comes back mid-session, the local instance keeps serving
  until the next rebuild or a manual recipe re-run.

## Performance over the tailnet (measured 2026-11-26)

`tailscale ping pgi-desktop` → direct path, RTT ≈ **128–152 ms** (not same-LAN;
both machines are on separate networks).

- **Added latency:** ~130 ms per request round trip (connection setup +
  first byte). Invisible next to LLM generation, which runs seconds.
- **Throughput:** not throttled. Streaming tokens are provider-limited
  (tens of tokens/sec ≈ KB/s); WireGuard overhead is negligible at that rate.
- **Large contexts:** a 400k-token prompt ≈ 1–2 MB upload. On broadband
  upstreams that adds ~1–2 s worst case to big first prompts only.
- **Egress IP change:** topher-laptop used a Mullvad exit node for internet;
  OmniRoute's upstream provider calls now leave from pgi-desktop's ISP IP
  (68.70.141.83). Matters only if a provider rate-limits or geo-blocks by IP.
- **Availability:** pgi-desktop asleep/shut = no gateway. Disable sleep on it,
  or accept the outage. `Restart=on-failure` already covers crashes.
