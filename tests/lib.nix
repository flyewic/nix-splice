{
  lib,
  spliceLib,
  helpers,
}:
let
  inherit (spliceLib) spliceFile spliceDir mkSplicer;
  inherit (helpers) fails;
in
{
  testMkSplicerAndRenderWith = {
    expr =
      let
        s = mkSplicer {
          prefix = "nixos";
          vars.a = "base";
        };
      in
      s.renderWith { b = "override"; } "@nixos:a@ + @nixos:b@";
    expected = "base + override";
  };

  testSpliceFileAndSourceName = {
    expr = {
      rendered = spliceFile {
        path = ./fixtures/main.kdl;
        vars = {
          item = "hello";
          extra = true;
        };
        sourceName = "custom/main.kdl";
      };
      missingFails = fails (spliceFile {
        path = ./fixtures/main.kdl;
        vars = { };
        sourceName = "custom/main.kdl";
      });
    };
    expected = {
      rendered = ''
        section {
            key "hello"
            extra true
        }
      '';
      missingFails = true;
    };
  };

  testSpliceDirAndRenderDir = {
    expr =
      let
        s = mkSplicer {
          vars = {
            theme.bg = "#1e1e2e";
            scale = 1.6;
          };
        };
      in
      {
        all = s.renderDir ./fixtures/dir;
        filtered = spliceDir {
          dir = ./fixtures/dir;
          vars.theme.bg = "#1e1e2e";
          filter = rel: lib.hasSuffix ".toml" rel;
        };
      };
    expected = {
      all = {
        "app.toml" = "theme = \"#1e1e2e\"\n";
        "sub/display.kdl" = "scale 1.6\n";
      };
      filtered = {
        "app.toml" = "theme = \"#1e1e2e\"\n";
      };
    };
  };
}
