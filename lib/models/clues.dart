/// Clue for one line: the lengths of each run of filled cells, in order.
/// An empty line gives `[0]`, following the usual Nonogram convention.
List<int> computeLineClue(List<bool> line) {
  final clue = <int>[];
  var run = 0;
  for (final filled in line) {
    if (filled) {
      run++;
    } else if (run > 0) {
      clue.add(run);
      run = 0;
    }
  }
  if (run > 0) clue.add(run);
  return clue.isEmpty ? const [0] : clue;
}

/// Clues for every row of [grid], top to bottom.
List<List<int>> computeRowClues(List<List<bool>> grid) => [
  for (final row in grid) computeLineClue(row),
];

/// Clues for every column of [grid], left to right.
List<List<int>> computeColumnClues(List<List<bool>> grid) {
  if (grid.isEmpty) return const [];
  return [
    for (var c = 0; c < grid.first.length; c++)
      computeLineClue([for (final row in grid) row[c]]),
  ];
}
