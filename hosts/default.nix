{ hostName, ... }:
{
  imports = [
    ./${hostName}
    ./internationalisation
  ];

  services.upower.enable = true;
}
