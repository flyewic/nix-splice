{ spliceLib, helpers }:
let
  inherit (spliceLib) splice;
  inherit (helpers) fails;
in
{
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
}
