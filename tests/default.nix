{ lib, spliceLib }:
let
  helpers = import ./_helpers.nix { inherit lib spliceLib; };
in
lib.runTests (
  (import ./engine.nix { inherit spliceLib helpers; })
  // (import ./conditionals.nix { inherit spliceLib helpers; })
  // (import ./next.nix { inherit spliceLib helpers; })
  // (import ./lib.nix { inherit lib spliceLib helpers; })
  // (import ./modules.nix { inherit lib spliceLib helpers; })
)
