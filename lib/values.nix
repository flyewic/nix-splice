{ lib }:
let
  missingSentinel = {
    __nixSpliceMissing = true;
  };

  # Stringify a Nix value sensibly for config files.
  # Booleans become "true"/"false", floats avoid trailing zeros, and derivations/paths work directly.
  valueToString =
    v:
    if builtins.isString v then
      v
    else if builtins.isBool v then
      if v then "true" else "false"
    else if builtins.isInt v then
      toString v
    else if builtins.isFloat v then
      builtins.toJSON v
    else if builtins.isList v then
      lib.concatMapStringsSep "\n" valueToString v
    else if builtins.isPath v then
      toString v
    else if builtins.isAttrs v && (v ? outPath || v ? __toString) then
      toString v
    else
      throw "nix-splice: unsupported value type (${builtins.typeOf v}); expected string, bool, int, float, path, derivation, or list";

  # Truthiness for `@splice:if` conditions.
  isTruthy =
    v:
    if v == null then
      false
    else if builtins.isBool v then
      v
    else if builtins.isString v then
      v != ""
    else if builtins.isList v then
      v != [ ]
    else if builtins.isInt v || builtins.isFloat v then
      v != 0
    else if builtins.isAttrs v then
      v != { }
    else
      true;

  # Look up a key in `vars`. Supports both literal dotted keys and nested attrsets.
  # Null values are treated as unset so hosts can clear/skip optional slots.
  lookupVar =
    vars: key:
    if builtins.hasAttr key vars then
      let
        v = vars.${key};
      in
      if v == null then
        { found = false; }
      else
        {
          found = true;
          value = v;
        }
    else
      let
        parts = lib.splitString "." key;
        v = lib.attrByPath parts missingSentinel vars;
      in
      if (builtins.isAttrs v && v ? __nixSpliceMissing) || v == null then
        { found = false; }
      else
        {
          found = true;
          value = v;
        };
in
{
  inherit
    missingSentinel
    valueToString
    isTruthy
    lookupVar
    ;
}
