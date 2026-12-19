{
  description = "autism-wm 1.2.0 local source packaging";
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; };
      package = pkgs.callPackage ./package.nix { };
    in {
      packages.${system}.default = package;
      packages.${system}.autism-wm = package;
      nixosModules.default = { pkgs, lib, config, ... }: {
        options.services.autism-wm.enable = lib.mkEnableOption "autism-wm X11 session";
        config = lib.mkIf config.services.autism-wm.enable {
          services.xserver.enable = true;
          services.displayManager.sessionPackages = [ self.packages.${pkgs.system}.default ];
          environment.systemPackages = [ self.packages.${pkgs.system}.default ];
        };
      };
    };
}
