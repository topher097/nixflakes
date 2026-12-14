user := file_stem(home_directory())

# Own the current directory as the logged in user
own:
    sudo chown -R {{ user }} .

# Set the remote URL for the git repository, useful if the repository is moved to a different location
set-remote:
    git remote set-url origin git@github.com:topher097/nixflakes.git

# Latest GitHub release tag for a repo, via gh api (authenticated, 5000/hr)
# with fallback to unauthenticated curl (60/hr) plus a warning when gh is
# not logged in. Every update recipe goes through this so rate limits are
# centralized here.
gh-tag repo:
    #!/usr/bin/env bash
    set -euo pipefail
    if gh auth status >/dev/null 2>&1; then
        gh api "repos/{{repo}}/releases/latest" --jq .tag_name
    else
        echo "WARNING: gh not authenticated; using unauthenticated GitHub API (60/hr) — run 'gh auth login' + 'just gh-token-sync'" >&2
        curl -fsS "https://api.github.com/repos/{{repo}}/releases/latest" | jq -r .tag_name
    fi

# Sync the gh CLI token into nix access-tokens for the current user and
# root, so `nix flake update` / `nixos-rebuild` (which run as root and
# resolve ~92 flake input HEADs via the GitHub API) use the authenticated
# 5000/hr limit instead of the unauthenticated 60/hr one. Re-run after
# `gh auth login` or token refresh. Soft-fails when gh is not logged in.
gh-token-sync:
    #!/usr/bin/env bash
    set -euo pipefail
    if ! gh auth status >/dev/null 2>&1; then
        echo "WARNING: gh not authenticated; nix keeps the unauthenticated GitHub API limit (60/hr). Run 'gh auth login' then 'just gh-token-sync'" >&2
        exit 0
    fi
    line="access-tokens = github.com=$(gh auth token)"
    for target in "$HOME" /root; do
        dir="$target/.config/nix"
        sudo mkdir -p "$dir"
        { sudo grep -v '^access-tokens' "$dir/nix.conf" 2>/dev/null || true; printf '%s\n' "$line"; } | sudo tee "$dir/nix.conf" >/dev/null
        sudo chmod 600 "$dir/nix.conf"
        sudo chown "$(stat -c '%U' "$target")" "$dir/nix.conf"
        echo "gh-token-sync: $dir/nix.conf updated"
    done

# Reload the waybar with config and style file from repo
waybar:
    bash sh/launch_waybar.sh --config ./modules/hyprland/waybar/config.jsonc --style ./modules/hyprland/waybar/style.css

# Weather
weather:
    bash modules/hyprland/waybar/scripts/waybar-wttr.sh

