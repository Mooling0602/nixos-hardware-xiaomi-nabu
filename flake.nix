{
  description = "Experimental NixOS hardware profile for Xiaomi Pad 5 (nabu)";

  outputs = { self }: {
    nixosModules = {
      xiaomi-pad-5 = ./default.nix;
      default = self.nixosModules.xiaomi-pad-5;
    };
  };
}
