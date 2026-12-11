import 'package:material_ui/material_ui.dart';

import '../models/puzzle.dart';
import '../providers/game_provider.dart';
import '../widgets/closable_screen.dart';
import '../widgets/game_board.dart';

class HowToPlayScreen extends StatefulWidget {
  const HowToPlayScreen({super.key});

  /// The worked example: a 5x5 heart, shown solved.
  static final example = Puzzle(
    id: 'how-to-play-example',
    name: 'Heart',
    creator: '',
    solution: [
      for (final row in ['01010', '11111', '11111', '01110', '00100'])
        [for (final ch in row.split('')) ch == '1'],
    ],
  );

  @override
  State<HowToPlayScreen> createState() => _HowToPlayScreenState();
}

class _HowToPlayScreenState extends State<HowToPlayScreen> {
  // Filled to match the solution, with X marks on the blank cells, so the
  // example shows both kinds of mark.
  late final GameProvider _example = GameProvider(
    HowToPlayScreen.example,
    savedGrid: '["21212","11111","11111","21112","22122"]',
  );

  @override
  void dispose() {
    _example.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return ClosableScreen(
      title: 'How to Play',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          const _Paragraph(
            'A Nonogram is a picture hidden in a grid. Use the number clues '
            'to work out which squares are filled. When every filled square '
            'matches the picture, the puzzle is solved.',
          ),
          const _Heading('Reading the clues'),
          const _Paragraph(
            'Each row has clues on its left and each column has clues above '
            'it. A clue lists the runs of filled squares in that line, in '
            'order.',
          ),
          const _Bullet(
            '"3" means one run of 3 filled squares in a row, somewhere in '
            'the line.',
          ),
          const _Bullet(
            '"1 1" means two single squares with at least one empty square '
            'between them.',
          ),
          const _Bullet('"0" means the whole line is empty.'),
          const _Bullet(
            'Runs are always separated by at least one empty square, but '
            'the gaps can be any length.',
          ),
          const SizedBox(height: 16),
          Text('Example: the solved heart', style: textTheme.titleSmall),
          const SizedBox(height: 8),
          Center(
            child: SizedBox(
              width: 240,
              height: 240,
              // Look but don't touch: this board is for reading only. Its
              // lines are all finished, so the clues are left at full
              // strength instead of crossed out, to keep them readable
              // beside the text that explains them.
              child: IgnorePointer(
                child: GameBoard(
                  key: const Key('how-to-play-example'),
                  game: _example,
                  crossOutCompletedClues: false,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          const _Paragraph(
            'The top row\'s clue "1 1" gives two single squares. The middle '
            'rows are "5", completely filled. The bottom row\'s "1" is the '
            'point of the heart. X marks show squares known to be empty.',
          ),
          const _Heading('Controls'),
          const _Control(
            icon: Icons.touch_app,
            title: 'Tap',
            text: 'Fill a square. Tap it again to clear it.',
          ),
          const _Control(
            icon: Icons.cancel_outlined,
            title: 'Long-press',
            text:
                'Mark a square with an X to remember it is empty. Long-press '
                'again to remove the X.',
          ),
          const _Control(
            icon: Icons.swipe,
            title: 'Drag',
            text:
                'Fill or mark a whole line in one go. A drag stays in the row '
                'or column it starts in, and never overwrites the other kind '
                'of mark.',
          ),
          const _Control(
            icon: Icons.square,
            title: 'Mode button',
            text:
                'The button under the grid switches between filling and '
                'marking, so a plain tap or drag places X marks.',
          ),
          const _Heading('Tips'),
          const _Bullet(
            'Start with the biggest clues. In a 5-square line, a "4" must '
            'cover the middle 3 squares wherever it sits.',
          ),
          const _Bullet(
            'A clue is crossed out once that line\'s filled runs match it. '
            'The line fits the clue, which is not the same as being right, '
            'so a crossed-out clue can come back.',
          ),
          const _Bullet(
            'Fill in a line\'s X marks as soon as its clue is crossed out. '
            'A "0" line is crossed out once every square in it has an X.',
          ),
          const _Bullet(
            'Wrong fills are shown in red. You can turn this off in '
            'Settings for a harder game.',
          ),
          const _Bullet(
            'Your progress and time are saved. Leave at any point and the '
            'Continue button on the home screen brings you back to it.',
          ),
          const SizedBox(height: 16),
          Text(
            'Sizes: 5x5 is Easy, 10x10 is Medium and 15x15 is Hard.',
            style: textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Text(text, style: Theme.of(context).textTheme.titleLarge),
    );
  }
}

class _Paragraph extends StatelessWidget {
  const _Paragraph(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text, style: Theme.of(context).textTheme.bodyLarge),
    );
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyLarge;
    return Padding(
      padding: const EdgeInsets.only(left: 8, bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('•  ', style: style),
          Expanded(child: Text(text, style: style)),
        ],
      ),
    );
  }
}

class _Control extends StatelessWidget {
  const _Control({required this.icon, required this.title, required this.text});

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: textTheme.titleMedium),
                Text(text, style: textTheme.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
