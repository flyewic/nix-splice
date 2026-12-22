# Shared option types and rendering helpers for platform modules (NixOS, Hjem, Home Manager).
{ spliceLib, lib }:
let
  mkEntryType =
    {
      sourceDesc,
      extraOptions ? { },
    }:
    lib.types.coercedTo lib.types.path (source: { inherit source; }) (
      lib.types.submodule {
        options = {
          source = lib.mkOption {
            type = lib.types.path;
            description = sourceDesc;
          };
          vars = lib.mkOption {
            type = lib.types.attrsOf lib.types.anything;
            default = { };
            description = "Extra variables merged over `config.splice.vars` for this entry.";
          };
          prefix = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Override `config.splice.prefix` for this entry.";
          };
          strict = lib.mkOption {
            type = lib.types.nullOr lib.types.bool;
            default = null;
            description = "Override `config.splice.strict` for this entry.";
          };
          keepMarkers = lib.mkOption {
            type = lib.types.nullOr lib.types.bool;
            default = null;
            description = "Override `config.splice.keepMarkers` for this entry.";
          };
        }
        // extraOptions;
      }
    );

  fileEntryType = mkEntryType {
    sourceDesc = "Template file path to splice.";
  };

  dirEntryType = mkEntryType {
    sourceDesc = "Template directory path to recursively splice.";
    extraOptions.filter = lib.mkOption {
      type = lib.types.functionTo lib.types.bool;
      default = _relPath: true;
      description = "Predicate on relative paths to include when splicing the directory.";
    };
  };

  resolveArgs = cfg: entry: {
    vars = if entry.vars == { } then cfg.vars else lib.recursiveUpdate cfg.vars entry.vars;
    prefix = if entry.prefix != null then entry.prefix else cfg.prefix;
    strict = if entry.strict != null then entry.strict else cfg.strict;
    keepMarkers = if entry.keepMarkers != null then entry.keepMarkers else cfg.keepMarkers;
  };

  renderFileEntries =
    cfg: entries:
    lib.mapAttrs (_: entry: {
      text = spliceLib.spliceFile ({ path = entry.source; } // resolveArgs cfg entry);
    }) entries;

  # Returns a list of attrsets (one per declared directory) suitable for `lib.mkMerge`.
  # Uses `lib.mkDefault` so explicit file entries override directory entries cleanly, while
  # collisions between two directory entries still fail evaluation.
  renderDirEntries =
    cfg: entries:
    lib.mapAttrsToList (
      targetPrefix: entry:
      let
        rendered = spliceLib.spliceDir (
          {
            dir = entry.source;
            inherit (entry) filter;
          }
          // resolveArgs cfg entry
        );
      in
      lib.mapAttrs' (
        relPath: text:
        let
          fullPath = if targetPrefix == "" then relPath else "${targetPrefix}/${relPath}";
        in
        lib.nameValuePair fullPath { text = lib.mkDefault text; }
      ) rendered
    ) entries;

  mkRenderedEntries =
    {
      cfg,
      attrPath,
      files ? { },
      dirs ? { },
    }:
    lib.mkIf (files != { } || dirs != { }) (
      lib.setAttrByPath attrPath (
        lib.mkMerge ((renderDirEntries cfg dirs) ++ [ (renderFileEntries cfg files) ])
      )
    );

  # Factory for user-level modules (Hjem and Home Manager).
  mkUserModule =
    {
      key,
      xdgAttrPath,
      homeAttrPath,
      xdgOptionName,
      homeOptionName,
    }:
    { config, ... }:
    let
      cfg = config.splice;
    in
    {
      inherit key;
      imports = [ (import ./shared.nix { inherit spliceLib; }) ];

      options.splice = {
        xdgConfigFiles = lib.mkOption {
          type = lib.types.attrsOf fileEntryType;
          default = { };
          description = "Template files to splice into `${xdgOptionName}.<name>.text`. Accepts a path or `{ source, vars, prefix, strict, keepMarkers }`.";
        };

        xdgConfigDirs = lib.mkOption {
          type = lib.types.attrsOf dirEntryType;
          default = { };
          description = "Template directories to recursively splice into `${xdgOptionName}`. Keys are target prefixes under `$XDG_CONFIG_HOME` (use `\"\"` for root).";
        };

        files = lib.mkOption {
          type = lib.types.attrsOf fileEntryType;
          default = { };
          description = "Template files to splice into `${homeOptionName}.<name>.text` (`$HOME`-relative).";
        };
      };

      config = lib.mkMerge [
        (mkRenderedEntries {
          inherit cfg;
          attrPath = xdgAttrPath;
          files = cfg.xdgConfigFiles;
          dirs = cfg.xdgConfigDirs;
        })
        (mkRenderedEntries {
          inherit cfg;
          inherit (cfg) files;
          attrPath = homeAttrPath;
        })
      ];
    };
in
{
  inherit
    fileEntryType
    dirEntryType
    renderFileEntries
    renderDirEntries
    mkRenderedEntries
    mkUserModule
    ;
}
