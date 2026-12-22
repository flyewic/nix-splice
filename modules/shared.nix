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

  renderOptions =
    lib.mapAttrs
      (
        _: description:
        lib.mkOption {
          type = lib.types.raw;
          readOnly = true;
          inherit description;
        }
      )
      {
        render = "Render a string using `config.splice` settings and `vars`.";
        renderWith = "Render a string with extra variables merged over `config.splice.vars`.";
        renderFile = "Read and render a file path using `config.splice` settings and `vars`.";
        renderFileWith = "Read and render a file path with extra variables merged over `config.splice.vars`.";
        renderDir = "Recursively render all files in a directory into a `{ relPath = text; }` attrset.";
        renderDirWith = "Recursively render all files in a directory with extra variables merged over `config.splice.vars`.";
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
  }
  // renderOptions;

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
