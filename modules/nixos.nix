{ spliceLib }:
{ config, lib, ... }:
let
  cfg = config.splice;
  helpers = import ./_helpers.nix { inherit spliceLib lib; };
in
{
  key = "nix-splice-nixos";
  imports = [ (import ./shared.nix { inherit spliceLib; }) ];

  options.splice = {
    etc = lib.mkOption {
      type = lib.types.attrsOf helpers.fileEntryType;
      default = { };
      description = "Template files to splice into `environment.etc.<name>.text`. Accepts a path or `{ source, vars, prefix, strict, keepMarkers }`.";
    };

    etcDirs = lib.mkOption {
      type = lib.types.attrsOf helpers.dirEntryType;
      default = { };
      description = "Template directories to recursively splice into `environment.etc`. Keys are target prefixes under `/etc` (use `\"\"` for `/etc` root).";
    };
  };

  config = helpers.mkRenderedEntries {
    inherit cfg;
    attrPath = [
      "environment"
      "etc"
    ];
    files = cfg.etc;
    dirs = cfg.etcDirs;
  };
}
