/// What the player has put in one grid cell.
enum CellState {
  /// Nothing yet.
  empty,

  /// Player believes the cell is part of the picture.
  filled,

  /// Player marked the cell with an X (believes it is blank).
  marked,
}
