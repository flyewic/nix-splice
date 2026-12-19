{ lib, spliceLib }:
let
  inherit (spliceLib)
    splice
    spliceFile
    spliceDir
    mkSplicer
    ;

  fails = expr: !(builtins.tryEval (builtins.deepSeq expr expr)).success;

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
lib.runTests {
  testBlockReplaceIndented = {
    expr = splice {
      text = ''
        input {
            // @splice:begin keyboard
            layout "us"
            // @splice:end keyboard
        }
      '';
      vars.keyboard = ''
        xkb {
            layout "se"
            variant "nodeadkeys"
        }
      '';
    };
    expected = ''
      input {
          xkb {
              layout "se"
              variant "nodeadkeys"
          }
      }
    '';
  };

  testBlockReplaceTabIndent = {
    expr = splice {
      text = "root:\n\t# @splice:begin items\n\t- old\n\t# @splice:end items\n";
      vars.items = "  - a\n\n  - b\n";
    };
    expected = "root:\n\t- a\n\n\t- b\n";
  };

  testBlockDefaultFallbackWithInline = {
    expr = splice {
      text = ''
        # @splice:begin monitors
        output "@splice:monitor.name|eDP-1@" {
            scale @splice:monitor.scale|1.5@
        }
        # @splice:end monitors
      '';
      vars = { };
    };
    expected = ''
      output "eDP-1" {
          scale 1.5
      }
    '';
  };

  testBlockClearWithEmptyString = {
    expr = splice {
      text = ''
        before
        // @splice:begin extra
        default line
        // @splice:end extra
        after
      '';
      vars.extra = "";
    };
    expected = ''
      before
      after
    '';
  };

  testSingleLineSlotAndCommentStyles = {
    expr = splice {
      text = ''
        -- @splice:luaBlock
        ; @splice:iniBlock
        /* @splice:cBlock */
        <!-- @splice:opt? -->
      '';
      vars = {
        luaBlock = "local x = 1";
        iniBlock = "key = val";
        cBlock = "int y = 2;";
      };
    };
    expected = ''
      local x = 1
      key = val
      int y = 2;
    '';
  };

  testInlineTypesAndNestedPaths = {
    expr = splice {
      text = ''
        layout = "@splice:kb.layout@"
        variant = "@splice:kb.variant?@"
        cursor = @splice:cursor.hw@
        gap = @splice:gap@
        fallback = "@splice:missing|Super@"
      '';
      vars = {
        kb.layout = "se";
        cursor.hw = false;
        gap = 4;
      };
    };
    expected = ''
      layout = "se"
      variant = ""
      cursor = false
      gap = 4
      fallback = "Super"
    '';
  };

  testCustomPrefixAndKeepMarkers = {
    expr = splice {
      prefix = "nixos";
      keepMarkers = true;
      text = ''
        # @nixos:begin slot
        old
        # @nixos:end slot
      '';
      vars.slot = "new";
    };
    expected = ''
      # @nixos:begin slot
      new
      # @nixos:end slot
    '';
  };

  testListValues = {
    expr = splice {
      text = ''
        section {
          # @splice:lines
        }
      '';
      vars.lines = [
        "one"
        "two"
      ];
    };
    expected = ''
      section {
        one
        two
      }
    '';
  };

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

  testErrorOnUnclosedBegin = {
    expr = fails (splice {
      text = "# @splice:begin foo\nbar\n";
      vars = { };
    });
    expected = true;
  };

  testErrorOnMismatchedEnd = {
    expr = fails (splice {
      text = "# @splice:begin foo\n# @splice:end bar\n";
      vars = { };
    });
    expected = true;
  };

  testErrorOnStrayEnd = {
    expr = fails (splice {
      text = "# @splice:end foo\n";
      vars = { };
    });
    expected = true;
  };

  testErrorOnMissingStrictVar = {
    expr = fails (splice {
      text = "x = @splice:nope@\n";
      vars = { };
      strict = true;
    });
    expected = true;
  };

  testErrorOnMissingStrictSlot = {
    expr = fails (splice {
      text = "# @splice:nope\n";
      vars = { };
      strict = true;
    });
    expected = true;
  };

  testErrorOnNestedBegin = {
    expr = fails (splice {
      text = ''
        # @splice:begin outer
        # @splice:begin inner
        # @splice:end inner
        # @splice:end outer
      '';
      vars = { };
    });
    expected = true;
  };

  testCrlfPreserved = {
    expr = splice {
      text = "root:\r\n  # @splice:begin block\r\n  old\r\n  # @splice:end block\r\n";
      vars.block = "a: 1\r\nb: 2\r\n";
    };
    expected = "root:\r\n  a: 1\r\n  b: 2\r\n";
  };

  testEmptyAndSingleNewlineAndNoTrailingNewline = {
    expr = {
      empty = splice {
        text = "";
        vars = { };
      };
      justNewline = splice {
        text = "\n";
        vars = { };
      };
      noTrailing = splice {
        text = "a = @splice:x@";
        vars.x = "ok";
      };
    };
    expected = {
      empty = "";
      justNewline = "\n";
      noTrailing = "a = ok";
    };
  };

  testRepeatedCommentPrefixes = {
    expr = splice {
      text = ''
        ## @splice:a
        /// @splice:b
        --- @splice:c
        ;;; @splice:d
        %% @splice:e
      '';
      vars = {
        a = "1";
        b = "2";
        c = "3";
        d = "4";
        e = "5";
      };
    };
    expected = ''
      1
      2
      3
      4
      5
    '';
  };

  testMultipleInlineTokensAndUnrelatedAtSymbols = {
    expr = splice {
      text = ''
        email = "me@example.com"
        mode = "@splice:res@@165.002"
        pair = "@splice:a@ / @splice:b@"
        pipeDefault = "@splice:missing|foo|bar|baz@"
        emptyDefault = "@splice:missing|@"
      '';
      vars = {
        res = "3072x1920";
        a = "left";
        b = "right";
      };
    };
    expected = ''
      email = "me@example.com"
      mode = "3072x1920@165.002"
      pair = "left / right"
      pipeDefault = "foo|bar|baz"
      emptyDefault = ""
    '';
  };

  testNoRecursiveExpansion = {
    expr = splice {
      text = ''
        # @splice:payload
        inline = "@splice:token@"
      '';
      vars = {
        payload = "# @splice:begin boom\n@splice:secret@";
        token = "@splice:secret@";
        secret = "LEAKED";
      };
    };
    expected = ''
      # @splice:begin boom
      @splice:secret@
      inline = "@splice:secret@"
    '';
  };

  testDottedBlockNameAndFlatVsNestedVars = {
    expr = splice {
      text = ''
        // @splice:begin monitors.niri
        default
        // @splice:end monitors.niri
        flat = "@splice:a.b@"
        nested = "@splice:c.d@"
        nonAttrParent = "@splice:scalar.child?@"
      '';
      vars = {
        monitors.niri = "output \"DP-1\" {}";
        "a.b" = "flat-val";
        c.d = "nested-val";
        scalar = "not-an-attrset";
      };
    };
    expected = ''
      output "DP-1" {}
      flat = "flat-val"
      nested = "nested-val"
      nonAttrParent = ""
    '';
  };

  testEmptyDefaultBlockAndNonStrictMode = {
    expr = splice {
      strict = false;
      text = ''
        # @splice:begin emptyBlock
        # @splice:end emptyBlock
        # @splice:missingSlot
        x = "@splice:missingInline@"
      '';
      vars = { };
    };
    expected = ''
      x = ""
    '';
  };

  testRegexSpecialCharsInPrefix = {
    expr = splice {
      prefix = "my.nix+";
      text = ''
        # @my.nix+:begin slot
        old
        # @my.nix+:end slot
        val = "@my.nix+:v@"
      '';
      vars = {
        slot = "new";
        v = "42";
      };
    };
    expected = ''
      new
      val = "42"
    '';
  };

  testConditionalIfElseAndNegation = {
    expr = splice {
      text = ''
        // @splice:if isLaptop
        touchpad { natural-scroll }
        // @splice:else
        mouse { accel-profile "flat" }
        // @splice:endif
        // @splice:if !isLaptop
        desktop-only
        // @splice:endif
        // @splice:if hasNvidia
        nvidia-only @splice:doesNotExist@
        // @splice:endif
      '';
      vars = {
        isLaptop = true;
        hasNvidia = false;
      };
    };
    expected = ''
      touchpad { natural-scroll }
    '';
  };

  testConditionalNested = {
    expr = splice {
      text = ''
        # @splice:if a
        a-on
        # @splice:if b
        b-on
        # @splice:else
        b-off
        # @splice:endif
        # @splice:else
        # @splice:if b
        never
        # @splice:endif
        a-off
        # @splice:endif
      '';
      vars = {
        a = true;
        b = false;
      };
    };
    expected = ''
      a-on
      b-off
    '';
  };

  testConditionalErrors = {
    expr = {
      unclosedIf = fails (splice {
        text = "# @splice:if a\nx\n";
        vars.a = true;
      });
      strayElse = fails (splice {
        text = "# @splice:else\n";
        vars = { };
      });
      strayEndif = fails (splice {
        text = "# @splice:endif\n";
        vars = { };
      });
      duplicateElse = fails (splice {
        text = "# @splice:if a\n# @splice:else\n# @splice:else\n# @splice:endif\n";
        vars.a = true;
      });
    };
    expected = {
      unclosedIf = true;
      strayElse = true;
      strayEndif = true;
      duplicateElse = true;
    };
  };

  testNextLineOverrideSetAndUnset = {
    expr = splice {
      text = ''
        // @splice:begin monitors
        output "eDP-1" {
            // @splice:next scale @splice:monitor.scale@
            scale 1.0
        }
        // @splice:end monitors
        section {
            # @splice:next font_size = @splice:fontSize@
            font_size = 12
            // @splice:next scale @splice:scale@
            scale 1.0
            /* @splice:next int x = @splice:cVal@; */
            int x = 0;
        }
      '';
      vars = {
        monitor.scale = 1.5;
        fontSize = 14;
        cVal = 99;
      };
    };
    expected = ''
      output "eDP-1" {
          scale 1.5
      }
      section {
          font_size = 14
          scale 1.0
          int x = 99;
      }
    '';
  };

  testNextLineErrorAtEof = {
    expr = fails (splice {
      text = "# @splice:next font_size = @splice:fontSize@\n";
      vars.fontSize = 14;
    });
    expected = true;
  };

  testEscapeHatch = {
    expr = splice {
      text = ''
        literal = "@@splice:foo@"
        comment = "// @@splice:begin bar"
        mixed = "@@splice:x@ and @splice:x@"
      '';
      vars.x = "ok";
    };
    expected = ''
      literal = "@splice:foo@"
      comment = "// @splice:begin bar"
      mixed = "@splice:x@ and ok"
    '';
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
      s.renderDir ./fixtures/dir;
    expected = {
      "app.toml" = "theme = \"#1e1e2e\"\n";
      "sub/display.kdl" = "scale 1.6\n";
    };
  };

  testHjemModuleDeclarativeWiring = {
    expr =
      let
        stubHjem = {
          options = {
            xdg.config.files = lib.mkOption {
              type = lib.types.attrsOf (lib.types.attrsOf lib.types.anything);
              default = { };
            };
            files = lib.mkOption {
              type = lib.types.attrsOf (lib.types.attrsOf lib.types.anything);
              default = { };
            };
          };
        };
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
        stubEtc = {
          options.environment.etc = lib.mkOption {
            type = lib.types.attrsOf (lib.types.attrsOf lib.types.anything);
            default = { };
          };
        };
        stubHm = {
          options = {
            xdg.configFile = lib.mkOption {
              type = lib.types.attrsOf (lib.types.attrsOf lib.types.anything);
              default = { };
            };
            home.file = lib.mkOption {
              type = lib.types.attrsOf (lib.types.attrsOf lib.types.anything);
              default = { };
            };
          };
        };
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

  testBeginDefaultBlankLinesAndNext = {
    expr = {
      emptyOptSlot = splice {
        text = "a\n# @splice:begin b\n# @splice:opt?\n# @splice:end b\nc\n";
        vars = { };
      };
      singleBlankLine = splice {
        text = "a\n# @splice:begin b\n\n# @splice:end b\nc\n";
        vars = { };
      };
      nextBeforeBlank = splice {
        text = "# @splice:begin b\n# @splice:next x = @splice:x@\n\n# @splice:end b\n";
        vars.x = 1;
      };
    };
    expected = {
      emptyOptSlot = "a\nc\n";
      singleBlankLine = "a\n\nc\n";
      nextBeforeBlank = "x = 1\n";
    };
  };

  testMalformedDirectives = {
    expr = {
      bareBegin = fails (splice {
        text = "# @splice:begin\n";
        vars.begin = "nope";
      });
      bareIf = fails (splice {
        text = "# @splice:if\n";
        vars."if" = "nope";
      });
      bareNext = fails (splice {
        text = "# @splice:next\n";
        vars.next = "nope";
      });
    };
    expected = {
      bareBegin = true;
      bareIf = true;
      bareNext = true;
    };
  };

  testReindentMixedTabsAndSpaces = {
    expr = splice {
      text = "root:\n  # @splice:body\n";
      vars.body = "\tfoo\n    bar\n";
    };
    expected = "root:\n  \tfoo\n      bar\n";
  };

  testDerivationAndToStringValues = {
    expr = splice {
      text = "bin = @splice:pkg@/bin/app\ncustom = @splice:obj@\n";
      vars = {
        pkg = {
          outPath = "/nix/store/fake-app";
        };
        obj = {
          __toString = _: "hello-obj";
        };
      };
    };
    expected = "bin = /nix/store/fake-app/bin/app\ncustom = hello-obj\n";
  };

  testKeepMarkersAllDirectives = {
    expr = splice {
      keepMarkers = true;
      text = ''
        # @splice:if flag
        # @splice:next x = @splice:x@
        x = 0
        # @splice:else
        skipped
        # @splice:endif
        # @splice:slot
      '';
      vars = {
        flag = true;
        x = 5;
        slot = "val";
      };
    };
    expected = ''
      # @splice:if flag
      # @splice:next x = @splice:x@
      x = 5
      # @splice:else
      # @splice:endif
      # @splice:slot
      val
    '';
  };

  testModuleDuplicateImportAndCrossModuleOverride = {
    expr =
      let
        stubHjem = {
          options = {
            xdg.config.files = lib.mkOption {
              type = lib.types.attrsOf (lib.types.attrsOf lib.types.anything);
              default = { };
            };
            files = lib.mkOption {
              type = lib.types.attrsOf (lib.types.attrsOf lib.types.anything);
              default = { };
            };
          };
        };
        hjemMod = import ../modules/hjem.nix { inherit spliceLib; };
        eval = lib.evalModules {
          modules = [
            stubHjem
            hjemMod
            hjemMod
            {
              splice.vars = {
                item = "base";
                extra = false;
                theme.bg = "#123456";
              };
              splice.xdgConfigFiles."niri/main.kdl" = ./fixtures/main.kdl;
              splice.xdgConfigFiles."store.toml" = "${./fixtures/dir/app.toml}";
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
