import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/puzzle.dart';
import '../providers/game_provider.dart';
import '../services/settings_dao.dart';
import '../widgets/app_bottom_bar.dart';
import '../widgets/game_board.dart';

class PuzzleScreen extends StatefulWidget {
  const PuzzleScreen({super.key, required this.puzzle});

  final Puzzle puzzle;

  @override
  State<PuzzleScreen> createState() => _PuzzleScreenState();
}

class _PuzzleScreenState extends State<PuzzleScreen> {
  late final GameProvider _game = GameProvider(widget.puzzle);
  bool _dialogShown = false;

  @override
  void initState() {
    super.initState();
    _game.addListener(_onGameChanged);
    context.read<SettingsDao>().getBool(SettingsDao.showMistakes).then((value) {
      if (mounted) _game.showMistakes = value;
    });
  }

  @override
  void dispose() {
    _game.removeListener(_onGameChanged);
    _game.dispose();
    super.dispose();
  }

  void _onGameChanged() {
    if (!_game.isComplete || _dialogShown) return;
    _dialogShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showCompleteDialog();
    });
  }

  Future<void> _showCompleteDialog() async {
    final backToList = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Puzzle complete!'),
        content: Text('You solved ${widget.puzzle.name}.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Back to puzzles'),
          ),
        ],
      ),
    );
    if (backToList == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final puzzle = widget.puzzle;
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(puzzle.name, style: textTheme.titleLarge),
                  ),
                  // Placeholder until the timer arrives in Task 6.
                  Text('0:00:00', style: textTheme.titleLarge),
                ],
              ),
              const SizedBox(height: 16),
              Expanded(child: GameBoard(game: _game)),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _ModeToggle(game: _game),
                  Text(
                    puzzle.creator.isEmpty
                        ? 'Creator: unknown'
                        : 'Creator: ${puzzle.creator}',
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: const AppBottomBar(),
    );
  }
}

/// Switches between fill and X-mark mode.
class _ModeToggle extends StatelessWidget {
  const _ModeToggle({required this.game});

  final GameProvider game;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: game,
      builder: (context, _) {
        final marking = game.markMode;
        return Tooltip(
          message: marking ? 'Mode: mark (X)' : 'Mode: fill',
          child: IconButton.outlined(
            key: const Key('mode-toggle'),
            onPressed: () => game.markMode = !marking,
            icon: Icon(marking ? Icons.close : Icons.square),
          ),
        );
      },
    );
  }
}
