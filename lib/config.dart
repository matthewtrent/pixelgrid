/// Where the app downloads extra puzzles from.
///
/// The file uses the same manifest format as the bundled
/// `assets/puzzles/<size>/puzzles.json` files, but may hold puzzles of any
/// size. It must be served over HTTPS. Set to an empty string to turn remote
/// puzzles off.
///
/// This points at `remote/puzzles.json` on the `main` branch of the app's own
/// GitHub repository, which only works while that repository is public.
const String remotePuzzlesUrl =
    'https://raw.githubusercontent.com/matthewtrent/pixelgrid/main/remote/puzzles.json';
