{
  description = "Indentation-aware, comment-marker config templating for NixOS, Hjem, and Home Manager";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs =
    { self, nixpkgs }:
    let
      inherit (nixpkgs) lib;
      spliceLib = import ./lib { inherit lib; };

      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];
      forAllSystems = lib.genAttrs systems;
    in
    {
      lib = spliceLib;

      nixosModules.default = import ./modules/nixos.nix { inherit spliceLib; };
      hjemModules.default = import ./modules/hjem.nix { inherit spliceLib; };
      homeManagerModules.default = import ./modules/home-manager.nix { inherit spliceLib; };

      checks = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          tests = import ./tests { inherit lib spliceLib; };
        in
        {
          tests =
            if tests == [ ] then
              pkgs.runCommand "nix-splice-tests" { } "touch $out"
            else
              throw "nix-splice test failures:\n${lib.generators.toPretty { } tests}";
        }
      );

      formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixfmt-tree);
    };
}
