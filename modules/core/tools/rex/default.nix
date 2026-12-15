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

  # oh-my-opencode-slim's Rex adapter still requires REX_SESSION + REX_BLOCK,
  # but rex >= 0.1.0-preview.23 stopped exporting REX_SESSION ("REX_BLOCK
  # replaces REX_SESSION"). Rex accepts a full block ID anywhere a session
  # target goes (it resolves to the session that holds the block), so alias
  # REX_SESSION to REX_BLOCK in interactive shells; opencode's TUI inherits
  # it and multiplexer pane admission passes. The alias stays correct even
  # if the block moves sessions (same block ID, same resolution).
  # Revisit when slim's resolveRexContext derives the session from
  # REX_BLOCK alone (upstream bug, alvinunreal/oh-my-opencode-slim).
  environment.interactiveShellInit = ''
    if [ -n "$REX_BLOCK" ] && [ -z "$REX_SESSION" ]; then
      export REX_SESSION="$REX_BLOCK"
    fi
  '';

  home-manager.users.${username} = {
    imports = [
      inputs.rex.homeManagerModules.default
    ];

    programs.rex.enable = true;
  };
}
