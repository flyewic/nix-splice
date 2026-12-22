{ lib, values }:
let
  inherit (values) lookupVar valueToString;

  # Inline token regex:
  #   Group 0: escaped `@@<prefix>:` (or null)
  #   Group 1: key
  #   Group 2: optional `?` (or null)
  #   Group 3: `|default` (or null)
  #   Group 4: default value (or null)
  mkTokenRe =
    prefix:
    let
      p = lib.escapeRegex prefix;
    in
    "(@@${p}:)|@${p}:([A-Za-z0-9_.-]+)(\\?)?(\\|([^@]*))?@";

  # Check whether every required inline token (no `?`, no `|default`) in `line` is found in `vars`.
  allRequiredInlineFound =
    { tokenRe, vars }:
    line:
    let
      tokens = builtins.filter (p: builtins.isList p && builtins.elemAt p 0 == null) (
        builtins.split tokenRe line
      );
    in
    builtins.all (
      part:
      let
        key = builtins.elemAt part 1;
        isOptional = builtins.elemAt part 2 != null;
        hasDefault = builtins.elemAt part 3 != null;
      in
      if isOptional || hasDefault then true else (lookupVar vars key).found
    ) tokens;

  # Render inline `@<prefix>:<key>[?][|default]@` tokens and `@@<prefix>:` escapes.
  renderInline =
    {
      prefix,
      tokenRe,
      markerNeedle,
      vars,
      strict,
      sourceName,
      lineNo,
    }:
    line:
    if !(lib.hasInfix markerNeedle line) then
      line
    else
      lib.concatMapStrings (
        part:
        if builtins.isString part then
          part
        else if builtins.elemAt part 0 != null then
          "@${prefix}:"
        else
          let
            key = builtins.elemAt part 1;
            isOptional = builtins.elemAt part 2 != null;
            hasDefault = builtins.elemAt part 3 != null;
            defaultVal = builtins.elemAt part 4;
            res = lookupVar vars key;
          in
          if res.found then
            valueToString res.value
          else if hasDefault then
            defaultVal
          else if isOptional || !strict then
            ""
          else
            throw "nix-splice: ${sourceName}:${toString lineNo}: missing variable '${key}'"
      ) (builtins.split tokenRe line);

  commentOpen = "(#+|//+|-{2,}|;+|%+|/\\*|<!--)";
  commentClose = "([ \t]*(\\*/|-->))?[ \t]*";

  mkPatterns =
    prefix:
    let
      p = lib.escapeRegex prefix;
      dirPrefix = "^([ \t]*)${commentOpen}[ \t]*@${p}:";
    in
    {
      beginRe = "${dirPrefix}begin[ \t]+([A-Za-z0-9_.-]+)${commentClose}$";
      endRe = "${dirPrefix}end[ \t]+([A-Za-z0-9_.-]+)${commentClose}$";
      ifRe = "${dirPrefix}if[ \t]+(!)?([A-Za-z0-9_.-]+)${commentClose}$";
      elseRe = "${dirPrefix}else${commentClose}$";
      endifRe = "${dirPrefix}endif${commentClose}$";
      nextRe = "${dirPrefix}next[ \t]+(.*)$";
      slotRe = "${dirPrefix}([A-Za-z0-9_.-]+)(\\?)?${commentClose}$";
    };
in
{
  inherit
    mkTokenRe
    allRequiredInlineFound
    renderInline
    commentOpen
    commentClose
    mkPatterns
    ;
}
