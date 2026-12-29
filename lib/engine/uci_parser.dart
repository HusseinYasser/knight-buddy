/// One `info` line from the engine, with the score still from the point of
/// view of the side to move (as UCI reports it).
class UciInfo {
  const UciInfo({
    required this.depth,
    required this.multipv,
    required this.cp,
    required this.mate,
    required this.pv,
    this.nodes,
    this.nps,
  });

  final int depth;
  final int multipv;

  /// Centipawns for the side to move, or null if the score is a mate.
  final int? cp;

  /// Moves to mate for the side to move (negative = being mated), or null.
  final int? mate;

  /// Principal variation in UCI notation, e.g. `['e2e4', 'e7e5']`.
  final List<String> pv;
  final int? nodes;
  final int? nps;
}

/// Parses an engine `info` line. Returns null for lines that don't carry a
/// usable score (e.g. `info string ...`, `info currmove ...`) and for partial
/// results (`lowerbound` / `upperbound`).
UciInfo? parseInfoLine(String line) {
  final t = line.trim().split(RegExp(r'\s+'));
  if (t.isEmpty || t.first != 'info') return null;

  int? depth, cp, mate, nodes, nps;
  var multipv = 1;
  var pv = <String>[];

  for (var i = 1; i < t.length; i++) {
    switch (t[i]) {
      case 'string':
        return null;
      case 'depth':
        depth = int.tryParse(t[++i]);
      case 'multipv':
        multipv = int.tryParse(t[++i]) ?? 1;
      case 'nodes':
        nodes = int.tryParse(t[++i]);
      case 'nps':
        nps = int.tryParse(t[++i]);
      case 'score':
        final kind = t[++i];
        final value = int.tryParse(t[++i]);
        if (kind == 'cp') cp = value;
        if (kind == 'mate') mate = value;
      case 'lowerbound' || 'upperbound':
        return null;
      case 'pv':
        pv = t.sublist(i + 1);
        i = t.length;
    }
  }

  if (depth == null || (cp == null && mate == null)) return null;
  return UciInfo(
    depth: depth,
    multipv: multipv,
    cp: cp,
    mate: mate,
    pv: pv,
    nodes: nodes,
    nps: nps,
  );
}

/// Parses `bestmove e2e4 [ponder e7e5]`. Returns null for non-bestmove lines.
/// For `bestmove (none)` the result is an empty string.
String? parseBestMove(String line) {
  final t = line.trim().split(RegExp(r'\s+'));
  if (t.length < 2 || t.first != 'bestmove') return null;
  return t[1] == '(none)' ? '' : t[1];
}
