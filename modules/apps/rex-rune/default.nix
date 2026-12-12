{
  username,
  inputs,
  pkgs,
  ...
}: {
  # rex-rune GUI client on desktop hosts only (not the headless server).
  # Per-host import; flake input keeps its own nixpkgs (no follows).
  home-manager.users.${username} = {
    home.packages = [inputs.rex-rune.packages.${pkgs.stdenv.hostPlatform.system}.default];
  };

  # rex-rune upstream binary cache (docs/nix.md: system-level config, not
  # home-manager nix.settings).
  nix.settings = {
    extra-substituters = ["https://rex-rune.cachix.org"];
    extra-trusted-public-keys = ["rex-rune.cachix.org-1:a4YAUumUdnqntmKL5x1x7tg5v6JQ7Th2S8oBIZlO71E="];
  };
}
