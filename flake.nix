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

          formatting = pkgs.runCommand "nix-splice-formatting" { nativeBuildInputs = [ pkgs.nixfmt ]; } ''
            find ${self} -name '*.nix' -exec nixfmt --check {} +
            touch $out
          '';

          statix = pkgs.runCommand "nix-splice-statix" { nativeBuildInputs = [ pkgs.statix ]; } ''
            statix check ${self}
            touch $out
          '';

          deadnix = pkgs.runCommand "nix-splice-deadnix" { nativeBuildInputs = [ pkgs.deadnix ]; } ''
            deadnix --fail ${self}
            touch $out
          '';
        }
      );

      devShells = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          default = pkgs.mkShellNoCC {
            packages = [
              pkgs.nixfmt-tree
              pkgs.statix
              pkgs.deadnix
            ];
          };
        }
      );

      formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixfmt-tree);
    };
}
