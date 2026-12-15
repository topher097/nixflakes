{
  description = "topher's machine specific configuration flake.";

  inputs = {
    #nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";

    # You can access packages and modules from different nixpkgs revs
    # at the same time. Here's an working example:
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixos-unstable";
    # Also see the 'unstable-packages' overlay at 'overlays/default.nix'.

    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    hyprland = {
      url = "git+https://github.com/hyprwm/Hyprland?submodules=1";
    };

    hyprlock = {
      url = "github:hyprwm/hyprlock";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    hyprpicker = {
      url = "github:hyprwm/hyprpicker";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    tophvim = {
      # TEMP: local patched copy — neovim-overlay.nix now sets allowUnfree in
      # pkgs-locked (vimplugin-wezterm.nvim is unfree in nixpkgs-26.05).
      # Push the tophvim fix, then restore: url = "github:topher097/tophvim";
      url = "path:/home/topher/Documents/tophvim";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    NixOS-WSL = {
      url = "github:nix-community/NixOS-WSL";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    stylix = {
      #url = "github:danth/stylix";
      url = "github:nix-community/stylix/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Env file system
    envfs = {
      url = "github:Mic92/envfs";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Weekly updated nix-index database.
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Nix User Repository
    nur = {
      url = "github:nix-community/NUR";
    };

    # Nixcord
    nixcord = {
      url = "github:kaylorben/nixcord";
      #inputs.nixpkgs.follows = "nixpkgs";
    };

    # Portainer
    portainer-on-nixos = {
      url = "gitlab:cbleslie/portainer-on-nixos";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # MicroVM
    microvm = {
      url = "github:astro/microvm.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Agent skills declarative management
    agent-skills = {
      url = "github:Kyure-A/agent-skills-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Caveman skills (caveman, caveman-commit, caveman-help, caveman-review, compress)
    # Used by agent-skills-nix to install into ~/.config/opencode/skills
    caveman = {
      url = "github:JuliusBrussee/caveman";
      flake = false;
    };

    # pstack skills (53).
    # Skills via agent-skills-nix into ~/.config/opencode/skills.
    pstack = {
      url = "github:painhardcore/pstack";
      flake = false;
    };

    # Impeccable design skill (impeccable.style).
    # The skill itself ships in the repo at .agents/skills/impeccable.
    impeccable = {
      url = "github:pbakaus/impeccable";
      flake = false;
    };

    # Emil Kowalski UI/animation skills.
    emil-skills = {
      url = "github:emilkowalski/skills";
      flake = false;
    };

    # herdr — terminal workspace manager for AI coding agents (persistent
    # pane server, opencode integration, worktree workspaces). URL pinned
    # to a release tag; `just herdr-release-update` rewrites it to the
    # latest stable release and refreshes the lock entry.
    herdr = {
      url = "github:herdrdev/herdr/v0.9.5";
    };

    # herdr-board kanban plugin (cards are prompts; moving a card dispatches
    # an agent into a herdr pane, one worktree workspace per card). Forked to
    # carry a patch: opencode 2.5.0 dropped the `--agent`/`-m`/`--fork` TUI
    # flags, so upstream v0.19.1 (unmaintained since Oct 2026) fails every
    # spawn. The fork's fix/opencode-2-5-argv branch selects model/effort via
    # the V2 `OPENCODE_CONFIG_CONTENT` config and degrades fork to a plain
    # `-s <id>` resume; revisit upstream once it fixes the argv.
    herdr-board = {
      url = "github:topher097/herdr-board/d68adf712b289966fc268dd1b1f741cf4287b0f4";
      flake = false;
    };

    # OpenCode from upstream, pinned to the latest release tag; the tag
    # line below is the source of truth. nixpkgs unstable lags upstream
    # releases; the upstream flake
    # exposes packages.<system>.opencode. Bump the tag when a new release
    # ships, then `nix flake update opencode`.
    opencode = {
      url = "github:anomalyco/opencode/v2.5.1";
    };

    # Rex — terminal multiplexer by Superlogical. Not in nixpkgs; ships an
    # official flake (nixosModules, homeManagerModules, CLI/server packages).
    # Tarball flake URL; keep its own pinned nixpkgs (no follows).
    rex = {
      url = "tarball+https://pkgs.superlogical.com/rex/nix/stable.tar.gz";
    };

    # rex-rune — unofficial native Linux Rex client (github:shuv1337/rex-rune).
    # Pinned to the latest release tag; keep its own nixpkgs (no follows):
    # overriding nixpkgs changes derivation hashes and forces a full source
    # build needing newer Rust+Zig than nixos-26.05 provides (docs/nix.md).
    rex-rune = {
      url = "github:shuv1337/rex-rune/v0.18.0";
    };

  };

  outputs =
    {
      self,
      tophvim,
      nixpkgs,
      envfs,
      home-manager,
      nur,
      microvm,
      nix-index-database,
      agent-skills,
      ...
    }@attrs:
    let
      inherit (self) outputs;
      supportedSystems = [ "x86_64-linux" ];
      forAllSystems = nixpkgs.lib.genAttrs supportedSystems;

      nixpkgsFor = forAllSystems (
        system:
        import nixpkgs {
          inherit system;
          config = {
            allowUnfree = true;
          };
        }
      );
    in
    {
      # Your custom packages
      # Accessible through 'nix build', 'nix shell', etc
      packages = forAllSystems (system: import ./pkgs nixpkgs.legacyPackages.${system});

      # Your custom packages and modifications, exported as overlays
      overlays = import ./overlays { inherit attrs; };

      nixosConfigurations = {

        pgi-desktop =
          let
            system = "x86_64-linux";
          in
          nixpkgs.lib.nixosSystem {
            specialArgs = {
              username = "topher";
              hostName = "pgi-desktop";
              hyprlandConfig = "desktop";
              hyprlandScale = "1.25";
              DE = "hyprland"; # options: gnome, hyprland
              inherit system outputs attrs;
              inputs = attrs;
            }
            // attrs;
            modules = [
              ./.
              ./modules/apps/ms-teams # teams-for-linux
              ./modules/hardware/nvidia # Nvidia hardware
              ./modules/virt # Virtualization tools
              #./modules/virt/portainer.nix    # Portainer docker auto run
              #./modules/apps/3d-printing  # 3D printing tools
              nix-index-database.nixosModules.default
            ];
          }; # pgi-desktop

        topher-laptop =
          let
            system = "x86_64-linux";
          in
          nixpkgs.lib.nixosSystem {
            specialArgs = {
              username = "topher";
              hostName = "topher-laptop";
              hyprlandConfig = "laptop";
              hyprlandScale = "1.0";
              DE = "hyprland";
              inherit system outputs attrs;
              inputs = attrs;
            }
            // attrs;
            modules = [
              ./.
              ./modules/apps/ms-teams # teams-for-linux
              ./modules/hardware/nvidia # Nvidia hardware
              ./modules/virt # Virtualization tools
              nix-index-database.nixosModules.default
            ];
          }; # topher-laptop

        endwell-server =
          let
            system = "x86_64-linux";
          in
          nixpkgs.lib.nixosSystem {
            specialArgs = {
              username = "topher";
              hostName = "endwell-server";
              hyprlandConfig = "desktop";
              hyprlandScale = "1.0";
              DE = "hyprland"; # options: gnome, hyprland
              inherit system outputs attrs;
              inputs = attrs;
            }
            // attrs;
            modules = [
              ./.
              ./modules/hardware/nvidia # Nvidia hardware
              ./modules/virt # Virtualization tools
              nix-index-database.nixosModules.default
            ];
          }; # endwell-server

        live-image =
          let
            system = "x86_64-linux";
          in
          nixpkgs.lib.nixosSystem {
            inherit system;
            specialArgs = {
              username = "nixos";
              hostName = "live-image";
              hyprlandConfig = "laptop";
              inherit system outputs attrs;
              inputs = attrs;
            }
            // attrs;
            modules = [ ./minimal.nix ];
          }; # live-image

        winix =
          let
            system = "x86_64-linux";
          in
          nixpkgs.lib.nixosSystem {
            inherit system;
            specialArgs = {
              username = "topher";
              hostName = "winix-pgi-laptop";
              inherit system outputs attrs;
              inputs = attrs;
            }
            // attrs;
            modules = [
              ./wsl.nix
              {
                wsl.enable = true;
              }
              home-manager.nixosModules.home-manager
              {
                home-manager.useGlobalPkgs = true;
                home-manager.useUserPackages = true;
                home-manager.extraSpecialArgs = {
                  inputs = attrs;
                };
                home-manager.users.topher = import ./home.nix;
              }
            ];
          }; # winix

      };

      # All systems/hosts get these packages installed
      devShells = forAllSystems (
        system:
        let
          pkgs = nixpkgsFor.${system};
        in
        {
          default = pkgs.mkShell {
            # Can use mkShellNoCC, but do more research on that...
            buildInputs = with pkgs; [
              nixfmt
              statix
              #tophvim.nixosModules.${system}.default
            ];

            # shellHook = ''
            #   if [[ "$TERM_PROGRAM" == "ghostty" ]]; then
            #     export TERM=xterm-256color
            #   fi
            #   export NIXPKGS_ALLOW_UNFREE=1
            #   export EZA_COLORS = "da=1;34:gm=1;34:Su=1;34";
            # '';
          };
        }
      );

      templates.default = {
        path = ./.;
        description = "The default template for topher's nixflakes.";
      }; # templates

      formatter.x86_64-linux = nixpkgs.legacyPackages.x86_64-linux.nixfmt-rfc-style;
    };
}
