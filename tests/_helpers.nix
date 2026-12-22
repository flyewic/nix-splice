{ lib, spliceLib }:
let
  fails = expr: !(builtins.tryEval (builtins.deepSeq expr expr)).success;

  mkFileAttrsStub = paths: {
    options = lib.foldl' (
      acc: path:
      lib.recursiveUpdate acc (
        lib.setAttrByPath path (
          lib.mkOption {
            type = lib.types.attrsOf (lib.types.attrsOf lib.types.anything);
            default = { };
          }
        )
      )
    ) { } paths;
  };

  stubHjem = mkFileAttrsStub [
    [
      "xdg"
      "config"
      "files"
    ]
    [ "files" ]
  ];

  stubHm = mkFileAttrsStub [
    [
      "xdg"
      "configFile"
    ]
    [
      "home"
      "file"
    ]
  ];

  stubEtc = mkFileAttrsStub [
    [
      "environment"
      "etc"
    ]
  ];

  modEval = lib.evalModules {
    modules = [
      (import ../modules/shared.nix { inherit spliceLib; })
      {
        splice = {
          prefix = "nixos";
          vars = {
            keyboard = {
              layout = "se";
              variant = "nodeadkeys";
            };
            hardwareCursor = false;
          };
        };
      }
    ];
  };
in
{
  inherit
    fails
    mkFileAttrsStub
    stubHjem
    stubHm
    stubEtc
    modEval
    ;
}