# Home Manager refuses to clobber ~/.config/opencode/opencode.json when
# omniroute-fallback relinked it to a ~/.cache variant (non-store target),
# which failed the whole rebuild. Drop the relink first; HM recreates the
# managed symlink during activation, and omniroute-fallback re-evaluates after.
pre-rebuild:
    #!/usr/bin/env bash
    set -euo pipefail
    cfg="$HOME/.config/opencode/opencode.json"
    if [ -L "$cfg" ]; then
        case "$(readlink "$cfg")" in
            /nix/store/*) exit 0 ;;
            *) ;;
        esac
        # Relink to the current HM generation's file (same lookup the
        # omniroute-fallback recipe uses); HM treats that path as its own,
        # so activation proceeds. No rebuild between here and activation,
        # so opencode.json also stays a valid config in the meantime.
        gen_dir="$(dirname "$(readlink "$HOME/.config/opencode/AGENTS.md" 2>/dev/null || true)")"
        case "$gen_dir" in
            /nix/store/*) ln -sf "$gen_dir/opencode.json" "$cfg" ;;
            *) rm -f "$cfg" ;;
        esac
    fi

# Reload Hyprland and relaunch waybar after a rebuild. Safeguard: fails
# soft when no Hyprland session is live (WSL/ssh/headless) or when the
# shell ran without the session env (herdr/opencode panes) — detect the
# running instance via XDG_RUNTIME_DIR and export its signature so
# hyprctl still works from there.
desktop-reload:
    #!/usr/bin/env bash
    set -euo pipefail
    if ! command -v hyprctl >/dev/null; then
        echo "hyprctl not found; skipping desktop reload"
        exit 0
    fi
    if [ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] && [ -n "${XDG_RUNTIME_DIR:-}" ]; then
        sig="$(ls -1 "$XDG_RUNTIME_DIR/hypr" 2>/dev/null | grep -v '\.lock' | head -n1 || true)"
        if [ -n "$sig" ]; then
            export HYPRLAND_INSTANCE_SIGNATURE="$sig"
            export HYPRLAND_RUNTIME_DIR="$XDG_RUNTIME_DIR/hypr/$sig"
        fi
    fi
    if [ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
        echo "no running Hyprland session; skipping desktop reload"
        exit 0
    fi
    if ! hyprctl reload; then
        echo "WARNING: hyprctl reload failed" >&2
    fi
    # Only relaunch waybar when a display is reachable: the launch script
    # pkill's running bars, so calling it headless kills the session's bar.
    if [ -n "${WAYLAND_DISPLAY:-}" ] || [ -n "${DISPLAY:-}" ]; then
        bash sh/launch_waybar.sh
    else
        echo "no display in this shell; waybar not relaunched (run 'just waybar' in your session)"
    fi

# NixOS flake test
test name: pre-rebuild
    NIXPKGS_ALLOW_UNFREE=1 NIXOS_NO_CHECK=1 nixos-rebuild test --flake .#{{name}} --show-trace --impure --sudo
    just omniroute-fallback {{name}}
    just desktop-reload

# NixOS flake
switch name: pre-rebuild
    NIXPKGS_ALLOW_UNFREE=1 NIXOS_NO_CHECK=1 nixos-rebuild switch --flake .#{{name}} --show-trace --impure --sudo
    just omniroute-fallback {{name}}
    just desktop-reload

# NixOS flake build (without switching or adding to GRUB menu)
build name:
    NIXPKGS_ALLOW_UNFREE=1 nixos-rebuild build --flake .#{{name}} --show-trace --impure
    just desktop-reload

# Use the custom ranger preview composite of media files
preview-composite $filepath:
    python3 ./modules/core/tools/ranger/preview_composite.py --preview ${filepath}

# NixOS flake test when in WSL
wsl-test: pre-rebuild
    NIXPKGS_ALLOW_UNFREE=1 NIXOS_NO_CHECK=1 nixos-rebuild test --flake .#winix --show-trace --impure --sudo
    just omniroute-fallback winix

# NixOS flake switch when in WSL
wsl-switch: pre-rebuild
    NIXPKGS_ALLOW_UNFREE=1 NIXOS_NO_CHECK=1 nixos-rebuild switch --flake .#winix --show-trace --impure --sudo
    just omniroute-fallback winix

# Check the pgi-desktop OmniRoute gateway; when it is unreachable, start the
# local omniroute-fallback.service and point opencode.json at it. When the
# remote answers again, stop the local instance and restore the symlink.
# A rebuild restores opencode.json on its own (home-manager), so the state
# always converges at the next switch/test.
omniroute-fallback name:
    #!/usr/bin/env bash
    set -euo pipefail
    remote="http://pgi-desktop.tail8dc3e.ts.net:20128"
    local_url="http://localhost:20128"
    cfg="$HOME/.config/opencode/opencode.json"
    state_dir="$HOME/.cache/opencode/omniroute-fallback"
    target_state="$state_dir/opencode.json.target"

    if [ "{{name}}" = "pgi-desktop" ]; then
        echo "omniroute-fallback: this is the gateway host, nothing to do"
        exit 0
    fi

    mkdir -p "$state_dir"
    code="$(curl -sS -o /dev/null --connect-timeout 4 --max-time 6 -w '%{http_code}' "$remote/healthz" || true)"

    if [ "$code" != "000" ]; then
        echo "omniroute-fallback: pgi-desktop gateway reachable (HTTP $code)"
        sudo systemctl stop omniroute-fallback >/dev/null 2>&1 || true
        if [ -s "$target_state" ]; then
            saved="$(cat "$target_state")"
            case "$saved" in
                /nix/store/*)
                    if [ -s "$saved" ]; then
                        # pre-rebuild + HM activation may already have
                        # re-created cfg as a fresh store symlink; relinking
                        # the saved (older-generation) path would stale it.
                        case "$(readlink "$cfg" 2>/dev/null || true)" in
                            /nix/store/*)
                                echo "omniroute-fallback: opencode.json already on pgi-desktop"
                                ;;
                            *)
                                ln -sf "$saved" "$cfg"
                                echo "omniroute-fallback: opencode.json restored to pgi-desktop"
                                ;;
                        esac
                    else
                        echo "omniroute-fallback: WARNING saved target missing; config left as-is" >&2
                    fi
                    ;;
            esac
            rm -f "$target_state"
        fi
        exit 0
    fi

    echo "omniroute-fallback: pgi-desktop unreachable (HTTP $code), starting local instance"
    if ! sudo systemctl start omniroute-fallback; then
        echo "omniroute-fallback: WARNING could not start local instance; opencode.json left as-is" >&2
        exit 0
    fi

    up="000"
    for _ in $(seq 1 15); do
        up="$(curl -sS -o /dev/null --connect-timeout 2 --max-time 3 -w '%{http_code}' "$local_url/v1/models" || true)"
        if [ "$up" != "000" ]; then
            break
        fi
        sleep 2
    done
    if [ "$up" = "000" ]; then
        echo "omniroute-fallback: WARNING local instance did not come up; opencode.json left as-is" >&2
        exit 0
    fi

    # Build the fallback variant from the current home-manager generation,
    # never from $cfg itself: in fallback mode $cfg IS the variant, and a
    # single read+write redirect truncates it to empty (that is how the
    # plugin list was lost once). The variant is regenerated every run, so
    # an emptied or stale variant self-heals here.
    gen_dir="$(dirname "$(readlink "$HOME/.config/opencode/AGENTS.md" 2>/dev/null || true)")"
    store_cfg=""
    case "$gen_dir" in
        /nix/store/*) store_cfg="$(readlink -f "$gen_dir/opencode.json" 2>/dev/null || true)" ;;
    esac
    if [ -z "$store_cfg" ] || [ ! -s "$store_cfg" ]; then
        store_cfg="$(cat "$target_state" 2>/dev/null || true)"
    fi
    if [ -z "$store_cfg" ] || [ ! -s "$store_cfg" ]; then
        echo "omniroute-fallback: WARNING no opencode.json source found; config left as-is" >&2
        exit 0
    fi

    # Marker holds the newest store target seen; never the variant path.
    cur="$(readlink "$cfg" 2>/dev/null || true)"
    case "$cur" in
        /nix/store/*) printf '%s\n' "$cur" > "$target_state" ;;
        *)
            if [ ! -s "$target_state" ] || ! grep -q '^/nix/store/' "$target_state"; then
                printf '%s\n' "$store_cfg" > "$target_state"
            fi
            ;;
    esac

    variant="$state_dir/opencode.json"
    tmp="$variant.tmp"
    jq '.provider.omniroute.options.baseURL = "http://localhost:20128/v1"' "$store_cfg" > "$tmp"
    # Guard: only swap a variant that still carries the plugin list.
    if jq -e '.plugins | length > 0' "$tmp" >/dev/null 2>&1; then
        mv "$tmp" "$variant"
        ln -sf "$variant" "$cfg"
        echo "omniroute-fallback: opencode.json now points at $local_url"
    else
        rm -f "$tmp"
        echo "omniroute-fallback: WARNING rebuilt variant incomplete; config left as-is" >&2
    fi

# Show which OmniRoute gateway is in play — the pgi-desktop remote over
# Tailscale or the local omniroute-fallback instance — plus the health of
# both and the baseURL opencode.json currently targets
omniroute-info:
    #!/usr/bin/env bash
    set -euo pipefail
    remote="http://pgi-desktop.tail8dc3e.ts.net:20128"
    local_url="http://localhost:20128"
    cfg="$HOME/.config/opencode/opencode.json"
    host="$(hostname -s)"

    if [ -L "$cfg" ]; then
        cfg_target="$(readlink -f "$cfg")"
    else
        cfg_target="$cfg"
    fi
    base_url="$(jq -r '.provider.omniroute.options.baseURL // "?"' "$cfg_target" 2>/dev/null || echo "?")"

    if [ "$host" = "pgi-desktop" ]; then
        code="$(curl -sS -o /dev/null --connect-timeout 4 --max-time 6 -w '%{http_code}' "$local_url/healthz" || true)"
        echo "omniroute: this is the gateway host"
        echo "omniroute: gateway $local_url -> HTTP $code ($( [ "$code" != 000 ] && echo UP || echo DOWN ))"
        echo "omniroute: tailnet clients use $remote"
        echo "omniroute: dashboard $local_url (login required)"
        echo "omniroute: state /var/lib/private/omniroute (storage.sqlite + .env)"
        exit 0
    fi

    rcode="$(curl -sS -o /dev/null --connect-timeout 4 --max-time 6 -w '%{http_code}' "$remote/healthz" || true)"
    lstate="$(systemctl is-active omniroute-fallback 2>/dev/null || true)"
    echo "omniroute: pgi-desktop $remote -> HTTP $rcode ($( [ "$rcode" != 000 ] && echo UP || echo DOWN ))"
    echo "omniroute: local omniroute-fallback.service -> ${lstate:-unknown}"
    echo "omniroute: opencode.json baseURL $base_url"
    case "$base_url" in
        localhost*)
            echo "omniroute: opencode targets LOCAL fallback"
            echo "omniroute: dashboard $local_url (login required)"
            ;;
        *pgi-desktop*)
            echo "omniroute: opencode targets REMOTE pgi-desktop"
            echo "omniroute: dashboard $remote (login required)"
            ;;
        *)
            echo "omniroute: opencode targets unknown baseURL"
            echo "omniroute: dashboard $remote (login required)"
            ;;
    esac

# Add every tailnet node as a rex host right now (rex home host only: pgi-desktop).
@rex-hosts-sync:
    #!/usr/bin/env bash
    set -euo pipefail
    if ! systemctl --user cat rex-tailnet-sync.service >/dev/null 2>&1; then
        echo "rex-tailnet-sync.service not installed here — run on the rex home host (pgi-desktop)" >&2
        exit 1
    fi
    systemctl --user start rex-tailnet-sync.service
    journalctl --user -u rex-tailnet-sync.service -n 20 --no-pager -o cat

# Update agent skill flake inputs (installed into ~/.config/opencode/skills by
# agent-skills-nix) so every rebuild picks up the latest upstream revision
opencode-skill-update:
    nix flake update caveman pstack impeccable emil-skills

# Update the opencode plugin version pins in
# modules/core/tools/llm-agents/opencode.json to the latest npm releases
opencode-plugin-update:
    bash modules/core/tools/llm-agents/update_latest_pins.sh

# Bump the herdr and herdr-board inputs to each repo's latest GitHub
# release tag, then refresh the lock entries. No-op while tags are
# unchanged; the rebuild that follows builds the new tag.
herdr-release-update:
    #!/usr/bin/env bash
    set -euo pipefail
    flake=flake.nix

    herdr_new="$(just gh-tag herdrdev/herdr)"
    herdr_old="$(grep -oE 'github:herdrdev/herdr/[^"]+' "$flake" | head -n1 | cut -d/ -f3 || true)"

    # Board repo + current pin come from flake.nix itself, so the recipe
    # follows whichever fork/rev the flake actually pins.
    board_pin="$(grep -oE 'github:[^"/]+/herdr-board/[^"]+' "$flake" | head -n1 || true)"
    board_owner="$(echo "$board_pin" | cut -d/ -f1 | cut -d: -f2 || true)"
    board_old="$(echo "$board_pin" | cut -d/ -f3 || true)"

    # Fork pin (full commit sha): upstream release tracking is meaningless
    # here; never 404-abort the recipe over it.
    if [ -z "$board_pin" ]; then
        echo "herdr-board: no pinned ref in flake.nix; skipping board update"
    elif echo "$board_old" | grep -qE '^[0-9a-f]{40}$'; then
        echo "herdr-board: pinned to fork commit $board_old (upstream unmaintained)"
    else
        board_new="$(just gh-tag "$board_owner/herdr-board")"

        # Risky step first: regenerate the vendored skill doc before any
        # flake.nix edit, so a board failure leaves the tree unedited. Captured
        # from the currently installed plugin binary, so it may still be the
        # previous rev until the first rebuild after the bump (the SKILL.md
        # footer names the source rev; refresh it there too if exactness matters).
        if [ "$board_new" != "$board_old" ]; then
            tmp="$(mktemp)"
            # board ships via the herdr-board plugin (scripts/install-cli.sh
            # -> ~/.local/bin); HM rebuild lag can drop it from PATH.
            board_bin="$(command -v board || echo "$HOME/.local/bin/board")"
            [ -x "$board_bin" ] || { echo "ERROR: board CLI not found (install herdr-board first)" >&2; exit 1; }
            "$board_bin" skill > "$tmp"
            mv "$tmp" modules/core/tools/llm-agents/herdr-board/SKILL.md
            cat modules/core/tools/llm-agents/herdr-board/ADDENDUM.md >> modules/core/tools/llm-agents/herdr-board/SKILL.md
        fi

        if grep -q 'github:[^"/]*/herdr-board/' "$flake"; then
            sed -i "s#github:[^\"/]*/herdr-board/[^\"]*#github:$board_owner/herdr-board/$board_new#" "$flake"
        else
            sed -i "s#github:[^\"/]*/herdr-board\"#github:$board_owner/herdr-board/$board_new\"#" "$flake"
        fi
        if [ "$board_new" != "$board_old" ]; then
            echo "herdr-board: ${board_old:-<unpinned>} -> $board_new"
        else
            echo "herdr-board: already at $board_new"
        fi
    fi

    if [ "$herdr_new" != "$herdr_old" ]; then
        sed -i "s#github:herdrdev/herdr/[^\"]*#github:herdrdev/herdr/$herdr_new#" "$flake"
        echo "herdr: $herdr_old -> $herdr_new"
    else
        echo "herdr: already at $herdr_new"
    fi

    nix flake update herdr herdr-board

