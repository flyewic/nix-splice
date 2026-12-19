# Shared module options for NixOS, Hjem, and Home Manager.
{ spliceLib }:
{ config, lib, ... }:
let
  cfg = config.splice;
  splicer = spliceLib.mkSplicer {
    inherit (cfg)
      vars
      prefix
      strict
      keepMarkers
      ;
  };
in
{
  key = "nix-splice-shared";

  options.splice = {
    prefix = lib.mkOption {
      type = lib.types.str;
      default = "splice";
      description = "Marker namespace used in comments and inline tokens (e.g. `@splice:foo` or `@nixos:foo`).";
    };

    strict = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Fail evaluation when a non-optional slot or inline token has no matching variable.";
    };

    keepMarkers = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Preserve comment markers in the rendered output.";
    };

    vars = lib.mkOption {
      type = lib.types.attrsOf lib.types.anything;
      default = { };
      description = "Variables and replacement snippets exposed to spliced config files (nested attrsets addressed via dot paths).";
    };

    render = lib.mkOption {
      type = lib.types.raw;
      readOnly = true;
      description = "Render a string using `config.splice` settings and `vars`.";
    };

    renderWith = lib.mkOption {
      type = lib.types.raw;
      readOnly = true;
      description = "Render a string with extra variables merged over `config.splice.vars`.";
    };

    renderFile = lib.mkOption {
      type = lib.types.raw;
      readOnly = true;
      description = "Read and render a file path using `config.splice` settings and `vars`.";
    };

    renderFileWith = lib.mkOption {
      type = lib.types.raw;
      readOnly = true;
      description = "Read and render a file path with extra variables merged over `config.splice.vars`.";
    };

    renderDir = lib.mkOption {
      type = lib.types.raw;
      readOnly = true;
      description = "Recursively render all files in a directory into a `{ relPath = text; }` attrset.";
    };

    renderDirWith = lib.mkOption {
      type = lib.types.raw;
      readOnly = true;
      description = "Recursively render all files in a directory with extra variables merged over `config.splice.vars`.";
    };
  };

  config.splice = {
    inherit (splicer)
      render
      renderWith
      renderFile
      renderFileWith
      renderDir
      renderDirWith
      ;
  };
}
