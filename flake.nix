{
  description = "iMac 19,1 (A2115) — NixOS profile, plus a VM that builds and tests it";

  # PINNED ON PURPOSE. Do not "update" this input blindly.
  #
  # The six amdgpu patches in patches/amdgpu-5k/ target the 7.1.x–7.2.x series.
  # Upstream amdgpu drifts, and the patch will not apply to 7.3+. nixpkgs
  # removed linux_7_2 from nixos-26.05 and later, so this points at the last
  # 26.05 commit that still ships linuxPackages_7_2, and it happens to carry
  # 7.2.9 — the exact version the patches were verified against.
  #
  # When this needs to move, re-port the patches first, then move the pin.
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/6b6193417114a1acf46b557940b45274cd82f929";

  outputs = { self, nixpkgs, ... }:
    let
      system = "x86_64-linux";
      imac = nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [ ./nixos/imac.nix ];
      };
      vm = nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [ ./nixos/vm.nix ];
      };
    in {
      nixosConfigurations = { inherit imac vm; };

      # Build just the patched kernel, without installing anything:
      #   nix build .#imac-kernel
      # This is the fastest way to prove the patch stack still applies.
      packages.${system} = {
        imac-kernel = imac.config.boot.kernelPackages.kernel;

        # nixos-install / nixos-generate-config from the same pinned nixpkgs.
        install-tools = imac.pkgs.nixos-install-tools;
      };
    };
}
