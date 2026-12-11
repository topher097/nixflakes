{
  username,
  inputs,
  ...
}:
{
  # Rex CLI on client hosts via the official Superlogical flake
  # (tarball input; keeps its own pinned nixpkgs). The server side lives in
  # hosts/endwell-server/default.nix.
  home-manager.users.${username} = {
    imports = [
      inputs.rex.homeManagerModules.default
    ];

    programs.rex.enable = true;
  };
}
