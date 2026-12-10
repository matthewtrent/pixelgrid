import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/settings_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/closable_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static const _themeLabels = {
    ThemeMode.system: 'System',
    ThemeMode.light: 'Light',
    ThemeMode.dark: 'Dark',
  };

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final textTheme = Theme.of(context).textTheme;
    return ClosableScreen(
      title: 'Settings',
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          _SectionHeader('Appearance', style: textTheme.titleSmall),
          ListTile(
            title: const Text('Theme'),
            trailing: DropdownButton<ThemeMode>(
              key: const Key('setting-theme-mode'),
              value: settings.themeMode,
              onChanged: (mode) {
                if (mode != null) settings.setThemeMode(mode);
              },
              items: [
                for (final entry in _themeLabels.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
            ),
          ),
          ListTile(
            title: const Text('Accent color'),
            trailing: DropdownButton<AccentColor>(
              key: const Key('setting-accent'),
              value: settings.accent,
              onChanged: (accent) {
                if (accent != null) settings.setAccent(accent);
              },
              items: [
                for (final accent in AccentColor.values)
                  DropdownMenuItem(
                    value: accent,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircleAvatar(radius: 8, backgroundColor: accent.seed),
                        const SizedBox(width: 8),
                        Text(accent.label),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const Divider(),
          _SectionHeader('Sound', style: textTheme.titleSmall),
          CheckboxListTile(
            key: const Key('setting-music'),
            title: const Text('Music'),
            value: settings.musicEnabled,
            onChanged: (v) => settings.setMusicEnabled(v ?? false),
          ),
          ListTile(
            title: const Text('Music volume'),
            enabled: settings.musicEnabled,
            subtitle: Slider(
              key: const Key('setting-music-volume'),
              value: settings.musicVolume.toDouble(),
              max: 100,
              divisions: 20,
              label: '${settings.musicVolume}%',
              onChanged: settings.musicEnabled
                  ? (v) => settings.previewMusicVolume(v.round())
                  : null,
              onChangeEnd: (v) => settings.setMusicVolume(v.round()),
            ),
            trailing: SizedBox(
              width: 48,
              child: Text(
                '${settings.musicVolume}%',
                key: const Key('setting-music-volume-label'),
                textAlign: TextAlign.end,
              ),
            ),
          ),
          CheckboxListTile(
            key: const Key('setting-sound-effects'),
            title: const Text('Sound effects'),
            value: settings.soundEffectsEnabled,
            onChanged: (v) => settings.setSoundEffectsEnabled(v ?? false),
          ),
          const Divider(),
          _SectionHeader('Gameplay', style: textTheme.titleSmall),
          CheckboxListTile(
            key: const Key('setting-show-mistakes'),
            title: const Text('Highlight mistakes'),
            subtitle: const Text('Show wrong fills in red as you play'),
            value: settings.showMistakes,
            onChanged: (v) => settings.setShowMistakes(v ?? false),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.text, {this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        text,
        style: style?.copyWith(color: Theme.of(context).colorScheme.primary),
      ),
    );
  }
}
