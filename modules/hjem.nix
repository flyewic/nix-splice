{ spliceLib }:
{ lib, ... }@args:
let
  helpers = import ./_helpers.nix { inherit spliceLib lib; };
in
helpers.mkUserModule {
  key = "nix-splice-hjem";
  xdgAttrPath = [
    "xdg"
    "config"
    "files"
  ];
  homeAttrPath = [ "files" ];
  xdgOptionName = "xdg.config.files";
  homeOptionName = "files";
} args
