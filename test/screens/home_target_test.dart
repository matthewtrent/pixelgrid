import 'package:flutter_test/flutter_test.dart';
import 'package:pixelgrid/models/puzzle.dart';
import 'package:pixelgrid/screens/home_screen.dart';

/// A square puzzle of [size] with every cell filled; only its id, name and
/// size matter to the resolver.
Puzzle puzzle(String id, {int size = 5, String? name}) => Puzzle(
  id: id,
  name: name ?? id,
  creator: '',
  solution: List.filled(size, List.filled(size, true)),
);

/// Calls the resolver with sets of ids instead of a database.
HomeTarget? select({
  required List<Puzzle> puzzles,
  String? resumeId,
  Set<String> completed = const {},
  Set<String> inProgress = const {},
}) => HomeTarget.select(
  puzzles: puzzles,
  resumeId: resumeId,
  isCompleted: completed.contains,
  isInProgress: inProgress.contains,
);

void main() {
  final mug = puzzle('5x5-001', name: 'Mug');
  final sun = puzzle('5x5-002', name: 'Sun');
  final boat = puzzle('10x10-001', size: 10, name: 'Small Boat');
  final all = [mug, sun, boat];

  group('HomeTarget.select', () {
    test('a fresh install starts the first puzzle', () {
      final target = select(puzzles: all);

      expect(target!.puzzle.id, mug.id);
      expect(target.isResume, isFalse);
    });

    test('skips solved puzzles', () {
      final target = select(puzzles: all, completed: {mug.id, sun.id});

      expect(target!.puzzle.id, boat.id);
      expect(target.isResume, isFalse);
    });

    test('an unfinished puzzle is continued, even when a later one', () {
      // Mug is unsolved and earlier in the list, but Sun was left open, so
      // carrying on with Sun wins over starting Mug.
      final target = select(
        puzzles: all,
        resumeId: sun.id,
        inProgress: {sun.id},
      );

      expect(target!.puzzle.id, sun.id);
      expect(target.isResume, isTrue);
    });

    test('falls back to the first unsolved puzzle when the resume puzzle has '
        'gone from the list', () {
      // The remote manifest dropped Sun while it was in progress.
      final target = select(
        puzzles: [mug, boat],
        resumeId: sun.id,
        inProgress: {sun.id},
      );

      expect(target!.puzzle.id, mug.id);
      expect(target.isResume, isFalse);
    });

    test('the fallback still reads as a resume when that puzzle is unfinished',
        () {
      // Sun was played most recently but is gone; Mug is also unfinished, so
      // the button should offer to continue it rather than to start it.
      final target = select(
        puzzles: [mug, boat],
        resumeId: sun.id,
        inProgress: {sun.id, mug.id},
      );

      expect(target!.puzzle.id, mug.id);
      expect(target.isResume, isTrue);
    });

    test('returns null once everything is solved', () {
      final target = select(
        puzzles: all,
        completed: {mug.id, sun.id, boat.id},
      );

      expect(target, isNull);
    });

    test('returns null when there are no puzzles at all', () {
      expect(select(puzzles: const []), isNull);
    });

    test('a completed puzzle named by resumeId is still continued', () {
      // resumePuzzleId only ever names an unfinished puzzle, so this cannot
      // happen in practice; pinning it down keeps the precedence explicit.
      final target = select(
        puzzles: all,
        resumeId: mug.id,
        completed: {mug.id},
      );

      expect(target!.puzzle.id, mug.id);
      expect(target.isResume, isTrue);
    });
  });
}
