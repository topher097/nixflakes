# This file defines overlays
{
  attrs,
}:
{
  # This one brings our custom packages from the 'pkgs' directory
  additions = final: _prev: import ../pkgs final.pkgs;

  # This one contains whatever you want to overlay
  # You can change versions, add patches, set compilation flags, anything really.
  # https://nixos.wiki/wiki/Overlays
  modifications = final: prev: {
    # example = prev.example.overrideAttrs (oldAttrs: rec {
    # ...
    # });
  };

  # When applied, the unstable nixpkgs set (declared in the flake attrs) will
  # be accessible through 'pkgs.unstable'
  unstable-packages = final: _prev: {
    unstable = (import attrs.nixpkgs-unstable {
      system = final.stdenv.hostPlatform.system;
      config.allowUnfree = true;
    }).extend (ufinal: uprev: {
      # Vendored copies bumped to the latest upstream releases
      # (upstream nixpkgs-unstable lags behind). Linux only.
      opencode = uprev.callPackage ../pkgs/opencode/package.nix {};
      # Vendored copy of nixpkgs omniroute bumped to the latest npm release
      # (upstream nixpkgs-unstable lags behind).
      omniroute = uprev.callPackage ../pkgs/omniroute/package.nix {};
    });
  };
}
