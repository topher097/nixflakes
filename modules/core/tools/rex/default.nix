{
  username,
  inputs,
  ...
}:
{
  # Rex CLI on client hosts via the official Superlogical flake
  # (tarball input; keeps its own pinned nixpkgs).
  imports = [
    inputs.rex.nixosModules.default
    ./tailnet-hosts.nix
  ];

  # Rex server on every host, started at boot (rex.service,
  # multi-user.target). Tailscale Serve exposes it to the tailnet with
  # caller identity forwarded, so no ssh hop or anonymous listener:
  #   rex -S <host>.tail8dc3e.ts.net
  # Needs MagicDNS + HTTPS certificates enabled in the Tailscale admin
  # console; rex.service is only reachable over Tailscale by default.
  services.rex = {
    enable = true;
    tailscaleServe.enable = true;
  };

  # Socket access: /run/rex/server.sock is mode 0660 owned by rex:rex,
  # so the user must be in the rex group to reach the shared server.
  users.users.${username}.extraGroups = [ "rex" ];

  home-manager.users.${username} = {
    imports = [
      inputs.rex.homeManagerModules.default
    ];

    programs.rex.enable = true;
  };
}
