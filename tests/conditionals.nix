{ spliceLib, helpers }:
let
  inherit (spliceLib) splice;
  inherit (helpers) fails;
in
{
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
}
