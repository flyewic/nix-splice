{ lib }:
let
  inherit (import ./engine.nix { inherit lib; }) splice;

  # Recursively list all regular files under `dir` as `{ rel, full }` records.
  # Symlinks to directories are traversed safely instead of crashing `builtins.readFile`.
  listFilesRel =
    dir: relPrefix:
    let
      entries = builtins.readDir dir;
    in
    lib.concatLists (
      lib.mapAttrsToList (
        name: kind:
        let
          rel = if relPrefix == "" then name else "${relPrefix}/${name}";
          full = dir + "/${name}";
        in
        if kind == "directory" then
          listFilesRel full rel
        else if kind == "regular" then
          [
            {
              inherit rel full;
            }
          ]
        else if kind == "symlink" then
          if (builtins.tryEval (builtins.readDir full)).success then
            listFilesRel full rel
          else
            [
              {
                inherit rel full;
              }
            ]
        else
          [ ]
      ) entries
    );

  spliceFile =
    {
      path,
      vars ? { },
      prefix ? "splice",
      strict ? true,
      keepMarkers ? false,
      sourceName ? toString path,
    }:
    splice {
      text = builtins.readFile path;
      inherit
        vars
        prefix
        strict
        keepMarkers
        sourceName
        ;
    };

  spliceDir =
    {
      dir,
      vars ? { },
      prefix ? "splice",
      strict ? true,
      keepMarkers ? false,
      filter ? (_relPath: true),
    }:
    let
      files = builtins.filter (f: filter f.rel) (listFilesRel dir "");
    in
    builtins.listToAttrs (
      map (f: {
        name = f.rel;
        value = spliceFile {
          path = f.full;
          inherit
            vars
            prefix
            strict
            keepMarkers
            ;
        };
      }) files
    );

  # Create a pre-configured splicer bound to shared `vars`, `prefix`, `strict`, and `keepMarkers`.
  mkSplicer =
    {
      vars ? { },
      prefix ? "splice",
      strict ? true,
      keepMarkers ? false,
    }:
    let
      mergeVars = extra: if extra == { } then vars else lib.recursiveUpdate vars extra;

      renderWith =
        extraVars: text:
        splice {
          inherit
            text
            prefix
            strict
            keepMarkers
            ;
          vars = mergeVars extraVars;
        };

      renderFileWith =
        extraVars: path:
        spliceFile {
          inherit
            path
            prefix
            strict
            keepMarkers
            ;
          vars = mergeVars extraVars;
        };

      renderDirWith =
        extraVars: dir:
        spliceDir {
          inherit
            dir
            prefix
            strict
            keepMarkers
            ;
          vars = mergeVars extraVars;
        };
    in
    {
      inherit
        vars
        prefix
        strict
        keepMarkers
        renderWith
        renderFileWith
        renderDirWith
        ;

      render = renderWith { };
      renderFile = renderFileWith { };
      renderDir = renderDirWith { };
    };
in
{
  inherit
    splice
    spliceFile
    spliceDir
    mkSplicer
    ;
}
