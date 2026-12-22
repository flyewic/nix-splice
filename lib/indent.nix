{ lib }:
let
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
in
{
  inherit
    leadingWs
    commonPrefix
    stripTrailingNewline
    splitLines
    reindentLines
    stripCommentTail
    ;
}
