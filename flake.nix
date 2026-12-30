{
  description = "Xiaomi Pad 5 (nabu) hardware and Linux 6.17 reference profile";

  inputs = { };

  outputs = _: {
    nixosModules = {
      xiaomi-pad-5 = ./default.nix;
      xiaomi-pad-5-baseline = ./baseline.nix;
    };
  };
}
