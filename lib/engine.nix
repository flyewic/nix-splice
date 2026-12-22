{ lib }:
let
  values = import ./values.nix { inherit lib; };
  indent = import ./indent.nix { inherit lib; };
  patterns = import ./patterns.nix { inherit lib values; };

  inherit (values) valueToString isTruthy lookupVar;
  inherit (indent) stripTrailingNewline reindentLines stripCommentTail;
  inherit (patterns)
    mkTokenRe
    allRequiredInlineFound
    renderInline
    mkPatterns
    ;

  reservedKeywords = [
    "begin"
    "end"
    "if"
    "else"
    "endif"
    "next"
  ];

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
      failAt = lineNo: msg: throw "nix-splice: ${sourceName}:${toString lineNo}: ${msg}";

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

      handlePendingNext =
        state: lineNo: line: anyDirective:
        if anyDirective then
          failAt lineNo "@${prefix}:next (from line ${toString state.pendingNext.lineNo}) must be followed by a normal content line"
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
          };

      handleIf =
        state: lineNo: line: active: mIf:
        if state.block != null then
          failAt lineNo "@${prefix}:if is not allowed inside open @${prefix}:begin '${state.block.name}' (opened at line ${toString state.block.startLine})"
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
          };

      handleElse =
        state: lineNo: line:
        if state.block != null then
          failAt lineNo "unclosed @${prefix}:begin '${state.block.name}' before @${prefix}:else"
        else if state.condStack == [ ] then
          failAt lineNo "unexpected @${prefix}:else with no matching @${prefix}:if"
        else
          let
            top = builtins.head state.condStack;
            rest = builtins.tail state.condStack;
          in
          if top.inElse then
            failAt lineNo "duplicate @${prefix}:else for @${prefix}:if '${top.expr}' (opened at line ${toString top.startLine})"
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
            };

      handleEndif =
        state: lineNo: line:
        if state.block != null then
          failAt lineNo "unclosed @${prefix}:begin '${state.block.name}' before @${prefix}:endif"
        else if state.condStack == [ ] then
          failAt lineNo "unexpected @${prefix}:endif with no matching @${prefix}:if"
        else
          let
            top = builtins.head state.condStack;
            rest = builtins.tail state.condStack;
          in
          state
          // {
            out = state.out ++ (lib.optional (top.parentActive && keepMarkers) line);
            condStack = rest;
          };

      handleInBlock =
        state: lineNo: line: mBegin: mEnd:
        if mBegin != null then
          failAt lineNo "nested @${prefix}:begin '${builtins.elemAt mBegin 2}' inside open block '${state.block.name}' (opened at line ${toString state.block.startLine})"
        else if mEnd != null then
          let
            endName = builtins.elemAt mEnd 2;
          in
          if endName != state.block.name then
            failAt lineNo "mismatched @${prefix}:end '${endName}' (expected '${state.block.name}' from line ${toString state.block.startLine})"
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
          };

      handleSlot =
        state: lineNo: line: mSlot:
        let
          slotIndent = builtins.elemAt mSlot 0;
          key = builtins.elemAt mSlot 2;
          isOptional = builtins.elemAt mSlot 3 != null;
        in
        if builtins.elem key reservedKeywords then
          failAt lineNo "malformed @${prefix}:${key} directive (missing required argument)"
        else
          let
            res = lookupVar vars key;
          in
          if res.found then
            state
            // {
              out =
                state.out
                ++ (lib.optional keepMarkers line)
                ++ (reindentLines slotIndent (valueToString res.value));
            }
          else if isOptional || !strict then
            state // { out = state.out ++ (lib.optional keepMarkers line); }
          else
            failAt lineNo "missing variable '${key}'";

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
            anyDirective = builtins.any (m: m != null) [
              mIf
              mElse
              mEndif
              mBegin
              mEnd
              mNext
              mSlot
            ];
          in
          if state.pendingNext != null then
            handlePendingNext state lineNo line anyDirective
          else if mIf != null then
            handleIf state lineNo line active mIf
          else if mElse != null then
            handleElse state lineNo line
          else if mEndif != null then
            handleEndif state lineNo line
          else if !active then
            state
          else if state.block != null then
            handleInBlock state lineNo line mBegin mEnd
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
            failAt lineNo "unexpected @${prefix}:end '${builtins.elemAt mEnd 2}' with no matching begin"
          else if mNext != null then
            state
            // {
              pendingNext = {
                indent = builtins.elemAt mNext 0;
                template = stripCommentTail (builtins.elemAt mNext 1) (builtins.elemAt mNext 2);
                inherit lineNo;
                markerLine = line;
              };
            }
          else if mSlot != null then
            handleSlot state lineNo line mSlot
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
      failAt finalState.pendingNext.lineNo "@${prefix}:next has no following line"
    else if finalState.block != null then
      failAt finalState.block.startLine "unclosed @${prefix}:begin '${finalState.block.name}'"
    else if finalState.condStack != [ ] then
      let
        top = builtins.head finalState.condStack;
      in
      failAt top.startLine "unclosed @${prefix}:if '${top.expr}'"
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
