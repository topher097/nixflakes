# LINK: https://tailscale.com/download/linux/nixos
{ 
  username,
  home-manager,
  hostName,
  pkgs,
  ... 
}:
{
  services.tailscale = {
    enable = true;
    useRoutingFeatures = "client";
    extraSetFlags = [
      # NOTE: extraUpFlags is only applied when authKeyFile is set (NixOS bug #276912)
      # so all flags must go in extraSetFlags which runs `tailscale set` on every boot
      "--operator=${username}"
      "--ssh"
      "--accept-routes"
      # NOTE: auto:any previously picked us-chi-wg-306 (dead endpoints, tx>0 rx=0)
      # and blackholed all traffic; pinned to a verified-working node instead
      "--exit-node=us-chi-wg-303.mullvad.ts.net"
      "--exit-node-allow-lan-access=true"
    ];
  };

  # davfs2 for mounting taildrive
  # LINK: https://tailscale.com/kb/1369/taildrive?tab=linux#sharing-and-accessing-folders-with-taildrive
  services.davfs2 = {
    enable = true;
  };
  users.users.${username} = {
    extraGroups = [ "davfs2" ];
  };

  # Set the SSH config to allow host forwarding
  home-manager.users.${username}.programs.ssh = {
    enable = true;
    enableDefaultConfig = false;

    settings = {
      "github.com" = {
        # Port 22 is blocked on some networks; GitHub offers SSH over 443
        HostName = "ssh.github.com";
        Port = 443;
        User = "git";
        IdentityFile = "~/.ssh/topher097-github";
      };

      "*" = {
        ServerAliveInterval = 120;
        Compression = true;
      };
    };

    extraConfig = ''
    Host *.ts.net
      ForwardAgent yes
    '';
  };
  # home-manager.useGlobalPkgs = true;
  # home-manager.useUserPackages = true;

  # MagicDNS (100.100.100.100) is installed per-link by tailscale's accept-dns;
  # hardcoding it in global resolved DNS made tailscale's forwarder SERVFAIL
  # whenever the exit node was off (no upstream resolvers)
  networking.nameservers = [ "8.8.8.8" "1.1.1.1" ];
  networking.search = [ "tail8dc3e.ts.net" ];   # Found in the DNS section on tailscale admin console
}
