/// Sound effects the game can ask for.
enum GameSound {
  /// A fill stroke changed a cell (filling or erasing a fill).
  fill('fill.ogg'),

  /// A mark stroke changed a cell (placing or removing an X).
  mark('mark.ogg'),

  /// The puzzle was solved.
  win('win.ogg');

  const GameSound(this.fileName);

  /// File name inside `assets/audio/`.
  final String fileName;
}
