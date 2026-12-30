{
  description = "Experimental NixOS hardware profile for Xiaomi Pad 5 (nabu)";

  outputs = { self }: {
    nixosModules = {
      xiaomi-pad-5 = ./default.nix;
      default = self.nixosModules.xiaomi-pad-5;
    };

    packages.aarch64-linux =
      let
        nixpkgs = import ./nixpkgs.nix;
        pkgs = import nixpkgs {
          system = "aarch64-linux";
          config = { };
          overlays = [ ];
        };
        kernel = pkgs.callPackage ./kernel.nix { };
      in
      {
        inherit kernel;
        kernel-source = pkgs.callPackage ./ci/source.nix { inherit kernel nixpkgs; };
      };
  };
}
