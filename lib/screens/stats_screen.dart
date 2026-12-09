import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/time_format.dart';
import '../providers/puzzle_library_provider.dart';
import '../providers/stats_provider.dart';
import '../services/app_database.dart';
import '../widgets/closable_screen.dart';

class StatsScreen extends StatelessWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // A fresh provider each time the page opens, so the numbers are current.
    return ChangeNotifierProvider<StatsProvider>(
      create: (context) =>
          StatsProvider(context.read<AppDatabase>().progress)..load(),
      child: const ClosableScreen(title: 'Stats', child: _StatsBody()),
    );
  }
}

class _StatsBody extends StatelessWidget {
  const _StatsBody();

  @override
  Widget build(BuildContext context) {
    final stats = context.watch<StatsProvider>();
    if (!stats.isLoaded) {
      if (stats.error != null) {
        return const Center(child: Text('Could not load stats.'));
      }
      return const Center(child: CircularProgressIndicator());
    }
    final counts = {
      for (final entry in context.watch<PuzzleLibraryProvider>().bySize.entries)
        entry.key: entry.value.length,
    };
    final sections = stats.sections(counts);
    final textTheme = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _StatLine(
          label: 'Total play time',
          value: formatDuration(stats.totalPlaySeconds),
          valueKey: const Key('stat-total-time'),
        ),
        const SizedBox(height: 24),
        if (sections.isEmpty) const Text('No puzzles yet.'),
        for (final section in sections) ...[
          Text(section.stats.sizeLabel, style: textTheme.titleLarge),
          const Divider(),
          _StatLine(
            label: 'Completed',
            value: section.available > 0
                ? '${section.stats.completed} / ${section.available}'
                : '${section.stats.completed}',
            valueKey: Key('stat-${section.stats.size}-completed'),
          ),
          _StatLine(
            label: 'Fastest',
            value: formatDuration(section.stats.fastestSeconds),
            valueKey: Key('stat-${section.stats.size}-fastest'),
          ),
          _StatLine(
            label: 'Average',
            value: formatDuration(section.stats.averageSeconds),
            valueKey: Key('stat-${section.stats.size}-average'),
          ),
          const SizedBox(height: 24),
        ],
      ],
    );
  }
}

class _StatLine extends StatelessWidget {
  const _StatLine({
    required this.label,
    required this.value,
    required this.valueKey,
  });

  final String label;
  final String value;
  final Key valueKey;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text('$label:')),
          Text(
            value,
            key: valueKey,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ],
      ),
    );
  }
}