# Update every installed herdr plugin to its pinned-latest version:
# - release-pinned plugins go to the latest GitHub release tag
# - flake-pinned plugins (herdr-board) follow the flake.nix tag so the
#   installed binary, the vendored SKILL.md, and the flake input stay in
#   lockstep (run herdr-release-update first; it bumps the flake input and
#   regenerates SKILL.md at the new tag).
# `herdr plugin update` is NOT used: it tracks the default branch, which
# would desync the flake-pinned plugins. Reinstall (uninstall + install
# --ref) runs the plugin's own build step (checksum-verified prebuilt for
# space-scoped-agents, cargo build for herdr-board).
herdr-plugin-update:
    #!/usr/bin/env bash
    set -euo pipefail
    flake=flake.nix
    # herdr is only guaranteed in PATH after an HM rebuild; run the pinned
    # binary from the flake lock instead so the recipe works pre-rebuild.
    herdr_rev=$(jq -r '.nodes.herdr.locked.rev // empty' flake.lock)
    herdr_ref="github:herdrdev/herdr/${herdr_rev:?no herdr rev in flake.lock}"
    # id|owner/repo|pin mode (release | flake:<grep pattern for the tag>)
    plugins=(
      "herdr-space-scoped-agents|ShankyJS/herdr-space-scoped-agents|release"
      "herdr-board|topher097/herdr-board|flake:github:topher097/herdr-board/[^\"]*"
    )

    for entry in "${plugins[@]}"; do
      IFS='|' read -r id repo pin <<<"$entry"
      case "$pin" in
        release)
          new="$(just gh-tag "$repo")"
          ;;
        flake:*)
          pat=${pin#flake:}
          new="$(grep -oE "$pat" "$flake" | head -n1 | cut -d/ -f3 || true)"
          ;;
      esac
      if [ -z "$new" ]; then
        echo "$id: no pin found; skipping"
        continue
      fi
      old="$(jq -r '.[] | select(.plugin_id=="'"$id"'") | .version' \
          "$HOME/.config/herdr/plugins.json" 2>/dev/null || true)"
      old_commit="$(jq -r '.[] | select(.plugin_id=="'"$id"'") | .source.resolved_commit // ""' \
          "$HOME/.config/herdr/plugins.json" 2>/dev/null || true)"
      ref=$new
      # A release pin tracks the reported plugin version; a flake pin is a
      # commit/ref, so compare the installed source commit instead.
      case "$pin" in
        release) cmp=${new#v}; current=$old ;;
        flake:*) cmp=$new; current=$old_commit ;;
      esac

      # herdr-board's build is a cargo release build; the recipe runs outside
      # the HM activation hook, so borrow the toolchain from nix per install.
      install() {
        nix shell "$herdr_ref#herdr" nixpkgs#cargo nixpkgs#rustc nixpkgs#gcc nixpkgs#pkg-config \
          -c herdr plugin install "$repo" --ref "$ref" --yes
      }

      if [ -z "$old" ]; then
        echo "$id: not installed; installing ${cmp:0:12}"
        install
      elif [ "$cmp" != "$current" ]; then
        echo "$id: ${current:0:12} -> ${cmp:0:12}"
        nix shell "$herdr_ref#herdr" -c herdr plugin uninstall "$id"
        install
      else
        echo "$id: already at ${cmp:0:12}"
      fi
    done

    # Re-assert persisted plugin modes so their views apply immediately
    # instead of waiting for the first workspace focus after a reinstall.
    # Only meaningful with a running herdr; skip silently otherwise.
    nix shell "$herdr_ref#herdr" -c herdr plugin action invoke current \
      --plugin herdr-space-scoped-agents >/dev/null 2>&1 \
      && echo "herdr-space-scoped-agents: current mode active" \
      || echo "herdr not running; mode re-assert skipped"

