{
  username,
  inputs,
  pkgs,
  lib,
  config,
  ...
}:
let
  cfg = config.services.rexTailnetSync;
  rex = inputs.rex.packages.${pkgs.system}.default;

  # Runs on the host whose rex server is the user's "home": adds every
  # Tailscale peer (all of which run a rex server per the rex module) as
  # a home host, so `rex -S <label>` and remote host lists stay current
  # on every device that follows the home.
  syncScript = pkgs.writeShellScript "rex-tailnet-sync" ''
    set -euo pipefail

    status="$(${pkgs.tailscale}/bin/tailscale status --json 2>/dev/null)" || exit 0

    self="$(${pkgs.jq}/bin/jq -r '.Self.DNSName // "" | sub("\\.$"; "")' <<<"$status")"
    # tailscaled up but not logged in yet — nothing to sync
    [ -n "$self" ] || exit 0

    # Only own-tailnet nodes: peers include hundreds of Mullvad exit
    # nodes (*.mullvad.ts.net) that must not become rex hosts.
    suffix="''${self#*.}"

    # Host labels are unique ignoring case; compare lowercase.
    have="$(${rex}/bin/rex hosts list --json \
      | ${pkgs.jq}/bin/jq -r '.hosts[].label' | tr '[:upper:]' '[:lower:]')"

    # Every own-tailnet peer with a MagicDNS name, minus this node.
    # Nodes that don't run rex (phone, homeassistant) sit as unreachable
    # hosts until removed with `rex hosts remove`.
    peers="$(${pkgs.jq}/bin/jq -r --arg self "$self" --arg suffix "$suffix" '
      (.Peer // {} | to_entries[] | .value)
      | .DNSName // empty | sub("\\.$"; "")
      | select(. != "" and . != $self and endswith($suffix))' <<<"$status")"

    printf '%s\n' "$peers" |
    while read -r fqdn; do
      [ -n "$fqdn" ] || continue
      label="''${fqdn%%.*}"
      ${pkgs.gnugrep}/bin/grep -Fxq "$label" <<<"$have" && continue
      ${rex}/bin/rex hosts add "$label" "$fqdn" \
        || echo "rex hosts add $label failed" >&2
    done
  '';
in
{
  options.services.rexTailnetSync.enable = lib.mkEnableOption ''
    automatically adding every Tailscale node in the tailnet as a rex host.
    Run on the host whose server is your rex home.
  '';

  config = lib.mkIf cfg.enable {
    # Keep the home server's user units alive without an active login.
    users.users.${username}.linger = true;

    home-manager.users.${username} = {
      systemd.user.services.rex-tailnet-sync = {
        Unit.Description = "Add tailnet nodes as rex hosts";
        Service = {
          Type = "oneshot";
          ExecStart = "${syncScript}";
        };
      };

      systemd.user.timers.rex-tailnet-sync = {
        Unit.Description = "Add tailnet nodes as rex hosts, once after boot or switch";
        Timer = {
          # No OnUnitActiveSec: runs once 2min after boot. A switch that
          # changes this unit restarts the timer, so it also runs once
          # after a switch that touched it.
          OnBootSec = "2min";
          AccuracySec = "1min";
        };
        Install.WantedBy = [ "timers.target" ];
      };
    };
  };
}
