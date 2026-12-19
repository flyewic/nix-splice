{ lib }:
let
  missingSentinel = {
    __nixSpliceMissing = true;
  };

  reservedKeywords = [
    "begin"
    "end"
    "if"
    "else"
    "endif"
    "next"
  ];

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

  # Leading spaces/tabs of a string.
  leadingWs =
    s:
    let
      m = builtins.match "^([ \t]*).*" s;
    in
    if m == null then "" else builtins.elemAt m 0;

  # Longest common prefix of two strings.
  commonPrefix =
    a: b:
    let
      lenA = builtins.stringLength a;
      lenB = builtins.stringLength b;
      maxLen = if lenA < lenB then lenA else lenB;
      go =
        i:
        if i >= maxLen || builtins.substring i 1 a != builtins.substring i 1 b then
          builtins.substring 0 i a
        else
          go (i + 1);
    in
    go 0;

  # Strip a single trailing newline (typical of Nix ''...'' multiline strings).
  stripTrailingNewline =
    s: if lib.hasSuffix "\n" s then builtins.substring 0 (builtins.stringLength s - 1) s else s;

  # Split text into lines, preserving empty lines.
  splitLines = s: if s == "" then [ ] else lib.splitString "\n" s;

  # Dedent a list of lines by the longest common leading whitespace across non-empty lines,
  # then apply `indent` to every non-empty line. Empty lines remain empty.
  reindentLines =
    indent: rawText:
    let
      norm = builtins.replaceStrings [ "\r\n" ] [ "\n" ] rawText;
      cleaned = stripTrailingNewline norm;
      lines = splitLines cleaned;
      isBlank = l: builtins.match "^[ \t]*$" l != null;
      nonEmptyWs = map leadingWs (builtins.filter (l: !(isBlank l)) lines);
      commonLen =
        if nonEmptyWs == [ ] then
          0
        else
          builtins.stringLength (
            lib.foldl' commonPrefix (builtins.head nonEmptyWs) (builtins.tail nonEmptyWs)
          );
    in
    if cleaned == "" then
      [ ]
    else
      map (
        l:
        if isBlank l then
          ""
        else
          indent + (builtins.substring commonLen (builtins.stringLength l - commonLen) l)
      ) lines;

  # Strip trailing closing comment delimiter (`*/` or `-->`) and surrounding whitespace.
  stripCommentTail =
    openToken: rest:
    let
      trimmed = lib.strings.trim rest;
      withoutClose =
        if openToken == "/*" then
          lib.removeSuffix "*/" trimmed
        else if openToken == "<!--" then
          lib.removeSuffix "-->" trimmed
        else
          trimmed;
    in
    lib.strings.trim withoutClose;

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
    in
    {
      beginRe = "^([ \t]*)${commentOpen}[ \t]*@${p}:begin[ \t]+([A-Za-z0-9_.-]+)${commentClose}$";
      endRe = "^([ \t]*)${commentOpen}[ \t]*@${p}:end[ \t]+([A-Za-z0-9_.-]+)${commentClose}$";
      ifRe = "^([ \t]*)${commentOpen}[ \t]*@${p}:if[ \t]+(!)?([A-Za-z0-9_.-]+)${commentClose}$";
      elseRe = "^([ \t]*)${commentOpen}[ \t]*@${p}:else${commentClose}$";
      endifRe = "^([ \t]*)${commentOpen}[ \t]*@${p}:endif${commentClose}$";
      nextRe = "^([ \t]*)${commentOpen}[ \t]*@${p}:next[ \t]+(.*)$";
      slotRe = "^([ \t]*)${commentOpen}[ \t]*@${p}:([A-Za-z0-9_.-]+)(\\?)?${commentClose}$";
    };

  # Process a list of `{ lineNo, line }` records and return a list of rendered output lines.
  spliceLines =
    {
      indexedLines,
      vars,
      prefix,
      strict,
      keepMarkers,
      tokenRe,
      pats,
      markerNeedle,
      sourceName,
    }:
    let
      inlineFor =
        lineNo:
        renderInline {
          inherit
            prefix
            tokenRe
            markerNeedle
            vars
            strict
            sourceName
            lineNo
            ;
        };

      isCondActive = stack: builtins.all (f: f.active) stack;

      step =
        state:
        { lineNo, line }:
        let
          active = isCondActive state.condStack;
          hasMarker = lib.hasInfix markerNeedle line;
        in
        # Fast path: plain line with no marker substring and no open block/pendingNext.
        if !hasMarker && state.pendingNext == null && state.block == null then
          if active then state // { out = state.out ++ [ line ]; } else state
        else
          let
            mIf = if hasMarker then builtins.match pats.ifRe line else null;
            mElse = if hasMarker then builtins.match pats.elseRe line else null;
            mEndif = if hasMarker then builtins.match pats.endifRe line else null;
            mBegin = if hasMarker then builtins.match pats.beginRe line else null;
            mEnd = if hasMarker then builtins.match pats.endRe line else null;
            mNext = if hasMarker then builtins.match pats.nextRe line else null;
            mSlot = if hasMarker then builtins.match pats.slotRe line else null;
          in
          # Handle pending `@splice:next` before anything else.
          if state.pendingNext != null then
            if
              mIf != null
              || mElse != null
              || mEndif != null
              || mBegin != null
              || mEnd != null
              || mNext != null
              || mSlot != null
            then
              throw "nix-splice: ${sourceName}:${toString lineNo}: @${prefix}:next (from line ${toString state.pendingNext.lineNo}) must be followed by a normal content line"
            else
              let
                pNext = state.pendingNext;
                canApply = allRequiredInlineFound { inherit tokenRe vars; } pNext.template;
                renderedLine =
                  if canApply then pNext.indent + (inlineFor pNext.lineNo pNext.template) else inlineFor lineNo line;
                emitted = (lib.optional keepMarkers pNext.markerLine) ++ [ renderedLine ];
              in
              state
              // {
                out = state.out ++ emitted;
                pendingNext = null;
              }
          # Conditional directives (`if` / `else` / `endif`) are always tracked, even in inactive branches.
          else if mIf != null then
            if state.block != null then
              throw "nix-splice: ${sourceName}:${toString lineNo}: @${prefix}:if is not allowed inside open @${prefix}:begin '${state.block.name}' (opened at line ${toString state.block.startLine})"
            else
              let
                negated = builtins.elemAt mIf 2 != null;
                key = builtins.elemAt mIf 3;
                res = lookupVar vars key;
                rawTruthy = if res.found then isTruthy res.value else false;
                condVal = if negated then !rawTruthy else rawTruthy;
                frame = {
                  parentActive = active;
                  rawCond = condVal;
                  active = active && condVal;
                  inElse = false;
                  startLine = lineNo;
                  expr = (if negated then "!" else "") + key;
                };
              in
              state
              // {
                out = state.out ++ (lib.optional (active && keepMarkers) line);
                condStack = [ frame ] ++ state.condStack;
              }
          else if mElse != null then
            if state.block != null then
              throw "nix-splice: ${sourceName}:${toString lineNo}: unclosed @${prefix}:begin '${state.block.name}' before @${prefix}:else"
            else if state.condStack == [ ] then
              throw "nix-splice: ${sourceName}:${toString lineNo}: unexpected @${prefix}:else with no matching @${prefix}:if"
            else
              let
                top = builtins.head state.condStack;
                rest = builtins.tail state.condStack;
              in
              if top.inElse then
                throw "nix-splice: ${sourceName}:${toString lineNo}: duplicate @${prefix}:else for @${prefix}:if '${top.expr}' (opened at line ${toString top.startLine})"
              else
                let
                  updated = top // {
                    inElse = true;
                    active = top.parentActive && !top.rawCond;
                  };
                in
                state
                // {
                  out = state.out ++ (lib.optional (top.parentActive && keepMarkers) line);
                  condStack = [ updated ] ++ rest;
                }
          else if mEndif != null then
            if state.block != null then
              throw "nix-splice: ${sourceName}:${toString lineNo}: unclosed @${prefix}:begin '${state.block.name}' before @${prefix}:endif"
            else if state.condStack == [ ] then
              throw "nix-splice: ${sourceName}:${toString lineNo}: unexpected @${prefix}:endif with no matching @${prefix}:if"
            else
              let
                top = builtins.head state.condStack;
                rest = builtins.tail state.condStack;
              in
              state
              // {
                out = state.out ++ (lib.optional (top.parentActive && keepMarkers) line);
                condStack = rest;
              }
          # Inactive conditional branch: skip everything else.
          else if !active then
            state
          # Inside an open `@splice:begin` block.
          else if state.block != null then
            if mBegin != null then
              throw "nix-splice: ${sourceName}:${toString lineNo}: nested @${prefix}:begin '${builtins.elemAt mBegin 2}' inside open block '${state.block.name}' (opened at line ${toString state.block.startLine})"
            else if mEnd != null then
              let
                endName = builtins.elemAt mEnd 2;
              in
              if endName != state.block.name then
                throw "nix-splice: ${sourceName}:${toString lineNo}: mismatched @${prefix}:end '${endName}' (expected '${state.block.name}' from line ${toString state.block.startLine})"
              else
                let
                  res = lookupVar vars state.block.name;
                  replacementLines =
                    if res.found then
                      reindentLines state.block.indent (valueToString res.value)
                    else
                      # Splice default body lines directly, preserving original line numbers and blank lines.
                      spliceLines {
                        indexedLines = state.block.defaultLines;
                        inherit
                          vars
                          prefix
                          strict
                          keepMarkers
                          tokenRe
                          pats
                          markerNeedle
                          sourceName
                          ;
                      };
                  emitted =
                    (lib.optional keepMarkers state.block.beginLine)
                    ++ replacementLines
                    ++ (lib.optional keepMarkers line);
                in
                state
                // {
                  out = state.out ++ emitted;
                  block = null;
                }
            else
              state
              // {
                block = state.block // {
                  defaultLines = state.block.defaultLines ++ [ { inherit lineNo line; } ];
                };
              }
          else if mBegin != null then
            state
            // {
              block = {
                name = builtins.elemAt mBegin 2;
                indent = builtins.elemAt mBegin 0;
                startLine = lineNo;
                beginLine = line;
                defaultLines = [ ];
              };
            }
          else if mEnd != null then
            throw "nix-splice: ${sourceName}:${toString lineNo}: unexpected @${prefix}:end '${builtins.elemAt mEnd 2}' with no matching begin"
          else if mNext != null then
            let
              indent = builtins.elemAt mNext 0;
              openTok = builtins.elemAt mNext 1;
              template = stripCommentTail openTok (builtins.elemAt mNext 2);
            in
            state
            // {
              pendingNext = {
                inherit
                  indent
                  template
                  lineNo
                  ;
                markerLine = line;
              };
            }
          else if mSlot != null then
            let
              indent = builtins.elemAt mSlot 0;
              key = builtins.elemAt mSlot 2;
              isOptional = builtins.elemAt mSlot 3 != null;
            in
            if builtins.elem key reservedKeywords then
              throw "nix-splice: ${sourceName}:${toString lineNo}: malformed @${prefix}:${key} directive (missing required argument)"
            else
              let
                res = lookupVar vars key;
              in
              if res.found then
                state
                // {
                  out =
                    state.out ++ (lib.optional keepMarkers line) ++ (reindentLines indent (valueToString res.value));
                }
              else if isOptional || !strict then
                state // { out = state.out ++ (lib.optional keepMarkers line); }
              else
                throw "nix-splice: ${sourceName}:${toString lineNo}: missing variable '${key}'"
          else
            state // { out = state.out ++ [ (inlineFor lineNo line) ]; };

      finalState = lib.foldl' step {
        out = [ ];
        block = null;
        condStack = [ ];
        pendingNext = null;
      } indexedLines;
    in
    if finalState.pendingNext != null then
      throw "nix-splice: ${sourceName}:${toString finalState.pendingNext.lineNo}: @${prefix}:next has no following line"
    else if finalState.block != null then
      throw "nix-splice: ${sourceName}:${toString finalState.block.startLine}: unclosed @${prefix}:begin '${finalState.block.name}'"
    else if finalState.condStack != [ ] then
      let
        top = builtins.head finalState.condStack;
      in
      throw "nix-splice: ${sourceName}:${toString top.startLine}: unclosed @${prefix}:if '${top.expr}'"
    else
      finalState.out;

  # Main pure-Nix splice engine.
  splice =
    {
      text,
      vars ? { },
      prefix ? "splice",
      strict ? true,
      keepMarkers ? false,
      sourceName ? "<inline>",
    }:
    let
      isCrlf = lib.hasInfix "\r\n" text;
      normalized = if isCrlf then builtins.replaceStrings [ "\r\n" ] [ "\n" ] text else text;
      hasTrailingNewline = lib.hasSuffix "\n" normalized;
      body = stripTrailingNewline normalized;
      rawLines = if normalized == "" then [ ] else lib.splitString "\n" body;
      indexedLines = lib.imap1 (i: l: {
        lineNo = i;
        line = l;
      }) rawLines;

      outLines = spliceLines {
        inherit
          indexedLines
          vars
          prefix
          strict
          keepMarkers
          sourceName
          ;
        tokenRe = mkTokenRe prefix;
        pats = mkPatterns prefix;
        markerNeedle = "@${prefix}:";
      };
    in
    if normalized == "" then
      ""
    else
      let
        joined = lib.concatStringsSep "\n" outLines;
        rendered = if hasTrailingNewline && outLines != [ ] then joined + "\n" else joined;
      in
      if isCrlf then builtins.replaceStrings [ "\n" ] [ "\r\n" ] rendered else rendered;
in
{
  inherit splice;
}
