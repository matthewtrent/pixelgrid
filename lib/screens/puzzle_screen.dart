import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/puzzle.dart';
import '../models/time_format.dart';
import '../providers/game_provider.dart';
import '../providers/progress_provider.dart';
import '../providers/settings_provider.dart';
import '../services/audio_service.dart';
import '../services/route_observer.dart';
import '../widgets/app_bottom_bar.dart';
import '../widgets/game_board.dart';
import 'puzzle_select_screen.dart';

class PuzzleScreen extends StatefulWidget {
  const PuzzleScreen({
    super.key,
    required this.puzzle,
    this.openedFromList = false,
  });

  final Puzzle puzzle;

  /// True when Puzzle Select pushed this screen, so it is still underneath
  /// and finishing can simply pop back to it. Home can also open a puzzle
  /// directly, and then there is nothing to pop back to, so finishing
  /// replaces this screen with Puzzle Select instead. Either way the player
  /// ends up on the list rather than back on Home.
  final bool openedFromList;

  @override
  State<PuzzleScreen> createState() => _PuzzleScreenState();
}

class _PuzzleScreenState extends State<PuzzleScreen>
    with WidgetsBindingObserver, RouteAware {
  late final ProgressProvider _progress;
  late final SettingsProvider _settings;
  late final GameProvider _game;

  /// Seconds of play already written to the database.
  late int _savedElapsed;

  /// True when this puzzle was already solved. A replay starts blank and is
  /// not saved as in-progress, so the completed record is kept.
  late final bool _replay;

  /// True once an in-progress row exists for this puzzle.
  late bool _hasRow;

  bool _completionHandled = false;
  bool _coveredByRoute = false;
  bool _inBackground = false;
  PageRoute<dynamic>? _subscribedRoute;

  @override
  void initState() {
    super.initState();
    _progress = context.read<ProgressProvider>();
    final saved = _progress.of(widget.puzzle.id);
    _replay = saved?.isCompleted ?? false;
    final resume = saved != null && saved.isInProgress ? saved : null;
    _hasRow = resume != null;
    _game = GameProvider(
      widget.puzzle,
      savedGrid: resume?.gridJson,
      elapsedSeconds: resume?.elapsedSeconds ?? 0,
    );
    _savedElapsed = _game.elapsedSeconds;
    _game.onCheckpoint = _save;
    _game.addListener(_onGameChanged);
    WidgetsBinding.instance.addObserver(this);
    _game.resumeClock();
    _settings = context.read<SettingsProvider>();
    _game.showMistakes = _settings.showMistakes;
    _settings.addListener(_onSettingsChanged);
    _game.onSound = context.read<AudioService>().play;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute && route != _subscribedRoute) {
      _subscribedRoute = route;
      routeObserver.subscribe(this, route);
    }
  }

  /// Settings can change while this screen is open (bottom bar > Settings).
  void _onSettingsChanged() => _game.showMistakes = _settings.showMistakes;

  @override
  void dispose() {
    _settings.removeListener(_onSettingsChanged);
    routeObserver.unsubscribe(this);
    WidgetsBinding.instance.removeObserver(this);
    _game.removeListener(_onGameChanged);
    // Notifying other screens while the tree is being torn down is not
    // allowed, so the save is deferred a moment.
    _save(deferNotify: true);
    _game.dispose();
    super.dispose();
  }

  // --- clock: runs only while this screen is visible and in the foreground ---

  @override
  void didPushNext() {
    _coveredByRoute = true;
    _syncClock();
  }

  @override
  void didPopNext() {
    _coveredByRoute = false;
    _syncClock();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _inBackground = state != AppLifecycleState.resumed;
    _syncClock();
  }

  void _syncClock() {
    if (_game.isComplete) return;
    if (_coveredByRoute || _inBackground) {
      _game.pauseClock();
      _save();
    } else {
      _game.resumeClock();
    }
  }

  // --- saving ----------------------------------------------------------------

  /// Writes the grid and time. Safe to call at any time and more than once.
  void _save({bool deferNotify = false}) {
    if (_game.isComplete) return;
    final played = _game.elapsedSeconds - _savedElapsed;
    _savedElapsed = _game.elapsedSeconds;

    final VoidCallback write;
    if (!_replay && (_hasRow || !_game.isBlank)) {
      _hasRow = true;
      final grid = _game.gridJson;
      final elapsed = _game.elapsedSeconds;
      write = () => unawaited(
        _progress.saveInProgress(
          puzzleId: widget.puzzle.id,
          size: widget.puzzle.size,
          gridJson: grid,
          elapsedSeconds: elapsed,
          playedSeconds: played,
        ),
      );
    } else if (played > 0) {
      write = () => unawaited(_progress.addPlayTime(played));
    } else {
      return;
    }
    if (deferNotify) {
      scheduleMicrotask(write);
    } else {
      write();
    }
  }

  void _onGameChanged() {
    if (!_game.isComplete || _completionHandled) return;
    _completionHandled = true;
    final played = _game.elapsedSeconds - _savedElapsed;
    _savedElapsed = _game.elapsedSeconds;
    final result = _progress.completePuzzle(
      puzzleId: widget.puzzle.id,
      size: widget.puzzle.size,
      elapsedSeconds: _game.elapsedSeconds,
      playedSeconds: played,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showCompleteDialog(result);
    });
  }

  Future<void> _showCompleteDialog(CompletionResult result) async {
    final backToList = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Puzzle complete!'),
        content: Text(
          'You solved ${widget.puzzle.name} in '
          '${formatClock(result.elapsedSeconds)}.'
          '${result.isNewBest ? '\nNew best time!' : ''}'
          '\nBest: ${formatClock(result.bestSeconds)}',
        ),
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
    if (backToList == true && mounted) _openPuzzleList();
  }

  /// Leaves a solved puzzle for Puzzle Select, whichever screen opened it.
  void _openPuzzleList() {
    final navigator = Navigator.of(context);
    if (widget.openedFromList) {
      navigator.pop();
    } else {
      navigator.pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const PuzzleSelectScreen()),
      );
    }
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
                    child: Text(
                      puzzle.name,
                      style: textTheme.titleLarge,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  // The clock always reads h:mm:ss, which is wide at large
                  // system font sizes. Scaling it down keeps every digit
                  // readable instead of overflowing the row.
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: ListenableBuilder(
                        listenable: _game,
                        builder: (context, _) => Text(
                          formatClock(_game.elapsedSeconds),
                          key: const Key('puzzle-timer'),
                          style: textTheme.titleLarge,
                          maxLines: 1,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              // The board and its controls are one block: _FittedBoard is
              // no taller than the grid it draws, so the controls sit
              // against the bottom edge of the grid instead of being pushed
              // down to the bottom bar. Whatever height is left over is
              // split above and below the block.
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(child: _FittedBoard(game: _game)),
                    const SizedBox(height: 16),
                    _BoardControls(game: _game, puzzle: puzzle),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: const AppBottomBar(),
    );
  }
}

