{
  imports = [
    ./hardware-configuration.nix

    # Single-source OmniRoute gateway: this host runs it, every other
    # machine talks to it over Tailscale.
    ../../modules/apps/omniroute

    # rex-rune GUI client (desktop hosts only).
    ../../modules/apps/rex-rune
  ];

  # pgi-desktop is the rex home: sync every tailnet node into its host
  # list; devices following this home see the same hosts.
  services.rexTailnetSync.enable = true;
}
