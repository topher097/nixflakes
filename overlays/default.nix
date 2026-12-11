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
    # Upstream (26.05) fetches steamcmd only from web.archive.org, which
    # rate-limits with HTTP 429 and breaks the whole rebuild. Valve's live
    # CDN still serves the identical file (hash verified), so fetch direct.
    steamcmd = prev.steamcmd.overrideAttrs (old: {
      src = prev.fetchurl {
        url = "https://steamcdn-a.akamaihd.net/client/installer/steamcmd_linux.tar.gz";
        hash = old.src.outputHash or "sha256-zr8ARr/QjPRdprwJSuR6o56/QVXl7eQTc7V5uPEHHnw=";
      };
    });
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
