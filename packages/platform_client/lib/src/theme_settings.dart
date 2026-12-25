import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LearningThemeSettings extends StatefulWidget {
  const LearningThemeSettings({super.key, required this.builder});

  final Widget Function(ThemeMode mode) builder;

  @override
  State<LearningThemeSettings> createState() => _LearningThemeSettingsState();
}

class _LearningThemeSettingsState extends State<LearningThemeSettings> {
  static const _key = 'theme_mode';
  final _preferences = SharedPreferencesAsync();
  ThemeMode _mode = ThemeMode.system;

  @override
  void initState() {
    super.initState();
    unawaited(_restore());
  }

  Future<void> _restore() async {
    try {
      final saved = await _preferences.getString(_key);
      if (!mounted || _mode != ThemeMode.system) return;
      if (saved == 'light' || saved == 'dark') {
        setState(
          () => _mode = saved == 'dark' ? ThemeMode.dark : ThemeMode.light,
        );
      }
    } on Exception {
      // The system theme remains available if preferences cannot be read.
    }
  }

  void _select(ThemeMode mode) {
    setState(() => _mode = mode);
    unawaited(_save(mode));
  }

  Future<void> _save(ThemeMode mode) async {
    try {
      await _preferences.setString(_key, mode.name);
    } on Exception {
      // Keep the selected appearance for the current session.
    }
  }

  @override
  Widget build(BuildContext context) => _ThemeSettingsScope(
    mode: _mode,
    select: _select,
    child: widget.builder(_mode),
  );
}

class _ThemeSettingsScope extends InheritedWidget {
  const _ThemeSettingsScope({
    required this.mode,
    required this.select,
    required super.child,
  });

  final ThemeMode mode;
  final ValueChanged<ThemeMode> select;

  @override
  bool updateShouldNotify(_ThemeSettingsScope oldWidget) =>
      mode != oldWidget.mode || select != oldWidget.select;
}

class ThemeToggleButton extends StatelessWidget {
  const ThemeToggleButton({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context
        .dependOnInheritedWidgetOfExactType<_ThemeSettingsScope>();
    if (settings == null) return const SizedBox.shrink();
    final dark = settings.mode == ThemeMode.system
        ? MediaQuery.platformBrightnessOf(context) == Brightness.dark
        : settings.mode == ThemeMode.dark;
    return IconButton(
      tooltip: dark
          ? 'Chuyển sang giao diện sáng'
          : 'Chuyển sang giao diện tối',
      onPressed: () => settings.select(dark ? ThemeMode.light : ThemeMode.dark),
      icon: Icon(dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
    );
  }
}
