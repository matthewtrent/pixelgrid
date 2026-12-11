import 'clues.dart';

/// A single Nonogram puzzle. The grid is always square.
class Puzzle {
  Puzzle({
    required this.id,
    required this.name,
    required this.creator,
    required List<List<bool>> solution,
  }) : solution = List.unmodifiable(
         solution.map((row) => List<bool>.unmodifiable(row)),
       ),
       assert(solution.isNotEmpty),
       assert(solution.every((row) => row.length == solution.length));

  final String id;
  final String name;
  final String creator;

  /// `solution[row][column]` is true when the cell is filled.
  final List<List<bool>> solution;

  /// Width and height of the grid.
  int get size => solution.length;

  /// Label such as `5x5`, used to group puzzles in the list.
  String get sizeLabel => '${size}x$size';

  /// Difficulty is decided by size alone. Sizes without a name get their size
  /// label, so a new size becomes its own tier automatically.
  String get difficulty => switch (size) {
    5 => 'Easy',
    10 => 'Medium',
    15 => 'Hard',
    _ => sizeLabel,
  };

  /// This puzzle as one manifest entry, the shape [PuzzleManifest] reads.
  Map<String, Object> toJson() => {
    'id': id,
    'name': name,
    'creator': creator,
    'solution': [
      for (final row in solution)
        row.map((filled) => filled ? '1' : '0').join(),
    ],
  };

  /// Clues for each row, top to bottom.
  List<List<int>> get rowClues => computeRowClues(solution);

  /// Clues for each column, left to right.
  List<List<int>> get columnClues => computeColumnClues(solution);
}
