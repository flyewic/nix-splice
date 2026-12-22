{
  lib,
  spliceLib,
  helpers,
}:
let
  inherit (helpers)
    stubHjem
    stubHm
    stubEtc
    modEval
    ;
in
{
  testSharedModule = {
    expr = modEval.config.splice.render ''
      layout = "@nixos:keyboard.layout@"
      variant = "@nixos:keyboard.variant@"
      hardware_cursor = @nixos:hardwareCursor@
    '';
    expected = ''
      layout = "se"
      variant = "nodeadkeys"
      hardware_cursor = false
    '';
  };

  testHjemModuleDeclarativeWiring = {
    expr =
      let
        eval = lib.evalModules {
          modules = [
            stubHjem
            (import ../modules/hjem.nix { inherit spliceLib; })
            {
              splice.vars.theme.bg = "#1e1e2e";
              splice.vars.item = "base";
            }
            {
              splice = {
                vars.scale = 1.6;
                vars.extra = true;
                xdgConfigFiles = {
                  "niri/main.kdl" = ./fixtures/main.kdl;
                  "niri/override.kdl" = {
                    source = ./fixtures/main.kdl;
                    vars.item = "custom";
                  };
                };
                xdgConfigDirs = {
                  "myapps" = ./fixtures/dir;
                };
                files.".myrc" = ./fixtures/dir/app.toml;
              };
            }
          ];
        };
      in
      {
        xdg = eval.config.xdg.config.files;
        home = eval.config.files;
      };
    expected = {
      xdg = {
        "niri/main.kdl".text = ''
          section {
              key "base"
              extra true
          }
        '';
        "niri/override.kdl".text = ''
          section {
              key "custom"
              extra true
          }
        '';
        "myapps/app.toml".text = "theme = \"#1e1e2e\"\n";
        "myapps/sub/display.kdl".text = "scale 1.6\n";
      };
      home = {
        ".myrc".text = "theme = \"#1e1e2e\"\n";
      };
    };
  };

  testNixosAndHomeManagerDeclarativeWiring = {
    expr =
      let
        nixosEval = lib.evalModules {
          modules = [
            stubEtc
            (import ../modules/nixos.nix { inherit spliceLib; })
            {
              splice = {
                vars.theme.bg = "#abcdef";
                etc."app.toml" = ./fixtures/dir/app.toml;
                etcDirs."" = {
                  source = ./fixtures/dir;
                  filter = rel: lib.hasSuffix ".toml" rel;
                };
              };
            }
          ];
        };
        hmEval = lib.evalModules {
          modules = [
            stubHm
            (import ../modules/home-manager.nix { inherit spliceLib; })
            {
              splice = {
                vars.theme.bg = "#112233";
                xdgConfigFiles."app.toml" = ./fixtures/dir/app.toml;
                files.".app.toml" = ./fixtures/dir/app.toml;
              };
            }
          ];
        };
      in
      {
        etc = nixosEval.config.environment.etc;
        hmXdg = hmEval.config.xdg.configFile;
        hmHome = hmEval.config.home.file;
      };
    expected = {
      etc = {
        "app.toml".text = "theme = \"#abcdef\"\n";
      };
      hmXdg = {
        "app.toml".text = "theme = \"#112233\"\n";
      };
      hmHome = {
        ".app.toml".text = "theme = \"#112233\"\n";
      };
    };
  };

  testModuleDuplicateImportAndCrossModuleOverride = {
    expr =
      let
        hjemMod = import ../modules/hjem.nix { inherit spliceLib; };
        eval = lib.evalModules {
          modules = [
            stubHjem
            hjemMod
            hjemMod
            {
              splice = {
                vars = {
                  item = "base";
                  extra = false;
                  theme.bg = "#123456";
                };
                xdgConfigFiles = {
                  "niri/main.kdl" = ./fixtures/main.kdl;
                  "store.toml" = "${./fixtures/dir/app.toml}";
                };
              };
            }
            {
              splice.xdgConfigFiles."niri/main.kdl".vars.item = "overridden";
            }
          ];
        };
      in
      eval.config.xdg.config.files;
    expected = {
      "niri/main.kdl".text = ''
        section {
            key "overridden"
        }
      '';
      "store.toml".text = "theme = \"#123456\"\n";
    };
  };
}
