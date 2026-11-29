user := file_stem(home_directory())

# Own the current directory as the logged in user
own:
    sudo chown -R {{ user }} .

# Set the remote URL for the git repository, useful if the repository is moved to a different location
set-remote:
    git remote set-url origin git@github.com:topher097/nixflakes.git

# Reload the waybar with config and style file from repo
waybar:
    bash sh/launch_waybar.sh --config ./modules/hyprland/waybar/config.jsonc --style ./modules/hyprland/waybar/style.css

# Weather
weather:
    bash modules/hyprland/waybar/scripts/waybar-wttr.sh

# NixOS flake test
test name: opencode-skill-update
    NIXPKGS_ALLOW_UNFREE=1 NIXOS_NO_CHECK=1 nixos-rebuild test --flake .#{{name}} --show-trace --impure --sudo
    hyprctl reload
    bash sh/launch_waybar.sh

# NixOS flake
switch name: opencode-skill-update
    NIXPKGS_ALLOW_UNFREE=1 NIXOS_NO_CHECK=1 nixos-rebuild switch --flake .#{{name}} --show-trace --impure --sudo
    hyprctl reload
    bash sh/launch_waybar.sh

# NixOS flake build (without switching or adding to GRUB menu)
build name:
    NIXPKGS_ALLOW_UNFREE=1 nixos-rebuild build --flake .#{{name}} --show-trace --impure
    hyprctl reload
    bash sh/launch_waybar.sh

# Use the custom ranger preview composite of media files
preview-composite $filepath:
    python3 ./modules/core/tools/ranger/preview_composite.py --preview ${filepath}

# NixOS flake test when in WSL
wsl-test: opencode-skill-update
    NIXPKGS_ALLOW_UNFREE=1 NIXOS_NO_CHECK=1 nixos-rebuild test --flake .#winix --show-trace --impure --sudo

# NixOS flake switch when in WSL
wsl-switch: opencode-skill-update
    NIXPKGS_ALLOW_UNFREE=1 NIXOS_NO_CHECK=1 nixos-rebuild switch --flake .#winix --show-trace --impure --sudo

# Update agent skill flake inputs (installed into ~/.config/opencode/skills by
# agent-skills-nix) so every rebuild picks up the latest upstream revision
opencode-skill-update:
    nix flake update caveman pstack

# Update the opencode plugin version pins in
# modules/core/tools/llm-agents/opencode.json to the latest npm releases
opencode-plugin-update:
    bash modules/core/tools/llm-agents/update_latest_pins.sh

# Refresh the OmniRoute model catalog (gateway combos included) in
# modules/core/tools/llm-agents/opencode.json; rebuild afterwards to roll it out
opencode-models-update:
    bash modules/core/tools/llm-agents/update_omniroute_models.sh

# Update the flake inputs and the nix channel
update:
    sudo nix-channel --update
    sudo nix flake update

# Pin the lockfile to the current inputs
lockfile-pin:
    git add flake.lock
    git commit -m "pin: update flake.lock"
    git push

# Upgrade the inputs and update the lockfile
upgrade name: update (test name)

# Add all changes to the git repository
gadd:
    git add .

# https://nix.dev/manual/nix/2.18/package-management/garbage-collection
gc:
    sudo nix-env --delete-generations old --profile /nix/var/nix/profiles/system
    sudo nix-store --gc
    sudo nix store gc
    sudo nix-store --optimise
    sudo nix-collect-garbage --delete-old
    sudo devenv gc
