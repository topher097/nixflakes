{
  pkgs,
  lib,
  ...
}:
# Local OmniRoute fallback: an on-demand, localhost-only gateway used when the
# pgi-desktop gateway is unreachable. Never started at boot — the
# `omniroute-fallback` just recipe starts it after a rebuild and stops it once
# the remote gateway answers again.
#
# State is SEEDED, not fresh: this machine's pre-single-source gateway state
# (storage.sqlite + .env + oauth) was copied into the fallback dir on
# 2026-11-29, so the fallback carries the API keys, combos and dashboard
# password as of that snapshot. It does not track pgi-desktop — reseed
# manually to refresh. The copy retains the original .env key, so all stored
# credentials decrypt.
#
# Static system user on purpose: DynamicUser UIDs are hashed per unit name
# (and would differ per machine), which makes pre-seeding ownership
# impossible to predict. uid/gid 240 is pinned for the same reason.
{
  environment.systemPackages = with pkgs; [ unstable.omniroute ];

  users.users.omniroute-fallback = {
    isSystemUser = true;
    group = "omniroute-fallback";
    uid = 240;
    home = "/var/lib/omniroute-fallback";
  };
  users.groups.omniroute-fallback = { gid = 240; };

  systemd.services.omniroute-fallback = {
    description = "OmniRoute local fallback gateway";
    documentation = [ "https://github.com/diegosouzapw/OmniRoute" ];

    environment = {
      DATA_DIR = "/var/lib/omniroute-fallback";
      OMNIROUTE_SERVER_HOST = "127.0.0.1";
      PORT = "20128";
    };

    serviceConfig = {
      Type = "exec";
      User = "omniroute-fallback";
      Group = "omniroute-fallback";
      StateDirectory = "omniroute-fallback";
      WorkingDirectory = "/var/lib/omniroute-fallback";
      ExecStart = "${lib.getExe pkgs.unstable.omniroute} --no-open";
      Restart = "on-failure";

      # Same sandbox the upstream module gives the real gateway; kept so the
      # browser-based (Playwright) executors keep working.
      ProtectHome = true;
      PrivateDevices = true;
      ProtectClock = true;
      ProtectKernelLogs = true;
      ProtectControlGroups = true;
      ProtectKernelModules = true;
      ProtectHostname = true;
      ProtectKernelTunables = true;
      PrivateUsers = true;
      ProtectProc = "ptraceable";
      ProcSubset = "pid";
      RestrictRealtime = true;
      RestrictAddressFamilies = [
        "AF_INET"
        "AF_INET6"
        "AF_UNIX"
      ];
      RestrictNamespaces = [
        "~uts"
        "~mnt"
        "~cgroup"
        "~ipc"
      ];
      CapabilityBoundingSet = null;
      LockPersonality = true;
      SystemCallArchitectures = "native";
      SystemCallFilter = [
        "@system-service"
        "@mount"
        "~@resources"
      ];
      SystemCallErrorNumber = "EPERM";
      UMask = "0077";
    };
    # Static unit: no WantedBy. Started/stopped on demand by the
    # omniroute-fallback just recipe.
  };
}
