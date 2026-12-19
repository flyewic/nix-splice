{ spliceLib }:
{ lib, ... }@args:
let
  helpers = import ./_helpers.nix { inherit spliceLib lib; };
in
helpers.mkUserModule {
  key = "nix-splice-home-manager";
  xdgAttrPath = [
    "xdg"
    "configFile"
  ];
  homeAttrPath = [
    "home"
    "file"
  ];
  xdgOptionName = "xdg.configFile";
  homeOptionName = "home.file";
} args