/// The board, no taller than the grid it draws.
///
/// [GameBoard] centres itself in whatever height it is given, so on its own
/// it would leave the controls stranded at the bottom of the screen. Asking
/// [BoardGeometry] for the height the board will actually take, and giving
/// [GameBoard] exactly that, removes the slack inside it and lets the
/// controls sit against the grid. The fit is pure maths on the same
/// constraints [GameBoard] sees, so both arrive at the same cell size.
class _FittedBoard extends StatelessWidget {
  const _FittedBoard({required this.game});

  final GameProvider game;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SizedBox(
        height: BoardGeometry.fit(game.puzzle, constraints.biggest).size.height,
        child: GameBoard(game: game),
      ),
    );
  }
}

/// The mode toggle and the puzzle's creator, shown directly under the board.
class _BoardControls extends StatelessWidget {
  const _BoardControls({required this.game, required this.puzzle});

  final GameProvider game;
  final Puzzle puzzle;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _ModeToggle(game: game),
        const SizedBox(width: 12),
        // Flexible so a long creator name, or a large system font, wraps
        // instead of overflowing the row.
        Flexible(
          child: Text(
            puzzle.creator.isEmpty
                ? 'Creator: unknown'
                : 'Creator: ${puzzle.creator}',
            textAlign: TextAlign.end,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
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
