# nix-splice

Pure-Nix, indentation-aware config templating using comment markers. Keep real config files valid in your editor and override blocks or values per host.

## Example

Start with a normal config file (`niri/config.kdl`):

```kdl
// @splice:begin monitors
output "eDP-1" {
    mode "1920x1080@60"
    // @splice:next scale @splice:monitor.scale@
    scale 1.0
}
// @splice:end monitors

input {
    // @splice:if isLaptop
    touchpad {
        natural-scroll
    }
    // @splice:endif
    keyboard {
        xkb {
            layout "@splice:keyboard.layout|us@"
            variant "@splice:keyboard.variant?@"
        }
    }
}
```

Then splice values from Nix.

### Flake input

```nix
inputs.nix-splice.url = "github:flyewic/nix-splice";
```

### NixOS / Hjem / Home Manager

Import `nixosModules.default`, `hjemModules.default`, or `homeManagerModules.default`:

```nix
{ inputs, ... }:
{
  imports = [ inputs.nix-splice.hjemModules.default ];

  splice = {
    # prefix = "nixos"; # optional, defaults to "splice"
    vars = {
      isLaptop = true;
      keyboard = { layout = "se"; variant = "nodeadkeys"; };
      monitors = ''
        output "eDP-1" {
            mode "3072x1920@165.002"
            scale 1.6
        }
      '';
    };

    # Declarative file & directory wiring:
    xdgConfigFiles."niri/config.kdl" = ./niri/config.kdl;
    xdgConfigDirs."waybar" = ./waybar;

    # Or with per-file / per-dir overrides:
    xdgConfigFiles."alacritty/alacritty.toml" = {
      source = ./alacritty.toml;
      vars.fontSize = 14;
    };
  };
}
```

Platform options:
- **Hjem / Home Manager**: `splice.xdgConfigFiles`, `splice.xdgConfigDirs`, `splice.files` (wire into `xdg.config.files` / `xdg.configFile` and `files` / `home.file`).
- **NixOS**: `splice.etc`, `splice.etcDirs` (wire into `environment.etc`).
- **All modules**: `splice.prefix`, `splice.strict`, `splice.keepMarkers`, `splice.vars`, plus `config.splice.render*` helpers.

### Standalone `lib`

```nix
let
  inherit (inputs.nix-splice.lib) mkSplicer;

  splicer = mkSplicer {
    vars = {
      isLaptop = false;
      monitor.scale = 1.5;
      keyboard = { layout = "us"; variant = ""; };
      monitors = null; # keep the default block from the file
    };
  };
in
splicer.renderFile ./niri/config.kdl
```

## Markers

Recognizes `#`, `//`, `--`, `;`, `%`, `/* ... */`, and `<!-- ... -->` comments. Inserted snippets match the marker's indentation. Missing required vars and mismatched markers fail evaluation.

| Syntax | Behavior |
| --- | --- |
| `@splice:begin key` ... `@splice:end key` | Replaces the block when `key` is set; keeps the default body when unset or `null`. |
| `@splice:if [!]key` / `@splice:else` / `@splice:endif` | Conditional block (nestable, truthy check). |
| `@splice:next <template>` | Replaces the following line when all required tokens in `<template>` are set; otherwise keeps the next line. |
| `@splice:key` / `@splice:key?` | Inserts a single- or multi-line snippet (`?` omits the line if unset). |
| `@splice:a.b@` / `@splice:a.b?@` / `@splice:a.b\|fallback@` | Inline lookup for strings, numbers, bools, paths, derivations, and lists. |
| `@@splice:` | Escapes to a literal `@splice:`. |

## Tests

```bash
nix flake check
```

## License

MIT
