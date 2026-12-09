{
  imports = [
    ./hardware-configuration.nix

    # Single-source OmniRoute gateway: this host runs it, every other
    # machine talks to it over Tailscale.
    ../../modules/apps/omniroute

    # rex-rune GUI client (desktop hosts only).
    ../../modules/apps/rex-rune
  ];
}
