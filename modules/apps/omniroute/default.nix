{
  pkgs,
  inputs,
  ...
}:
# Single-source OmniRoute gateway. ONE host runs the service (pgi-desktop);
# every other machine talks to it over Tailscale. The Nix config only
# provisions the service — settings, provider credentials and API keys live
# in /var/lib/omniroute (systemd StateDirectory) and are NOT declarative.
# The AES key in /var/lib/omniroute/.env encrypts storage.sqlite at rest:
# losing it loses every stored credential.
#
# Reachable on the tailnet at http://pgi-desktop.tail8dc3e.ts.net:20128.
# The server binds 0.0.0.0 by default; the firewall line below keeps every
# non-Tailscale interface closed. Dashboard and /v1 API have no API-key auth
# by default (REQUIRE_API_KEY=false), so do not open 20128 wider.
#
# Trap: `omniroute serve` started inside an opencode session runs with a
# sandboxed HOME under /tmp/opencode — that data dir is wiped on reboot.
# Configure the gateway through the systemd service only; for an ad-hoc
# instance export DATA_DIR to a persistent path first.
{
  environment.systemPackages = with pkgs; [ unstable.omniroute ];

  # Upstream NixOS module only exists in nixpkgs-unstable (nixos-26.05 lacks it).
  imports = [ "${inputs.nixpkgs-unstable}/nixos/modules/services/web-apps/omniroute.nix" ];

  services.omniroute = {
    enable = true;
    # Module default resolves pkgs.omniroute, which stable 26.05 does not have.
    package = pkgs.unstable.omniroute;
  };

  # Accept inbound on the Tailscale interface only; LAN/WAN interfaces stay
  # firewalled.
  networking.firewall.trustedInterfaces = [ "tailscale0" ];
}
