{ spliceLib, helpers }:
let
  inherit (spliceLib) splice;
  inherit (helpers) fails;
in
{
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
}
