{
  pkgs,
  inputs,
  ...
}:
# OmniRoute persists ALL web-console configuration (providers, API keys,
# combos, settings) in /var/lib/omniroute (systemd StateDirectory), which
# survives nix rebuilds and reboots. The encryption key lives in
# /var/lib/omniroute/.env — do not delete it, the storage.sqlite contents
# are unreadable without it.
#
# Trap: `omniroute serve` started inside an opencode session runs with a
# sandboxed HOME under /tmp/opencode — that data dir is wiped on reboot.
# Configure the gateway through the systemd service (http://localhost:20128)
# only; if you ever need an ad-hoc instance, export DATA_DIR to a persistent
# path first.
{
  environment.systemPackages = with pkgs; [ unstable.omniroute ];

  # Upstream NixOS module only exists in nixpkgs-unstable (nixos-26.05 lacks it).
  imports = [ "${inputs.nixpkgs-unstable}/nixos/modules/services/web-apps/omniroute.nix" ];

  services.omniroute = {
    enable = true;
    # Module default resolves pkgs.omniroute, which stable 26.05 does not have.
    package = pkgs.unstable.omniroute;
  };
}