# Bump the OpenCode input to the latest upstream release tag (repo:
# anomalyco/opencode) and refresh its lock entry; rebuild afterwards
opencode-release-update:
    #!/usr/bin/env bash
    set -euo pipefail
    flake=flake.nix
    # The pinned node_modules hash in default.nix is tag-specific (upstream's
    # nix/hashes.json can be stale), so refresh it after every tag bump:
    # seed a fake hash, eval the derivation, and take the got-hash nix
    # prints on the fixed-output mismatch.
    mod=modules/core/tools/llm-agents/default.nix

    new="$(just gh-tag anomalyco/opencode)"
    old="$(grep -oE 'github:anomalyco/opencode/[^"]+' "$flake" | head -n1 | cut -d/ -f3 || true)"
    if [ "$new" != "$old" ]; then
        sed -i "s#github:anomalyco/opencode/[^\"]*#github:anomalyco/opencode/$new#" "$flake"
        echo "opencode: $old -> $new"
        nix flake update opencode
    else
        echo "opencode: already at $new"
    fi

    # The hash pin is rev-specific: a same-tag lock drift (full `nix flake
    # update` moves the lock to a newer commit without a tag change) changes
    # node_modules content and breaks the build. So refresh on every run,
    # evaluated against the lock rev — what the system build actually uses:
    # seed a fake hash, eval the derivation, and take the got-hash nix
    # prints on the fixed-output mismatch.
    rev="$(jq -r '.nodes.opencode.locked.rev // empty' flake.lock)"
    if [ -z "$rev" ]; then
        echo "ERROR: no locked rev for opencode in flake.lock" >&2
        exit 1
    fi

    pin="$(grep -oE 'hash = "sha256-[^"]+"' "$mod" | head -n1)"
    if [ -z "$pin" ]; then
        echo "ERROR: no node_modules hash pin found in $mod" >&2
        exit 1
    fi
    fake='sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA='
    sed -i "s#hash = \"sha256-[^\"]*\"#hash = \"$fake\"#" "$mod"
    expr="let oc = builtins.getFlake \"github:anomalyco/opencode/$rev\"; pkgs = import oc.inputs.nixpkgs { system = builtins.currentSystem; config.allowUnfree = true; }; in pkgs.callPackage (oc + \"/nix/node_modules.nix\") { rev = oc.rev; hash = \"$fake\"; }"
    # `|| true`: under pipefail, head closing the pipe early can SIGPIPE the
    # grep upstream (exit 141), failing the substitution despite a good hash.
    got="$(nix build --impure --no-link --expr "$expr" 2>&1 | grep -oE 'sha256-[A-Za-z0-9+/=]{43,}' | grep -v "$fake" | head -n1 || true)"
    if [ -n "$got" ]; then
        sed -i "s#hash = \"$fake\"#hash = \"$got\"#" "$mod"
        echo "node_modules pin refreshed: $got"
    else
        sed -i "s#hash = \"$fake\"#${pin}#" "$mod"
        echo "ERROR: could not auto-refresh the node_modules hash; set 'hash =' in modules/core/tools/llm-agents/default.nix manually (host builds break until it matches the new tag)" >&2
        exit 1
    fi

# Refresh the OmniRoute model catalog (gateway combos included) in
# modules/core/tools/llm-agents/opencode.json; rebuild afterwards to roll it out
opencode-models-update:
    bash modules/core/tools/llm-agents/update_omniroute_models.sh

# Update the flake inputs and the nix channel
update: gh-token-sync opencode-skill-update opencode-plugin-update opencode-release-update herdr-release-update herdr-plugin-update
    # HM rebuild lag leaves flake-managed tools (herdr, board) off PATH;
    # update recipes work around it, but flag it so a rebuild isn't forgotten.
    # NOTE: just runs non-shebang recipes line-by-line via sh — keep each
    # check a single line.
    command -v herdr >/dev/null || echo "WARNING: 'herdr' not on PATH — user env predates the flake; run a home-manager rebuild" >&2
    command -v board >/dev/null || echo "WARNING: 'board' not on PATH — user env predates the flake; run a home-manager rebuild" >&2
    sudo nix-channel --update
    sudo nix flake update

# Pin the lockfile to the current inputs
lockfile-pin:
    git add flake.lock
    git commit -m "pin: update flake.lock"
    git push

# Upgrade the inputs and update the lockfile
upgrade name: update (test name)

# Add all changes to the git repository
gadd:
    git add .

# https://nix.dev/manual/nix/2.18/package-management/garbage-collection
gc:
    sudo nix-env --delete-generations old --profile /nix/var/nix/profiles/system
    sudo nix-store --gc
    sudo nix store gc
    sudo nix-store --optimise
    sudo nix-collect-garbage --delete-old
    sudo devenv gc

herdr-board:
    herdr plugin action invoke open-board --plugin herdr-board

# Create a new herdr space with three tabs: opencode (name), herdr board
# (board tui), and an empty term. Pass a name to override the default
# "Kanban Orchestrator". The agent name is a slug of it; slug must be unique
# among live agents, so drop the old space first to reuse it.
kanban-space name="Kanban Orchestrator":
    #!/usr/bin/env bash
    set -euo pipefail
    slug="$(echo '{{name}}' | tr '[:upper:]' '[:lower:]' | sed 's/[^a-z0-9]\+/-/g; s/^-//; s/-$//' | cut -c1-32)"
    out="$(herdr workspace create --label '{{name}}' --cwd ~/nixflakes --no-focus)"
    ws="$(jq -r '.result.workspace.workspace_id' <<<"$out")"
    root="$(jq -r '.result.root_pane.pane_id' <<<"$out")"
    herdr tab rename "$(jq -r '.result.tab.tab_id' <<<"$out")" '{{name}}' >/dev/null
    echo "kanban-space: workspace $ws"
    herdr agent start "$slug" --kind opencode --pane "$root" >/dev/null
    board="$(herdr tab create --workspace "$ws" --label 'herdr board' --cwd ~/nixflakes --no-focus \
        | jq -r '.result.root_pane.pane_id')"
    herdr pane run "$board" "board tui" >/dev/null
    herdr tab create --workspace "$ws" --label 'term' --cwd ~/nixflakes --no-focus >/dev/null
    herdr workspace focus "$ws"
    echo "kanban-space: ready (opencode, herdr board, term)"

# Clear the board for new work: archive every card in the Done column (or
# every active card with all=1), then run kanban-poll once — its presence
# policy closes the archived cards' agent panes, so the agents list goes
# quiet too. Poller/watcher state resets so old rescued_run/retried_run
# records can't suppress behavior on fresh cards. Blocked/intake cards in
# Todo survive unless all=1 — archive those by hand if truly dead.
# New space: create it in the herdr TUI (`n` on the sidebar) afterwards.
board-clear all="0":
    #!/usr/bin/env bash
    set -euo pipefail
    poll=""
    for p in "$HOME/.local/bin/kanban-poll" "$HOME/.config/opencode/kanban-poll" \
             "$PWD/modules/core/tools/llm-agents/kanban-poll"; do
        [ -x "$p" ] && poll="$p" && break
    done
    if [ "{{all}}" = "1" ]; then
        columns="Done Review In Progress Todo"
    else
        columns="Done"
    fi
    for col in $columns; do
        ids=$(board card list --json --column "$col" | jq -r '.[].id')
        for id in $ids; do
            board card archive "$id" && echo "archived card $id"
        done
    done
    if [ -n "$poll" ]; then
        "$poll"
    else
        echo "board clear: kanban-poll not found; agent panes stay until poll runs"
    fi
    rm -f "$HOME/.local/share/kanban-poll/state.json" \
          "$HOME/.local/share/kanban-watch/state.json"
    echo "board clear: $(board card list --json --visibility active | jq length) active cards left"

# Countdown timer with progress bar: OSC 9 desktop notifications at start,
# the last 5 seconds, and done. Shows up in ghostty and rex clients natively.
timer seconds='30':
    #!/usr/bin/env bash
    set -euo pipefail
    secs={{ seconds }}
    if ! [[ $secs =~ ^[0-9]+$ ]] || (( secs == 0 )); then
        echo "usage: just timer <seconds>" >&2
        exit 1
    fi
    notify() { printf '\033]9;Timer: %s\007' "$1" >&2; }
    width=30
    notify "$secs s started"
    deadline=$(( $(date +%s) + secs ))
    while :; do
        i=$(( deadline - $(date +%s) ))
        if (( i <= 0 )); then break; fi
        filled=$(( width * (secs - i) / secs ))
        printf '\r[%s%s] %ds left ' \
            "$(printf '%*s' "$filled" '' | tr ' ' '=')" \
            "$(printf '%*s' "$((width - filled))" '')" \
            "$i"
        if (( i <= 5 )) && [ -z "${five:-}" ]; then
            five=1
            notify "$i second$([ "$i" -eq 1 ] && echo '' || echo 's') left"
        fi
        sleep 1
    done
    printf '\r[%s] done%*s\n' "$(printf '%*s' "$width" '' | tr ' ' '=')" 9 ''
    notify 'done'
